import SwiftUI

@main
struct TidyApp: App {
    @State private var state = AppState()
    @State private var stats = SystemStats()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(state)
                .environment(stats)
                .frame(minWidth: 760, idealWidth: 1100, minHeight: 540, idealHeight: 720)
                .preferredColorScheme(.dark)
                // Tidy is dark-only: also covers Settings, alerts and the menu bar panel.
                .onAppear { NSApp.appearance = NSAppearance(named: .darkAqua) }
        }
        .windowToolbarStyle(.unified)

        Settings {
            SettingsView()
                .preferredColorScheme(.dark)
        }

        MenuBarExtra {
            MenuBarView()
                .environment(stats)
                .preferredColorScheme(.dark)
        } label: {
            Image(systemName: "sparkles")
        }
        .menuBarExtraStyle(.window)
    }
}

struct ContentView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        NavigationSplitView {
            List(selection: $state.selection) {
                Section {
                    row(.smartScan)
                }
                Section("Cleanup") {
                    row(.junk)
                    row(.largeFiles)
                    row(.duplicates)
                    row(.trash)
                }
                Section("Applications") {
                    row(.uninstaller)
                    row(.startup)
                }
                Section("Speed") {
                    row(.performance)
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 215, max: 280)
        } detail: {
            ZStack(alignment: .top) {
                Group {
                    switch state.selection ?? .smartScan {
                    case .smartScan: SmartScanView()
                    case .junk: JunkView()
                    case .largeFiles: LargeFilesView()
                    case .duplicates: DuplicatesView()
                    case .uninstaller: UninstallerView()
                    case .startup: StartupView()
                    case .trash: TrashView()
                    case .performance: PerformanceView()
                    }
                }
                .id(state.selection)
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .offset(y: 16))
                        .animation(.smooth(duration: 0.35).delay(0.06)),
                    removal: .opacity.animation(.easeOut(duration: 0.1))
                ))
            }
            .animation(.smooth(duration: 0.35), value: state.selection)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(ModuleBackground(tint: (state.selection ?? .smartScan).tint))
            .navigationTitle("")
            .toolbarBackground(.hidden, for: .windowToolbar)
        }
        .alert("Some items couldn't be removed", isPresented: Binding(
            get: { !state.errors.isEmpty },
            set: { if !$0 { state.errors.removeAll() } }
        )) {
            Button("OK") { state.errors.removeAll() }
            if !state.hasFullDiskAccess {
                Button("Open Full Disk Access Settings") {
                    NSWorkspace.shared.open(Permissions.fullDiskAccessSettingsURL)
                }
            }
        } message: {
            Text(state.errors.prefix(5).joined(separator: "\n")
                 + (state.errors.count > 5 ? "\n…and \(state.errors.count - 5) more" : ""))
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            state.hasFullDiskAccess = Permissions.hasFullDiskAccess
        }
    }

    private func row(_ module: Module) -> some View {
        Label {
            Text(module.title)
        } icon: {
            Image(systemName: module.symbol)
                .foregroundStyle(module.tint)
                .symbolEffect(.bounce, value: state.selection == module)
        }
        .tag(module)
    }
}

struct SettingsView: View {
    @AppStorage("deletePermanently") private var deletePermanently = false

    var body: some View {
        Form {
            Section("Cleaning") {
                Picker("Cleaned items", selection: $deletePermanently) {
                    Text("Move to Trash (safer)").tag(false)
                    Text("Delete immediately").tag(true)
                }
                .pickerStyle(.radioGroup)
                Text("Moving to Trash lets you restore anything removed by mistake. Space is freed once you empty the Trash. Uninstalled apps always go to the Trash.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("Permissions") {
                LabeledContent("Full Disk Access") {
                    Text(Permissions.hasFullDiskAccess ? "Granted" : "Not granted")
                        .foregroundStyle(Permissions.hasFullDiskAccess ? .green : .orange)
                }
                Button("Open Privacy Settings…") {
                    NSWorkspace.shared.open(Permissions.fullDiskAccessSettingsURL)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 340)
    }
}
