import SwiftUI

@main
struct GuitarMasterApp: App {
    @StateObject private var app: AppModel
    @StateObject private var sync: CloudSyncService
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let app = AppModel()
        let sync = CloudSyncService(app: app)
        app.onChange = { [weak sync] in sync?.scheduleSync() }
        _app = StateObject(wrappedValue: app)
        _sync = StateObject(wrappedValue: sync)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(sync)
                .onAppear { IntentRouter.handler = { app.handle($0) } }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await sync.sync() } }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        Group {
            if app.data.profile.hasCompletedOnboarding {
                MainTabView()
            } else {
                OnboardingView()
            }
        }
        .tint(DesignTokens.accent)
        .fullScreenCover(item: $app.activeLesson) { request in
            LessonView(lesson: request.lesson, guitar: app.guitar, checksStrokes: app.data.profile.checksStrokes) { result, seconds in
                app.record(result, seconds: seconds, title: request.lesson.title)
            }
            .environmentObject(app)
        }
        .fullScreenCover(item: $app.benchmark) { request in
            BenchmarkFlowView(request: request) { app.benchmark = nil }
                .environmentObject(app)
        }
        .sheet(item: $app.addingGuitar) { request in
            AddGuitarView(replacing: request.replacing) { app.addingGuitar = nil }
                .environmentObject(app)
        }
    }
}

struct MainTabView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        let tabs = TabView(selection: $app.selectedTab) {
            TodayView().tabItem { Label("Today", systemImage: "sun.max") }.tag(AppModel.Tab.today)
            LearnView().tabItem { Label("Learn", systemImage: "book") }.tag(AppModel.Tab.learn)
            PracticeView().tabItem { Label("Practice", systemImage: "guitars") }.tag(AppModel.Tab.practice)
            TunerView().tabItem { Label("Tuner", systemImage: "tuningfork") }.tag(AppModel.Tab.tuner)
            ProgressTabView().tabItem { Label("Progress", systemImage: "chart.bar") }.tag(AppModel.Tab.progress)
        }
        // iPad: a sidebar when there's room (iOS 18+); iPhone keeps the tab bar.
        if #available(iOS 18.0, *) {
            tabs.tabViewStyle(.sidebarAdaptable)
        } else {
            tabs
        }
    }
}

extension View {
    /// Keeps text-heavy screens a comfortable width on iPad and in landscape.
    func readableWidth(_ max: CGFloat = 720) -> some View {
        frame(maxWidth: max).frame(maxWidth: .infinity)
    }
}
