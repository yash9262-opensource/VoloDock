import AppKit
import SwiftUI

@MainActor
final class SplashWindowController {
    private var panel: NSPanel?
    private var isDismissing = false

    func show(onFinish: @escaping () -> Void) {
        dismissImmediately()
        isDismissing = false

        let size = NSSize(width: 340, height: 360)
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(
            x: screenFrame.midX - size.width / 2,
            y: screenFrame.midY - size.height / 2 + 24
        )

        let panel = NSPanel(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true

        let splashView = VoloDockSplashView(
            startDate: Date(),
            autoFinishDuration: 2.45
        ) { [weak self] in
            self?.fadeOutAndFinish(onFinish: onFinish)
        }

        let hosting = NSHostingView(rootView: splashView)
        hosting.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hosting
        panel.alphaValue = 1.0
        panel.orderFrontRegardless()
        self.panel = panel
    }

    private func fadeOutAndFinish(onFinish: @escaping () -> Void) {
        guard !isDismissing, let panel = self.panel else { return }
        isDismissing = true

        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.28
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 0.0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                self?.dismissImmediately()
                onFinish()
            }
        })
    }

    func dismissImmediately() {
        panel?.orderOut(nil)
        panel = nil
    }
}
