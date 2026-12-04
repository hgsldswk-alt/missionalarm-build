import SwiftUI
import UIKit

struct ContentView: View {
    private enum Page {
        case home, editor(AlarmRule), departureEditor, settings, diagnostics, history, importRecipe
    }

    @EnvironmentObject private var engine: AlarmEngine
    @EnvironmentObject private var model: AppModel
    @State private var page = Page.home
    @State private var updating: Set<UUID> = []
    @State private var selectedGroup: String?

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            if engine.showDepartureTimeline, let session = engine.ledger.departureSession {
                departureSurface { DepartureTimeline(session: session) }
            } else if let run = engine.activeRun {
                MissionView(run: run).id(run.id)
            } else if let wake = engine.wake {
                WakeView(wake: wake).id(wake.id)
            } else if model.showWelcomeOffer {
                PaywallView(welcome: true, close: model.closeWelcomeOffer)
                    .onAppear { model.markWelcomeOfferSeen() }
            } else if !model.entitlementChecked {
                ProgressView()
            } else {
                navigationContent
            }
        }
        .foregroundStyle(Palette.text)
        .preferredColorScheme(showsDepartureSurface ? .light : .dark)
        .tint(model.effectiveAccent)
        .environment(\.alarmAccent, model.effectiveAccent)
        .onChange(of: engine.activeRun?.id) { _, id in
            if id != nil {
                model.showPaywall = false
                model.previewRequest = nil
                page = .home
            }
        }
        .onChange(of: engine.showDepartureTimeline) { _, showing in
            if showing {
                model.showPaywall = false
                model.previewRequest = nil
                model.closeWelcomeOffer()
                page = .home
            }
        }
        .fullScreenCover(isPresented: $model.showPaywall) {
            PaywallView { model.showPaywall = false }
                .foregroundStyle(Palette.text)
                .preferredColorScheme(.dark)
                .tint(Palette.accent)
        }
        .alert(L.t("高级功能可免费体验 1 次"), isPresented: Binding(
            get: { model.previewRequest != nil },
            set: { if !$0 { model.previewRequest = nil } }
        ), presenting: model.previewRequest) { request in
            Button(L.t("体验一次")) { request.perform(true) }
            Button(L.t("解锁高级版")) { model.openPaywall() }
            Button(L.t("取消"), role: .cancel) {}
        }
    }

    private var showsDepartureSurface: Bool {
        if engine.showDepartureTimeline { return true }
        guard engine.activeRun == nil, engine.wake == nil, !model.showWelcomeOffer else { return false }
        switch page {
        case .home, .departureEditor: return true
        default: return false
        }
    }

    private func departureSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ZStack {
            DepartureStyle.background.ignoresSafeArea()
            content()
        }
        .foregroundStyle(DepartureStyle.ink)
        .tint(DepartureStyle.accent)
    }

    @ViewBuilder private var navigationContent: some View {
        switch page {
        case .home:
            departureSurface { home }
        case .editor(let alarm):
            AlarmEditor(original: alarm) { page = .home }
                .id(alarm.id)
        case .departureEditor:
            departureSurface {
                DepartureEditor(template: engine.ledger.departureTemplate ?? DepartureTemplate()) {
                    engine.message = nil
                    page = .home
                }
            }
        case .settings:
            settings
        case .diagnostics:
            DiagnosticsView { page = .settings }
        case .history:
            WakeHistoryView { page = .settings }
        case .importRecipe:
            AlarmRecipeImport(close: { page = .settings }, onImport: { recipe in
                if model.canAddAlarm(count: engine.ledger.ordinaryAlarms.count) { page = .editor(recipe) }
                else { model.openPaywall() }
            })
        }
    }

    private var home: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            #if DEBUG
            let now = StoreScreenshotFixtures.isEnabled ? StoreScreenshotFixtures.now : context.date
            #else
            let now = context.date
            #endif
            let alarms = engine.ledger.ordinaryAlarms
            let groups = Set(alarms.compactMap { $0.rule.groupName }).sorted()
            let group = selectedGroup.flatMap { groups.contains($0) ? $0 : nil }
            let visibleAlarms = alarms.filter { group == nil || $0.rule.groupName == group }
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    homeHeader(at: now)
                    DepartureHero(now: now) {
                        engine.message = nil
                        page = .departureEditor
                    }
                    if engine.ledger.departureSession != nil {
                        Button(action: engine.resumePreparation) {
                            Label(L.t("继续准备"), systemImage: "list.bullet.clipboard")
                        }
                        .buttonStyle(DepartureButton(primary: false))
                        .accessibilityIdentifier("resumePreparation")
                    }
                    permissionStatus
                    if let message = engine.message {
                        Text(message).font(.footnote).foregroundStyle(DepartureStyle.danger).departureCard()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(group ?? L.t("全部闹钟")).font(.headline)
                                .foregroundStyle(DepartureStyle.muted).accessibilityAddTraits(.isHeader)
                            Spacer()
                            if !groups.isEmpty {
                                Menu {
                                    Button(L.t("全部闹钟")) { selectedGroup = nil }
                                    ForEach(groups, id: \.self) { name in
                                        Button(name) { selectedGroup = name }
                                    }
                                } label: {
                                    Label(L.t("闹钟分组"), systemImage: "folder")
                                        .labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
                                }
                            }
                        }
                        if alarms.isEmpty {
                            emptyAlarm
                        } else {
                            ForEach(visibleAlarms) { row in alarmRow(row.rule) }
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
            }
            .safeAreaInset(edge: .bottom) {
                addAlarm(group: group)
                .padding(.horizontal, 22)
                .padding(.vertical, 8)
                .background(DepartureStyle.background)
            }
        }
    }

    private func addAlarm(group: String?) -> some View {
        Button {
            if model.canAddAlarm(count: engine.ledger.ordinaryAlarms.count) {
                engine.message = nil
                var rule = AlarmRule()
                if model.hasPro { rule.groupName = group }
                page = .editor(rule)
            } else {
                model.openPaywall()
            }
        } label: {
            Label(L.t("闹钟"), systemImage: "plus")
        }
        .buttonStyle(DepartureButton(primary: false))
        .accessibilityLabel(L.t("新建闹钟"))
        .accessibilityIdentifier("addAlarm")
    }

    private func homeHeader(at date: Date) -> some View {
        let streak = engine.ledger.history.currentStreak(at: date, timeZone: .current)
        return HStack {
            Text(streak == 0 ? L.t("任务闹钟") : L.f("已连续早起 %@ 天", String(streak)))
                .font(.headline)
                .foregroundStyle(streak == 0 ? DepartureStyle.ink : DepartureStyle.accent)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                page = .settings
            } label: {
                Image(systemName: "ellipsis")
                    .font(.headline)
                    .frame(width: 44, height: 44)
                    .background(.white, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L.t("设置"))
            .accessibilityIdentifier("openSettings")
        }
    }

    @ViewBuilder private var permissionStatus: some View {
        if engine.authorization == .denied {
            VStack(alignment: .leading, spacing: 8) {
                Label(L.t("闹钟权限已关，现在不会响"), systemImage: "alarm")
                    .font(.subheadline.bold())
                Button(L.t("去系统设置"), action: openSystemSettings)
                    .font(.subheadline.weight(.semibold)).padding(.vertical, 8)
            }
            .foregroundStyle(DepartureStyle.danger)
            .departureCard()
        } else if engine.systemCheckFailed || !engine.unarmed.isEmpty || !engine.incompleteBackups.isEmpty || engine.cleanupPending {
            VStack(alignment: .leading, spacing: 8) {
                Text(alarmStatus)
                Button(L.t("重试")) { Task { await engine.refresh() } }.padding(.vertical, 8)
            }
            .font(.subheadline)
            .foregroundStyle(DepartureStyle.accent)
            .departureCard()
        }
    }

    private var alarmStatus: String {
        if engine.cleanupPending { return L.t("部分铃声还在等待关闭") }
        if engine.systemCheckFailed { return L.t("无法核对系统闹钟") }
        if !engine.unarmed.isEmpty { return L.t("部分主闹钟未排上，请重试") }
        return L.t("部分补响未排上，主闹钟仍会响")
    }

    private var emptyAlarm: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .bottom, spacing: 5) {
                DepartureIcon(symbol: "moon.stars", fill: DepartureStyle.sky).scaleEffect(0.85)
                DepartureIcon(symbol: "alarm.fill")
                DepartureIcon(symbol: "sun.max", fill: DepartureStyle.mint).scaleEffect(0.85)
            }
            Text(L.t("还没有普通闹钟")).font(.headline)
            Text(L.t("新闹钟默认为工作日 7:00，完成三道算术题后停止"))
                .font(.subheadline).foregroundStyle(DepartureStyle.muted)
        }
        .departureCard()
    }

    private func alarmRow(_ rule: AlarmRule) -> some View {
        HStack(spacing: 12) {
            Button {
                edit(rule)
            } label: {
                HStack(spacing: 12) {
                    DepartureIcon(symbol: rule.mission.kind.icon,
                                  fill: rule.mission.kind == .math ? DepartureStyle.sky : DepartureStyle.mint)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(rule.timeLabel).font(.system(.title3, design: .rounded).bold()).monospacedDigit()
                        Text(L.f("%@ · %@", rule.repeatLabel, rule.mission.kind.title))
                            .font(.subheadline).foregroundStyle(DepartureStyle.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(L.t("编辑闹钟"))
            .accessibilityIdentifier("alarmRow")
            Toggle(isOn: Binding(get: { rule.enabled }, set: { enabled in
                guard updating.insert(rule.id).inserted else { return }
                var changed = rule
                changed.enabled = enabled
                if enabled && !changed.isRepeating { changed.oneShot = nil }
                Task {
                    engine.message = nil
                    _ = await engine.save(changed)
                    updating.remove(rule.id)
                }
            })) {
                Text(L.f("%@ 闹钟", rule.timeLabel))
            }
            .labelsHidden()
            .tint(model.usesAlternateTheme ? Color(red: 0.19, green: 0.40, blue: 0.31) : DepartureStyle.accent)
            .disabled(updating.contains(rule.id))
        }
        .departureCard()
        .opacity(rule.enabled ? 1 : 0.66)
    }

    private var settings: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(title: L.t("设置")) { page = .home }
                if !model.freePeriod {
                    Button(action: model.openPaywall) {
                        PremiumHero(
                            title: L.t(model.entitlement.purchasedPro ? "已解锁高级版" : "解锁高级版"),
                            subtitle: model.legacyDaysRemaining > 0
                                ? L.f("高级功能还剩 %@ 天", String(model.legacyDaysRemaining))
                                : L.t("更多闹钟，更灵活的起床任务"),
                            compact: true
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("openPro")
                }
                settingsRow("早起记录", icon: "calendar") { page = .history }
                settingsRow("切换主题配色", icon: "paintpalette") {
                    if model.usesAlternateTheme && !model.hasPro { model.toggleTheme() }
                    else {
                        model.access(.theme) { preview in
                            model.toggleTheme()
                            if preview { model.usePreview(.theme) }
                        }
                    }
                }
                .accessibilityIdentifier("openTheme")
                settingsRow("锁屏早起卡", icon: "lock.rectangle") {
                    lockScreenCard(countdown: false)
                }
                settingsRow("锁屏倒计时样式", icon: "timer") {
                    lockScreenCard(countdown: true)
                }
                if engine.hasWakeCardActivity {
                    settingsRow("移除锁屏早起卡", icon: "xmark.circle") {
                        model.settingsNotice = nil
                        Task { await engine.endWakeCardActivity() }
                    }
                }
                if let notice = model.settingsNotice {
                    Text(notice).font(.footnote).foregroundStyle(Palette.secondary)
                }
                settingsRow("导入同款闹钟", icon: "square.and.arrow.down") { page = .importRecipe }
                settingsRow("运行记录", icon: "list.bullet.rectangle") { page = .diagnostics }
            }.padding(22)
        }
    }

    private func lockScreenCard(countdown: Bool) {
        guard engine.ledger.alarms.contains(where: {
            $0.rule.enabled && $0.rule.next(after: .now, calendar: .autoupdatingCurrent) != nil
        }) else {
            model.settingsNotice = L.t("先启用一个闹钟")
            return
        }
        let feature: PremiumFeature = countdown ? .widgetStyles : .lockScreen
        model.access(feature) { preview in
            if engine.startWakeCardActivity(countdown: countdown) {
                if preview { model.usePreview(feature) }
                model.settingsNotice = L.t("早起卡已添加到锁屏")
            } else {
                model.settingsNotice = L.t("请在系统设置中允许实时活动")
            }
        }
    }

    private func settingsRow(_ key: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(L.t(key), systemImage: icon)
                Spacer()
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Palette.secondary)
            }.alarmCard()
        }.buttonStyle(.plain)
    }

    private func edit(_ alarm: AlarmRule) {
        engine.message = nil
        page = .editor(alarm)
    }

}

private struct DiagnosticsView: View {
    @EnvironmentObject private var engine: AlarmEngine
    let close: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(title: L.t("运行记录"), close: close)
                HStack {
                    Button(L.t("复制")) { UIPasteboard.general.string = engine.logs.joined(separator: "\n") }
                    Spacer()
                    Button(L.t("清空"), role: .destructive) { engine.clearLogs() }
                }
                .buttonStyle(.bordered)
                .disabled(engine.logs.isEmpty)
                if engine.logs.isEmpty {
                    Text(L.t("暂无记录")).foregroundStyle(Palette.secondary)
                }
                ForEach(Array(engine.logs.enumerated()), id: \.offset) { _, line in
                    Text(line).font(.caption.monospaced()).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(22)
        }
    }
}
