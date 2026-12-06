import SwiftUI

// MARK: - Uninstaller

struct UninstallerView: View {
    @Environment(AppState.self) private var state
    @State private var search = ""
    @State private var selectedID: URL?

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(.uninstaller) {
                if state.appsPhase == .ready {
                    Button("Refresh") { Task { await state.scanApps() } }
                }
            }
            PhaseSwitch(phase: state.appsPhase == .ready ? .ready : .scanning("")) {
                if state.appsPhase == .ready {
                    HSplitView {
                        appList.frame(minWidth: 220, idealWidth: 300, maxWidth: 420)
                        detail.frame(minWidth: 320, maxWidth: .infinity)
                    }
                } else {
                    ScanningView(message: scanningMessage, tint: Module.uninstaller.tint)
                }
            }
        }
        .task {
            if state.appsPhase == .idle { await state.scanApps() }
        }
    }

    private var scanningMessage: String {
        if case .scanning(let m) = state.appsPhase { return m }
        return "Finding apps…"
    }

    private var filtered: [InstalledApp] {
        guard !search.isEmpty else { return state.apps }
        return state.apps.filter {
            $0.name.localizedCaseInsensitiveContains(search) || $0.bundleID.localizedCaseInsensitiveContains(search)
        }
    }

    private var appList: some View {
        VStack(spacing: 0) {
            TextField("Search apps", text: $search)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            List(filtered, selection: $selectedID) { app in
                HStack(spacing: 10) {
                    FileIcon(url: app.url, size: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(app.name).lineLimit(1)
                        Text(app.version.isEmpty ? app.bundleID : "Version \(app.version)")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Text(app.size.formattedBytes)
                        .font(.callout).monospacedDigit().foregroundStyle(.secondary)
                        .fixedSize()
                }
                .padding(.vertical, 2)
                .tag(app.url)
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
            .animation(.snappy, value: filtered.map(\.url))
            .scrollContentBackground(.hidden)
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let id = selectedID, let app = state.apps.first(where: { $0.url == id }) {
            AppDetailView(app: app)
                .id(app.url)
                .transition(.opacity.combined(with: .offset(x: 12)))
        } else {
            ContentUnavailableView("Select an app", systemImage: "app.dashed",
                                   description: Text("See its size and the files it keeps in your Library."))
        }
    }
}

private struct AppDetailView: View {
    @Environment(AppState.self) private var state
    let app: InstalledApp

    @State private var leftovers: [CleanableItem] = []
    @State private var loading = true
    @State private var confirming = false
    @State private var running: [NSRunningApplication] = []
    @State private var removing = false

    private var leftoverSize: Int64 { leftovers.filter(\.isSelected).reduce(0) { $0 + $1.size } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                FileIcon(url: app.url, size: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text(app.name).font(.title2.weight(.semibold)).lineLimit(1)
                    Text(app.bundleID).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                        .lineLimit(1).truncationMode(.middle)
                    if let used = app.lastUsed {
                        Text("Last opened \(used.formatted(.relative(presentation: .named)))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.vertical, 16)

            if app.isSystemApp {
                notice("This app comes with macOS and is protected by the system.", symbol: "lock.fill", tint: .secondary)
            } else if !running.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    notice("\(app.name) is open. Quit it before uninstalling.", symbol: "exclamationmark.triangle.fill", tint: .orange)
                    Button("Quit \(app.name)") {
                        running.forEach { $0.terminate() }
                        Task {
                            try? await Task.sleep(for: .seconds(1.5))
                            running = AppScanner.runningInstances(of: app).filter { !$0.isTerminated }
                        }
                    }
                    .padding(.horizontal, Layout.gutter)
                    .padding(.bottom, 8)
                }
            }

            List {
                Section("Application") {
                    HStack {
                        Image(systemName: "app.fill").foregroundStyle(Module.uninstaller.tint).frame(width: 22)
                        Text(app.url.path.abbreviatingHome).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 8)
                        Text(app.size.formattedBytes).monospacedDigit().foregroundStyle(.secondary)
                            .frame(minWidth: 72, alignment: .trailing)
                    }
                }
                Section("Leftover files") {
                    if loading {
                        HStack { ProgressView().controlSize(.small); Text("Searching your Library…").foregroundStyle(.secondary) }
                    } else if leftovers.isEmpty {
                        Text("No leftover files found.").foregroundStyle(.secondary)
                    } else {
                        ForEach(Array($leftovers.enumerated()), id: \.element.id) { index, $item in
                            ItemRow(item: $item, onReveal: state.reveal)
                                .staggered(index)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)

            ActionBar(
                summary: "Total: \((app.size + leftoverSize).formattedBytes)",
                buttonTitle: removing ? "Removing…" : "Uninstall",
                tint: Module.uninstaller.tint,
                disabled: app.isSystemApp || !running.isEmpty || removing || loading
            ) { confirming = true }
        }
        .task {
            running = AppScanner.runningInstances(of: app)
            leftovers = await state.leftovers(for: app)
            loading = false
        }
        .confirmationDialog("Uninstall \(app.name)?", isPresented: $confirming) {
            Button("Move to Trash", role: .destructive) {
                removing = true
                Task {
                    _ = await state.uninstall(app, leftovers: leftovers)
                    removing = false
                }
            }
        } message: {
            Text("The app and \(leftovers.filter(\.isSelected).count) related items will be moved to the Trash. You can put them back from there.")
        }
    }

    private func notice(_ text: String, symbol: String, tint: Color) -> some View {
        Label(text, systemImage: symbol)
            .foregroundStyle(tint)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Layout.gutter)
            .padding(.bottom, 8)
    }
}

// MARK: - Performance

struct PerformanceView: View {
    @Environment(SystemStats.self) private var stats

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(.performance)
            ScrollView {
                VStack(spacing: 28) {
                    let gauges = Group {
                        RingGauge(fraction: stats.cpuUsage, tint: .teal, label: "CPU",
                                  value: "\(ProcessInfo.processInfo.activeProcessorCount) cores")
                        RingGauge(fraction: stats.memoryFraction, tint: .indigo, label: "Memory",
                                  value: "\(stats.memoryUsed.formattedBytes) of \(stats.memoryTotal.formattedBytes)")
                        RingGauge(fraction: stats.diskUsedFraction, tint: .orange, label: "Disk",
                                  value: "\(stats.diskFree.formattedBytes) free")
                    }
                    // Three across when there's room, otherwise a centered two-column grid.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 24) { gauges }.frame(minWidth: 3 * 150 + 48)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 24), GridItem(.flexible())], spacing: 24) { gauges }
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .staggered(0)

                    let charts = Group {
                        LiveChart(title: "CPU load", samples: stats.cpuHistory, tint: .teal,
                                  current: "\(Int(stats.cpuUsage * 100))%")
                        LiveChart(title: "Memory pressure", samples: stats.memoryHistory, tint: .indigo,
                                  current: "\(Int(stats.memoryFraction * 100))%")
                    }
                    // Side by side, filling the width; stacked when narrow.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 16) { charts }.frame(minWidth: 2 * 260 + 16)
                        VStack(spacing: 16) { charts }
                    }
                    .staggered(1)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Apps using the most memory").font(.headline)
                        VStack(spacing: 0) {
                            ForEach(stats.topApps) { proc in
                                HStack(spacing: 10) {
                                    if let icon = proc.icon {
                                        Image(nsImage: icon).resizable().frame(width: 24, height: 24)
                                    }
                                    Text(proc.name).lineLimit(1)
                                    Spacer(minLength: 8)
                                    MemoryBar(fraction: Double(proc.memory) / Double(max(1, stats.topApps.first?.memory ?? 1)))
                                    Text(proc.memory.formattedBytes)
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                        .contentTransition(.numericText())
                                        .frame(minWidth: 72, alignment: .trailing)
                                    Button("Quit") { proc.app.terminate() }
                                        .controlSize(.small)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                if proc.id != stats.topApps.last?.id { Divider().padding(.leading, 48) }
                            }
                        }
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .animation(.snappy, value: stats.topApps.map(\.id))
                    }
                    .staggered(2)
                }
                .padding(.horizontal, Layout.gutter)
                .padding(.bottom, Layout.gutter)
            }
        }
    }
}

private struct MemoryBar: View {
    let fraction: Double
    var body: some View {
        GeometryReader { geo in
            Capsule().fill(.indigo.opacity(0.15))
                .overlay(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [.indigo, .purple], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * min(1, max(0.02, fraction)))
                }
        }
        .frame(width: 90, height: 6)
        .animation(.spring(duration: 0.8), value: fraction)
    }
}

// MARK: - Menu bar

struct MenuBarView: View {
    @Environment(SystemStats.self) private var stats

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Tidy", systemImage: "sparkles").font(.headline)
            meter("CPU", stats.cpuUsage, .teal, "\(Int(stats.cpuUsage * 100))%")
            meter("Memory", stats.memoryFraction, .indigo,
                  "\(stats.memoryUsed.formattedBytes) / \(stats.memoryTotal.formattedBytes)")
            meter("Disk", stats.diskUsedFraction, .orange, "\(stats.diskFree.formattedBytes) free")
            Divider()
            HStack {
                Button("Open Tidy") {
                    NSApp.activate(ignoringOtherApps: true)
                    NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(16)
        .frame(width: 280)
    }

    private func meter(_ title: String, _ value: Double, _ tint: Color, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(detail).foregroundStyle(.secondary).monospacedDigit()
            }
            .font(.callout)
            ProgressView(value: min(1, max(0, value))).tint(tint)
        }
    }
}
