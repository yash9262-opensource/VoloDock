import SwiftUI

/// Faithful native SwiftUI port of `VoloDock — App Opening Animation.html`.
struct VoloDockSplashView: View {
    let startDate: Date
    var autoFinishDuration: TimeInterval? = 2.45
    var fixedElapsed: TimeInterval? = nil
    var onSkipOrFinish: (() -> Void)? = nil

    @State private var didFireFinish = false

    private let cyanColor = Color(red: 34 / 255, green: 211 / 255, blue: 238 / 255)   // #22d3ee
    private let purpleColor = Color(red: 168 / 255, green: 85 / 255, blue: 247 / 255) // #a855f7
    private let orangeColor = Color(red: 251 / 255, green: 146 / 255, blue: 60 / 255) // #fb923c
    private let obsidianBg = Color(red: 11 / 255, green: 13 / 255, blue: 18 / 255)    // #0b0d12

    var body: some View {
        if let fixed = fixedElapsed {
            splashStage(elapsed: fixed)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
                let elapsed = max(0, context.date.timeIntervalSince(startDate))
                let _ = checkFinish(elapsed: elapsed)
                splashStage(elapsed: elapsed)
            }
        }
    }

    private func splashStage(elapsed: TimeInterval) -> some View {
        ZStack {
            // Matte obsidian stage with subtle radial vignette
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(obsidianBg)
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color(red: 28 / 255, green: 34 / 255, blue: 48 / 255).opacity(0.42),
                                    obsidianBg.opacity(0.0)
                                ],
                                center: .init(x: 0.5, y: 0.46),
                                startRadius: 10,
                                endRadius: 220
                            )
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )

            // Ambient radial glow behind the icon
            ambientGlow(elapsed: elapsed)

            VStack(spacing: 0) {
                // Authentic macOS 196×196 Squircle Icon
                iconSquircle(elapsed: elapsed)
                    .frame(width: 196, height: 196)

                // Wordmark Reveal (1.25s – 1.85s)
                wordmarkView(elapsed: elapsed)
                    .padding(.top, 26)
            }
        }
        .frame(width: 340, height: 360)
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .onTapGesture {
            triggerFinish()
        }
    }

    private func checkFinish(elapsed: TimeInterval) {
        if let duration = autoFinishDuration, elapsed >= duration, !didFireFinish {
            DispatchQueue.main.async {
                triggerFinish()
            }
        }
    }

    private func triggerFinish() {
        guard !didFireFinish else { return }
        didFireFinish = true
        onSkipOrFinish?()
    }

    // MARK: - Ambient Glow (0s -> 2.2s)

    private func ambientGlow(elapsed: TimeInterval) -> some View {
        let p = clamp01(elapsed / 2.2)
        let opacity: Double
        let scale: Double
        if p < 0.35 {
            let t = p / 0.35
            opacity = 0.6 * t
            scale = 0.7 + (0.96 - 0.7) * t
        } else if p < 0.62 {
            let t = (p - 0.35) / 0.27
            opacity = 0.6 + 0.4 * t
            scale = 0.96 + (1.08 - 0.96) * t
        } else {
            let t = (p - 0.62) / 0.38
            opacity = 1.0 - 0.28 * t
            scale = 1.08 - 0.08 * t
        }

        return Circle()
            .fill(
                RadialGradient(
                    stops: [
                        .init(color: cyanColor.opacity(0.24), location: 0.0),
                        .init(color: purpleColor.opacity(0.20), location: 0.44),
                        .init(color: orangeColor.opacity(0.11), location: 0.68),
                        .init(color: .clear, location: 0.85)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: 165
                )
            )
            .frame(width: 330, height: 330)
            .blur(radius: 48)
            .opacity(opacity)
            .scaleEffect(scale)
            .offset(y: -22)
            .allowsHitTesting(false)
    }

    // MARK: - Squircle Icon (Steps 1–5)

    private func iconSquircle(elapsed: TimeInterval) -> some View {
        // Step 1: 0.0s – 0.48s squircle scales in (0.78 -> 1.018 -> 1.0)
        let enterP = clamp01(elapsed / 0.48)
        let enterOpacity = clamp01(enterP / 0.65)
        let enterScale: Double
        if enterP < 0.72 {
            let t = easeOutCubic(enterP / 0.72)
            enterScale = 0.78 + (1.018 - 0.78) * t
        } else {
            let t = (enterP - 0.72) / 0.28
            enterScale = 1.018 - (1.018 - 1.0) * easeOutCubic(t)
        }

        // Step 2: 0.35s – 0.95s bold gradient "V" draws itself
        let vDraw = easeOutCubic(clamp01((elapsed - 0.35) / 0.60))

        // Fader track groove: 0.72s – 1.02s
        let trackOpacity = clamp01((elapsed - 0.72) / 0.30) * 0.62

        // Step 3: 0.75s – 1.15s fader knob slides & snaps into place
        let knobState = computeKnobState(elapsed: elapsed)

        // Step 4: 0.92s+ dynamic glowing waveform
        let waveState = computeWaveState(elapsed: elapsed)

        // Step 5b: 1.38s – 2.23s diagonal glass shimmer
        let shimmerP = clamp01((elapsed - 1.38) / 0.85)

        let shape = RoundedRectangle(cornerRadius: 44, style: .continuous)

        return Canvas { ctx, size in
            let s = size.width / 512.0

            // Clip to squircle
            let clipPath = RoundedRectangle(cornerRadius: 115 * s, style: .continuous)
                .path(in: CGRect(origin: .zero, size: size))
            ctx.clip(to: clipPath)

            // Dark metallic navy-charcoal vertical gradient
            ctx.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Color(red: 30 / 255, green: 36 / 255, blue: 49 / 255), location: 0.0),
                        .init(color: Color(red: 20 / 255, green: 24 / 255, blue: 34 / 255), location: 0.52),
                        .init(color: Color(red: 15 / 255, green: 18 / 255, blue: 25 / 255), location: 1.0)
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )

            // Subtle inner radial glow behind the V
            ctx.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(stops: [
                        .init(color: purpleColor.opacity(0.20), location: 0.0),
                        .init(color: cyanColor.opacity(0.08), location: 0.55),
                        .init(color: Color(red: 15 / 255, green: 18 / 255, blue: 25 / 255).opacity(0), location: 1.0)
                    ]),
                    center: CGPoint(x: size.width * 0.5, y: size.height * 0.48),
                    startRadius: 0,
                    endRadius: 235 * s
                )
            )

            // Step 2: Bold geometric gradient "V"
            if vDraw > 0.001 {
                var vPath = Path()
                vPath.move(to: CGPoint(x: 140 * s, y: 132 * s))
                vPath.addLine(to: CGPoint(x: 256 * s, y: 382 * s))
                vPath.addLine(to: CGPoint(x: 372 * s, y: 132 * s))
                let trimmedV = vPath.trimmedPath(from: 0, to: vDraw)

                let vGrad = GraphicsContext.Shading.linearGradient(
                    Gradient(stops: [
                        .init(color: cyanColor, location: 0.0),
                        .init(color: purpleColor, location: 0.5),
                        .init(color: orangeColor, location: 1.0)
                    ]),
                    startPoint: CGPoint(x: 82 * s, y: 61 * s),
                    endPoint: CGPoint(x: 450 * s, y: 143 * s)
                )

                var glowCtx = ctx
                glowCtx.opacity = 0.40
                glowCtx.addFilter(.blur(radius: 12 * s))
                glowCtx.stroke(trimmedV, with: vGrad, style: StrokeStyle(lineWidth: 64 * s, lineCap: .round, lineJoin: .round))

                ctx.stroke(trimmedV, with: vGrad, style: StrokeStyle(lineWidth: 62 * s, lineCap: .round, lineJoin: .round))
            }

            // Recessed diagonal fader groove on left arm
            if trackOpacity > 0.001 {
                var groove = Path()
                groove.move(to: CGPoint(x: 158 * s, y: 170 * s))
                groove.addLine(to: CGPoint(x: 229 * s, y: 324 * s))
                var grooveCtx = ctx
                grooveCtx.opacity = trackOpacity
                grooveCtx.stroke(
                    groove,
                    with: .color(obsidianBg),
                    style: StrokeStyle(lineWidth: 13 * s, lineCap: .round)
                )
            }

            // Step 4: Dynamic Glowing Audio Waveform across the right arm
            if waveState.opacity > 0.001 {
                let xStart = 264.0
                let xEnd = 426.0
                let centerY = 238.0
                let points = 60
                let phase = max(0, elapsed - 0.9) * waveState.speed

                var wavePath = Path()
                for i in 0...points {
                    let u = Double(i) / Double(points)
                    let x = xStart + (xEnd - xStart) * u
                    let env = pow(sin(u * .pi), 1.3)
                    let wave = sin(u * .pi * 6.5 - phase * 1.45) + sin(u * .pi * 13.0 + phase * 2.0) * 0.34
                    let y = centerY + wave * waveState.amplitude * env
                    let pt = CGPoint(x: x * s, y: y * s)
                    if i == 0 {
                        wavePath.move(to: pt)
                    } else {
                        wavePath.addLine(to: pt)
                    }
                }

                let waveGrad = GraphicsContext.Shading.linearGradient(
                    Gradient(stops: [
                        .init(color: cyanColor, location: 0.0),
                        .init(color: purpleColor, location: 0.48),
                        .init(color: orangeColor, location: 1.0)
                    ]),
                    startPoint: CGPoint(x: xStart * s, y: centerY * s),
                    endPoint: CGPoint(x: xEnd * s, y: centerY * s)
                )

                var waveGlowCtx = ctx
                waveGlowCtx.opacity = waveState.opacity
                waveGlowCtx.addFilter(.blur(radius: waveState.blur * s))
                waveGlowCtx.stroke(wavePath, with: waveGrad, style: StrokeStyle(lineWidth: 9 * s, lineCap: .round, lineJoin: .round))

                var waveMidCtx = ctx
                waveMidCtx.opacity = waveState.opacity
                waveMidCtx.stroke(wavePath, with: waveGrad, style: StrokeStyle(lineWidth: 6.5 * s, lineCap: .round, lineJoin: .round))

                var waveCoreCtx = ctx
                waveCoreCtx.opacity = waveState.opacity * 0.92
                waveCoreCtx.stroke(wavePath, with: .color(.white), style: StrokeStyle(lineWidth: 2.4 * s, lineCap: .round, lineJoin: .round))
            }

            // Step 3: Tactile Silver-White Fader Knob
            if knobState.opacity > 0.001 {
                var knobCtx = ctx
                knobCtx.opacity = knobState.opacity
                knobCtx.addFilter(.shadow(color: .black.opacity(0.62), radius: 6 * s, x: 0, y: 5 * s))
                knobCtx.translateBy(x: knobState.x * s, y: knobState.y * s)
                knobCtx.rotate(by: .degrees(-24.8))
                knobCtx.scaleBy(x: knobState.scale, y: knobState.scale)

                let knobRect = CGRect(x: -34 * s, y: -15 * s, width: 68 * s, height: 30 * s)
                let knobPath = RoundedRectangle(cornerRadius: 15 * s, style: .continuous).path(in: knobRect)
                knobCtx.fill(
                    knobPath,
                    with: .linearGradient(
                        Gradient(stops: [
                            .init(color: .white, location: 0.0),
                            .init(color: Color(red: 226 / 255, green: 232 / 255, blue: 240 / 255), location: 0.55),
                            .init(color: Color(red: 148 / 255, green: 163 / 255, blue: 184 / 255), location: 1.0)
                        ]),
                        startPoint: CGPoint(x: 0, y: -15 * s),
                        endPoint: CGPoint(x: 0, y: 15 * s)
                    )
                )
                knobCtx.stroke(knobPath, with: .color(.white.opacity(0.85)), lineWidth: 1.4 * s)

                let notchRect = CGRect(x: -14 * s, y: -2.2 * s, width: 28 * s, height: 4.4 * s)
                let notchPath = RoundedRectangle(cornerRadius: 2.2 * s, style: .continuous).path(in: notchRect)
                knobCtx.fill(notchPath, with: .color(Color(red: 71 / 255, green: 85 / 255, blue: 105 / 255).opacity(0.65)))
            }
        }
        .overlay(
            // Glass border highlight
            shape
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.14), location: 0.0),
                            .init(color: .white.opacity(0.03), location: 0.2),
                            .init(color: .clear, location: 0.45),
                            .init(color: .black.opacity(0.28), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .allowsHitTesting(false)
        )
        .overlay(
            // Step 5b: Shimmer sweep across squircle glass
            GeometryReader { geo in
                let opacity: Double = {
                    if shimmerP <= 0 || shimmerP >= 1 {
                        return 0
                    } else if shimmerP < 0.2 {
                        return shimmerP / 0.2
                    } else if shimmerP < 0.85 {
                        return 1.0 - (shimmerP - 0.2) * 0.15
                    } else {
                        return 0.9 * (1.0 - (shimmerP - 0.85) / 0.15)
                    }
                }()

                Rectangle()
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.38),
                                .init(color: .white.opacity(0.03), location: 0.45),
                                .init(color: .white.opacity(0.18), location: 0.50),
                                .init(color: .white.opacity(0.03), location: 0.55),
                                .init(color: .clear, location: 0.62)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: geo.size.width * 1.8, height: geo.size.height * 1.8)
                    .rotationEffect(.degrees(14))
                    .offset(x: (-0.85 + shimmerP * 1.65) * geo.size.width - geo.size.width * 0.4, y: -geo.size.height * 0.4)
                    .opacity(opacity)
            }
            .clipShape(shape)
            .allowsHitTesting(false)
        )
        .overlay(
            shape.stroke(Color.white.opacity(0.14), lineWidth: 1)
                .allowsHitTesting(false)
        )
        .shadow(color: .black.opacity(0.75), radius: 24, x: 0, y: 16)
        .opacity(enterOpacity)
        .scaleEffect(enterScale)
    }

    // MARK: - Wordmark (Step 5a: 1.25s – 1.85s)

    private func wordmarkView(elapsed: TimeInterval) -> some View {
        let p = easeOutCubic(clamp01((elapsed - 1.25) / 0.60))
        let yOffset = 14.0 * (1.0 - p)
        let tracking = 2.0 - (2.0 + 0.65) * p

        return Text("VoloDock")
            .font(.system(size: 26, weight: .semibold, design: .default))
            .tracking(tracking)
            .foregroundColor(Color(red: 248 / 255, green: 250 / 255, blue: 252 / 255))
            .opacity(0.96 * p)
            .offset(y: yOffset)
    }

    // MARK: - Animation Curve Helpers

    private func computeKnobState(elapsed: TimeInterval) -> (x: Double, y: Double, scale: Double, opacity: Double) {
        let p = clamp01((elapsed - 0.75) / 0.40)
        if p <= 0 {
            return (152, 158, 0.86, 0)
        }
        let opacity = min(1.0, p / 0.25)
        if p < 0.76 {
            let t = easeOutCubic(p / 0.76)
            return (
                152 + (198 - 152) * t,
                158 + (256 - 158) * t,
                0.86 + (1.03 - 0.86) * t,
                opacity
            )
        } else {
            let t = easeOutCubic((p - 0.76) / 0.24)
            return (
                198 + (194 - 198) * t,
                256 + (247 - 256) * t,
                1.03 + (1.0 - 1.03) * t,
                1.0
            )
        }
    }

    private func computeWaveState(elapsed: TimeInterval) -> (opacity: Double, amplitude: Double, blur: Double, speed: Double) {
        if elapsed < 0.92 {
            return (0, 0, 6, 3.2)
        } else if elapsed < 1.18 {
            let p = (elapsed - 0.92) / 0.26
            let eased = easeOutCubic(p)
            return (min(1.0, p * 1.6), 34.0 * eased, 6.0 + 6.0 * eased, 6.2)
        } else if elapsed < 1.65 {
            let p = (elapsed - 1.18) / 0.47
            let eased = easeOutCubic(p)
            return (0.92, 34.0 - (34.0 - 11.5) * eased, 12.0 - (12.0 - 5.5) * eased, 6.2 - (6.2 - 3.0) * eased)
        } else {
            return (0.88, 11.5 + sin(elapsed * 2.2) * 1.6, 5.5, 3.0)
        }
    }

    private func clamp01(_ x: Double) -> Double {
        max(0.0, min(1.0, x))
    }

    private func easeOutCubic(_ t: Double) -> Double {
        1.0 - pow(1.0 - t, 3.0)
    }
}
