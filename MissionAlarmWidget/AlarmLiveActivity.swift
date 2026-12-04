import ActivityKit
import AlarmKit
import SwiftUI
import WidgetKit

@main
struct MissionAlarmWidgetBundle: WidgetBundle {
    var body: some Widget {
        AlarmLiveActivity()
        WakeShortcutWidget()
        WakeCardActivity()
    }
}

private struct WakeShortcutWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WakeShortcut", provider: WakeShortcutProvider()) { _ in
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "alarm.fill").font(.title)
                Text("任务闹钟").font(.headline)
                Text("打开闹钟").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .containerBackground(for: .widget) {
                LinearGradient(colors: [.orange.opacity(0.28), .orange.opacity(0.06)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .configurationDisplayName("任务闹钟")
        .description("从主屏幕打开任务闹钟")
        .supportedFamilies([.systemSmall])
    }
}

private struct WakeShortcutProvider: TimelineProvider {
    struct Entry: TimelineEntry { let date: Date }

    func placeholder(in context: Context) -> Entry { Entry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry(date: .now)], policy: .never))
    }
}

private struct WakeCardActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WakeCardAttributes.self) { context in
            HStack(spacing: 14) {
                Image(systemName: "sunrise.fill").font(.title).foregroundStyle(.orange)
                VStack(alignment: .leading) {
                    Text(context.isStale ? LocalizedStringKey("已到闹钟时间") : LocalizedStringKey("下次闹钟"))
                        .font(.subheadline)
                    alarmTime(context).font(.title2.bold()).monospacedDigit()
                }
                Spacer()
            }
            .padding()
            .activityBackgroundTint(.orange.opacity(0.16))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    Label { alarmTime(context) } icon: {
                        Image(systemName: "sunrise.fill").foregroundStyle(.orange)
                    }
                }
            } compactLeading: {
                Image(systemName: "sunrise.fill").foregroundStyle(.orange)
            } compactTrailing: {
                alarmTime(context).monospacedDigit()
            } minimal: {
                Image(systemName: "alarm.fill").foregroundStyle(.orange)
            }
        }
    }

    private func alarmTime(_ context: ActivityViewContext<WakeCardAttributes>) -> Text {
        Text(context.state.nextAlarm, style: context.state.countdown && !context.isStale ? .timer : .time)
    }
}

struct AlarmLiveActivity: Widget {
    private let accent = Color(red: 242 / 255, green: 169 / 255, blue: 59 / 255)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<WakeMeta>.self) { _ in
            HStack(spacing: 12) {
                Image(systemName: "alarm.fill")
                    .font(.title2)
                    .foregroundStyle(accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("起床任务")
                        .font(.headline)
                    Text("做完任务才算起床")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding()
        } dynamicIsland: { _ in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    Text("起床任务")
                }
            } compactLeading: {
                Image(systemName: "alarm.fill").foregroundStyle(accent)
            } compactTrailing: {
                Text("任务")
            } minimal: {
                Image(systemName: "alarm.fill").foregroundStyle(accent)
            }
        }
    }
}
