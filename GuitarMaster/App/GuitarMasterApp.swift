import SwiftUI

@main
struct GuitarMasterApp: App {
    @StateObject private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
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
        TabView(selection: $app.selectedTab) {
            TodayView().tabItem { Label("Today", systemImage: "sun.max") }.tag(AppModel.Tab.today)
            LearnView().tabItem { Label("Learn", systemImage: "book") }.tag(AppModel.Tab.learn)
            PracticeView().tabItem { Label("Practice", systemImage: "guitars") }.tag(AppModel.Tab.practice)
            TunerView().tabItem { Label("Tuner", systemImage: "tuningfork") }.tag(AppModel.Tab.tuner)
            ProgressTabView().tabItem { Label("Progress", systemImage: "chart.bar") }.tag(AppModel.Tab.progress)
        }
    }
}
