import SwiftUI

extension Grade {
    var color: Color {
        switch self {
        case .right: DesignTokens.right
        case .close: DesignTokens.close
        case .wrong: DesignTokens.wrong
        }
    }

    var symbol: String {
        switch self {
        case .right: "checkmark.circle.fill"
        case .close: "circle.lefthalf.filled"
        case .wrong: "xmark.circle.fill"
        }
    }
}

/// The line under the target that says what was heard.
struct FeedbackBanner: View {
    var feedback: LessonFeedback?

    var body: some View {
        HStack(spacing: DesignTokens.spaceXS) {
            if let feedback {
                Image(systemName: feedback.grade.symbol).foregroundStyle(feedback.grade.color)
                Text(feedback.message)
            } else {
                Image(systemName: "ear").foregroundStyle(.secondary)
                Text("Listening…").foregroundStyle(.secondary)
            }
        }
        .font(.headline)
        .padding(.horizontal, DesignTokens.spaceMD)
        .padding(.vertical, DesignTokens.spaceSM)
        .background(.regularMaterial, in: Capsule())
        .animation(.snappy, value: feedback)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// Four dots, the current beat lit; count-in beats shown hollow.
struct BeatIndicator: View {
    var beat: Int?
    var beatsPerBar = 4
    var countingIn = false

    var body: some View {
        HStack(spacing: DesignTokens.spaceSM) {
            ForEach(0..<beatsPerBar, id: \.self) { i in
                let lit = beat.map { (($0 % beatsPerBar) + beatsPerBar) % beatsPerBar == i } ?? false
                Circle()
                    .strokeBorder(DesignTokens.accent, lineWidth: 2)
                    .background(Circle().fill(lit && !countingIn ? DesignTokens.accent : lit ? DesignTokens.accent.opacity(0.35) : .clear))
                    .frame(width: i == 0 ? 18 : 14, height: i == 0 ? 18 : 14)
            }
        }
        .animation(.easeOut(duration: 0.08), value: beat)
        .accessibilityHidden(true)
    }
}

/// Level meter with the sensitivity gate marked.
struct LevelMeter: View {
    var db: Double
    var gateDB: Double

    var body: some View {
        GeometryReader { geo in
            let frac = { (d: Double) in CGFloat(min(1, max(0, (d + 70) / 70))) }
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(db >= gateDB ? DesignTokens.right : .secondary).frame(width: geo.size.width * frac(db))
                Rectangle().fill(.primary).frame(width: 2).offset(x: geo.size.width * frac(gateDB) - 1)
            }
        }
        .frame(height: 8)
        .accessibilityLabel("Input level")
        .accessibilityValue("\(Int(db)) decibels")
    }
}

/// Small stat block used on Today and Progress.
struct StatTile: View {
    var title: String
    var value: String
    var symbol: String
    var tint: Color = DesignTokens.accent

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.spaceXXS) {
            Label(title, systemImage: symbol).font(.caption).foregroundStyle(tint)
            Text(value).font(DesignTokens.TypeStyle.bigNumber(26)).contentTransition(.numericText())
        }
        .gmCard()
        .accessibilityElement(children: .combine)
    }
}

/// Toolbar menu: which guitar is in your hands (design §5.7).
struct GuitarSwitcher: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        Menu {
            ForEach(app.data.guitars) { guitar in
                Button {
                    app.switchTo(guitar)
                } label: {
                    if guitar.id == app.guitar.id { Label(guitar.name, systemImage: "checkmark") } else { Text(guitar.name) }
                }
            }
            Divider()
            Button("Add a guitar…", systemImage: "plus") { app.addingGuitar = .init(replacing: nil) }
        } label: {
            Label(app.guitar.name, systemImage: "guitars")
                .labelStyle(.titleAndIcon)
                .font(.subheadline.weight(.semibold))
        }
        .accessibilityLabel("Guitar: \(app.guitar.name)")
    }
}
