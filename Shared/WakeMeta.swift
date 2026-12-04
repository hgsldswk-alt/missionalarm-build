import AlarmKit
import ActivityKit
import Foundation

struct WakeMeta: AlarmMetadata {
    var label: String

    init(label: String = "") {
        self.label = label
    }
}

struct WakeCardAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let nextAlarm: Date
        let countdown: Bool
    }
}
