import ActivityKit
import SwiftUI
import WidgetKit

/// The lesson in progress on the Lock Screen and in the Dynamic Island.
struct PracticeLiveActivityWidget: Widget {
    private let accent = Color(red: 0.18, green: 0.45, blue: 0.98)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PracticeActivityAttributes.self) { context in
            HStack(spacing: 12) {
                Image(systemName: "guitars.fill").font(.title2).foregroundStyle(accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.lessonTitle).font(.headline).lineLimit(1)
                    Text(context.state.target).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    ProgressView(value: Double(context.state.step), total: Double(max(1, context.state.steps))).tint(accent)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(timerInterval: context.attributes.startedAt...Date.distantFuture, countsDown: false)
                        .font(.title3.monospacedDigit()).multilineTextAlignment(.trailing).frame(width: 72)
                    if let bpm = context.state.bpm { Text("\(bpm) bpm").font(.caption).foregroundStyle(.secondary) }
                }
            }
            .padding()
            .activityBackgroundTint(nil)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("\(context.state.step)/\(context.state.steps)", systemImage: "guitars.fill").foregroundStyle(accent)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: context.attributes.startedAt...Date.distantFuture, countsDown: false)
                        .monospacedDigit().frame(width: 60)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading) {
                        Text(context.attributes.lessonTitle).font(.headline)
                        Text(context.state.target).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                Image(systemName: "guitars.fill").foregroundStyle(accent)
            } compactTrailing: {
                Text(timerInterval: context.attributes.startedAt...Date.distantFuture, countsDown: false)
                    .monospacedDigit().frame(width: 44)
            } minimal: {
                Image(systemName: "guitars.fill").foregroundStyle(accent)
            }
        }
    }
}
