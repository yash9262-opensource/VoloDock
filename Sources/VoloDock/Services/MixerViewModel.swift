import AppKit
import Combine
import Foundation

@MainActor
final class MixerViewModel: ObservableObject {
    @Published var devices: [OutputDevice] = []
    @Published var apps: [ActiveAudioApp] = []
    @Published var singleOutputUID: String = ""
    @Published var syncSettings = SyncSettings()
    @Published var masterVolume: Float = 0.85
    @Published var masterMuted: Bool = false
    @Published var soloedAppID: String? = nil
    @Published var autoDuckingEnabled: Bool = true
    @Published var isDuckingActive: Bool = false
    @Published var isDarkMode: Bool = true
    @Published var outputDrawerOpen: Bool = false
    @Published var permissionDenied: Bool = false
    @Published var syncErrorMessage: String? = nil
    @Published var isSoundCheckPlaying: Bool = false
    @Published var isPopoverOpen: Bool = false
    @Published var macModelName: String = MacModelDetector.shared.modelName

    var onMenuBarStateChanged: (() -> Void)?

    let deviceManager: CoreAudioDeviceManager?
    let tapEngine: CoreAudioTapEngine?
    private let soundCheckPlayer = SoundCheckPlayer()
    private let isPreviewMode: Bool

    private var pollTimer: Timer?
    private var meterTimer: Timer?
    private var lastCommVoiceDate: Date = .distantPast
    private var simPhase: Double = 0

    var activeTapCount: Int {
        if isPreviewMode { return apps.filter { abs($0.volume - 1.0) > 0.01 || $0.isMuted || $0.outputDeviceUID != nil }.count }
        return tapEngine?.activeTapCount ?? 0
    }

    var isAnyAudioActive: Bool {
        isSoundCheckPlaying || apps.contains(where: { $0.isPlaying && !$0.isMuted })
    }

    var activeSyncCount: Int {
        guard syncSettings.isEnabled else { return 0 }
        let valid = devices.filter { syncSettings.syncedUIDs.contains($0.id) }
        return valid.count >= 2 ? valid.count : 0
    }

    var currentOutputDevice: OutputDevice? {
        if syncSettings.isEnabled, let first = syncSettings.syncedUIDs.first {
            return devices.first(where: { $0.id == first }) ?? devices.first
        }
        return devices.first(where: { $0.id == singleOutputUID }) ?? devices.first
    }

    var syncedDevices: [OutputDevice] {
        devices.filter { syncSettings.syncedUIDs.contains($0.id) }
    }

    init() {
        self.isPreviewMode = false
        self.deviceManager = CoreAudioDeviceManager()
        self.tapEngine = CoreAudioTapEngine()
        setupCallbacks()
        refreshAll()
        startPolling()
    }

    init(previewMode: Bool) {
        self.isPreviewMode = previewMode
        self.deviceManager = previewMode ? nil : CoreAudioDeviceManager()
        self.tapEngine = previewMode ? nil : CoreAudioTapEngine()
        if !previewMode {
            setupCallbacks()
            refreshAll()
            startPolling()
        }
    }

    private func setupCallbacks() {
        deviceManager?.onDevicesChanged = { [weak self] in
            Task { @MainActor in
                self?.syncFromDeviceManager()
            }
        }
        deviceManager?.onDefaultDeviceChanged = { [weak self] in
            Task { @MainActor in
                self?.syncFromDeviceManager()
            }
        }
        deviceManager?.onMasterVolumeChanged = { [weak self] vol, muted in
            Task { @MainActor in
                guard let self else { return }
                self.masterVolume = vol
                self.masterMuted = muted
            }
        }
        tapEngine?.onProcessesChanged = { [weak self] in
            Task { @MainActor in
                self?.refreshApps()
            }
        }
    }

    // MARK: - Refresh & Polling

    func refreshAll() {
        guard !isPreviewMode else { return }
        syncFromDeviceManager()
        refreshApps()
    }

    private func syncFromDeviceManager() {
        guard let deviceManager else { return }
        deviceManager.refreshDevices(preserving: syncSettings)
        devices = deviceManager.devices
        masterVolume = deviceManager.masterVolume
        masterMuted = deviceManager.masterMuted

        if !deviceManager.currentDefaultUID.hasPrefix("com.volodock.") && !deviceManager.currentDefaultUID.isEmpty {
            singleOutputUID = deviceManager.currentDefaultUID
        } else if singleOutputUID.isEmpty {
            singleOutputUID = devices.first(where: { $0.isBuiltInSpeaker })?.id ?? devices.first?.id ?? ""
        }

        // Remove disconnected devices from sync selection
        let availableIDs = Set(devices.map(\.id))
        syncSettings.syncedUIDs.removeAll { !availableIDs.contains($0) }

        if syncSettings.isEnabled && syncSettings.syncedUIDs.count < 2 {
            syncSettings.isEnabled = false
            deviceManager.disableSyncOutput()
        }

        onMenuBarStateChanged?()
    }

    func refreshApps() {
        guard let tapEngine else { return }
        let discovered = tapEngine.discoverActiveApps(existing: apps)
        apps = discovered
        let activeIDs = Set(discovered.map(\.id))
        tapEngine.pruneSessions(keeping: activeIDs)
        if let soloID = soloedAppID, !activeIDs.contains(soloID) {
            soloedAppID = nil
        }
        applyAllAppTaps()
        permissionDenied = tapEngine.permissionDenied
        onMenuBarStateChanged?()
    }

    func setPopoverOpen(_ open: Bool) {
        isPopoverOpen = open
        if open {
            refreshAll()
            startMeterTimer()
        } else {
            stopMeterTimer()
        }
    }

    private func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.refreshApps()
            }
        }
    }

    private func startMeterTimer() {
        stopMeterTimer()
        meterTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 25.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tickMeters()
            }
        }
    }

    private func stopMeterTimer() {
        meterTimer?.invalidate()
        meterTimer = nil
    }

    private func tickMeters() {
        guard isPopoverOpen else { return }
        simPhase += 0.14
        var commSpeaking = false

        for idx in apps.indices {
            let appID = apps[idx].id
            let effGain = effectiveGain(for: apps[idx])
            let tapPeak = tapEngine?.consumePeak(for: appID) ?? 0.0

            let level: Float
            if tapPeak > 0.002 {
                level = tapPeak
            } else if apps[idx].isPlaying && effGain > 0.01 {
                // Subtle liveliness pulse for active untap-processed apps (no idle CPU tap needed at 100%)
                let p = simPhase + Double(idx) * 1.47
                let wave = abs(sin(p * 1.25) * 0.45 + sin(p * 2.4) * 0.32 + cos(p * 0.9) * 0.18)
                level = Float(min(1.0, wave * 0.55 * Double(effGain) * Double(masterVolume)))
            } else {
                level = 0.0
            }

            apps[idx].peakLevel = level
            if apps[idx].isCommunicationApp && apps[idx].isPlaying && tapPeak > 0.06 {
                commSpeaking = true
            }
        }

        if commSpeaking {
            lastCommVoiceDate = Date()
        }

        let shouldDuck = autoDuckingEnabled && Date().timeIntervalSince(lastCommVoiceDate) < 1.8
        if shouldDuck != isDuckingActive {
            isDuckingActive = shouldDuck
            for idx in apps.indices {
                apps[idx].isDucked = shouldDuck && !apps[idx].isCommunicationApp
            }
            applyAllAppTaps()
        }
    }

    // MARK: - Master Controls

    func setMasterVolume(_ volume: Float) {
        let clamped = max(0.0, min(1.0, volume))
        masterVolume = clamped
        if clamped > 0.005 && masterMuted {
            masterMuted = false
        }
        deviceManager?.setMasterVolume(clamped)
    }

    func toggleMasterMute() {
        masterMuted.toggle()
        deviceManager?.setMasterMute(masterMuted)
    }

    // MARK: - Output & Multi-Bluetooth Sync Listening

    func selectSingleOutput(uid: String) {
        syncErrorMessage = nil
        if syncSettings.isEnabled {
            syncSettings.isEnabled = false
            deviceManager?.disableSyncOutput()
        }
        if deviceManager?.setDefaultOutput(uid: uid) ?? false {
            singleOutputUID = uid
            applyAllAppTaps()
        }
        onMenuBarStateChanged?()
    }

    func setSyncMode(_ enabled: Bool) {
        syncErrorMessage = nil
        if enabled {
            if syncSettings.syncedUIDs.count < 2 {
                // Pre-select up to 2 available devices (prefer Bluetooth devices first, else built-in + first)
                let candidates = devices.prefix(2).map(\.id)
                syncSettings.syncedUIDs = Array(candidates)
            }
            if syncSettings.syncedUIDs.count < 2 {
                syncSettings.isEnabled = false
                syncErrorMessage = "Connect 2+ audio devices (e.g. AirPods + \(macModelName) Speakers) to enable Sync Listening."
                return
            }
            syncSettings.isEnabled = true
            rebuildSyncAggregateDevice()
        } else {
            syncSettings.isEnabled = false
            deviceManager?.disableSyncOutput()
            if let defUID = deviceManager?.currentDefaultUID {
                singleOutputUID = defUID
            }
            applyAllAppTaps()
        }
        onMenuBarStateChanged?()
    }

    func toggleDeviceInSync(uid: String) {
        syncErrorMessage = nil
        if syncSettings.syncedUIDs.contains(uid) {
            guard syncSettings.syncedUIDs.count > 1 else { return }
            syncSettings.syncedUIDs.removeAll { $0 == uid }
        } else {
            syncSettings.syncedUIDs.append(uid)
        }

        if syncSettings.isEnabled {
            if syncSettings.syncedUIDs.count >= 2 {
                rebuildSyncAggregateDevice()
            } else {
                syncSettings.isEnabled = false
                deviceManager?.disableSyncOutput()
                singleOutputUID = syncSettings.syncedUIDs.first ?? singleOutputUID
            }
        }
        onMenuBarStateChanged?()
    }

    func setDeviceTrim(uid: String, trim: Float) {
        let clamped = max(0.0, min(1.0, trim))
        syncSettings.trims[uid] = clamped
        if let idx = devices.firstIndex(where: { $0.id == uid }) {
            devices[idx].trim = clamped
        }
        deviceManager?.setSubDeviceTrim(uid: uid, trim: clamped)
    }

    func setDeviceOffset(uid: String, offsetMs: Int) {
        let clamped = max(-40, min(40, offsetMs))
        syncSettings.offsetsMs[uid] = clamped
        if let idx = devices.firstIndex(where: { $0.id == uid }) {
            devices[idx].offsetMs = clamped
        }
        if syncSettings.isEnabled && syncSettings.syncedUIDs.count >= 2 {
            rebuildSyncAggregateDevice()
        }
    }

    private func rebuildSyncAggregateDevice() {
        guard let deviceManager else { return }
        let (ok, error) = deviceManager.enableSyncOutput(
            deviceUIDs: syncSettings.syncedUIDs,
            trims: syncSettings.trims,
            offsetsMs: syncSettings.offsetsMs
        )
        if !ok {
            syncErrorMessage = error
            syncSettings.isEnabled = false
        } else {
            syncErrorMessage = nil
            applyAllAppTaps()
        }
    }

    func openBluetoothSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
            NSWorkspace.shared.open(url)
        }
    }

    func openAudioRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Per-App Mixer Controls

    func effectiveGain(for app: ActiveAudioApp) -> Float {
        if let soloID = soloedAppID, soloID != app.id { return 0.0 }
        if app.isMuted { return 0.0 }
        if app.isDucked && autoDuckingEnabled && !app.isCommunicationApp {
            return min(app.volume, 0.25)
        }
        return app.volume
    }

    func setAppVolume(id: String, volume: Float) {
        guard let idx = apps.firstIndex(where: { $0.id == id }) else { return }
        let clamped = max(0.0, min(2.0, volume))
        apps[idx].volume = clamped
        if clamped > 0.005 && apps[idx].isMuted {
            apps[idx].isMuted = false
        }
        syncTap(for: apps[idx])
        permissionDenied = tapEngine?.permissionDenied ?? false
    }

    func toggleAppMute(id: String) {
        guard let idx = apps.firstIndex(where: { $0.id == id }) else { return }
        apps[idx].isMuted.toggle()
        syncTap(for: apps[idx])
        permissionDenied = tapEngine?.permissionDenied ?? false
        onMenuBarStateChanged?()
    }

    func toggleAppSolo(id: String) {
        soloedAppID = (soloedAppID == id) ? nil : id
        applyAllAppTaps()
        permissionDenied = tapEngine?.permissionDenied ?? false
    }

    func routeApp(id: String, to deviceUID: String?) {
        guard let idx = apps.firstIndex(where: { $0.id == id }) else { return }
        apps[idx].outputDeviceUID = deviceUID
        syncTap(for: apps[idx])
        permissionDenied = tapEngine?.permissionDenied ?? false
    }

    func toggleAutoDucking() {
        autoDuckingEnabled.toggle()
        if !autoDuckingEnabled {
            isDuckingActive = false
            for idx in apps.indices {
                apps[idx].isDucked = false
            }
        }
        applyAllAppTaps()
    }

    func toggleSoundCheck() {
        soundCheckPlayer.toggle()
        isSoundCheckPlaying = soundCheckPlayer.isPlaying
        onMenuBarStateChanged?()
    }

    private func applyAllAppTaps() {
        guard !isPreviewMode else { return }
        for app in apps {
            syncTap(for: app)
        }
    }

    private func syncTap(for app: ActiveAudioApp) {
        guard let tapEngine else { return }
        let targetUID = app.outputDeviceUID
            ?? (syncSettings.isEnabled && syncSettings.syncedUIDs.count >= 2 ? CoreAudioDeviceManager.syncAggregateUID : singleOutputUID)
        let gain = effectiveGain(for: app)
        tapEngine.syncTap(for: app, effectiveGain: gain, targetDeviceUID: targetUID)
    }

    // MARK: - Reset & Clean Shutdown

    func resetAll() {
        soloedAppID = nil
        isDuckingActive = false
        for idx in apps.indices {
            apps[idx].volume = 1.0
            apps[idx].isMuted = false
            apps[idx].outputDeviceUID = nil
            apps[idx].isDucked = false
        }
        tapEngine?.destroyAllTaps()
        tapEngine?.resetPermissionFlag()
        permissionDenied = false
        onMenuBarStateChanged?()
    }

    func shutdown() {
        stopMeterTimer()
        pollTimer?.invalidate()
        pollTimer = nil
        soundCheckPlayer.stop()
        tapEngine?.destroyAllTaps()
        deviceManager?.teardown()
    }

    func quitApp() {
        shutdown()
        NSApp.terminate(nil)
    }
}
