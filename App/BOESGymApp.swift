import SwiftUI

@main
struct BOESGymApp: App {
    @State private var store: WorkoutStore
    @State private var timer: RecoveryTimer
    @Environment(\.scenePhase) private var scenePhase
    private let settings: UserDefaults

    init() {
        #if DEBUG
        // Keep UI tests from changing the user's workout files or presets.
        if let value = ProcessInfo.processInfo.environment["BOES_GYM_TEST_NAMESPACE"], let id = UUID(uuidString: value),
           let defaults = UserDefaults(suiteName: "it.boes.gym.tests.\(id.uuidString)") {
            settings = defaults
            _store = State(initialValue: WorkoutStore(directory: URL.temporaryDirectory.appending(path: id.uuidString)))
            _timer = State(initialValue: RecoveryTimer(defaults: defaults))
            return
        }
        #endif
        settings = .standard
        _store = State(initialValue: WorkoutStore())
        _timer = State(initialValue: RecoveryTimer())
    }

    var body: some Scene {
        WindowGroup {
            GymTabs()
                .defaultAppStorage(settings)
                .environment(store)
                .environment(timer)
                .task(id: timer.remainingDeadline) { [deadline = timer.remainingDeadline] in
                    await timer.waitForDeadline(deadline)
                }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active { timer.refresh() }
                }
        }
    }
}

private struct GymTabs: View {
    enum Page { case timer, sheets }

    struct EditorRequest: Identifiable {
        let id = UUID()
        let sheet: WorkoutSheet?
    }

    @State private var page: Page = .timer
    @State private var sheetPath: [WorkoutSheet.ID] = []
    @State private var editor: EditorRequest?

    var body: some View {
        TabView(selection: $page) {
            Tab("Timer", systemImage: "timer", value: .timer) {
                NavigationStack {
                    TimerScreen(open: { id in
                        sheetPath = [id]
                        page = .sheets
                    }, create: { editor = EditorRequest(sheet: nil) })
                }
            }
            Tab("Schede", systemImage: "list.bullet.clipboard", value: .sheets) {
                NavigationStack(path: $sheetPath) {
                    WorkoutLibrary(create: { editor = EditorRequest(sheet: nil) })
                        .navigationDestination(for: WorkoutSheet.ID.self) { id in
                            WorkoutDetail(id: id, edit: { editor = EditorRequest(sheet: $0) })
                        }
                }
            }
        }
        .tabBarMinimizeBehavior(.never)
        .fullScreenCover(item: $editor) { request in
            WorkoutEditor(sheet: request.sheet) { id in
                if request.sheet == nil {
                    page = .sheets
                    sheetPath = [id]
                }
                editor = nil
            } cancel: {
                editor = nil
            }
        }
        .onOpenURL { url in
            if url.scheme == "boesgym", url.host == "timer" { page = .timer }
        }
    }
}
