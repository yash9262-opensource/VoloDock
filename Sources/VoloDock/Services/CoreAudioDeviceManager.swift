import AudioToolbox
import CoreAudio
import Foundation

final class CoreAudioDeviceManager {
    static let syncAggregateUID = "com.volodock.sync.multioutput"
    static let syncAggregateName = "VoloDock Sync Output"

    var onDevicesChanged: (() -> Void)?
    var onDefaultDeviceChanged: (() -> Void)?
    var onMasterVolumeChanged: ((Float, Bool) -> Void)?

    private(set) var devices: [OutputDevice] = []
    private(set) var currentDefaultUID: String = ""
    private(set) var masterVolume: Float = 0.85
    private(set) var masterMuted: Bool = false

    private(set) var syncAggregateDeviceID: AudioObjectID = kAudioObjectUnknown
    private var previousSingleOutputUID: String?
    private var volumeListenerDeviceID: AudioObjectID = kAudioObjectUnknown

    private let listenerQueue = DispatchQueue(label: "com.volodock.coreaudio.listeners")
    private var devicesListenerBlock: AudioObjectPropertyListenerBlock?
    private var defaultListenerBlock: AudioObjectPropertyListenerBlock?
    private var volumeListenerBlock: AudioObjectPropertyListenerBlock?
    private var muteListenerBlock: AudioObjectPropertyListenerBlock?

    init() {
        refreshDevices()
        installSystemListeners()
    }

    deinit {
        removeSystemListeners()
        teardown()
    }

    // MARK: - Device Enumeration

    func refreshDevices(preserving syncSettings: SyncSettings? = nil) {
        let systemObj = AudioObjectID(kAudioObjectSystemObject)
        let deviceIDs = CoreAudioHelpers.getObjectIDArrayProperty(
            objectID: systemObj,
            selector: kAudioHardwarePropertyDevices
        )

        var newDevices: [OutputDevice] = []

        for devID in deviceIDs {
            let channels = CoreAudioHelpers.outputChannelCount(for: devID)
            guard channels > 0 else { continue }

            guard let uid = CoreAudioHelpers.getStringProperty(
                objectID: devID,
                selector: kAudioDevicePropertyDeviceUID
            ), !uid.isEmpty else {
                continue
            }

            // Skip VoloDock's own aggregate/tap virtual devices
            if uid.hasPrefix("com.volodock.") {
                continue
            }

            let rawName = CoreAudioHelpers.getStringProperty(
                objectID: devID,
                selector: kAudioObjectPropertyName
            ) ?? "Output Device"

            let transport = CoreAudioHelpers.getUInt32Property(
                objectID: devID,
                selector: kAudioDevicePropertyTransportType
            ) ?? 0

            let isBuiltIn = (transport == kAudioDeviceTransportTypeBuiltIn)
            let lowerName = rawName.lowercased()
            let isBuiltInSpeaker = isBuiltIn && !lowerName.contains("headphone") && !lowerName.contains("headset")

            let displayName: String
            if isBuiltIn {
                displayName = MacModelDetector.shared.builtInSpeakerDisplayName(rawCoreAudioName: rawName)
            } else {
                displayName = rawName
            }

            let deviceType = classifyDevice(name: displayName, transport: transport, isBuiltInSpeaker: isBuiltInSpeaker)
            let codecLabel = codecLabel(for: transport)
            let battery: Int? = (transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE)
                ? BluetoothBatteryReader.shared.batteryPercent(for: rawName)
                : nil

            let supportsVol = CoreAudioHelpers.hasProperty(
                objectID: devID,
                selector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                scope: kAudioDevicePropertyScopeOutput
            ) || CoreAudioHelpers.hasProperty(
                objectID: devID,
                selector: kAudioDevicePropertyVolumeScalar,
                scope: kAudioDevicePropertyScopeOutput,
                element: 1
            )

            let savedTrim = syncSettings?.trims[uid] ?? devices.first(where: { $0.id == uid })?.trim ?? 1.0
            let savedOffset = syncSettings?.offsetsMs[uid] ?? devices.first(where: { $0.id == uid })?.offsetMs ?? 0

            newDevices.append(
                OutputDevice(
                    id: uid,
                    audioDeviceID: devID,
                    name: rawName,
                    displayName: displayName,
                    type: deviceType,
                    codecLabel: codecLabel,
                    batteryPercent: battery,
                    isBuiltIn: isBuiltIn,
                    isBuiltInSpeaker: isBuiltInSpeaker,
                    trim: savedTrim,
                    offsetMs: savedOffset,
                    supportsHardwareVolume: supportsVol
                )
            )
        }

        // Put built-in speaker first, then Bluetooth, then everything else
        newDevices.sort { lhs, rhs in
            if lhs.isBuiltInSpeaker != rhs.isBuiltInSpeaker { return lhs.isBuiltInSpeaker }
            if lhs.isBluetooth != rhs.isBluetooth { return lhs.isBluetooth }
            return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
        }

        devices = newDevices

        if let defaultID = CoreAudioHelpers.getUInt32Property(
            objectID: systemObj,
            selector: kAudioHardwarePropertyDefaultOutputDevice
        ) {
            if let uid = CoreAudioHelpers.getStringProperty(objectID: defaultID, selector: kAudioDevicePropertyDeviceUID) {
                currentDefaultUID = uid
            }
            installVolumeListeners(for: defaultID)
            let (vol, muted) = readVolumeAndMute(for: defaultID)
            masterVolume = vol
            masterMuted = muted
        }
    }

    // MARK: - Selection & Volume

    @discardableResult
    func setDefaultOutput(uid: String) -> Bool {
        guard let devID = CoreAudioHelpers.translateUIDToDeviceID(uid) else { return false }
        let systemObj = AudioObjectID(kAudioObjectSystemObject)
        let s1 = CoreAudioHelpers.setUInt32Property(
            objectID: systemObj,
            selector: kAudioHardwarePropertyDefaultOutputDevice,
            value: devID
        )
        _ = CoreAudioHelpers.setUInt32Property(
            objectID: systemObj,
            selector: kAudioHardwarePropertyDefaultSystemOutputDevice,
            value: devID
        )
        if s1 == noErr {
            currentDefaultUID = uid
            installVolumeListeners(for: devID)
            let (vol, muted) = readVolumeAndMute(for: devID)
            masterVolume = vol
            masterMuted = muted
            return true
        }
        return false
    }

    func activeTargetDeviceID() -> AudioObjectID? {
        if syncAggregateDeviceID != kAudioObjectUnknown {
            return syncAggregateDeviceID
        }
        return CoreAudioHelpers.getUInt32Property(
            objectID: AudioObjectID(kAudioObjectSystemObject),
            selector: kAudioHardwarePropertyDefaultOutputDevice
        )
    }

    func setMasterVolume(_ volume: Float) {
        let clamped = max(0.0, min(1.0, volume))
        masterVolume = clamped

        if syncAggregateDeviceID != kAudioObjectUnknown,
           let subUIDs = currentSyncSubDeviceUIDs() {
            // Apply master scale across all synced devices using each device's trim
            for uid in subUIDs {
                let trim = devices.first(where: { $0.id == uid })?.trim ?? 1.0
                if let devID = CoreAudioHelpers.translateUIDToDeviceID(uid) {
                    writeVolume(clamped * trim, to: devID)
                }
            }
            return
        }

        if let devID = CoreAudioHelpers.getUInt32Property(
            objectID: AudioObjectID(kAudioObjectSystemObject),
            selector: kAudioHardwarePropertyDefaultOutputDevice
        ) {
            writeVolume(clamped, to: devID)
            if clamped > 0.005 && masterMuted {
                setMasterMute(false)
            }
        }
    }

    func setMasterMute(_ muted: Bool) {
        masterMuted = muted
        if let devID = CoreAudioHelpers.getUInt32Property(
            objectID: AudioObjectID(kAudioObjectSystemObject),
            selector: kAudioHardwarePropertyDefaultOutputDevice
        ) {
            _ = CoreAudioHelpers.setUInt32Property(
                objectID: devID,
                selector: kAudioDevicePropertyMute,
                value: muted ? 1 : 0,
                scope: kAudioDevicePropertyScopeOutput
            )
        }
    }

    func setSubDeviceTrim(uid: String, trim: Float) {
        let clamped = max(0.0, min(1.0, trim))
        if let idx = devices.firstIndex(where: { $0.id == uid }) {
            devices[idx].trim = clamped
        }
        if let devID = CoreAudioHelpers.translateUIDToDeviceID(uid) {
            writeVolume(masterVolume * clamped, to: devID)
        }
    }

    // MARK: - Multi-Bluetooth Sync Aggregate Device

    @discardableResult
    func enableSyncOutput(deviceUIDs: [String], trims: [String: Float], offsetsMs: [String: Int]) -> (Bool, String?) {
        let validUIDs = deviceUIDs.filter { CoreAudioHelpers.translateUIDToDeviceID($0) != nil }
        guard validUIDs.count >= 2 else {
            return (false, "Select at least 2 output devices for Sync Listening.")
        }

        if syncAggregateDeviceID == kAudioObjectUnknown && !currentDefaultUID.hasPrefix("com.volodock.") && !currentDefaultUID.isEmpty {
            previousSingleOutputUID = currentDefaultUID
        }

        destroySyncAggregateDeviceOnly()

        let primaryUID = validUIDs[0]
        let primaryID = CoreAudioHelpers.translateUIDToDeviceID(primaryUID) ?? kAudioObjectUnknown
        let sampleRate = CoreAudioHelpers.getFloat64Property(
            objectID: primaryID,
            selector: kAudioDevicePropertyNominalSampleRate
        ) ?? 48000.0

        // Shift offsets so the minimum extra output latency is 0 frames (relative ms offset -40..+40 works cleanly)
        let rawOffsets = validUIDs.map { offsetsMs[$0] ?? 0 }
        let minOffset = rawOffsets.min() ?? 0

        let subDevices: [[String: Any]] = validUIDs.enumerated().map { idx, uid in
            let offsetMs = offsetsMs[uid] ?? 0
            let relativeMs = max(0, offsetMs - minOffset)
            let extraFrames = Int((Double(relativeMs) / 1000.0) * sampleRate)

            return [
                kAudioSubDeviceUIDKey: uid,
                kAudioSubDeviceDriftCompensationKey: (idx == 0 ? 0 : 1) as NSNumber,
                kAudioSubDeviceDriftCompensationQualityKey: Int(kAudioAggregateDriftCompensationHighQuality) as NSNumber,
                kAudioSubDeviceExtraOutputLatencyKey: extraFrames as NSNumber
            ]
        }

        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey: Self.syncAggregateName,
            kAudioAggregateDeviceUIDKey: Self.syncAggregateUID,
            kAudioAggregateDeviceMainSubDeviceKey: primaryUID,
            kAudioAggregateDeviceIsPrivateKey: 0 as NSNumber,
            kAudioAggregateDeviceIsStackedKey: 0 as NSNumber,
            kAudioAggregateDeviceSubDeviceListKey: subDevices
        ]

        var newDeviceID: AudioObjectID = kAudioObjectUnknown
        let status = AudioHardwareCreateAggregateDevice(description as CFDictionary, &newDeviceID)
        guard status == noErr, newDeviceID != kAudioObjectUnknown else {
            return (false, "Could not create Multi-Output Sync device (OSStatus \(status)).")
        }

        syncAggregateDeviceID = newDeviceID

        // Apply trim volumes to each subdevice
        for uid in validUIDs {
            let trim = trims[uid] ?? 1.0
            if let devID = CoreAudioHelpers.translateUIDToDeviceID(uid) {
                writeVolume(masterVolume * trim, to: devID)
            }
        }

        // Route system default output to the new mirrored aggregate device
        _ = setDefaultOutput(uid: Self.syncAggregateUID)
        return (true, nil)
    }

    func disableSyncOutput() {
        let fallbackUID = previousSingleOutputUID
            ?? devices.first(where: { $0.isBuiltInSpeaker })?.id
            ?? devices.first?.id

        if let uid = fallbackUID, CoreAudioHelpers.translateUIDToDeviceID(uid) != nil {
            _ = setDefaultOutput(uid: uid)
        }

        destroySyncAggregateDeviceOnly()
        previousSingleOutputUID = nil
    }

    func teardown() {
        if syncAggregateDeviceID != kAudioObjectUnknown {
            disableSyncOutput()
        }
    }

    private func destroySyncAggregateDeviceOnly() {
        if syncAggregateDeviceID != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(syncAggregateDeviceID)
            syncAggregateDeviceID = kAudioObjectUnknown
        } else if let staleID = CoreAudioHelpers.translateUIDToDeviceID(Self.syncAggregateUID) {
            AudioHardwareDestroyAggregateDevice(staleID)
        }
    }

    private func currentSyncSubDeviceUIDs() -> [String]? {
        guard syncAggregateDeviceID != kAudioObjectUnknown else { return nil }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioAggregateDevicePropertyFullSubDeviceList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(syncAggregateDeviceID, &address) else { return nil }
        var cfArray: Unmanaged<CFArray>?
        var size = UInt32(MemoryLayout<Unmanaged<CFArray>?>.size)
        guard AudioObjectGetPropertyData(syncAggregateDeviceID, &address, 0, nil, &size, &cfArray) == noErr,
              let array = cfArray?.takeRetainedValue() as? [String] else {
            return nil
        }
        return array
    }

    // MARK: - Volume Helpers

    private func readVolumeAndMute(for deviceID: AudioObjectID) -> (Float, Bool) {
        let vol = CoreAudioHelpers.getFloat32Property(
            objectID: deviceID,
            selector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            scope: kAudioDevicePropertyScopeOutput
        ) ?? CoreAudioHelpers.getFloat32Property(
            objectID: deviceID,
            selector: kAudioDevicePropertyVolumeScalar,
            scope: kAudioDevicePropertyScopeOutput,
            element: 1
        ) ?? masterVolume

        let muteVal = CoreAudioHelpers.getUInt32Property(
            objectID: deviceID,
            selector: kAudioDevicePropertyMute,
            scope: kAudioDevicePropertyScopeOutput
        ) ?? 0

        return (max(0, min(1, vol)), muteVal != 0)
    }

    private func writeVolume(_ volume: Float, to deviceID: AudioObjectID) {
        let clamped = max(0, min(1, volume))
        if CoreAudioHelpers.isPropertySettable(
            objectID: deviceID,
            selector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            scope: kAudioDevicePropertyScopeOutput
        ) {
            _ = CoreAudioHelpers.setFloat32Property(
                objectID: deviceID,
                selector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                value: clamped,
                scope: kAudioDevicePropertyScopeOutput
            )
            return
        }

        // Fallback to stereo channels 1 and 2
        for ch: UInt32 in [1, 2] {
            if CoreAudioHelpers.isPropertySettable(
                objectID: deviceID,
                selector: kAudioDevicePropertyVolumeScalar,
                scope: kAudioDevicePropertyScopeOutput,
                element: ch
            ) {
                _ = CoreAudioHelpers.setFloat32Property(
                    objectID: deviceID,
                    selector: kAudioDevicePropertyVolumeScalar,
                    value: clamped,
                    scope: kAudioDevicePropertyScopeOutput,
                    element: ch
                )
            }
        }
    }

    // MARK: - Classification

    private func classifyDevice(name: String, transport: UInt32, isBuiltInSpeaker: Bool) -> DeviceType {
        let lower = name.lowercased()
        if isBuiltInSpeaker {
            return .speaker
        }
        if lower.contains("airpods") || lower.contains("buds") || lower.contains("ear") || lower.contains("beats fit") || lower.contains("wf-1000") {
            return .earbuds
        }
        if lower.contains("headphone") || lower.contains("headset") || lower.contains("xm") || lower.contains("bose") || lower.contains("studio") || lower.contains("qc") || lower.contains("max") {
            return .headphones
        }
        switch transport {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            return .headphones
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeThunderbolt:
            return .display
        case kAudioDeviceTransportTypeUSB:
            return .usb
        case kAudioDeviceTransportTypeAirPlay:
            return .airplay
        default:
            return .speaker
        }
    }

    private func codecLabel(for transport: UInt32) -> String {
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: return "Built-in"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return "Bluetooth"
        case kAudioDeviceTransportTypeUSB: return "USB"
        case kAudioDeviceTransportTypeAirPlay: return "AirPlay"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: return "HDMI"
        case kAudioDeviceTransportTypeThunderbolt: return "Thunderbolt"
        case kAudioDeviceTransportTypeVirtual, kAudioDeviceTransportTypeAggregate: return "Virtual"
        default: return "Audio"
        }
    }

    // MARK: - Property Listeners

    private func installSystemListeners() {
        let systemObj = AudioObjectID(kAudioObjectSystemObject)

        var devicesAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let devBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self else { return }
            self.refreshDevices()
            self.onDevicesChanged?()
        }
        devicesListenerBlock = devBlock
        AudioObjectAddPropertyListenerBlock(systemObj, &devicesAddr, listenerQueue, devBlock)

        var defaultAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let defBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self else { return }
            self.refreshDevices()
            self.onDefaultDeviceChanged?()
        }
        defaultListenerBlock = defBlock
        AudioObjectAddPropertyListenerBlock(systemObj, &defaultAddr, listenerQueue, defBlock)
    }

    private func installVolumeListeners(for deviceID: AudioObjectID) {
        if volumeListenerDeviceID == deviceID { return }
        removeVolumeListeners()
        volumeListenerDeviceID = deviceID

        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &volAddr) {
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                guard let self else { return }
                let (vol, muted) = self.readVolumeAndMute(for: deviceID)
                self.masterVolume = vol
                self.masterMuted = muted
                self.onMasterVolumeChanged?(vol, muted)
            }
            volumeListenerBlock = block
            AudioObjectAddPropertyListenerBlock(deviceID, &volAddr, listenerQueue, block)
        }

        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &muteAddr) {
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                guard let self else { return }
                let (vol, muted) = self.readVolumeAndMute(for: deviceID)
                self.masterVolume = vol
                self.masterMuted = muted
                self.onMasterVolumeChanged?(vol, muted)
            }
            muteListenerBlock = block
            AudioObjectAddPropertyListenerBlock(deviceID, &muteAddr, listenerQueue, block)
        }
    }

    private func removeVolumeListeners() {
        guard volumeListenerDeviceID != kAudioObjectUnknown else { return }
        if let block = volumeListenerBlock {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(volumeListenerDeviceID, &addr, listenerQueue, block)
            volumeListenerBlock = nil
        }
        if let block = muteListenerBlock {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(volumeListenerDeviceID, &addr, listenerQueue, block)
            muteListenerBlock = nil
        }
        volumeListenerDeviceID = kAudioObjectUnknown
    }

    private func removeSystemListeners() {
        removeVolumeListeners()
        let systemObj = AudioObjectID(kAudioObjectSystemObject)
        if let block = devicesListenerBlock {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDevices,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(systemObj, &addr, listenerQueue, block)
            devicesListenerBlock = nil
        }
        if let block = defaultListenerBlock {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(systemObj, &addr, listenerQueue, block)
            defaultListenerBlock = nil
        }
    }
}
