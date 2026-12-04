import Foundation
import Security
import StoreKit
import SwiftUI

enum PremiumFeature: String, CaseIterable {
    case walks, scanning, fullHistory, charts, export, theme, earlyReminder, multipleReminders, lockScreen, widgetStyles
}

struct PremiumRequest {
    let perform: (Bool) -> Void
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var entitlement = Entitlement()
    @Published private(set) var proProduct: Product?
    @Published private(set) var showWelcomeOffer = false
    @Published private(set) var alternateTheme = false
    @Published private(set) var entitlementChecked = false
    @Published var showPaywall = false
    @Published var previewRequest: PremiumRequest?
    @Published private(set) var loading = false
    @Published private(set) var productLoadFailed = false
    @Published private(set) var purchasing = false
    @Published var message: String?
    @Published var settingsNotice: String?

    private let proID = "com.hgsldswk.missionalarm.pro"
    private let legacyTrialID = "com.hgsldswk.missionalarm.trial"
    let freePeriod = !StoreScreenshotFixtures.isEnabled && Launch.isFree

    private let defaults: UserDefaults
    private let entitlementKey = "paid-entitlement-v1"
    private let welcomeKey = "welcome-premium-offer-seen"
    private let previewsKey = "premium-previews-used"
    private var updates: Task<Void, Never>?
    private var refreshGeneration = 0
    private let fixtures: Bool
    private var welcomeCandidate = false
    private var starting = false
    private var themePreviewActive = false

    var hasPro: Bool { entitlement.hasPro(at: Date(), freePeriod: freePeriod) }
    var lastingPro: Bool { freePeriod || entitlement.purchasedPro }
    var legacyDaysRemaining: Int { hasPro && !lastingPro ? entitlement.remainingDays(at: Date()) : 0 }
    var usesAlternateTheme: Bool { alternateTheme && (hasPro || themePreviewActive) }
    var effectiveAccent: Color { usesAlternateTheme ? Palette.mint : Palette.accent }

    init() {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if StoreScreenshotFixtures.isEnabled, let sandbox = UserDefaults(suiteName: "mission-alarm-ui-fixture") {
            if args.contains("-reset-premium-ui-fixture") { sandbox.removePersistentDomain(forName: "mission-alarm-ui-fixture") }
            defaults = sandbox
        } else {
            defaults = .standard
        }
        fixtures = ProcessInfo.processInfo.arguments.contains("-expired")
        #else
        defaults = .standard
        fixtures = false
        #endif
        if StoreScreenshotFixtures.isEnabled {
            #if DEBUG
            if args.contains("-fixture-owned-premium") { entitlement.purchasedPro = true }
            if args.contains("-fixture-legacy-premium") {
                entitlement = Entitlement(proStartedAt: .now, trialDays: Entitlement.legacyTrialDays)
            }
            welcomeCandidate = args.contains("-test-welcome-paywall")
                && !args.contains("-skip-welcome-paywall") && !hasPro
            showWelcomeOffer = welcomeCandidate && !defaults.bool(forKey: welcomeKey)
            entitlementChecked = true
            #endif
            return
        }
        if fixtures {
            entitlementChecked = true
            return
        }
        if freePeriod {
            defaults.set(true, forKey: welcomeKey)
            entitlementChecked = true
            return
        }
        let data = defaults.data(forKey: entitlementKey)
        let oldStart = PaidStartKeychain.read()
        if let data, let saved = try? JSONDecoder().decode(Entitlement.self, from: data) {
            entitlement = saved
        } else if let oldStart {
            entitlement = Entitlement(proStartedAt: oldStart, trialDays: Entitlement.legacyTrialDays)
        }
        if entitlement.trialDays > 0 {
            entitlement.proStartedAt = [entitlement.proStartedAt, oldStart].compactMap { $0 }.min()
            entitlement.startPaidPeriod(at: Date())
        }
        let legacy = entitlement.trialDays > 0 || (data == nil && AlarmEngine.hasLocalAlarmData)
        if data == nil, oldStart == nil, legacy {
            entitlement = Entitlement(proStartedAt: Date(), trialDays: Entitlement.legacyTrialDays)
        }
        if legacy { defaults.set(true, forKey: welcomeKey) }
        welcomeCandidate = !defaults.bool(forKey: welcomeKey)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-skip-welcome-paywall") { welcomeCandidate = false }
        #endif
        alternateTheme = hasPro && defaults.bool(forKey: "premium-alternate-theme")
        persist()
    }

    func start() async {
        guard !freePeriod, !fixtures, !StoreScreenshotFixtures.isEnabled, !starting else { return }
        starting = true
        defer { starting = false }
        if updates == nil {
            updates = Task { [weak self] in
                for await verification in StoreKit.Transaction.updates {
                    guard let self, !Task.isCancelled else { return }
                    guard case .verified(let transaction) = verification, isOurs(transaction) else { continue }
                    apply(transaction)
                    await transaction.finish()
                    await refreshEntitlements()
                }
            }
        }
        await refreshEntitlements()
        entitlementChecked = true
        if welcomeCandidate {
            welcomeCandidate = false
            if !hasPro && entitlement.trialDays == 0 { showWelcomeOffer = true }
            else { markWelcomeOfferSeen() }
        }
    }

    func markWelcomeOfferSeen() {
        defaults.set(true, forKey: welcomeKey)
    }

    func closeWelcomeOffer() {
        markWelcomeOfferSeen()
        showWelcomeOffer = false
    }

    func openPaywall() {
        message = nil
        showPaywall = true
    }

    func canAddAlarm(count: Int) -> Bool { hasPro || count < Entitlement.freeAlarmLimit }

    func canPreview(_ feature: PremiumFeature) -> Bool {
        !(defaults.stringArray(forKey: previewsKey) ?? []).contains(feature.rawValue)
    }

    func access(_ feature: PremiumFeature, perform: @escaping (Bool) -> Void) {
        if hasPro { perform(false) }
        else if canPreview(feature) { previewRequest = PremiumRequest(perform: perform) }
        else { openPaywall() }
    }

    func usePreview(_ feature: PremiumFeature) {
        var used = Set(defaults.stringArray(forKey: previewsKey) ?? [])
        used.insert(feature.rawValue)
        defaults.set(used.sorted(), forKey: previewsKey)
    }

    func toggleTheme() {
        alternateTheme = !usesAlternateTheme
        if hasPro { defaults.set(alternateTheme, forKey: "premium-alternate-theme") }
        else { themePreviewActive = alternateTheme }
    }

    func loadProducts() async {
        guard !freePeriod, !loading, !StoreScreenshotFixtures.isEnabled else { return }
        loading = true
        defer { loading = false }
        do {
            proProduct = try await Product.products(for: [proID]).first { $0.id == proID && $0.type == .nonConsumable }
            productLoadFailed = proProduct == nil
        } catch {
            productLoadFailed = true
        }
    }

    func purchasePro() async {
        guard !freePeriod, !purchasing, !StoreScreenshotFixtures.isEnabled, let product = proProduct else { return }
        purchasing = true
        defer { purchasing = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification, isOurs(transaction) else {
                    message = L.t("无法验证购买，请尝试恢复购买")
                    return
                }
                apply(transaction)
                await transaction.finish()
                await refreshEntitlements()
            case .pending: message = L.t("购买正在等待批准，批准后会自动解锁")
            case .userCancelled: break
            @unknown default: break
            }
        } catch {
            message = L.t("购买未完成，请稍后重试")
        }
    }

    func restore() async {
        guard !freePeriod, !purchasing, !StoreScreenshotFixtures.isEnabled else { return }
        purchasing = true
        defer { purchasing = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            message = entitlement.purchasedPro || entitlement.trialClaimedAt != nil
                ? L.t("已恢复购买记录") : L.t("未找到可恢复的购买")
        } catch {
            message = L.t("恢复购买失败，请稍后重试")
        }
    }

    private func refreshEntitlements() async {
        refreshGeneration += 1
        let generation = refreshGeneration
        var boughtPro = false
        var trialDate: Date?
        for await verification in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = verification,
                  isOurs(transaction), transaction.revocationDate == nil else { continue }
            if transaction.productID == proID { boughtPro = true }
            if transaction.productID == legacyTrialID {
                let original = transaction.originalPurchaseDate
                trialDate = min(trialDate ?? original, original)
            }
        }
        guard generation == refreshGeneration, !Task.isCancelled else { return }
        entitlement.purchasedPro = boughtPro
        if let trialDate { entitlement.recordTrialClaim(at: trialDate) }
        persist()
    }

    private func apply(_ transaction: StoreKit.Transaction) {
        refreshGeneration += 1
        if transaction.productID == proID { entitlement.purchasedPro = transaction.revocationDate == nil }
        if transaction.productID == legacyTrialID, transaction.revocationDate == nil {
            entitlement.recordTrialClaim(at: transaction.originalPurchaseDate)
        }
        persist()
    }

    private func isOurs(_ transaction: StoreKit.Transaction) -> Bool {
        transaction.productType == .nonConsumable && [proID, legacyTrialID].contains(transaction.productID)
    }

    private func persist() {
        guard !fixtures, !freePeriod, let data = try? JSONEncoder().encode(entitlement) else { return }
        defaults.set(data, forKey: entitlementKey)
    }
}

private enum PaidStartKeychain {
    static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.hgsldswk.missionalarm",
        kSecAttrAccount as String: "paid-trial-start"
    ]

    static func read() -> Date? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Date.self, from: data)
    }
}
