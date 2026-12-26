import AppKit
import CoreGraphics
import Foundation
import SwiftUI

/// Renders high-resolution Retina @2x showcase screenshots of VoloDock views for GitHub README.
@MainActor
enum ScreenshotRenderer {
    static func renderAll(to outputDir: String) throws {
        let fm = FileManager.default
        try fm.createDirectory(atPath: outputDir, withIntermediateDirectories: true)

        // 1. Opening Animation Splash
        let splashBackdrop = ZStack {
            obsidianBackdrop
            VoloDockSplashView(
                startDate: Date(),
                autoFinishDuration: nil,
                fixedElapsed: 1.70
            )
            .shadow(color: .black.opacity(0.65), radius: 36, x: 0, y: 20)
        }
        .frame(width: 720, height: 500)
        try saveSnapshot(of: splashBackdrop, size: CGSize(width: 720, height: 500), to: "\(outputDir)/screenshot-splash.png")

        // 2. Per-App Volume Mixer (Dark Mode)
        let darkMixerVM = makeShowcaseViewModel(isDark: true, drawerOpen: false, syncActive: false, isDucking: false)
        let darkMixer = framedPopover(viewModel: darkMixerVM, isDark: true, size: CGSize(width: 580, height: 690))
        try saveSnapshot(of: darkMixer, size: CGSize(width: 580, height: 690), to: "\(outputDir)/screenshot-mixer-dark.png")

        // 3. Multi-Bluetooth Sync Listening Drawer (Dark Mode)
        let syncVM = makeShowcaseViewModel(isDark: true, drawerOpen: true, syncActive: true, isDucking: false)
        let syncView = framedPopover(viewModel: syncVM, isDark: true, size: CGSize(width: 580, height: 690))
        try saveSnapshot(of: syncView, size: CGSize(width: 580, height: 690), to: "\(outputDir)/screenshot-sync-dark.png")

        // 4. Light Mode Mixer
        let lightMixerVM = makeShowcaseViewModel(isDark: false, drawerOpen: false, syncActive: false, isDucking: true)
        let lightMixer = framedPopover(viewModel: lightMixerVM, isDark: false, size: CGSize(width: 580, height: 690))
        try saveSnapshot(of: lightMixer, size: CGSize(width: 580, height: 690), to: "\(outputDir)/screenshot-mixer-light.png")

        print("Rendered 4 screenshots to \(outputDir)")
    }

    // MARK: - Backdrop Framing

    private static var obsidianBackdrop: some View {
        ZStack {
            Color(red: 9 / 255, green: 12 / 255, blue: 22 / 255)
            RadialGradient(
                colors: [Color(red: 34 / 255, green: 211 / 255, blue: 238 / 255).opacity(0.18), .clear],
                center: .init(x: 0.18, y: 0.22),
                startRadius: 10,
                endRadius: 360
            )
            RadialGradient(
                colors: [Color(red: 168 / 255, green: 85 / 255, blue: 247 / 255).opacity(0.22), .clear],
                center: .init(x: 0.84, y: 0.78),
                startRadius: 10,
                endRadius: 380
            )
        }
    }

    private static func sequoiaBackdrop(isDark: Bool) -> some View {
        ZStack {
            if isDark {
                Color(red: 9 / 255, green: 14 / 255, blue: 28 / 255)
                RadialGradient(colors: [Color(red: 28 / 255, green: 96 / 255, blue: 180 / 255).opacity(0.68), .clear], center: .init(x: 0.14, y: 0.18), startRadius: 10, endRadius: 360)
                RadialGradient(colors: [Color(red: 168 / 255, green: 52 / 255, blue: 138 / 255).opacity(0.55), .clear], center: .init(x: 0.85, y: 0.22), startRadius: 10, endRadius: 340)
                RadialGradient(colors: [Color(red: 18 / 255, green: 134 / 255, blue: 146 / 255).opacity(0.60), .clear], center: .init(x: 0.65, y: 0.84), startRadius: 10, endRadius: 360)
                RadialGradient(colors: [Color(red: 226 / 255, green: 112 / 255, blue: 54 / 255).opacity(0.36), .clear], center: .init(x: 0.20, y: 0.86), startRadius: 10, endRadius: 320)
            } else {
                Color(red: 224 / 255, green: 235 / 255, blue: 249 / 255)
                RadialGradient(colors: [Color(red: 92 / 255, green: 174 / 255, blue: 255 / 255).opacity(0.62), .clear], center: .init(x: 0.14, y: 0.18), startRadius: 10, endRadius: 360)
                RadialGradient(colors: [Color(red: 255 / 255, green: 146 / 255, blue: 198 / 255).opacity(0.52), .clear], center: .init(x: 0.85, y: 0.22), startRadius: 10, endRadius: 340)
                RadialGradient(colors: [Color(red: 102 / 255, green: 214 / 255, blue: 206 / 255).opacity(0.56), .clear], center: .init(x: 0.68, y: 0.84), startRadius: 10, endRadius: 360)
                RadialGradient(colors: [Color(red: 255 / 255, green: 194 / 255, blue: 132 / 255).opacity(0.52), .clear], center: .init(x: 0.20, y: 0.85), startRadius: 10, endRadius: 320)
            }
        }
    }

    private static func framedPopover(viewModel: MixerViewModel, isDark: Bool, size: CGSize) -> some View {
        ZStack {
            sequoiaBackdrop(isDark: isDark)

            VoloDockPopoverView(viewModel: viewModel, onReplayIntro: {})
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.12), lineWidth: 0.8)
                )
                .shadow(color: Color.black.opacity(isDark ? 0.56 : 0.22), radius: 28, x: 0, y: 18)
        }
        .frame(width: size.width, height: size.height)
    }

    // MARK: - Offscreen NSWindow Snapshot (@2x Retina)

    private static func saveSnapshot<V: View>(of view: V, size: CGSize, to path: String) throws {
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.wantsLayer = true

        let window = NSWindow(
            contentRect: NSRect(x: -5000, y: -5000, width: size.width, height: size.height),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.contentView = hosting
        window.display()

        // Force SwiftUI layout & AppKit backing draw pass
        hosting.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.20))
        hosting.layoutSubtreeIfNeeded()
        window.displayIfNeeded()

        let scale: CGFloat = 2.0
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * scale),
            pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw NSError(domain: "ScreenshotRenderer", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate bitmap"])
        }
        rep.size = size
        hosting.cacheDisplay(in: hosting.bounds, to: rep)

        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "ScreenshotRenderer", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
        }
        try pngData.write(to: URL(fileURLWithPath: path))
        window.orderOut(nil)
    }

    // MARK: - Showcase Data

    private static func makeShowcaseViewModel(isDark: Bool, drawerOpen: Bool, syncActive: Bool, isDucking: Bool) -> MixerViewModel {
        let vm = MixerViewModel(previewMode: true)
        vm.isDarkMode = isDark
        vm.outputDrawerOpen = drawerOpen
        vm.masterVolume = 0.85
        vm.masterMuted = false
        vm.autoDuckingEnabled = true
        vm.isDuckingActive = isDucking
        vm.isPopoverOpen = true

        let speakerName = MacModelDetector.shared.builtInSpeakerDisplayName(rawCoreAudioName: "")
        vm.devices = [
            OutputDevice(
                id: "BuiltInSpeakerDevice",
                audioDeviceID: 100,
                name: speakerName,
                displayName: speakerName,
                type: .speaker,
                codecLabel: "Built-in",
                batteryPercent: nil,
                isBuiltIn: true,
                isBuiltInSpeaker: true,
                trim: 1.0,
                offsetMs: 0,
                supportsHardwareVolume: true
            ),
            OutputDevice(
                id: "airpods-pro-2",
                audioDeviceID: 101,
                name: "AirPods Pro 2",
                displayName: "AirPods Pro 2",
                type: .earbuds,
                codecLabel: "AAC",
                batteryPercent: 92,
                isBuiltIn: false,
                isBuiltInSpeaker: false,
                trim: 1.0,
                offsetMs: 0,
                supportsHardwareVolume: true
            ),
            OutputDevice(
                id: "nothing-ear-2",
                audioDeviceID: 102,
                name: "Nothing Ear (2)",
                displayName: "Nothing Ear (2)",
                type: .earbuds,
                codecLabel: "AAC",
                batteryPercent: 78,
                isBuiltIn: false,
                isBuiltInSpeaker: false,
                trim: 0.90,
                offsetMs: 5,
                supportsHardwareVolume: true
            ),
            OutputDevice(
                id: "sony-xm5",
                audioDeviceID: 103,
                name: "Sony WH-1000XM5",
                displayName: "Sony WH-1000XM5",
                type: .headphones,
                codecLabel: "AAC",
                batteryPercent: 64,
                isBuiltIn: false,
                isBuiltInSpeaker: false,
                trim: 0.95,
                offsetMs: -5,
                supportsHardwareVolume: true
            )
        ]

        if syncActive {
            vm.syncSettings = SyncSettings(
                isEnabled: true,
                syncedUIDs: ["airpods-pro-2", "nothing-ear-2"],
                trims: ["airpods-pro-2": 1.0, "nothing-ear-2": 0.90],
                offsetsMs: ["airpods-pro-2": 0, "nothing-ear-2": 5]
            )
            vm.singleOutputUID = "airpods-pro-2"
        } else {
            vm.singleOutputUID = "BuiltInSpeakerDevice"
        }

        vm.apps = [
            ActiveAudioApp(
                id: "com.spotify.client",
                pid: 1001,
                bundleID: "com.spotify.client",
                name: "Spotify",
                icon: drawAppIcon(.spotify),
                processObjectIDs: [10],
                isPlaying: true,
                volume: 0.80,
                isMuted: false,
                outputDeviceUID: nil,
                peakLevel: isDucking ? 0.16 : 0.34,
                isDucked: isDucking,
                isCommunicationApp: false
            ),
            ActiveAudioApp(
                id: "com.google.Chrome",
                pid: 1002,
                bundleID: "com.google.Chrome",
                name: "Google Chrome",
                icon: drawAppIcon(.chrome),
                processObjectIDs: [11],
                isPlaying: true,
                volume: 1.45,
                isMuted: false,
                outputDeviceUID: syncActive ? nil : "airpods-pro-2",
                peakLevel: 0.62,
                isDucked: false,
                isCommunicationApp: false
            ),
            ActiveAudioApp(
                id: "com.valvesoftware.steam",
                pid: 1003,
                bundleID: "com.valvesoftware.steam",
                name: "Steam",
                icon: drawAppIcon(.steam),
                processObjectIDs: [12],
                isPlaying: true,
                volume: 0.70,
                isMuted: false,
                outputDeviceUID: nil,
                peakLevel: 0.28,
                isDucked: false,
                isCommunicationApp: false
            ),
            ActiveAudioApp(
                id: "com.hnc.Discord",
                pid: 1004,
                bundleID: "com.hnc.Discord",
                name: "Discord",
                icon: drawAppIcon(.discord),
                processObjectIDs: [13],
                isPlaying: true,
                volume: 1.00,
                isMuted: false,
                outputDeviceUID: nil,
                peakLevel: isDucking ? 0.48 : 0.22,
                isDucked: false,
                isCommunicationApp: true
            )
        ]

        return vm
    }

    // MARK: - Vector App Icons

    private enum ShowcaseIconKind {
        case spotify, chrome, steam, discord
    }

    private static func drawAppIcon(_ kind: ShowcaseIconKind) -> NSImage {
        let size = NSSize(width: 64, height: 64)
        let image = NSImage(size: size, flipped: true) { rect in
            let bg = NSBezierPath(roundedRect: rect, xRadius: 14, yRadius: 14)
            switch kind {
            case .spotify:
                NSColor(red: 29 / 255, green: 185 / 255, blue: 84 / 255, alpha: 1).setFill()
                bg.fill()
                NSColor(red: 16 / 255, green: 18 / 255, blue: 20 / 255, alpha: 1).setStroke()
                for (y, w, lw, curve): (CGFloat, CGFloat, CGFloat, CGFloat) in [
                    (24, 34, 4.6, 5.5),
                    (33.5, 27, 4.0, 4.5),
                    (42, 21, 3.4, 3.5)
                ] {
                    let p = NSBezierPath()
                    p.move(to: NSPoint(x: 32 - w / 2, y: y))
                    p.curve(
                        to: NSPoint(x: 32 + w / 2, y: y + 2.5),
                        controlPoint1: NSPoint(x: 32 - w * 0.16, y: y - curve),
                        controlPoint2: NSPoint(x: 32 + w * 0.2, y: y - curve + 1.5)
                    )
                    p.lineWidth = lw
                    p.lineCapStyle = .round
                    p.stroke()
                }

            case .chrome:
                NSColor.white.setFill()
                bg.fill()
                let c = NSPoint(x: 32, y: 32)
                let r: CGFloat = 21
                // Outer colored wedges
                func wedge(start: CGFloat, end: CGFloat, color: NSColor) {
                    let p = NSBezierPath()
                    p.move(to: c)
                    p.appendArc(withCenter: c, radius: r, startAngle: start, endAngle: end, clockwise: false)
                    p.close()
                    color.setFill()
                    p.fill()
                }
                wedge(start: -150, end: -30, color: NSColor(red: 234 / 255, green: 67 / 255, blue: 53 / 255, alpha: 1))
                wedge(start: -30, end: 90, color: NSColor(red: 251 / 255, green: 188 / 255, blue: 5 / 255, alpha: 1))
                wedge(start: 90, end: 210, color: NSColor(red: 52 / 255, green: 168 / 255, blue: 83 / 255, alpha: 1))
                // Center white ring + blue circle
                NSColor.white.setFill()
                NSBezierPath(ovalIn: NSRect(x: 20.5, y: 20.5, width: 23, height: 23)).fill()
                NSColor(red: 66 / 255, green: 133 / 255, blue: 244 / 255, alpha: 1).setFill()
                NSBezierPath(ovalIn: NSRect(x: 23.5, y: 23.5, width: 17, height: 17)).fill()

            case .steam:
                let grad = NSGradient(colors: [
                    NSColor(red: 17 / 255, green: 29 / 255, blue: 46 / 255, alpha: 1),
                    NSColor(red: 27 / 255, green: 73 / 255, blue: 120 / 255, alpha: 1)
                ])
                grad?.draw(in: bg, angle: 90)
                NSColor.white.setStroke()
                NSColor.white.setFill()
                let arm = NSBezierPath()
                arm.move(to: NSPoint(x: 10, y: 36))
                arm.line(to: NSPoint(x: 25, y: 42))
                arm.line(to: NSPoint(x: 40, y: 24))
                arm.lineWidth = 4.6
                arm.lineCapStyle = .round
                arm.stroke()
                NSBezierPath(ovalIn: NSRect(x: 32, y: 15, width: 18, height: 18)).fill()
                NSColor(red: 20 / 255, green: 48 / 255, blue: 78 / 255, alpha: 1).setFill()
                NSBezierPath(ovalIn: NSRect(x: 36.5, y: 19.5, width: 9, height: 9)).fill()
                NSColor.white.setFill()
                NSBezierPath(ovalIn: NSRect(x: 18, y: 35, width: 14, height: 14)).fill()
                NSColor(red: 20 / 255, green: 48 / 255, blue: 78 / 255, alpha: 1).setFill()
                NSBezierPath(ovalIn: NSRect(x: 21.5, y: 38.5, width: 7, height: 7)).fill()

            case .discord:
                NSColor(red: 88 / 255, green: 101 / 255, blue: 242 / 255, alpha: 1).setFill()
                bg.fill()
                NSColor.white.setFill()
                let head = NSBezierPath(roundedRect: NSRect(x: 13, y: 19, width: 38, height: 26), xRadius: 12, yRadius: 12)
                head.fill()
                NSColor(red: 88 / 255, green: 101 / 255, blue: 242 / 255, alpha: 1).setFill()
                NSBezierPath(ovalIn: NSRect(x: 21.5, y: 28, width: 7.5, height: 8.5)).fill()
                NSBezierPath(ovalIn: NSRect(x: 35, y: 28, width: 7.5, height: 8.5)).fill()
            }
            return true
        }
        return image
    }
}
