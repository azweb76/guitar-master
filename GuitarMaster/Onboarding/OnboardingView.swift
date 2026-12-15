import SwiftUI

/// Welcome → microphone → your guitar → where to start (design §3: absolute beginners welcome).
struct OnboardingView: View {
    @EnvironmentObject private var app: AppModel
    @State private var page = Page.welcome
    @State private var micDenied = false

    enum Page { case welcome, microphone, guitar, start }

    var body: some View {
        VStack(spacing: DesignTokens.spaceLG) {
            Spacer()
            switch page {
            case .welcome:
                hero("guitars", "Guitar Master", "Your acoustic guitar coach. Play, and it listens — every note and chord, right as you play it.")
                primary("Get started") { page = .microphone }

            case .microphone:
                hero("mic.fill", "Let it listen", "Guitar Master uses the microphone to hear your guitar. Sound is analysed on your iPhone and never recorded or sent anywhere.")
                if micDenied {
                    Text("Microphone access is off. You can turn it on in Settings → Guitar Master.").font(.footnote).foregroundStyle(DesignTokens.close).multilineTextAlignment(.center)
                }
                primary(micDenied ? "Continue" : "Allow microphone") {
                    if micDenied || AudioInput.isSimulated { page = .guitar; return }
                    Task {
                        if await AudioSessionController.requestMicrophone() { page = .guitar } else { micDenied = true }
                    }
                }

            case .guitar:
                hero("tuningfork", "Your guitar", "Pluck each open string and Guitar Master works out how it's tuned. You can add more guitars later and switch between them.")
                primary("Listen to my guitar") { app.addingGuitar = .init(replacing: nil) }
                Button("I don't have it with me — assume standard tuning") {
                    app.add(Guitar(name: "My guitar"))
                    page = .start
                }

            case .start:
                hero("flag", "Where should we start?", "A short benchmark finds your level. It starts super simple and stops as soon as it's new to you.")
                VStack(spacing: DesignTokens.spaceSM) {
                    choice("I've never played", "Start with Meet Your Guitar", symbol: "hand.wave") {
                        app.applyPlacement(.level(0), allowLowering: true)
                        app.completeOnboarding()
                    }
                    choice("I know a little", "Take the benchmark from the start", symbol: "gauge.with.dots.needle.33percent") {
                        app.completeOnboarding()
                        app.benchmark = .init(experienced: false, allowLowering: true)
                    }
                    choice("I already play", "Start the benchmark at chords", symbol: "guitars") {
                        app.completeOnboarding()
                        app.benchmark = .init(experienced: true, allowLowering: true)
                    }
                }
            }
            Spacer()
        }
        .padding(DesignTokens.spaceLG)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(DesignTokens.groupedBackground)
        .animation(.snappy, value: page)
        .onChange(of: app.data.guitars.count) { _, count in
            if page == .guitar, count > 0 { page = .start }
        }
    }

    private func hero(_ symbol: String, _ title: String, _ text: String) -> some View {
        VStack(spacing: DesignTokens.spaceMD) {
            Image(systemName: symbol).font(.system(size: 72)).foregroundStyle(DesignTokens.accent)
            Text(title).font(DesignTokens.TypeStyle.hero).multilineTextAlignment(.center)
            Text(text).font(.title3).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).frame(maxWidth: .infinity) }
            .buttonStyle(.borderedProminent).controlSize(.large)
    }

    private func choice(_ title: String, _ detail: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DesignTokens.spaceMD) {
                Image(systemName: symbol).font(.title2).foregroundStyle(DesignTokens.accent).frame(width: 36)
                VStack(alignment: .leading) {
                    Text(title).font(.headline).foregroundStyle(.primary)
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .gmCard()
        }
        .buttonStyle(.plain)
    }
}
