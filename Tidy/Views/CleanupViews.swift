import SwiftUI

// MARK: - Smart Scan

struct SmartScanView: View {
    @Environment(AppState.self) private var state
    @Environment(SystemStats.self) private var stats

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(.smartScan)
            if !state.hasFullDiskAccess { FullDiskAccessBanner() }

            PhaseSwitch(phase: state.smartPhase) {
            switch state.smartPhase {
            case .idle:
                IdleView(module: .smartScan, buttonTitle: "Scan",
                         blurb: "Tidy checks caches, logs, developer junk and your Trash. Nothing is removed until you review it.") {
                    Task { await state.smartScan() }
                }
            case .scanning:
                ScanningView(message: currentMessage, tint: Module.smartScan.tint)
            case .cleaning:
                ScanningView(message: "Cleaning…", tint: Module.smartScan.tint)
            case .ready:
                results
            case .done(let freed):
                DoneView(freed: freed, tint: Module.smartScan.tint,
                         note: state.deletePermanently ? nil : "Items were moved to the Trash. Empty it to free the space.") {
                    Task { await state.smartScan() }
                }
            }
            }
        }
    }

    private var currentMessage: String {
        if case .scanning(let m) = state.junkPhase { return m }
        return "Finishing up…"
    }

    private var results: some View {
        CenteredScroll {
        VStack(spacing: 24) {
            Group {
                if state.junkSelectedSize > 0 {
                    CountUpBytes(target: state.junkSelectedSize)
                        .foregroundStyle(LinearGradient(colors: [.primary, Module.smartScan.tint],
                                                        startPoint: .top, endPoint: .bottom))
                } else {
                    Text("Your Mac looks tidy")
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                }
            }
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .staggered(0)
            if state.junkSelectedSize > 0 {
                Text("of junk ready to clean").foregroundStyle(.secondary).padding(.top, -16)
            }

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 190, maximum: 280), spacing: 16)],
                alignment: .center, spacing: 16
            ) {
                SummaryCard(module: .junk,
                            value: state.junkSelectedSize.formattedBytes,
                            caption: "\(state.junkGroups.reduce(0) { $0 + $1.items.count }) items found") {
                    state.selection = .junk
                }
                .staggered(1)
                SummaryCard(module: .trash,
                            value: state.trash.map { $0.readable ? $0.size.formattedBytes : "Locked" } ?? "–",
                            caption: state.trash.map { $0.readable ? "\($0.itemCount) items in Trash" : "Needs Full Disk Access" } ?? "") {
                    state.selection = .trash
                }
                .staggered(2)
                SummaryCard(module: .performance,
                            value: "\(Int(stats.memoryFraction * 100))% RAM",
                            caption: "\(stats.diskFree.formattedBytes) free on disk") {
                    state.selection = .performance
                }
                .staggered(3)
            }
            .frame(maxWidth: 880)

            HStack(spacing: 12) {
                Button("Review Details") { state.selection = .junk }
                    .controlSize(.large)
                Button {
                    Task { await state.smartClean() }
                } label: {
                    Text("Clean").frame(minWidth: 100)
                }
                .buttonStyle(.borderedProminent)
                .tint(Module.smartScan.tint)
                .controlSize(.large)
                .disabled(state.junkSelectedSize == 0)
            }
        }
        }
    }
}

struct SummaryCard: View {
    let module: Module
    let value: String
    let caption: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    ModuleIcon(module: module, size: 34)
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
                Text(module.title).font(.headline)
                Text(value).font(.title2.weight(.semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(caption).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .hoverLift()
    }
}

// MARK: - System Junk

struct JunkView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(.junk) {
                if state.junkPhase == .ready {
                    Button("Rescan") { Task { await state.scanJunk() } }
                }
            }
            if !state.hasFullDiskAccess { FullDiskAccessBanner() }

            PhaseSwitch(phase: state.junkPhase) {
            switch state.junkPhase {
            case .idle:
                IdleView(module: .junk, buttonTitle: "Scan",
                         blurb: "Finds caches, logs, Xcode leftovers and package-manager caches in your user folder.") {
                    Task { await state.scanJunk() }
                }
            case .scanning(let message):
                ScanningView(message: message, tint: Module.junk.tint)
            case .cleaning:
                ScanningView(message: "Cleaning…", tint: Module.junk.tint)
            case .done(let freed):
                DoneView(freed: freed, tint: Module.junk.tint,
                         note: state.deletePermanently ? nil : "Moved to the Trash. Empty it to free the space.") {
                    Task { await state.scanJunk() }
                }
            case .ready:
                results
            }
            }
        }
    }

    @ViewBuilder
    private var results: some View {
        @Bindable var state = state
        if state.junkGroups.isEmpty {
            ContentUnavailableView("No junk found", systemImage: "sparkles",
                                   description: Text("Nothing to clean right now."))
        } else {
            List {
                ForEach(Array($state.junkGroups.enumerated()), id: \.element.id) { index, $group in
                    JunkGroupSection(group: $group, onReveal: state.reveal)
                        .staggered(index)
                }
            }
            .resultsCard()
            ActionBar(
                summary: "\(state.junkSelectedSize.formattedBytes) selected of \(state.junkTotalSize.formattedBytes)",
                buttonTitle: "Clean",
                tint: Module.junk.tint,
                disabled: state.junkSelectedSize == 0
            ) {
                Task { await state.cleanJunk() }
            }
        }
    }
}

private struct JunkGroupSection: View {
    @Binding var group: JunkGroup
    let onReveal: (URL) -> Void
    @State private var expanded = false

    var body: some View {
        Section {
            DisclosureGroup(isExpanded: $expanded.animation(.snappy)) {
                ForEach($group.items) { $item in
                    ItemRow(item: $item, onReveal: onReveal)
                }
            } label: {
                HStack(spacing: 10) {
                    Toggle("", isOn: allSelected).labelsHidden()
                    Image(systemName: group.category.symbol)
                        .frame(width: 22)
                        .foregroundStyle(Module.junk.tint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(group.category.rawValue).font(.headline)
                        Text(group.category.detail).font(.caption).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.tail)
                    }
                    Spacer(minLength: 8)
                    Text(group.totalSize.formattedBytes)
                        .font(.headline)
                        .monospacedDigit()
                        .frame(minWidth: 72, alignment: .trailing)
                }
                .padding(.vertical, 4)
            }
        }
    }

    private var allSelected: Binding<Bool> {
        Binding(
            get: { group.items.allSatisfy(\.isSelected) },
            set: { value in
                for i in group.items.indices { group.items[i].isSelected = value }
            }
        )
    }
}

// MARK: - Large & Old Files

struct LargeFilesView: View {
    @Environment(AppState.self) private var state
    @State private var oldOnly = false
    @State private var confirming = false

    private let thresholds: [(String, Int64)] = [
        ("50 MB", 50_000_000), ("100 MB", 100_000_000),
        ("500 MB", 500_000_000), ("1 GB", 1_000_000_000),
    ]

    var body: some View {
        @Bindable var state = state
        VStack(spacing: 0) {
            ModuleHeader(.largeFiles) {
                Picker("Larger than", selection: $state.largeMinSize) {
                    ForEach(thresholds, id: \.1) { Text($0.0).tag($0.1) }
                }
                .fixedSize()
                .disabled(state.largePhase.isBusy)
                if state.largePhase == .ready {
                    Button("Rescan") { Task { await state.scanLargeFiles() } }
                }
            }

            PhaseSwitch(phase: state.largePhase) {
            switch state.largePhase {
            case .idle:
                IdleView(module: .largeFiles, buttonTitle: "Scan",
                         blurb: "Searches your home folder for big files. Nothing is selected for you: you decide what goes.") {
                    Task { await state.scanLargeFiles() }
                }
            case .scanning(let message):
                ScanningView(message: message, tint: Module.largeFiles.tint)
            case .cleaning:
                ScanningView(message: "Removing…", tint: Module.largeFiles.tint)
            case .done(let freed):
                DoneView(freed: freed, tint: Module.largeFiles.tint, note: nil) {
                    Task { await state.scanLargeFiles() }
                }
            case .ready:
                results
            }
            }
        }
        .confirmationDialog("Remove \(selectedCount) files?", isPresented: $confirming) {
            Button(state.deletePermanently ? "Delete Permanently" : "Move to Trash", role: .destructive) {
                Task { await state.removeLargeFiles() }
            }
        } message: {
            Text(state.deletePermanently ? "This can't be undone." : "You can restore them from the Trash.")
        }
    }

    private var selectedCount: Int { state.largeFiles.filter(\.isSelected).count }
    private var selectedSize: Int64 { state.largeFiles.filter(\.isSelected).reduce(0) { $0 + $1.size } }

    @ViewBuilder
    private var results: some View {
        @Bindable var state = state
        HStack {
            Toggle("Only files not opened in a year", isOn: $oldOnly)
                .toggleStyle(.checkbox)
            Spacer()
            Text("\(state.largeFiles.count) files · \(state.largeFiles.reduce(0) { $0 + $1.size }.formattedBytes)")
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, Layout.gutter + 12)
        .padding(.bottom, 8)

        if state.largeFiles.isEmpty {
            ContentUnavailableView("No large files", systemImage: "doc",
                                   description: Text("Try a smaller size threshold."))
        } else {
            List {
                ForEach($state.largeFiles) { $item in
                    if !oldOnly || LargeFileScanner.isOld(item) {
                        ItemRow(item: $item, subtitle: subtitle(for: item), onReveal: state.reveal)
                    }
                }
            }
            .resultsCard()
            ActionBar(
                summary: "\(selectedCount) selected · \(selectedSize.formattedBytes)",
                buttonTitle: "Remove",
                tint: Module.largeFiles.tint,
                disabled: selectedCount == 0
            ) { confirming = true }
        }
    }

    private func subtitle(for item: CleanableItem) -> String {
        let folder = item.url.deletingLastPathComponent().path.abbreviatingHome
        guard let date = item.lastAccess else { return folder }
        return "\(folder) · opened \(date.formatted(.relative(presentation: .named)))"
    }
}

// MARK: - Trash

struct TrashView: View {
    @Environment(AppState.self) private var state
    @State private var confirming = false

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(.trash)
            content
        }
        .task {
            if state.trashPhase == .idle { await state.scanTrash() }
        }
        .confirmationDialog("Empty the Trash?", isPresented: $confirming) {
            Button("Empty Trash", role: .destructive) { Task { await state.emptyTrash() } }
        } message: {
            Text("\(state.trash?.itemCount ?? 0) items (\((state.trash?.size ?? 0).formattedBytes)) will be deleted permanently. This can't be undone.")
        }
    }

    @ViewBuilder
    private var content: some View {
        PhaseSwitch(phase: state.trashPhase) {
        switch state.trashPhase {
        case .idle, .scanning:
            ScanningView(message: "Measuring Trash…", tint: Module.trash.tint)
        case .cleaning:
            ScanningView(message: "Emptying Trash…", tint: Module.trash.tint)
        case .done(let freed):
            DoneView(freed: freed, tint: Module.trash.tint, note: nil) {
                Task { await state.scanTrash() }
            }
        case .ready:
            if let trash = state.trash, !trash.readable {
                CenteredScroll {
                VStack(spacing: 18) {
                    FullDiskAccessBanner().padding(.horizontal, -Layout.gutter)
                    Text("macOS only lets apps with Full Disk Access look inside the Trash. You can still ask Finder to empty it.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 440)
                    Button("Empty Trash with Finder…") { confirming = true }
                        .controlSize(.large)
                }
                .frame(maxWidth: 560)
                }
            } else if let trash = state.trash, trash.itemCount > 0 {
                CenteredScroll {
                VStack(spacing: 22) {
                    Image(systemName: "trash.fill")
                        .font(.system(size: 72))
                        .foregroundStyle(Module.trash.tint.gradient)
                        .symbolEffect(.pulse)
                        .shadow(color: Module.trash.tint.opacity(0.5), radius: 18)
                    CountUpBytes(target: trash.size)
                    Text("\(trash.itemCount) items in your Trash").foregroundStyle(.secondary)
                    HStack {
                        Button("Open in Finder") { NSWorkspace.shared.open(Paths.trash) }
                        Button { confirming = true } label: { Text("Empty Trash").frame(minWidth: 100) }
                            .buttonStyle(.borderedProminent)
                            .tint(Module.trash.tint)
                    }
                    .controlSize(.large)
                }
                }
            } else {
                ContentUnavailableView("Trash is empty", systemImage: "trash",
                                       description: Text("Nothing to clean here."))
            }
        }
        }
    }
}
