import ActivityKit
import SwiftUI
import WidgetKit

@main
struct RecoveryWidgetBundle: WidgetBundle {
    var body: some Widget { RecoveryLiveActivity() }
}

struct RecoveryLiveActivity: Widget {
    private let blue = Color(red: 0.39, green: 0.70, blue: 1)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RecoveryActivityAttributes.self) { context in
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: context.isStale ? "checkmark.circle.fill" : "timer.circle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(context.isStale ? .orange : blue)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("BOES Gym").font(.headline)
                    Text(context.isStale ? "Tempo scaduto" : "Timer di recupero")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                time(context).font(.title2.weight(.semibold)).frame(maxWidth: 110, alignment: .trailing)
            }
            .padding(16)
            .widgetURL(URL(string: "boesgym://timer"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("Recupero", systemImage: "timer")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(context.isStale ? .orange : blue)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    time(context).font(.title3.bold()).frame(width: 78, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if context.isStale {
                        Text("Tempo scaduto").font(.footnote).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        ProgressView(timerInterval: context.state.interval, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                            .progressViewStyle(.linear).tint(blue)
                            .accessibilityLabel("Tempo di recupero rimanente")
                    }
                }
            } compactLeading: {
                Image(systemName: context.isStale ? "checkmark.circle.fill" : "timer")
                    .foregroundStyle(context.isStale ? .orange : blue)
                    .accessibilityLabel(context.isStale ? "Tempo scaduto" : "BOES Gym")
            } compactTrailing: {
                time(context).font(.system(size: 13, weight: .semibold)).frame(width: 42, alignment: .trailing)
                    .foregroundStyle(context.isStale ? .orange : blue)
            } minimal: {
                Image(systemName: context.isStale ? "checkmark.circle.fill" : "timer")
                    .foregroundStyle(context.isStale ? .orange : blue)
                    .accessibilityLabel(context.isStale ? "Tempo scaduto" : "Timer di BOES Gym")
            }
            .widgetURL(URL(string: "boesgym://timer"))
            .keylineTint(context.isStale ? .orange : blue)
        }
    }

    @ViewBuilder private func time(_ context: ActivityViewContext<RecoveryActivityAttributes>) -> some View {
        if context.isStale {
            Text("0:00").monospacedDigit()
        } else {
            Text(timerInterval: context.state.interval, countsDown: true, showsHours: false)
                .monospacedDigit().multilineTextAlignment(.trailing).lineLimit(1).minimumScaleFactor(0.72)
        }
    }
}
