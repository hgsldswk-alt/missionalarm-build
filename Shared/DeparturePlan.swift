import Foundation

struct DepartureStep: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var builtIn: String? = nil
    var minutes: Int
    var required = true
}

struct DepartureItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var builtIn: String? = nil
}

struct DepartureTemplate: Codable, Equatable {
    static let morningBuffer = 4
    static let checklistMinutes = 1

    var hour = 7
    var minute = 35
    var steps = [
        DepartureStep(name: "", builtIn: "洗漱", minutes: 12),
        DepartureStep(name: "", builtIn: "收拾随身物品", minutes: 8),
        DepartureStep(name: "", builtIn: "吃早餐", minutes: 10, required: false)
    ]
    var items = [
        DepartureItem(name: "", builtIn: "钥匙"),
        DepartureItem(name: "", builtIn: "工牌")
    ]

    var isValid: Bool {
        (0...23).contains(hour) && (0...59).contains(minute)
            && !steps.isEmpty && !items.isEmpty
            && steps.allSatisfy {
                (1...180).contains($0.minutes) && ($0.builtIn != nil || !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            && items.allSatisfy { $0.builtIn != nil || !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var preparationMinutes: Int {
        steps.reduce(Self.morningBuffer + Self.checklistMinutes) { $0 + $1.minutes }
    }

    func tomorrow(after now: Date, calendar: Calendar) -> DepartureOccurrence? {
        guard isValid,
              let day = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
              let deadline = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day,
                                           matchingPolicy: .nextTime, repeatedTimePolicy: .first),
              calendar.isDate(deadline, inSameDayAs: day) else { return nil }
        let alarm = deadline.addingTimeInterval(-Double(preparationMinutes) * 60)
        guard alarm > now else { return nil }
        return DepartureOccurrence(template: self, alarm: alarm, deadline: deadline)
    }
}

struct DepartureOccurrence: Codable, Equatable {
    var template: DepartureTemplate
    var alarm: Date
    var deadline: Date
}

struct DepartureSession: Codable, Equatable {
    var occurrence: DepartureOccurrence
    var startedAt: Date
    private(set) var updatedAt: Date
    private(set) var completedSeconds: [UUID: Double] = [:]
    private(set) var skipped: Set<UUID> = []
    private(set) var checked: Set<UUID> = []

    init(occurrence: DepartureOccurrence, now: Date) {
        self.occurrence = occurrence
        startedAt = now
        updatedAt = now
        replan()
    }

    var steps: [DepartureStep] { occurrence.template.steps }
    var items: [DepartureItem] { occurrence.template.items }
    var remaining: [DepartureStep] {
        steps.filter { completedSeconds[$0.id] == nil && !skipped.contains($0.id) }
    }
    var ready: Bool { remaining.isEmpty && items.allSatisfy { checked.contains($0.id) } }
    var completedCount: Int { completedSeconds.count + skipped.count + (ready ? 1 : 0) }
    var expectedDeparture: Date { updatedAt.addingTimeInterval(Double(remainingMinutes) * 60) }
    func projectedDeparture(at date: Date) -> Date {
        if ready { return updatedAt }
        let futureMinutes = remainingMinutes - (remaining.first?.minutes ?? DepartureTemplate.checklistMinutes)
        return max(expectedDeparture, date.addingTimeInterval(Double(futureMinutes) * 60))
    }

    func lateMinutes(at date: Date) -> Int {
        max(0, Int(ceil(projectedDeparture(at: date).timeIntervalSince(occurrence.deadline) / 60)))
    }

    func startTime(for id: UUID) -> Date? {
        let remainingSteps = remaining
        guard let index = remainingSteps.firstIndex(where: { $0.id == id }) else { return nil }
        let elapsed = remainingSteps.prefix(index).reduce(0) { $0 + $1.minutes }
        return updatedAt.addingTimeInterval(Double(elapsed) * 60)
    }

    private var remainingMinutes: Int {
        remaining.reduce(ready ? 0 : DepartureTemplate.checklistMinutes) { $0 + $1.minutes }
    }

    mutating func complete(_ id: UUID, now: Date) {
        guard remaining.first?.id == id else { return }
        completedSeconds[id] = max(0, now.timeIntervalSince(updatedAt))
        updatedAt = now
        replan()
    }

    mutating func toggle(_ id: UUID, now: Date) {
        guard remaining.isEmpty, items.contains(where: { $0.id == id }) else { return }
        if checked.remove(id) == nil { checked.insert(id) }
        updatedAt = now
    }

    func collectSamples(into history: inout [UUID: [Double]], allowed: Set<UUID>) {
        let buffer = Double(DepartureTemplate.morningBuffer) * 60
        guard ready, skipped.isEmpty, updatedAt <= occurrence.deadline,
              startedAt <= occurrence.alarm.addingTimeInterval(buffer) else { return }
        for (id, seconds) in completedSeconds where seconds > 0 && allowed.contains(id) {
            history[id, default: []].append(seconds)
            history[id] = Array(history[id, default: []].suffix(5))
        }
    }

    private mutating func replan() {
        var deficit = expectedDeparture.timeIntervalSince(occurrence.deadline)
        for step in remaining.reversed() where !step.required && deficit > 0 {
            skipped.insert(step.id)
            deficit -= Double(step.minutes) * 60
        }
    }
}
