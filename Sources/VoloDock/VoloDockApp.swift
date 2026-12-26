import AppKit
import Darwin
import Foundation

@main
enum VoloDockEntry {
    static func main() {
        // Diagnostics mode for CLI verification without starting the GUI loop
        if CommandLine.arguments.contains("--diagnostics") {
            let model = MacModelDetector.shared
            let devManager = CoreAudioDeviceManager()
            print("VoloDock Diagnostics")
            print("Detected Mac Model: \(model.modelName) (\(model.modelIdentifier))")
            print("Default Output UID: \(devManager.currentDefaultUID)")
            print("Master Volume: \(Int((devManager.masterVolume * 100).rounded()))% (Muted: \(devManager.masterMuted))")
            print("Output Devices (\(devManager.devices.count)):")
            for dev in devManager.devices {
                let batStr = dev.batteryPercent.map { "\($0)%" } ?? "N/A"
                print("  - \(dev.displayName) [raw: \(dev.name)] | type: \(dev.type.rawValue) | codec: \(dev.codecLabel) | builtInSpeaker: \(dev.isBuiltInSpeaker) | battery: \(batStr)")
            }
            devManager.teardown()
            return
        }

        // Screenshot generation mode for README assets
        if let idx = CommandLine.arguments.firstIndex(of: "--render-screenshots"),
           CommandLine.arguments.indices.contains(idx + 1) {
            let outDir = CommandLine.arguments[idx + 1]
            let app = NSApplication.shared
            app.setActivationPolicy(.prohibited)
            MainActor.assumeIsolated {
                do {
                    try ScreenshotRenderer.renderAll(to: outDir)
                } catch {
                    fputs("Screenshot render failed: \(error)\n", stderr)
                    exit(1)
                }
            }
            return
        }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var viewModel: MixerViewModel!
    private var menuBarController: MenuBarController!
    private var splashController: SplashWindowController!

    private var sigIntSource: DispatchSourceSignal?
    private var sigTermSource: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        viewModel = MixerViewModel()
        splashController = SplashWindowController()
        menuBarController = MenuBarController(viewModel: viewModel) { [weak self] in
            self?.playOpeningAnimation(openPopoverAfter: true)
        }

        installSignalHandlers()
        playOpeningAnimation(openPopoverAfter: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        viewModel?.shutdown()
    }

    private func playOpeningAnimation(openPopoverAfter: Bool) {
        splashController.show { [weak self] in
            guard openPopoverAfter else { return }
            self?.menuBarController.openPopover()
        }
    }

    private func installSignalHandlers() {
        signal(SIGINT, SIG_IGN)
        signal(SIGTERM, SIG_IGN)

        let intSrc = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        intSrc.setEventHandler { [weak self] in
            self?.viewModel?.quitApp()
        }
        intSrc.resume()
        sigIntSource = intSrc

        let termSrc = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        termSrc.setEventHandler { [weak self] in
            self?.viewModel?.quitApp()
        }
        termSrc.resume()
        sigTermSource = termSrc
    }
}
