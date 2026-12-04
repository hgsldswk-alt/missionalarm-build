import SwiftUI

struct AlarmEditor: View {
    private enum Repeat: CaseIterable, Identifiable {
        case once, workdays, daily, custom

        var id: Self { self }
        var title: String {
            switch self {
            case .once: return L.t("仅一次")
            case .workdays: return L.t("工作日")
            case .daily: return L.t("每天")
            case .custom: return L.t("自定义星期")
            }
        }

        init(_ days: Set<Weekday>) {
            if days.isEmpty { self = .once }
            else if days == Weekday.workdays { self = .workdays }
            else if days.count == Weekday.allCases.count { self = .daily }
            else { self = .custom }
        }
    }

    @EnvironmentObject private var engine: AlarmEngine
    @EnvironmentObject private var model: AppModel
    @State private var draft: AlarmRule
    @State private var repetition: Repeat
    @State private var showingScanner = false
    @State private var saving = false
    @State private var previewMission: PremiumFeature?
    @State private var previewReminders: Set<PremiumFeature> = []
    @State private var requestingNotificationPermission = false
    @State private var reminderNotice: String?
    @State private var groupName: String
    let close: () -> Void

    init(original: AlarmRule, close: @escaping () -> Void) {
        _draft = State(initialValue: original)
        _repetition = State(initialValue: Repeat(original.days))
        _groupName = State(initialValue: original.groupName ?? "")
        self.close = close
    }

    private var original: AlarmRule? { engine.ledger.alarms.first { $0.id == draft.id }?.rule }
    private var saveAllowed: Bool {
        draft.mission.isValid && (repetition != .custom || !draft.days.isEmpty)
    }

    var body: some View {
        if showingScanner {
            VStack(spacing: 16) {
                PageHeader(title: L.t("登记起床码")) { showingScanner = false }
                Text(L.t("把你要用来起床的二维码或条码放进取景框"))
                    .font(.subheadline).foregroundStyle(Palette.secondary)
                CodeCapture { code in
                    draft.mission.code = code
                    showingScanner = false
                }
                .frame(maxHeight: 460)
            }
            .padding(22)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PageHeader(title: L.t(original == nil ? "新建闹钟" : "编辑闹钟"), close: close)
                    DatePicker(L.t("响铃时间"), selection: timeBinding, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                    repeatOptions
                    missionOptions
                    reminderOptions
                    groupOption
                    if let message = engine.message {
                        Text(message).font(.footnote).foregroundStyle(Palette.danger)
                        if engine.authorization == .denied {
                            Button(L.t("去系统设置"), action: openSystemSettings).font(.subheadline)
                        }
                    }
                    if original != nil {
                        Button(role: .destructive) {
                            saving = true
                            Task {
                                if await engine.delete(draft) { close() }
                                saving = false
                            }
                        } label: {
                            Text(L.t("删除闹钟")).frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .disabled(saving)
                    }
                }
                .padding(22)
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: save) {
                    if saving { ProgressView().tint(Palette.background) }
                    else { Text(L.t("设好")) }
                }
                .buttonStyle(PrimaryButton())
                .disabled(!saveAllowed || saving || requestingNotificationPermission)
                .accessibilityIdentifier("saveAlarm")
                .padding(.horizontal, 22)
                .padding(.vertical, 10)
                .background(Palette.background)
            }
        }
    }

    @ViewBuilder private var groupOption: some View {
        if model.hasPro || original?.groupName != nil {
            TextField(L.t("闹钟分组名称"), text: $groupName)
                .textInputAutocapitalization(.words)
                .alarmCard()
        } else {
            Button(action: model.openPaywall) {
                HStack {
                    Label(L.t("闹钟分组"), systemImage: "folder")
                    Spacer()
                    Image(systemName: "lock")
                }
                .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .alarmCard()
        }
    }

    private var repeatOptions: some View {
        VStack(alignment: .leading, spacing: 13) {
            Picker(L.t("重复"), selection: $repetition) {
                ForEach(Repeat.allCases) { Text($0.title).tag($0) }
            }
            .onChange(of: repetition) { _, value in
                switch value {
                case .once: draft.days = []
                case .workdays: draft.days = Weekday.workdays
                case .daily: draft.days = Set(Weekday.allCases)
                case .custom:
                    if draft.days.isEmpty { draft.days = Weekday.workdays }
                }
            }
            if repetition == .custom {
                ForEach(Weekday.allCases) { day in
                    Toggle(day.title, isOn: Binding(get: { draft.days.contains(day) }, set: { selected in
                        if selected { draft.days.insert(day) }
                        else { draft.days.remove(day) }
                    }))
                }
            }
        }
        .alarmCard()
    }

    private var missionOptions: some View {
        VStack(alignment: .leading, spacing: 14) {
            Menu {
                ForEach(MissionKind.allCases) { kind in
                    Button { selectMission(kind) } label: {
                        Label(kind.title, systemImage: kind.requiresPro && !model.hasPro
                              && kind != original?.mission.kind ? "lock" : kind.icon)
                    }
                }
            } label: {
                HStack {
                    Text(L.t("起床任务")).foregroundStyle(Palette.text)
                    Spacer()
                    Label(draft.mission.kind.title, systemImage: "chevron.up.chevron.down")
                }
                .frame(minHeight: 44)
            }
            switch draft.mission.kind {
            case .math:
                Picker(L.t("难度"), selection: $draft.mission.difficulty) {
                    ForEach(MathDifficulty.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            case .shake:
                Stepper(draft.mission.instruction, value: $draft.mission.shakes, in: 5...60, step: 5)
            case .steps:
                Stepper(draft.mission.instruction, value: $draft.mission.steps, in: 5...120, step: 5)
            case .scan:
                Button(L.t(draft.mission.code == nil ? "登记一个码" : "已登记 · 重新登记")) {
                    showingScanner = true
                }
                .buttonStyle(SecondaryButton())
            }
            if previewMission != nil {
                Text(L.t("高级任务只用于下次响铃"))
                    .font(.footnote).foregroundStyle(Palette.secondary)
            }
        }
        .alarmCard()
    }

    private func selectMission(_ kind: MissionKind) {
        if let feature = missionFeature(kind), kind != original?.mission.kind {
            if draft.mission.kind == kind && previewMission == feature { return }
            model.access(feature) { preview in
                previewMission = preview ? feature : nil
                draft.mission.kind = kind
            }
        } else {
            previewMission = nil
            draft.mission.kind = kind
        }
    }

    private func missionFeature(_ kind: MissionKind) -> PremiumFeature? {
        switch kind {
        case .steps: return .walks
        case .scan: return .scanning
        case .math, .shake: return nil
        }
    }

    private var reminderOptions: some View {
        VStack(alignment: .leading, spacing: 6) {
            reminderButton("提前提醒", feature: .earlyReminder, offset: 10)
            reminderButton("多次提醒", feature: .multipleReminders, offset: 5)
            if let reminderNotice {
                Text(reminderNotice).font(.footnote).foregroundStyle(Palette.secondary)
            }
        }
        .alarmCard()
    }

    private func reminderButton(_ title: String, feature: PremiumFeature, offset: Int) -> some View {
        let selected = draft.notificationOffsets?.contains(offset) == true || previewReminders.contains(feature)
        return Button {
            if selected {
                draft.notificationOffsets?.remove(offset)
                previewReminders.remove(feature)
                return
            }
            model.access(feature) { preview in
                requestingNotificationPermission = true
                Task {
                    defer { requestingNotificationPermission = false }
                    if await AlarmReminderNotifications.requestPermission() {
                        if preview { previewReminders.insert(feature) }
                        else { draft.notificationOffsets = (draft.notificationOffsets ?? []).union([offset]) }
                        reminderNotice = preview ? L.t("所选高级提醒只用于下次闹钟") : nil
                    } else {
                        reminderNotice = L.t("请在系统设置中允许通知")
                    }
                }
            }
        } label: {
            HStack {
                Label(L.t(title), systemImage: "bell.badge")
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : (model.hasPro ? "plus.circle" : "lock"))
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .disabled(requestingNotificationPermission || saving)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var timeBinding: Binding<Date> {
        let calendar = Calendar(identifier: .gregorian)
        let day = calendar.date(from: DateComponents(year: 2001, month: 2, day: 1)) ?? Date()
        return Binding(get: {
            calendar.date(bySettingHour: draft.hour, minute: draft.minute, second: 0, of: day) ?? day
        }, set: { date in
            draft.hour = calendar.component(.hour, from: date)
            draft.minute = calendar.component(.minute, from: date)
        })
    }

    private func save() {
        guard !saving, !requestingNotificationPermission, saveAllowed else { return }
        if original == nil && !model.canAddAlarm(count: engine.ledger.ordinaryAlarms.count) {
            model.openPaywall()
            return
        }
        if !model.hasPro, let feature = missionFeature(draft.mission.kind), draft.mission.kind != original?.mission.kind {
            guard previewMission == feature, model.canPreview(feature) else {
                model.access(feature) { _ in
                    previewMission = feature
                    save()
                }
                return
            }
        }
        var rule = draft
        if model.hasPro || original?.groupName != nil {
            let name = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
            rule.groupName = name.isEmpty ? nil : String(name.prefix(40))
        }
        if let original, original.hour != rule.hour || original.minute != rule.minute || original.days != rule.days {
            rule.oneShot = nil
        }
        if rule.isRepeating { rule.oneShot = nil }
        let moment = Date()
        let calendar = Calendar.autoupdatingCurrent
        let next = rule.next(after: moment, calendar: calendar)
        if rule.singleMission?.fireDate != next || original?.mission.kind != rule.mission.kind { rule.singleMission = nil }
        if rule.singleReminder?.fireDate != next { rule.singleReminder = nil }
        let missionUse = model.hasPro ? nil : previewMission
        let reminderUses = model.hasPro ? [] : previewReminders
        if missionUse != nil || !reminderUses.isEmpty {
            guard rule.enabled, let next else {
                engine.message = L.t("先启用一个闹钟")
                return
            }
            if missionUse != nil {
                rule.singleMission = AlarmRule.SingleMission(mission: rule.mission, fireDate: next)
                rule.mission = original?.mission ?? Mission()
            }
            if !reminderUses.isEmpty {
                var offsets: Set<Int> = []
                if reminderUses.contains(.earlyReminder) { offsets.insert(10) }
                if reminderUses.contains(.multipleReminders) { offsets.formUnion([5, 1]) }
                guard offsets.allSatisfy({ next.addingTimeInterval(-Double($0) * 60) > moment }) else {
                    engine.message = L.t("闹钟太近，无法安排提前提醒")
                    return
                }
                rule.singleReminder = AlarmRule.SingleReminder(
                    offsets: offsets.union(rule.singleReminder?.offsets ?? []), fireDate: next
                )
            }
        }
        if model.hasPro {
            if previewReminders.contains(.earlyReminder) {
                rule.notificationOffsets = (rule.notificationOffsets ?? []).union([10])
            }
            if previewReminders.contains(.multipleReminders) {
                rule.notificationOffsets = (rule.notificationOffsets ?? []).union([5])
            }
        }
        engine.message = nil
        saving = true
        Task {
            if await engine.save(rule) {
                if let missionUse { model.usePreview(missionUse) }
                for feature in reminderUses { model.usePreview(feature) }
                close()
            }
            saving = false
        }
    }
}

struct AlarmRecipeImport: View {
    @State private var text = ""
    @State private var invalid = false
    let close: () -> Void
    let onImport: (AlarmRule) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(title: L.t("导入同款闹钟"), close: close)
                TextField(L.t("粘贴闹钟口令"), text: $text, axis: .vertical)
                    .lineLimit(3...6).autocorrectionDisabled().textInputAutocapitalization(.never)
                    .alarmCard()
                if invalid {
                    Text(L.t("未识别到完整的闹钟口令")).foregroundStyle(Palette.danger)
                }
                Button(L.t("打开闹钟设置")) {
                    if let rule = AlarmRecipe.decode(text) { onImport(rule) }
                    else { invalid = true }
                }
                .buttonStyle(PrimaryButton())
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.padding(22)
        }
    }
}
