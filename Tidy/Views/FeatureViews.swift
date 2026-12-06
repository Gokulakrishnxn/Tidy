import Charts
import SwiftUI

// MARK: - Duplicates

struct DuplicatesView: View {
    @Environment(AppState.self) private var state
    @State private var confirming = false

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(.duplicates) {
                if state.duplicatesPhase == .ready {
                    Button("Rescan") { Task { await state.scanDuplicates() } }
                }
            }
            Group {
                switch state.duplicatesPhase {
                case .idle:
                    IdleView(module: .duplicates, buttonTitle: "Scan",
                             blurb: "Compares files of 1 MB or more in your home folder, byte for byte. The oldest copy is kept by default.") {
                        Task { await state.scanDuplicates() }
                    }
                    .phaseTransition()
                case .scanning(let message):
                    ScanningView(message: message, tint: Module.duplicates.tint).phaseTransition()
                case .cleaning:
                    ScanningView(message: "Removing copies…", tint: Module.duplicates.tint).phaseTransition()
                case .done(let freed):
                    DoneView(freed: freed, tint: Module.duplicates.tint,
                             note: state.deletePermanently ? nil : "Copies were moved to the Trash.") {
                        Task { await state.scanDuplicates() }
                    }
                    .phaseTransition()
                case .ready:
                    results.phaseTransition()
                }
            }
            .animation(.smooth(duration: 0.45), value: state.duplicatesPhase)
        }
        .confirmationDialog("Remove \(selectedCount) duplicate copies?", isPresented: $confirming) {
            Button(state.deletePermanently ? "Delete Permanently" : "Move to Trash", role: .destructive) {
                Task { await state.removeDuplicates() }
            }
        } message: {
            Text("At least one copy of every file is always kept.")
        }
    }

    private var selectedCount: Int { state.duplicates.reduce(0) { $0 + $1.files.filter(\.isSelected).count } }

    @ViewBuilder
    private var results: some View {
        @Bindable var state = state
        if state.duplicates.isEmpty {
            ContentUnavailableView("No duplicates", systemImage: "checkmark.seal",
                                   description: Text("Every file of 1 MB or more is one of a kind."))
        } else {
            VStack(spacing: 0) {
                List {
                    ForEach(Array($state.duplicates.enumerated()), id: \.element.id) { index, $group in
                        DuplicateGroupSection(group: $group, onReveal: state.reveal)
                            .staggered(min(index, 10))
                    }
                }
                .resultsCard()
                ActionBar(
                    summary: "\(selectedCount) copies · \(state.duplicatesSelectedSize.formattedBytes)",
                    buttonTitle: "Remove",
                    tint: .orange,
                    disabled: selectedCount == 0
                ) { confirming = true }
            }
        }
    }
}

private struct DuplicateGroupSection: View {
    @Binding var group: DuplicateGroup
    let onReveal: (URL) -> Void

    var body: some View {
        Section {
            ForEach($group.files) { $file in
                ItemRow(item: $file, subtitle: subtitle(for: file), onReveal: onReveal)
                    .onChange(of: file.isSelected) { keepAtLeastOne(changed: file.id) }
            }
        } header: {
            HStack {
                FileIcon(url: group.files.first?.url ?? Paths.home, size: 18)
                Text(group.files.first?.name ?? "")
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text("\(group.files.count) copies · \(group.fileSize.formattedBytes) each")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.vertical, 4)
        }
    }

    private func subtitle(for file: CleanableItem) -> String {
        let folder = file.url.deletingLastPathComponent().path.abbreviatingHome
        guard let date = file.lastAccess else { return folder }
        return "\(folder) · modified \(date.formatted(date: .abbreviated, time: .omitted))"
    }

    /// Never let every copy in a group be selected.
    private func keepAtLeastOne(changed id: UUID) {
        guard group.files.allSatisfy(\.isSelected),
              let index = group.files.firstIndex(where: { $0.id != id }) else { return }
        withAnimation { group.files[index].isSelected = false }
    }
}

// MARK: - Startup items

struct StartupView: View {
    @Environment(AppState.self) private var state
    @State private var pending: StartupItem?

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(.startup) {
                Button("Login Items Settings…") { NSWorkspace.shared.open(StartupScanner.loginItemsSettingsURL) }
                if state.startupPhase == .ready {
                    Button("Refresh") { Task { await state.scanStartup() } }
                }
            }
            Group {
                if state.startupPhase == .ready {
                    list.phaseTransition()
                } else {
                    ScanningView(message: "Reading launch agents…", tint: Module.startup.tint).phaseTransition()
                }
            }
            .animation(.smooth(duration: 0.45), value: state.startupPhase)
        }
        .task { if state.startupPhase == .idle { await state.scanStartup() } }
        .confirmationDialog("Remove \(pending?.label ?? "")?", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }
        ), presenting: pending) { item in
            Button("Stop and Move to Trash", role: .destructive) {
                Task { await state.removeStartupItem(item) }
            }
        } message: { _ in
            Text("The agent is stopped now and won't start at your next login. Its file goes to the Trash, so you can put it back.")
        }
    }

    @ViewBuilder
    private var list: some View {
        if state.startupItems.isEmpty {
            ContentUnavailableView("No launch agents", systemImage: "power",
                                   description: Text("Nothing extra starts in the background."))
        } else {
            let groups = Dictionary(grouping: state.startupItems, by: \.scope)
            let order = ["Your launch agents", "All users · agents", "All users · daemons"]
            List {
                ForEach(order.filter { groups[$0] != nil }, id: \.self) { scope in
                    Section(scope) {
                        ForEach(Array((groups[scope] ?? []).enumerated()), id: \.element.id) { index, item in
                            row(item).staggered(min(index, 12))
                        }
                    }
                }
            }
            .resultsCard()
        }
    }

    private func row(_ item: StartupItem) -> some View {
        HStack(spacing: 12) {
            Image(systemName: item.isUserItem ? "person.crop.circle" : "building.2")
                .font(.title3)
                .foregroundStyle(Module.startup.tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.label).lineLimit(1).truncationMode(.middle)
                Text(item.program.abbreviatingHome)
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if item.runAtLoad {
                Text("At login")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Module.startup.tint.opacity(0.18), in: Capsule())
                    .foregroundStyle(Module.startup.tint)
            }
            if item.isUserItem {
                Button("Remove") { pending = item }.controlSize(.small)
            } else {
                Image(systemName: "lock.fill").foregroundStyle(.tertiary)
                    .help("Installed for all users. Needs an administrator to remove.")
            }
        }
        .padding(.vertical, 3)
        .contextMenu { Button("Show in Finder") { state.reveal(item.url) } }
    }
}

// MARK: - Live chart

struct LiveChart: View {
    let title: String
    let samples: [StatSample]
    let tint: Color
    let current: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                Text(current)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(tint)
            }
            Chart(samples) { sample in
                AreaMark(x: .value("Time", sample.date), y: .value(title, sample.value))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.45), tint.opacity(0.02)],
                                                    startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Time", sample.date), y: .value(title, sample.value))
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    .foregroundStyle(tint)
            }
            .chartYScale(domain: 0...1)
            .chartYAxis {
                AxisMarks(values: [0, 0.5, 1]) { value in
                    AxisGridLine().foregroundStyle(.secondary.opacity(0.2))
                    AxisValueLabel { Text("\(Int((value.as(Double.self) ?? 0) * 100))%") }
                }
            }
            .chartXAxis(.hidden)
            .frame(height: 120)
            .animation(.easeInOut(duration: 0.6), value: samples.last?.id)
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous))
    }
}
