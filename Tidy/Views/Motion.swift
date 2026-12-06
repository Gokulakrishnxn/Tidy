import SwiftUI

// MARK: - Scanning orb

/// Animated stand-in for a spinner: a glowing core, rotating gradient rings and orbiting particles.
struct ScanOrb: View {
    let tint: Color
    var size: CGFloat = 190

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                // Soft pulsing halo
                Circle()
                    .fill(RadialGradient(colors: [tint.opacity(0.45), .clear],
                                         center: .center, startRadius: 0, endRadius: size * 0.62))
                    .scaleEffect(1 + 0.06 * sin(t * 2.2))

                // Outer rotating sweep
                Circle()
                    .trim(from: 0, to: 0.72)
                    .stroke(
                        AngularGradient(colors: [tint.opacity(0), tint, Color.glint.opacity(0.9)], center: .center),
                        style: StrokeStyle(lineWidth: 5, lineCap: .round)
                    )
                    .frame(width: size * 0.86, height: size * 0.86)
                    .rotationEffect(.radians(t * 2.4))

                // Inner counter-rotating dashed ring
                Circle()
                    .stroke(tint.opacity(0.55), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 9]))
                    .frame(width: size * 0.64, height: size * 0.64)
                    .rotationEffect(.radians(-t * 1.3))

                // Orbiting particles
                ForEach(0..<8, id: \.self) { i in
                    let phase = Double(i) / 8 * .pi * 2
                    let radius = size * (0.36 + 0.06 * sin(t * 1.7 + phase))
                    let angle = t * (1.1 + Double(i % 3) * 0.35) + phase
                    Circle()
                        .fill(i.isMultiple(of: 2) ? Color.glint : tint)
                        .frame(width: i.isMultiple(of: 3) ? 6 : 4)
                        .shadow(color: tint, radius: 4)
                        .offset(x: cos(angle) * radius, y: sin(angle) * radius)
                        .opacity(0.55 + 0.45 * sin(t * 3 + phase))
                }

                // Core
                Circle()
                    .fill(LinearGradient(colors: [tint.opacity(0.9), tint.opacity(0.55)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: size * 0.42, height: size * 0.42)
                    .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1.5))
                    .shadow(color: tint.opacity(0.7), radius: 18)
                    .scaleEffect(1 + 0.04 * sin(t * 3.1))
                Image(systemName: "sparkles")
                    .font(.system(size: size * 0.13, weight: .semibold))
                    .foregroundStyle(.white)
                    .symbolEffect(.pulse)
            }
            .frame(width: size, height: size)
        }
        .accessibilityLabel("Scanning")
    }
}

// MARK: - Glowing ring around the scan button

struct BreathingRing: View {
    let tint: Color
    @State private var spin = false
    @State private var breathe = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(
                    AngularGradient(colors: [tint, Color.glint.opacity(0.7), tint.opacity(0.2), tint], center: .center),
                    lineWidth: 3
                )
                .rotationEffect(.degrees(spin ? 360 : 0))
                .blur(radius: 1)
            Circle()
                .stroke(tint.opacity(0.35), lineWidth: 1)
                .scaleEffect(breathe ? 1.18 : 1.0)
                .opacity(breathe ? 0 : 0.8)
        }
        .onAppear {
            withAnimation(.linear(duration: 6).repeatForever(autoreverses: false)) { spin = true }
            withAnimation(.easeOut(duration: 2.2).repeatForever(autoreverses: false)) { breathe = true }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Particle burst on completion

struct ParticleBurst: View {
    let tint: Color
    var count = 36
    @State private var fired = false

    private struct Particle: Identifiable {
        let id: Int
        let angle: Double
        let distance: CGFloat
        let size: CGFloat
        let color: Color
        let spin: Double
    }

    private var particles: [Particle] {
        let palette: [Color] = [tint, .glint, tint.opacity(0.7), .yellow, .mint]
        return (0..<count).map { i in
            var rng = SeededRandom(seed: UInt64(i + 1))
            return Particle(
                id: i,
                angle: Double(i) / Double(count) * .pi * 2 + rng.next() * 0.4,
                distance: 90 + CGFloat(rng.next()) * 110,
                size: 4 + CGFloat(rng.next()) * 6,
                color: palette[i % palette.count],
                spin: rng.next() * 720
            )
        }
    }

    var body: some View {
        ZStack {
            ForEach(particles) { p in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(p.color)
                    .frame(width: p.size, height: p.size * 1.6)
                    .rotationEffect(.degrees(fired ? p.spin : 0))
                    .offset(x: fired ? cos(p.angle) * p.distance : 0,
                            y: fired ? sin(p.angle) * p.distance + 40 : 0)
                    .opacity(fired ? 0 : 1)
                    .scaleEffect(fired ? 0.4 : 1)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.6)) { fired = true }
        }
        .allowsHitTesting(false)
    }
}

/// Tiny deterministic RNG so particle layouts are stable across redraws.
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 }
    mutating func next() -> Double {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return Double(state % 10_000) / 10_000
    }
}

// MARK: - Count-up bytes

/// Animates a byte count from zero (or its previous value) up to `value`.
struct CountingBytes: View, Animatable {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(Int64(value).formattedBytes)
            .monospacedDigit()
    }
}

struct CountUpBytes: View {
    let target: Int64
    var font: Font = .system(size: 44, weight: .bold, design: .rounded)
    @State private var shown: Double = 0

    var body: some View {
        CountingBytes(value: shown)
            .font(font)
            .onAppear { animate() }
            .onChange(of: target) { animate() }
    }

    private func animate() {
        withAnimation(.easeOut(duration: 1.1)) { shown = Double(target) }
    }
}

// MARK: - Staggered entrance

struct StaggeredAppear: ViewModifier {
    let index: Int
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : 14)
            .scaleEffect(visible ? 1 : 0.97)
            .onAppear {
                withAnimation(.spring(duration: 0.55, bounce: 0.25).delay(Double(index) * 0.07)) {
                    visible = true
                }
            }
    }
}

extension View {
    func staggered(_ index: Int) -> some View { modifier(StaggeredAppear(index: index)) }

    /// Fade + slight lift used when a screen swaps between idle, scanning and results.
    func phaseTransition() -> some View {
        transition(.asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.97)).combined(with: .offset(y: 10))
                .animation(.smooth(duration: 0.4).delay(0.08)),
            removal: .opacity.animation(.easeOut(duration: 0.12))
        ))
    }
}

// MARK: - Hover lift for cards

struct HoverLift: ViewModifier {
    @State private var hovering = false
    func body(content: Content) -> some View {
        content
            .scaleEffect(hovering ? 1.025 : 1)
            .shadow(color: .black.opacity(hovering ? 0.25 : 0.08), radius: hovering ? 14 : 6, y: hovering ? 8 : 3)
            .onHover { hovering = $0 }
            .animation(.spring(duration: 0.3, bounce: 0.3), value: hovering)
    }
}

extension View {
    func hoverLift() -> some View { modifier(HoverLift()) }
}
