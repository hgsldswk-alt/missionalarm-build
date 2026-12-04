import Combine
import SwiftUI
import UIKit

@main
struct MissionAlarmApp: App {
    @StateObject private var engine = AlarmEngine.shared
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var phase

    private var reminders: AlarmReminderNotifications.Configuration {
        AlarmReminderNotifications.Configuration(rules: engine.ledger.alarms.map(\.rule),
                                                lastingPro: model.lastingPro, legacyEnd: model.entitlement.trialEnd)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(engine)
                .environmentObject(model)
                .task { await engine.start() }
                .task { await model.start() }
                .task(id: model.entitlementChecked ? reminders : nil) {
                    if model.entitlementChecked { await engine.updateReminders(reminders) }
                }
                .onChange(of: phase) { _, newPhase in
                    if newPhase == .active {
                        Task { await engine.refresh() }
                        Task { await model.start() }
                        if model.entitlementChecked { Task { await engine.updateReminders(reminders) } }
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                    Task { await engine.refresh() }
                    if model.entitlementChecked { Task { await engine.updateReminders(reminders) } }
                }
                .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
                    Task { await engine.refresh() }
                    if model.entitlementChecked { Task { await engine.updateReminders(reminders) } }
                }
        }
    }
}
