import AppKit
import SwiftUI

enum Layout {
    /// Horizontal margin shared by headers, banners, cards and action bars so everything lines up.
    static let gutter: CGFloat = 24
    static let cardRadius: CGFloat = 14
}

extension View {
    /// Rounded material card inset by the shared gutter. Used for result lists.
    func resultsCard() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous).strokeBorder(Color.hairline))
            .padding(.horizontal, Layout.gutter)
            .padding(.bottom, 12)
    }
}

/// Centers content in the available space, but scrolls instead of clipping when the window is short.
struct CenteredScroll<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                content
                    .padding(.horizontal, Layout.gutter)
                    .padding(.vertical, 20)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

struct ModuleBackground: View {
    let tint: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // Light Mode needs a gentler wash so text keeps its contrast.
        let strength = scheme == .dark ? 0.22 : 0.14
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            RadialGradient(
                colors: [tint.opacity(strength), .clear],
                center: .topTrailing, startRadius: 40, endRadius: 700
            )
            RadialGradient(
                colors: [tint.opacity(strength * 0.45), .clear],
                center: .bottomLeading, startRadius: 20, endRadius: 500
            )
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.4), value: tint)
    }
}

struct ModuleHeader<Trailing: View>: View {
    let module: Module
    @ViewBuilder var trailing: Trailing

    init(_ module: Module, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.module = module
        self.trailing = trailing()
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 16) {
                titleBlock
                Spacer(minLength: 16)
                HStack(spacing: 10) { trailing }
            }
            VStack(alignment: .leading, spacing: 12) {
                titleBlock
                HStack(spacing: 10) { trailing }
            }
        }
        .padding(.horizontal, Layout.gutter)
        .padding(.top, 16)
        .padding(.bottom, 14)
    }

    private var titleBlock: some View {
        HStack(alignment: .center, spacing: 14) {
            ModuleIcon(module: module, size: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(module.title)
                    .font(.title2.weight(.semibold))
                Text(module.subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .layoutPriority(1)
        }
    }
}

struct ModuleIcon: View {
    let module: Module
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: module.symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                LinearGradient(
                    colors: [module.tint.opacity(0.85), module.tint],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            )
            .shadow(color: module.tint.opacity(0.35), radius: 8, y: 4)
    }
}

/// The large round call-to-action used to start a scan.
struct BigScanButton: View {
    let title: String
    let tint: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            ZStack {
            BreathingRing(tint: tint).frame(width: 178, height: 178)
            Text(title)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 150, height: 150)
                .background(
                    Circle().fill(
                        LinearGradient(colors: [tint.opacity(0.75), tint],
                                       startPoint: .top, endPoint: .bottom)
                    )
                )
                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 2))
                .shadow(color: tint.opacity(hovering ? 0.6 : 0.35), radius: hovering ? 24 : 14, y: 6)
                .scaleEffect(hovering ? 1.04 : 1)
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.spring(duration: 0.3), value: hovering)
    }
}

struct ScanningView: View {
    let message: String
    let tint: Color

    var body: some View {
        VStack(spacing: 18) {
            ScanOrb(tint: tint)
            Text(message)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.25), value: message)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 520)
        }
        .padding(.horizontal, Layout.gutter)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct DoneView: View {
    let freed: Int64
    let tint: Color
    let note: String?
    let again: () -> Void
    @State private var appeared = false

    var body: some View {
        CenteredScroll {
        VStack(spacing: 14) {
            ZStack {
                ParticleBurst(tint: tint)
                Circle()
                    .fill(tint.opacity(0.18))
                    .frame(width: 110, height: 110)
                    .blur(radius: 10)
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(.white, tint)
                    .symbolEffect(.bounce.up.byLayer, options: .nonRepeating, value: appeared)
                    .scaleEffect(appeared ? 1 : 0.3)
                    .opacity(appeared ? 1 : 0)
            }
            .frame(height: 130)
            if freed > 0 {
                HStack(spacing: 8) {
                    CountUpBytes(target: freed, font: .title.weight(.semibold))
                    Text("cleaned").font(.title.weight(.semibold))
                }
            } else {
                Text("All done").font(.title.weight(.semibold))
            }
            if let note {
                Text(note).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            Button("Scan Again", action: again)
                .controlSize(.large)
        }
        }
        .onAppear {
            withAnimation(.spring(duration: 0.6, bounce: 0.45)) { appeared = true }
        }
    }
}

struct IdleView: View {
    let module: Module
    let buttonTitle: String
    let blurb: String
    let action: () -> Void

    var body: some View {
        CenteredScroll {
            VStack(spacing: 26) {
                BigScanButton(title: buttonTitle, tint: module.tint, action: action)
                Text(blurb)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
        }
    }
}

/// Animates between a screen's idle, scanning, results and done states.
struct PhaseSwitch<Content: View>: View {
    let phase: Phase
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            content
                .id(phase.key)
                .phaseTransition()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.smooth(duration: 0.45), value: phase.key)
    }
}

/// Bar pinned to the bottom of results lists showing what will be removed.
struct ActionBar: View {
    let summary: String
    let buttonTitle: String
    let tint: Color
    let disabled: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(summary)
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 12)
            Button(action: action) {
                Text(buttonTitle).frame(minWidth: 90)
            }
            .buttonStyle(.borderedProminent)
            .tint(tint)
            .controlSize(.large)
            .disabled(disabled)
        }
        .padding(.horizontal, Layout.gutter)
        .padding(.vertical, 12)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}

struct FileIcon: View {
    let url: URL
    var size: CGFloat = 22

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .frame(width: size, height: size)
    }
}

struct ItemRow: View {
    @Binding var item: CleanableItem
    var subtitle: String? = nil
    var onReveal: (URL) -> Void

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: $item.isSelected).labelsHidden()
            FileIcon(url: item.url)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).lineLimit(1)
                Text(subtitle ?? item.displayPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Text(item.size.formattedBytes)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(minWidth: 72, alignment: .trailing)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .contextMenu {
            Button("Show in Finder") { onReveal(item.url) }
        }
    }
}

struct FullDiskAccessBanner: View {
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                icon
                text
                Spacer(minLength: 12)
                button
            }
            HStack(alignment: .top, spacing: 12) {
                icon
                VStack(alignment: .leading, spacing: 8) { text; button }
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.orange.opacity(0.3)))
        .padding(.horizontal, Layout.gutter)
        .padding(.bottom, 10)
    }

    private var icon: some View {
        Image(systemName: "lock.shield").font(.title2).foregroundStyle(.orange).frame(width: 28)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Give Tidy Full Disk Access for a complete scan").font(.headline)
            Text("Without it, macOS hides some caches and the Trash from Tidy.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private var button: some View {
        Button("Open Settings") { NSWorkspace.shared.open(Permissions.fullDiskAccessSettingsURL) }
    }
}

struct RingGauge: View {
    let fraction: Double
    let tint: Color
    let label: String
    let value: String
    var size: CGFloat = 120
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().stroke(tint.opacity(0.15), lineWidth: 12)
                Circle()
                    .trim(from: 0, to: appeared ? max(0.001, min(1, fraction)) : 0.001)
                    .stroke(tint.gradient, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.6), value: fraction)
                VStack(spacing: 0) {
                    Text("\(Int((fraction * 100).rounded()))%")
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
            .frame(width: size, height: size)
            Text(label).font(.headline)
            Text(value).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .onAppear { withAnimation(.spring(duration: 1.1, bounce: 0.2)) { appeared = true } }
    }
}
