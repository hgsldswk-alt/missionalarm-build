import Foundation
import UserNotifications

@MainActor
final class AlarmReminderNotifications {
    private static let prefix = "wake-reminder-"
    private let center = UNUserNotificationCenter.current()
    private var pending: Configuration?
    private var applying = false

    struct Configuration: Equatable {
        var rules: [AlarmRule]
        var lastingPro: Bool
        var legacyEnd: Date?
    }

    static func requestPermission() async -> Bool {
        if StoreScreenshotFixtures.isEnabled { return true }
        return (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound])) == true
    }

    func update(_ configuration: Configuration) async -> Bool {
        pending = configuration
        guard !applying else { return true }
        applying = true
        defer { applying = false }
        var succeeded = true
        while let next = pending {
            pending = nil
            succeeded = await apply(next)
        }
        return succeeded
    }

    private func apply(_ configuration: Configuration) async -> Bool {
        let calendar = Calendar.autoupdatingCurrent
        let now = Date()
        let old = await center.pendingNotificationRequests()
        let unrelated = old.filter { !$0.identifier.hasPrefix(Self.prefix) }
        let owned = old.filter { $0.identifier.hasPrefix(Self.prefix) }
        let desired = configuration.rules.filter(\.enabled).flatMap {
            requests(for: $0, configuration: configuration, now: now, calendar: calendar)
        }.sorted {
            (($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantFuture)
                < (($1.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantFuture)
        }
        let available = max(0, 64 - unrelated.count)
        let planned = Array(desired.prefix(available))
        let keep = Set(planned.map(\.identifier))
        center.removePendingNotificationRequests(withIdentifiers: owned.map(\.identifier).filter { !keep.contains($0) })
        let existing = Dictionary(uniqueKeysWithValues: owned.map { ($0.identifier, $0) })
        var succeeded = planned.count == desired.count
        for request in planned {
            if let previous = existing[request.identifier],
               previous.trigger == request.trigger, previous.content.title == request.content.title { continue }
            do { try await center.add(request) }
            catch { succeeded = false }
        }
        return succeeded
    }

    private func requests(for rule: AlarmRule, configuration: Configuration, now: Date,
                          calendar: Calendar) -> [UNNotificationRequest] {
        var result: [UNNotificationRequest] = []
        let offsets = (rule.notificationOffsets ?? []).reduce(into: Set<Int>()) { values, value in
            if value == 10 { values.insert(10) }
            if value == 5 { values.formUnion([5, 1]) }
        }
        if configuration.lastingPro && rule.isRepeating {
            for day in rule.days {
                for offset in offsets {
                    let minutes = rule.hour * 60 + rule.minute - offset
                    let weekday = minutes < 0 ? (day.rawValue + 5) % 7 + 1 : day.rawValue
                    let time = (minutes + 1440) % 1440
                    let parts = DateComponents(hour: time / 60, minute: time % 60, weekday: weekday)
                    result.append(request(rule.id, key: "weekly-\(day.rawValue)-\(offset)", parts: parts, repeats: true))
                }
            }
        } else if configuration.lastingPro || configuration.legacyEnd.map({ $0 > now }) == true {
            var reference = now
            for _ in 0..<Entitlement.legacyTrialDays {
                guard let fire = rule.next(after: reference, calendar: calendar),
                      configuration.lastingPro || configuration.legacyEnd.map({ fire < $0 }) == true,
                      !offsets.isEmpty else { break }
                result += oneTime(rule.id, fire: fire, offsets: offsets, now: now, calendar: calendar)
                if !rule.isRepeating { break }
                reference = fire
            }
        }
        if let single = rule.singleReminder,
           rule.next(after: now, calendar: calendar) == single.fireDate {
            let extra = configuration.lastingPro || configuration.legacyEnd.map({ single.fireDate < $0 }) == true
                ? single.offsets.subtracting(offsets) : single.offsets
            result += oneTime(rule.id, fire: single.fireDate, offsets: extra, now: now, calendar: calendar)
        }
        return result
    }

    private func oneTime(_ id: UUID, fire: Date, offsets: Set<Int>, now: Date,
                         calendar: Calendar) -> [UNNotificationRequest] {
        offsets.compactMap { offset in
            let date = fire.addingTimeInterval(-Double(offset) * 60)
            guard date > now else { return nil }
            var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            parts.timeZone = calendar.timeZone
            return request(id, key: "\(Int(date.timeIntervalSince1970))", parts: parts, repeats: false)
        }
    }

    private func request(_ id: UUID, key: String, parts: DateComponents, repeats: Bool) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = L.t("任务闹钟")
        content.body = L.t("闹钟快响了")
        content.sound = .default
        return UNNotificationRequest(identifier: Self.prefix + id.uuidString + "-" + key, content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: repeats))
    }
}
