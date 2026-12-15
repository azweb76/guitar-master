import SwiftUI

/// Most-missed notes and chords, with a drill button.
struct TroubleSpotsCard: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        let spots = TroubleSpots.spots(from: app.data.sessions)
        if !spots.isEmpty {
            VStack(alignment: .leading, spacing: DesignTokens.spaceSM) {
                Text("Trouble spots").font(.headline)
                ForEach(spots) { spot in
                    HStack {
                        Text(spot.title).fontWeight(.semibold)
                        if let heard = spot.usuallyHeard { Text("often heard as \(heard)").foregroundStyle(.secondary) }
                        Spacer()
                        Text("×\(spot.misses)").foregroundStyle(.secondary).monospacedDigit()
                    }
                    .font(.subheadline)
                }
                if let drill = TroubleSpots.drill(for: spots, guitar: app.guitar) {
                    Button { app.start(drill) } label: { Label("Drill these", systemImage: "scope").frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered)
                }
            }
            .gmCard()
        }
    }
}
