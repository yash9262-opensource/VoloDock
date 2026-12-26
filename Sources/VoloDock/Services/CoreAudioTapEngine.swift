import AppKit
import AudioToolbox
import CoreAudio
import Darwin
import Foundation
import UniformTypeIdentifiers

// MARK: - Lock-free-friendly real-time DSP State

final class DSPState {
    private var lock = os_unfair_lock()
    private var _targetGain: Float = 1.0
    private var _currentGain: Float = 1.0
    private var _peakLevel: Float = 0.0

    var targetGain: Float {
        get {
            os_unfair_lock_lock(&lock)
            defer { os_unfair_lock_unlock(&lock) }
            return _targetGain
        }
        set {
            os_unfair_lock_lock(&lock)
            _targetGain = max(0.0, min(2.0, newValue))
            os_unfair_lock_unlock(&lock)
        }
    }

    func consumePeak() -> Float {
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        let peak = _peakLevel
        _peakLevel *= 0.82
        return peak
    }

    func process(input: UnsafePointer<AudioBufferList>?, output: UnsafeMutablePointer<AudioBufferList>?) {
        guard let output else { return }

        os_unfair_lock_lock(&lock)
        let target = _targetGain
        var gain = _currentGain
        os_unfair_lock_unlock(&lock)

        let outList = UnsafeMutableAudioBufferListPointer(output)
        let smoothing: Float = 0.004
        var maxSample: Float = 0.0

        guard let input else {
            // No input buffers: clear output to silence
            for i in 0..<outList.count {
                if let ptr = outList[i].mData {
                    memset(ptr, 0, Int(outList[i].mDataByteSize))
                }
            }
            return
        }

        let inList = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        let bufferCount = min(inList.count, outList.count)

        if bufferCount > 0 {
            for b in 0..<bufferCount {
                guard let inData = inList[b].mData,
                      let outData = outList[b].mData else { continue }

                let byteCount = min(Int(inList[b].mDataByteSize), Int(outList[b].mDataByteSize))
                let sampleCount = byteCount / MemoryLayout<Float>.size
                let inPtr = inData.assumingMemoryBound(to: Float.self)
                let outPtr = outData.assumingMemoryBound(to: Float.self)

                let channels = max(1, Int(outList[b].mNumberChannels))
                if channels == 1 {
                    for s in 0..<sampleCount {
                        gain += (target - gain) * smoothing
                        let raw = inPtr[s]
                        let scaled = raw * gain
                        let outVal = gain > 1.01 ? tanhf(scaled) : scaled
                        outPtr[s] = outVal
                        let absVal = abs(outVal)
                        if absVal > maxSample { maxSample = absVal }
                    }
                } else {
                    // Interleaved multi-channel: advance gain once per frame
                    let frameCount = sampleCount / channels
                    for f in 0..<frameCount {
                        gain += (target - gain) * smoothing
                        let base = f * channels
                        for c in 0..<channels {
                            let idx = base + c
                            let raw = inPtr[idx]
                            let scaled = raw * gain
                            let outVal = gain > 1.01 ? tanhf(scaled) : scaled
                            outPtr[idx] = outVal
                            let absVal = abs(outVal)
                            if absVal > maxSample { maxSample = absVal }
                        }
                    }
                }
            }
        }

        // Zero any extra output buffers if output has more buffers than input
        if outList.count > bufferCount {
            for b in bufferCount..<outList.count {
                if let ptr = outList[b].mData {
                    memset(ptr, 0, Int(outList[b].mDataByteSize))
                }
            }
        }

        os_unfair_lock_lock(&lock)
        _currentGain = gain
        let clampedPeak = min(1.0, maxSample * 1.15)
        if clampedPeak > _peakLevel {
            _peakLevel = clampedPeak
        }
        os_unfair_lock_unlock(&lock)
    }
}

// MARK: - Per-App Tap Session

private final class AppTapSession {
    let appID: String
    let processObjectIDs: [AudioObjectID]
    let targetDeviceUID: String
    let tapID: AudioObjectID
    let aggregateDeviceID: AudioObjectID
    let ioProcID: AudioDeviceIOProcID
    let dsp: DSPState

    init(
        appID: String,
        processObjectIDs: [AudioObjectID],
        targetDeviceUID: String,
        tapID: AudioObjectID,
        aggregateDeviceID: AudioObjectID,
        ioProcID: AudioDeviceIOProcID,
        dsp: DSPState
    ) {
        self.appID = appID
        self.processObjectIDs = processObjectIDs
        self.targetDeviceUID = targetDeviceUID
        self.tapID = tapID
        self.aggregateDeviceID = aggregateDeviceID
        self.ioProcID = ioProcID
        self.dsp = dsp
    }

    func destroy() {
        AudioDeviceStop(aggregateDeviceID, ioProcID)
        AudioDeviceDestroyIOProcID(aggregateDeviceID, ioProcID)
        AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
        AudioHardwareDestroyProcessTap(tapID)
    }
}

// MARK: - CoreAudio Process Tap Engine (macOS 14.2+)

final class CoreAudioTapEngine {
    var onProcessesChanged: (() -> Void)?

    private(set) var permissionDenied: Bool = false
    private var sessions: [String: AppTapSession] = [:]
    private let ioQueue = DispatchQueue(label: "com.volodock.tapengine.io")
    private let listenerQueue = DispatchQueue(label: "com.volodock.tapengine.listeners")
    private var processListListenerBlock: AudioObjectPropertyListenerBlock?
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    var activeTapCount: Int { sessions.count }

    init() {
        installProcessListener()
    }

    deinit {
        removeProcessListener()
        destroyAllTaps()
    }

    // MARK: - Active Audio Process Discovery

    func discoverActiveApps(existing: [ActiveAudioApp]) -> [ActiveAudioApp] {
        let systemObj = AudioObjectID(kAudioObjectSystemObject)
        let procIDs = CoreAudioHelpers.getObjectIDArrayProperty(
            objectID: systemObj,
            selector: kAudioHardwarePropertyProcessObjectList
        )

        var grouped: [String: (owner: NSRunningApplication, procIDs: [AudioObjectID], isRunningOutput: Bool)] = [:]

        for procID in procIDs {
            guard let pidVal = CoreAudioHelpers.getUInt32Property(
                objectID: procID,
                selector: kAudioProcessPropertyPID
            ) else { continue }
            let pid = pid_t(pidVal)
            guard pid > 0, pid != ownPID else { continue }

            let isRunningOutput = (CoreAudioHelpers.getUInt32Property(
                objectID: procID,
                selector: kAudioProcessPropertyIsRunningOutput
            ) ?? 0) != 0

            let isRunning = (CoreAudioHelpers.getUInt32Property(
                objectID: procID,
                selector: kAudioProcessPropertyIsRunning
            ) ?? 0) != 0

            guard isRunningOutput || isRunning else { continue }

            // Ignore pure background system daemons without a owning GUI app
            guard let ownerApp = resolveOwnerApplication(for: pid) else { continue }
            if ownerApp.processIdentifier == ownPID { continue }
            let bundleID = ownerApp.bundleIdentifier ?? "pid-\(ownerApp.processIdentifier)"
            if bundleID == "com.apple.controlcenter" ||
               bundleID == "com.apple.loginwindow" ||
               bundleID == "com.apple.SystemUIServer" {
                continue
            }

            if var entry = grouped[bundleID] {
                if !entry.procIDs.contains(procID) {
                    entry.procIDs.append(procID)
                }
                entry.isRunningOutput = entry.isRunningOutput || isRunningOutput
                grouped[bundleID] = entry
            } else {
                grouped[bundleID] = (owner: ownerApp, procIDs: [procID], isRunningOutput: isRunningOutput)
            }
        }

        // Only surface apps that are actively outputting audio, or already known in our mixer list
        let existingByID = Dictionary(uniqueKeysWithValues: existing.map { ($0.id, $0) })

        var results: [ActiveAudioApp] = []
        for (bundleID, entry) in grouped {
            let prev = existingByID[bundleID]
            guard entry.isRunningOutput || (prev != nil && (abs((prev?.volume ?? 1.0) - 1.0) > 0.01 || prev?.isMuted == true || prev?.outputDeviceUID != nil)) else {
                continue
            }

            let appName = entry.owner.localizedName ?? bundleID.split(separator: ".").last.map(String.init) ?? "App"
            let icon = entry.owner.icon ?? NSWorkspace.shared.icon(for: .applicationBundle)
            let isComm = ActiveAudioApp.communicationBundleIDs.contains(bundleID) ||
                         appName.localizedCaseInsensitiveContains("discord") ||
                         appName.localizedCaseInsensitiveContains("zoom") ||
                         appName.localizedCaseInsensitiveContains("facetime")

            let app = ActiveAudioApp(
                id: bundleID,
                pid: entry.owner.processIdentifier,
                bundleID: bundleID,
                name: appName,
                icon: icon,
                processObjectIDs: entry.procIDs.sorted(),
                isPlaying: entry.isRunningOutput,
                volume: prev?.volume ?? 1.0,
                isMuted: prev?.isMuted ?? false,
                outputDeviceUID: prev?.outputDeviceUID,
                peakLevel: prev?.peakLevel ?? 0.0,
                isDucked: prev?.isDucked ?? false,
                isCommunicationApp: isComm
            )
            results.append(app)
        }

        results.sort { lhs, rhs in
            if lhs.isPlaying != rhs.isPlaying { return lhs.isPlaying }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        return results
    }

    // MARK: - Tap Lifecycle & Gain Sync

    /// Ensures a Core Audio Process Tap exists for `app` if needed (non-unity gain, muted, soloed, routed, or ducked).
    func syncTap(
        for app: ActiveAudioApp,
        effectiveGain: Float,
        targetDeviceUID: String
    ) {
        let needsTap = abs(effectiveGain - 1.0) > 0.015 ||
                       app.isMuted ||
                       app.isDucked ||
                       app.outputDeviceUID != nil

        if !needsTap {
            if let existing = sessions[app.id] {
                existing.destroy()
                sessions.removeValue(forKey: app.id)
            }
            return
        }

        guard !app.processObjectIDs.isEmpty, !targetDeviceUID.isEmpty else { return }

        if let existing = sessions[app.id] {
            let sameProcs = existing.processObjectIDs == app.processObjectIDs
            let sameDevice = existing.targetDeviceUID == targetDeviceUID
            if sameProcs && sameDevice {
                existing.dsp.targetGain = effectiveGain
                return
            }
            existing.destroy()
            sessions.removeValue(forKey: app.id)
        }

        if let session = createTapSession(
            appID: app.id,
            processObjectIDs: app.processObjectIDs,
            targetDeviceUID: targetDeviceUID,
            initialGain: effectiveGain
        ) {
            permissionDenied = false
            sessions[app.id] = session
        }
    }

    func updateGain(for appID: String, gain: Float) {
        sessions[appID]?.dsp.targetGain = gain
    }

    func consumePeak(for appID: String) -> Float {
        sessions[appID]?.dsp.consumePeak() ?? 0.0
    }

    func pruneSessions(keeping activeIDs: Set<String>) {
        let stale = sessions.keys.filter { !activeIDs.contains($0) }
        for id in stale {
            sessions[id]?.destroy()
            sessions.removeValue(forKey: id)
        }
    }

    func destroyAllTaps() {
        for session in sessions.values {
            session.destroy()
        }
        sessions.removeAll()
    }

    func resetPermissionFlag() {
        permissionDenied = false
    }

    // MARK: - Private Core Audio Tap Creation

    private func createTapSession(
        appID: String,
        processObjectIDs: [AudioObjectID],
        targetDeviceUID: String,
        initialGain: Float
    ) -> AppTapSession? {
        let desc = CATapDescription(stereoMixdownOfProcesses: processObjectIDs)
        desc.name = "VoloDock-\(appID)"
        desc.isPrivate = true
        desc.muteBehavior = .mutedWhenTapped

        var tapID: AudioObjectID = kAudioObjectUnknown
        let tapStatus = AudioHardwareCreateProcessTap(desc, &tapID)
        guard tapStatus == noErr, tapID != kAudioObjectUnknown else {
            // Permission denied or unsupported process tap
            permissionDenied = true
            return nil
        }

        let aggregateUID = "com.volodock.tap.\(UUID().uuidString)"
        let aggregateDescription: [String: Any] = [
            kAudioAggregateDeviceNameKey: "VoloDock Tap (\(appID))",
            kAudioAggregateDeviceUIDKey: aggregateUID,
            kAudioAggregateDeviceMainSubDeviceKey: targetDeviceUID,
            kAudioAggregateDeviceIsPrivateKey: 1 as NSNumber,
            kAudioAggregateDeviceIsStackedKey: 0 as NSNumber,
            kAudioAggregateDeviceTapAutoStartKey: 1 as NSNumber,
            kAudioAggregateDeviceSubDeviceListKey: [
                [
                    kAudioSubDeviceUIDKey: targetDeviceUID
                ]
            ],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapUIDKey: desc.uuid.uuidString,
                    kAudioSubTapDriftCompensationKey: 1 as NSNumber
                ]
            ]
        ]

        var aggregateID: AudioObjectID = kAudioObjectUnknown
        let aggStatus = AudioHardwareCreateAggregateDevice(aggregateDescription as CFDictionary, &aggregateID)
        guard aggStatus == noErr, aggregateID != kAudioObjectUnknown else {
            AudioHardwareDestroyProcessTap(tapID)
            return nil
        }

        let dsp = DSPState()
        dsp.targetGain = initialGain

        var ioProcID: AudioDeviceIOProcID?
        let procStatus = AudioDeviceCreateIOProcIDWithBlock(
            &ioProcID,
            aggregateID,
            ioQueue
        ) { _, inInputData, _, outOutputData, _ in
            dsp.process(input: inInputData, output: outOutputData)
        }

        guard procStatus == noErr, let validIOProc = ioProcID else {
            AudioHardwareDestroyAggregateDevice(aggregateID)
            AudioHardwareDestroyProcessTap(tapID)
            return nil
        }

        let startStatus = AudioDeviceStart(aggregateID, validIOProc)
        guard startStatus == noErr else {
            AudioDeviceDestroyIOProcID(aggregateID, validIOProc)
            AudioHardwareDestroyAggregateDevice(aggregateID)
            AudioHardwareDestroyProcessTap(tapID)
            return nil
        }

        return AppTapSession(
            appID: appID,
            processObjectIDs: processObjectIDs,
            targetDeviceUID: targetDeviceUID,
            tapID: tapID,
            aggregateDeviceID: aggregateID,
            ioProcID: validIOProc,
            dsp: dsp
        )
    }

    // MARK: - Helper Process -> Parent GUI App Resolution

    private func resolveOwnerApplication(for pid: pid_t) -> NSRunningApplication? {
        var currentPID = pid
        var visited: Set<pid_t> = []
        var fallbackApp: NSRunningApplication?

        while currentPID > 1 && !visited.contains(currentPID) {
            visited.insert(currentPID)

            if let running = NSRunningApplication(processIdentifier: currentPID) {
                if running.activationPolicy == .regular {
                    return running
                }
                if fallbackApp == nil, let bundleID = running.bundleIdentifier, !bundleID.isEmpty {
                    // Match Chrome/Electron/WebKit helper bundle ID prefix to parent regular app
                    if let parent = findParentRegularApp(matchingBundleID: bundleID) {
                        return parent
                    }
                    fallbackApp = running
                }
            }

            guard let parentPID = parentProcessID(of: currentPID), parentPID > 1 else { break }
            currentPID = parentPID
        }

        if let fb = fallbackApp, fb.activationPolicy == .regular {
            return fb
        }
        return nil
    }

    private func findParentRegularApp(matchingBundleID bundleID: String) -> NSRunningApplication? {
        let lower = bundleID.lowercased()
        if lower.contains("webkit") {
            return NSWorkspace.shared.runningApplications.first {
                $0.activationPolicy == .regular && $0.bundleIdentifier == "com.apple.Safari"
            }
        }

        let strippedSuffixes = [
            ".helper",
            ".helper.renderer",
            ".helper.gpu",
            ".helper.plugin",
            ".helper (renderer)",
            ".helper (gpu)",
            ".renderer",
            ".gpu"
        ]
        var candidatePrefix = bundleID
        for suffix in strippedSuffixes where lower.hasSuffix(suffix) {
            candidatePrefix = String(bundleID.dropLast(suffix.count))
            break
        }
        if candidatePrefix != bundleID {
            return NSWorkspace.shared.runningApplications.first {
                $0.activationPolicy == .regular && $0.bundleIdentifier == candidatePrefix
            }
        }
        return nil
    }

    private func parentProcessID(of pid: pid_t) -> pid_t? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        let result = sysctl(&mib, 4, &info, &size, nil, 0)
        guard result == 0, size > 0 else { return nil }
        return info.kp_eproc.e_ppid
    }

    // MARK: - Process List Listener

    private func installProcessListener() {
        let systemObj = AudioObjectID(kAudioObjectSystemObject)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.onProcessesChanged?()
        }
        processListListenerBlock = block
        AudioObjectAddPropertyListenerBlock(systemObj, &addr, listenerQueue, block)
    }

    private func removeProcessListener() {
        guard let block = processListListenerBlock else { return }
        let systemObj = AudioObjectID(kAudioObjectSystemObject)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectRemovePropertyListenerBlock(systemObj, &addr, listenerQueue, block)
        processListListenerBlock = nil
    }
}
