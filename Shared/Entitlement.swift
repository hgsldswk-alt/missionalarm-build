import Foundation

enum Launch {
    static let freePeriod = false

    static var isFree: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains(where: { ["-paid-mode", "-paywall", "-expired"].contains($0) }) {
            return false
        }
        #endif
        return freePeriod
    }
}

struct Entitlement: Codable, Equatable {
    static let legacyTrialDays = 30
    static let freeAlarmLimit = 3
    static let freeHistoryDays = 14

    var proStartedAt: Date?
    var trialClaimedAt: Date?
    var purchasedPro = false
    var trialDays = 0

    init(proStartedAt: Date? = nil, trialClaimedAt: Date? = nil,
         purchasedPro: Bool = false, trialDays: Int = 0) {
        self.proStartedAt = proStartedAt
        self.trialClaimedAt = trialClaimedAt
        self.purchasedPro = purchasedPro
        self.trialDays = trialDays
    }

    private enum CodingKeys: String, CodingKey {
        case proStartedAt, trialClaimedAt, purchasedPro, trialDays
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        proStartedAt = try values.decodeIfPresent(Date.self, forKey: .proStartedAt)
        trialClaimedAt = try values.decodeIfPresent(Date.self, forKey: .trialClaimedAt)
        purchasedPro = try values.decodeIfPresent(Bool.self, forKey: .purchasedPro) ?? false
        trialDays = try values.decodeIfPresent(Int.self, forKey: .trialDays) ?? Self.legacyTrialDays
    }

    var trialStart: Date? {
        [proStartedAt, trialClaimedAt].compactMap { $0 }.min()
    }

    private var trialLength: TimeInterval { Double(max(0, trialDays)) * 86_400 }
    var trialEnd: Date? {
        guard trialDays > 0 else { return nil }
        return trialStart?.addingTimeInterval(trialLength)
    }

    mutating func startPaidPeriod(at date: Date) {
        if proStartedAt == nil { proStartedAt = date }
    }

    mutating func recordTrialClaim(at date: Date) {
        if trialDays == 0 { trialDays = Self.legacyTrialDays }
        trialClaimedAt = min(trialClaimedAt ?? date, date)
    }

    func hasPro(at now: Date, freePeriod: Bool = Launch.isFree) -> Bool {
        if freePeriod || purchasedPro { return true }
        guard let start = trialStart, let end = trialEnd else { return false }
        return now.addingTimeInterval(600) >= start && now < end
    }

    func remainingDays(at now: Date) -> Int {
        guard let trialEnd else { return 0 }
        return Int(ceil(min(trialLength, max(0, trialEnd.timeIntervalSince(now))) / 86_400))
    }
}
