import AppKit
import SwiftUI

@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private let viewModel: MixerViewModel
    private let onReplayIntro: () -> Void
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private var lastCloseDate: Date = .distantPast
    private var eqTimer: Timer?
    private var eqPhase: Double = 0

    init(viewModel: MixerViewModel, onReplayIntro: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onReplayIntro = onReplayIntro
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        super.init()

        setupPopover()
        setupStatusButton()
        viewModel.onMenuBarStateChanged = { [weak self] in
            self?.updateStatusButtonAppearance()
        }
        updateStatusButtonAppearance()
    }

    private func setupPopover() {
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        let contentView = VoloDockPopoverView(viewModel: viewModel, onReplayIntro: { [weak self] in
            self?.closePopover()
            self?.onReplayIntro()
        })
        let controller = NSHostingController(rootView: contentView)
        controller.view.wantsLayer = true
        popover.contentViewController = controller
        popover.contentSize = NSSize(width: 372, height: 560)
    }

    private func setupStatusButton() {
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(handleStatusButtonClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.toolTip = "VoloDock — Per-App Volume Mixer"
        button.imagePosition = .imageLeading
    }

    @objc private func handleStatusButtonClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePopover()
            return
        }
        if event.type == .rightMouseUp {
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    func togglePopover() {
        if popover.isShown {
            closePopover()
        } else {
            // Avoid transient-dismiss reopen glitch when clicking the icon while open
            if Date().timeIntervalSince(lastCloseDate) < 0.16 {
                return
            }
            openPopover()
        }
    }

    func openPopover() {
        guard let button = statusItem.button else { return }
        if !popover.isShown {
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            viewModel.setPopoverOpen(true)
        }
    }

    func closePopover() {
        if popover.isShown {
            popover.performClose(nil)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        lastCloseDate = Date()
        viewModel.setPopoverOpen(false)
    }

    // MARK: - Animated 3-Bar Equalizer Status Icon & Sync Badge

    private func updateStatusButtonAppearance() {
        let shouldAnimate = viewModel.isAnyAudioActive
        if shouldAnimate && eqTimer == nil {
            eqTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.eqPhase += 0.45
                    self.renderStatusIcon(animated: true)
                }
            }
        } else if !shouldAnimate && eqTimer != nil {
            eqTimer?.invalidate()
            eqTimer = nil
            renderStatusIcon(animated: false)
        } else {
            renderStatusIcon(animated: shouldAnimate)
        }

        if let button = statusItem.button {
            let syncCount = viewModel.activeSyncCount
            if syncCount >= 2 {
                button.title = " \(syncCount)"
                button.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold)
            } else {
                button.title = ""
            }
        }
    }

    private func renderStatusIcon(animated: Bool) {
        guard let button = statusItem.button else { return }
        let size = NSSize(width: 16, height: 14)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.labelColor.setFill()
            let barWidth: CGFloat = 2.4
            let gap: CGFloat = 2.1
            let totalWidth = barWidth * 3 + gap * 2
            let startX = (size.width - totalWidth) / 2.0

            let heights: [CGFloat]
            if animated {
                heights = [
                    4.0 + CGFloat((sin(self.eqPhase) + 1) * 0.5) * 8.0,
                    5.0 + CGFloat((sin(self.eqPhase * 1.35 + 1.1) + 1) * 0.5) * 7.5,
                    3.5 + CGFloat((sin(self.eqPhase * 0.9 + 2.2) + 1) * 0.5) * 8.5
                ]
            } else {
                heights = [5.5, 10.5, 7.0]
            }

            for i in 0..<3 {
                let x = startX + CGFloat(i) * (barWidth + gap)
                let h = heights[i]
                let rect = NSRect(x: x, y: (size.height - h) / 2.0, width: barWidth, height: h)
                let path = NSBezierPath(roundedRect: rect, xRadius: barWidth / 2, yRadius: barWidth / 2)
                path.fill()
            }
            return true
        }
        image.isTemplate = true
        button.image = image
    }

    // MARK: - Right-Click Context Menu

    private func showContextMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Open VoloDock", action: #selector(menuOpen), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Replay Opening Animation", action: #selector(menuReplay), keyEquivalent: "").target = self
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "Reset All Volumes", action: #selector(menuReset), keyEquivalent: "").target = self
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "Quit VoloDock", action: #selector(menuQuit), keyEquivalent: "q").target = self

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func menuOpen() { openPopover() }
    @objc private func menuReplay() { closePopover(); onReplayIntro() }
    @objc private func menuReset() { viewModel.resetAll() }
    @objc private func menuQuit() { viewModel.quitApp() }
}
