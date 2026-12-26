import AppKit
import SwiftUI

/// Authentic macOS Control Center pill slider:
/// - Master mode: 0%...100% (`maxValue = 1.0`)
/// - Per-app mode: 0%...200% Boost (`maxValue = 2.0`) with magnetic 100% snap, orange boost gradient, live peak meter
struct ControlCenterSlider: View {
    let value: Float
    let effectiveDisplayValue: Float
    let maxValue: Float
    let isMuted: Bool
    let isSilenced: Bool
    let peakLevel: Float
    let rightCaption: String?
    let showMidpointTick: Bool
    let theme: VoloTheme
    let onChange: (Float) -> Void

    @State private var isDragging = false

    private var isBoosted: Bool {
        maxValue > 1.05 && value > 1.02 && !isMuted && !isSilenced
    }

    private var fillRatio: CGFloat {
        if isMuted || isSilenced { return 0 }
        return CGFloat(max(0, min(1, effectiveDisplayValue / maxValue)))
    }

    private var peakRatio: CGFloat {
        if isMuted || isSilenced { return 0 }
        return CGFloat(max(0, min(1, peakLevel)))
    }

    private var statusText: String {
        if let rightCaption { return rightCaption }
        if isMuted { return "Muted" }
        if isSilenced { return "Silenced" }
        return "\(Int((value * 100).rounded()))%"
    }

    private var speakerSymbol: String {
        if isMuted || isSilenced || value < 0.01 { return "speaker.slash.fill" }
        if value < 0.5 { return "speaker.wave.1.fill" }
        if value <= 1.04 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let minFill = height

            ZStack(alignment: .leading) {
                // Track
                Capsule()
                    .fill(theme.trackBg)
                    .overlay(Capsule().stroke(theme.trackBorder, lineWidth: 0.5))

                // Peak Meter behind fill
                if peakRatio > 0.01 {
                    Capsule()
                        .fill((isBoosted ? theme.orange : theme.accent).opacity(isBoosted ? 0.24 : 0.22))
                        .frame(width: max(0, width * peakRatio), height: height)
                        .animation(.linear(duration: 0.055), value: peakRatio)
                }

                // Active Fill
                Capsule()
                    .fill(fillGradient)
                    .frame(
                        width: (isMuted || isSilenced) ? 0 : max(minFill, width * fillRatio),
                        height: height
                    )
                    .animation(isDragging ? nil : .spring(response: 0.26, dampingFraction: 0.78), value: fillRatio)

                // Midpoint 100% Tick Mark
                if showMidpointTick {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(theme.textPrimary.opacity(0.28))
                        .frame(width: 1.5, height: 11)
                        .position(x: width * 0.5, y: height * 0.5)
                }

                // Foreground Icon + Labels
                HStack(spacing: 4) {
                    Image(systemName: speakerSymbol)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor((isMuted || isSilenced) ? theme.textSecondary : Color.white.opacity(0.95))
                        .frame(width: 14)

                    Spacer()

                    if isBoosted {
                        Text("BOOST")
                            .font(.system(size: 8.5, weight: .bold))
                            .tracking(0.4)
                            .foregroundColor(theme.orange)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(theme.orangeSoft)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }

                    Text(statusText)
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundColor(isBoosted ? theme.orange : theme.textSecondary)
                }
                .padding(.horizontal, 8)
                .allowsHitTesting(false)
            }
            .clipShape(Capsule())
            .shadow(color: isBoosted ? theme.orange.opacity(0.24) : .clear, radius: 7)
            .scaleEffect(isDragging ? 1.015 : 1.0)
            .animation(.easeOut(duration: 0.12), value: isDragging)
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        isDragging = true
                        let ratio = max(0, min(1, Float(gesture.location.x / max(1, width))))
                        var newVal = ratio * maxValue
                        if showMidpointTick && abs(newVal - 1.0) < 0.04 {
                            newVal = 1.0 // Magnetic snap at 96%–104%
                        }
                        onChange(newVal)
                    }
                    .onEnded { _ in
                        isDragging = false
                    }
            )
            .onTapGesture(count: 2) {
                guard showMidpointTick else { return }
                onChange(1.0)
            }
            .overlay(
                ScrollWheelCatcher { deltaY in
                    let step: Float = deltaY > 0 ? 0.05 : -0.05
                    let next = max(0, min(maxValue, ((value + step) * 20).rounded() / 20))
                    onChange(next)
                }
            )
        }
        .frame(height: 26)
    }

    private var fillGradient: LinearGradient {
        if isMuted || isSilenced {
            return LinearGradient(
                colors: [Color.gray.opacity(0.42), Color.gray.opacity(0.32)],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        if isBoosted {
            return LinearGradient(
                colors: [theme.accent, theme.orange],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        return LinearGradient(
            colors: [theme.accent.opacity(0.85), theme.accent],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

/// Transparent NSView overlay that forwards mouse wheel / trackpad vertical scrolls to SwiftUI
/// without blocking drag or tap gestures.
private struct ScrollWheelCatcher: NSViewRepresentable {
    let onScroll: (CGFloat) -> Void

    func makeNSView(context: Context) -> WheelView {
        let view = WheelView()
        view.onScroll = onScroll
        return view
    }

    func updateNSView(_ nsView: WheelView, context: Context) {
        nsView.onScroll = onScroll
    }

    final class WheelView: NSView {
        var onScroll: ((CGFloat) -> Void)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil && monitor == nil {
                monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                    guard let self, let win = self.window, event.window === win else { return event }
                    let localPoint = self.convert(event.locationInWindow, from: nil)
                    if self.bounds.contains(localPoint) && abs(event.scrollingDeltaY) > 0.5 {
                        self.onScroll?(event.scrollingDeltaY)
                        return nil
                    }
                    return event
                }
            } else if window == nil, let m = monitor {
                NSEvent.removeMonitor(m)
                monitor = nil
            }
        }

        deinit {
            if let m = monitor {
                NSEvent.removeMonitor(m)
            }
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            return nil // Let clicks/drags pass straight through to SwiftUI
        }
    }
}
