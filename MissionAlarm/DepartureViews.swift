import SwiftUI

enum DepartureStyle {
    static let background = Color(red: 0.97, green: 0.96, blue: 0.94)
    static let ink = Color(red: 0.16, green: 0.13, blue: 0.10)
    static let muted = Color(red: 0.37, green: 0.33, blue: 0.28)
    static let accent = Color(red: 0.57, green: 0.28, blue: 0.09)
    static let amber = Color(red: 0.99, green: 0.88, blue: 0.68)
    static let mint = Color(red: 0.87, green: 0.94, blue: 0.89)
    static let sky = Color(red: 0.88, green: 0.93, blue: 0.98)
    static let danger = Color(red: 0.65, green: 0.16, blue: 0.12)

    static func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
    static func minutes(_ minutes: Int) -> String { L.f("%@ 分钟", String(minutes)) }
}

struct DepartureButton: ButtonStyle {
    var primary = true
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
            .foregroundStyle(primary ? Color.white : DepartureStyle.accent)
            .background(primary ? DepartureStyle.accent : DepartureStyle.amber.opacity(0.65),
                        in: RoundedRectangle(cornerRadius: 14))
            .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.48)
    }
}

struct DepartureIcon: View {
    let symbol: String
    var fill = DepartureStyle.amber

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(DepartureStyle.ink)
            .frame(width: 38, height: 38)
            .background(fill, in: RoundedRectangle(cornerRadius: 11))
            .accessibilityHidden(true)
    }
}

extension View {
    func departureCard(hero: Bool = false) -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 20).fill(Color.white)
                if hero {
                    RoundedRectangle(cornerRadius: 20).fill(
                        LinearGradient(colors: [DepartureStyle.amber, Color(red: 1, green: 0.97, blue: 0.90)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                }
            }
            .shadow(color: .black.opacity(0.07), radius: 12, y: 4)
    }
}

struct DepartureHeader: View {
    let title: String
    let close: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: close) {
                Image(systemName: "chevron.left")
                    .font(.headline).frame(width: 44, height: 44)
                    .background(.white, in: Circle()).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L.t("返回"))
            Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
        }
    }
}

struct DepartureHero: View {
    @EnvironmentObject private var engine: AlarmEngine
    let now: Date
    let edit: () -> Void

    private var template: DepartureTemplate { engine.ledger.departureTemplate ?? DepartureTemplate() }

    var body: some View {
        let scheduled = engine.ledger.departureAlarm?.rule.departure
        let due = scheduled.map { $0.alarm <= now } ?? false
        let occurrence = scheduled ?? template.tomorrow(after: now, calendar: .autoupdatingCurrent)
        let leavesToday = scheduled.map { Calendar.autoupdatingCurrent.isDate($0.deadline, inSameDayAs: now) } ?? false
        let title = due ? "该开始准备了" : leavesToday ? "今天几点出门" : "明早几点出门"
        let unreliable = engine.authorization != .authorized || engine.systemCheckFailed
            || (engine.ledger.departureAlarm.map { engine.unarmed.contains($0.id) } ?? false)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L.t(title))
                        .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("departureHeroTitle")
                    if let occurrence {
                        Text(DepartureStyle.time(occurrence.deadline))
                            .font(.system(size: 54, weight: .bold, design: .rounded))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.48)
                            .accessibilityLabel(L.f("出门时间 %@", DepartureStyle.time(occurrence.deadline)))
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "sun.horizon.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(DepartureStyle.accent)
                    .frame(width: 58, height: 58)
                    .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 18))
                    .accessibilityHidden(true)
            }
            if let occurrence {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { timings(occurrence) }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 8) { timings(occurrence) }
                }
            }
            if let scheduled, !due, !unreliable {
                Label(L.f("%@ 闹钟已设好", scheduled.alarm.formatted(date: .abbreviated, time: .omitted)),
                      systemImage: "checkmark.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .accessibilityIdentifier("departureScheduled")
            }
            if due, let source = engine.ledger.departureAlarm?.primaryID {
                Button {
                    Task { await self.engine.startPreparation(source: source) }
                } label: { Label(L.t("开始准备"), systemImage: "play.fill") }
                .buttonStyle(DepartureButton())
                .accessibilityIdentifier("startPreparation")
            } else if scheduled == nil, engine.ledger.departureTemplate != nil, occurrence != nil {
                Button {
                    Task { _ = await self.engine.saveDeparture(self.template) }
                } label: { Label(L.t("设为明早"), systemImage: "alarm.fill") }
                .buttonStyle(DepartureButton())
                .disabled(engine.departureBusy)
                .accessibilityIdentifier("armDepartureAgain")
            }
            Button(action: edit) {
                Label(L.t(engine.ledger.departureTemplate == nil ? "设置出门计划" : "编辑出门计划"),
                      systemImage: engine.ledger.departureTemplate == nil ? "calendar.badge.clock" : "slider.horizontal.3")
            }
            .buttonStyle(DepartureButton(primary: scheduled != nil && !due || engine.ledger.departureTemplate == nil || occurrence == nil))
            .accessibilityIdentifier("editDeparture")
        }
        .departureCard(hero: true)
    }

    @ViewBuilder private func timings(_ occurrence: DepartureOccurrence) -> some View {
        Label(L.f("%@ 响铃", DepartureStyle.time(occurrence.alarm)), systemImage: "alarm.fill")
            .accessibilityIdentifier("departureAlarmTime")
        Label(DepartureStyle.minutes(occurrence.template.preparationMinutes), systemImage: "hourglass")
    }
}

struct DepartureEditor: View {
    @EnvironmentObject private var engine: AlarmEngine
    @State var template: DepartureTemplate
    let close: () -> Void

    var body: some View {
        let preview = template.tomorrow(after: engine.departureNow, calendar: .autoupdatingCurrent)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                DepartureHeader(title: L.t("出门计划"), close: close)
                VStack(alignment: .leading, spacing: 12) {
                    DatePicker(L.t("明早几点出门"), selection: departureTime, displayedComponents: .hourAndMinute)
                        .font(.headline)
                        .accessibilityIdentifier("departureTimePicker")
                    if let preview {
                        Label(L.f("%@ 响铃", DepartureStyle.time(preview.alarm)), systemImage: "alarm.fill")
                            .font(.title2.weight(.bold)).accessibilityIdentifier("departurePreviewAlarm")
                        if !Calendar.autoupdatingCurrent.isDate(preview.alarm, inSameDayAs: preview.deadline) {
                            Text(preview.alarm.formatted(date: .abbreviated, time: .omitted)).font(.subheadline)
                        }
                    } else if template.isValid {
                        Text(L.t("出门时间太近，请调整出门时间或准备时长")).foregroundStyle(DepartureStyle.danger)
                    }
                    Text(L.t("已预留 4 分钟起床、1 分钟核对清单"))
                        .font(.footnote).foregroundStyle(DepartureStyle.muted)
                }
                .departureCard(hero: true)
                stepsEditor
                itemsEditor
                if let alarm = engine.ledger.departureAlarm {
                    Button {
                        Task { if await self.engine.delete(alarm.rule) { self.close() } }
                    } label: { Label(L.t("取消本次出门闹钟"), systemImage: "bell.slash") }
                    .buttonStyle(DepartureButton(primary: false))
                    .disabled(engine.departureBusy)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                if let message = engine.message {
                    Text(message).font(.footnote).foregroundStyle(DepartureStyle.danger)
                }
                if engine.authorization == .denied {
                    Button(L.t("去系统设置"), action: openSystemSettings).font(.subheadline)
                }
                Button {
                    Task { if await self.engine.saveDeparture(self.template) { self.close() } }
                } label: { Label(L.t("保存模板并设闹钟"), systemImage: "alarm.fill") }
                .buttonStyle(DepartureButton())
                .disabled(preview == nil || engine.departureBusy)
                .accessibilityIdentifier("saveDeparture")
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
            .background(DepartureStyle.background)
        }
    }

    private var stepsEditor: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L.t("准备步骤")).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach($template.steps) { $step in
                let id = step.id
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        DepartureIcon(symbol: "clock", fill: DepartureStyle.sky)
                        TextField(L.t("步骤名称"), text: Binding(
                            get: { step.builtIn.map(L.t) ?? step.name },
                            set: { step.builtIn = nil; step.name = $0 }
                        ))
                        removeButton(L.t("删除步骤")) { self.template.steps.removeAll { $0.id == id } }
                    }
                    HStack {
                        Text(L.t("时长（分钟）"))
                        Spacer()
                        TextField(L.t("时长（分钟）"), value: $step.minutes, format: .number.grouping(.never))
                            .font(.body.monospacedDigit()).multilineTextAlignment(.trailing)
                            .keyboardType(.numberPad).textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 90)
                            .accessibilityIdentifier("departureStepDuration")
                    }
                    if !(1...180).contains(step.minutes) {
                        Text(L.t("每步填 1–180 分钟")).font(.footnote).foregroundStyle(DepartureStyle.danger)
                    }
                    Toggle(L.t("必做"), isOn: $step.required)
                        .accessibilityIdentifier("departureStepRequired")
                    if let samples = engine.ledger.departureSamples?[step.id], samples.count == 5 {
                        let suggested = min(180, Int(ceil(samples.sorted()[2] / 60)))
                        if suggested > step.minutes {
                            Button(L.f("采用近期建议 %@ 分钟", String(suggested))) { step.minutes = suggested }
                                .buttonStyle(DepartureButton(primary: false))
                        }
                    }
                }
                .departureCard()
            }
            Button {
                self.template.steps.append(DepartureStep(name: "", minutes: 5))
            } label: { Label(L.t("添加步骤"), systemImage: "plus.circle") }
            .buttonStyle(DepartureButton(primary: false))
        }
    }

    private var itemsEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L.t("出门前清单")).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach($template.items) { $item in
                let id = item.id
                HStack(spacing: 10) {
                    DepartureIcon(symbol: "checkmark.circle", fill: DepartureStyle.mint)
                    TextField(L.t("物品名称"), text: Binding(
                        get: { item.builtIn.map(L.t) ?? item.name },
                        set: { item.builtIn = nil; item.name = $0 }
                    ))
                    removeButton(L.t("删除物品")) { self.template.items.removeAll { $0.id == id } }
                }
            }
            Button {
                self.template.items.append(DepartureItem(name: ""))
            } label: { Label(L.t("添加物品"), systemImage: "plus.circle") }
            .buttonStyle(DepartureButton(primary: false))
        }
        .departureCard()
    }

    private var departureTime: Binding<Date> {
        Binding(get: {
            let calendar = Calendar.autoupdatingCurrent
            let reference = Date(timeIntervalSince1970: 1_736_942_400)
            return calendar.date(bySettingHour: self.template.hour, minute: self.template.minute,
                                 second: 0, of: reference) ?? reference
        }, set: {
            let clock = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: $0)
            self.template.hour = clock.hour ?? 0
            self.template.minute = clock.minute ?? 0
        })
    }

    private func removeButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "minus.circle").frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(DepartureStyle.danger)
        .accessibilityLabel(title)
    }
}

struct DepartureTimeline: View {
    @EnvironmentObject private var engine: AlarmEngine
    let session: DepartureSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                DepartureHeader(title: L.t("准备时间线"), close: engine.hideDepartureTimeline)
                summary
                VStack(spacing: 8) {
                    ForEach(session.steps) { step in stepRow(step) }
                    checklist
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                if let message = engine.message {
                    Text(message).font(.footnote).foregroundStyle(DepartureStyle.danger)
                }
                if let step = session.remaining.first {
                    Button {
                        Task { await self.engine.completeDepartureStep(step.id, alarm: self.session.occurrence.alarm) }
                    } label: { Label(L.t("完成这一步"), systemImage: "checkmark") }
                    .buttonStyle(DepartureButton())
                    .accessibilityIdentifier("completeDepartureStep")
                } else if session.ready {
                    Button {
                        Task { await self.engine.finishPreparation(alarm: self.session.occurrence.alarm) }
                    } label: { Label(L.t("完成"), systemImage: "checkmark.circle.fill") }
                    .buttonStyle(DepartureButton())
                    .accessibilityIdentifier("finishDeparture")
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
            .background(DepartureStyle.background)
        }
    }

    private var summary: some View {
        TimelineView(.periodic(from: .now, by: 15)) { _ in
            let now = engine.departureNow
            let estimate = session.projectedDeparture(at: now)
            let late = session.lateMinutes(at: now)
            VStack(alignment: .leading, spacing: 10) {
                if !session.skipped.isEmpty {
                    Label(L.t("已按剩余时间重排"), systemImage: "arrow.triangle.2.circlepath")
                        .font(.headline).accessibilityIdentifier("departureReplanned")
                }
                if late > 0 {
                    Label(L.f("预计晚 %@ 分钟", String(late)), systemImage: "exclamationmark.circle.fill")
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .foregroundStyle(DepartureStyle.danger)
                        .accessibilityIdentifier("departureLate")
                } else {
                    Label(L.t("预计准时出门"), systemImage: "clock.badge.checkmark")
                        .font(.title2.bold())
                }
                Text(L.f("目标 %@ · 预计 %@", DepartureStyle.time(session.occurrence.deadline), DepartureStyle.time(estimate)))
                    .font(.subheadline).foregroundStyle(DepartureStyle.muted)
                Text(L.f("实际开始 %@", DepartureStyle.time(session.startedAt)))
                    .font(.footnote).foregroundStyle(DepartureStyle.muted)
                ProgressView(value: Double(session.completedCount), total: Double(session.steps.count + 1))
                    .tint(DepartureStyle.accent)
                    .accessibilityLabel(L.t("准备进度"))
            }
            .departureCard(hero: true)
        }
    }

    private func stepRow(_ step: DepartureStep) -> some View {
        let done = session.completedSeconds[step.id] != nil
        let skipped = session.skipped.contains(step.id)
        let current = session.remaining.first?.id == step.id
        return HStack(spacing: 10) {
            DepartureIcon(symbol: done ? "checkmark" : skipped ? "forward.end" : "clock",
                          fill: done ? DepartureStyle.mint : skipped ? DepartureStyle.amber : DepartureStyle.sky)
            VStack(alignment: .leading, spacing: 3) {
                Text(step.builtIn.map(L.t) ?? step.name).font(.headline)
                let duration = DepartureStyle.minutes(step.minutes)
                Text(session.startTime(for: step.id).map { L.f("%@ · %@", DepartureStyle.time($0), duration) } ?? duration)
                    .font(.subheadline).foregroundStyle(DepartureStyle.muted)
            }
            Spacer(minLength: 4)
            status(skipped ? "已跳过" : done ? "已完成" : step.required ? "必做" : "可跳过",
                   fill: done ? DepartureStyle.mint : DepartureStyle.amber)
        }
        .departureCard()
        .overlay {
            if current { RoundedRectangle(cornerRadius: 20).strokeBorder(DepartureStyle.accent.opacity(0.65), lineWidth: 2) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(skipped ? "departureSkippedStep" : step.required && !done ? "departureRequiredStep" : "departureStep")
    }

    private var checklist: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                DepartureIcon(symbol: session.ready ? "checkmark.circle.fill" : "checklist", fill: DepartureStyle.mint)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L.t("出门前清单")).font(.headline)
                    if !session.remaining.isEmpty {
                        Text(L.t("最后一步")).font(.subheadline).foregroundStyle(DepartureStyle.muted)
                    }
                }
            }
            if session.remaining.isEmpty {
                ForEach(session.items) { item in
                    let checked = session.checked.contains(item.id)
                    Button {
                        Task { await self.engine.toggleDepartureItem(item.id, alarm: self.session.occurrence.alarm) }
                    } label: {
                        Label(item.builtIn.map(L.t) ?? item.name, systemImage: checked ? "checkmark.circle.fill" : "circle")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(checked ? .isSelected : [])
                    .accessibilityIdentifier("departureChecklistItem")
                }
                if session.ready {
                    Label(L.t("可以出门了"), systemImage: "door.left.hand.open")
                        .font(.title3.bold()).accessibilityIdentifier("departureReady")
                }
            }
        }
        .departureCard()
    }

    private func status(_ key: String, fill: Color) -> some View {
        Text(L.t(key)).font(.caption.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(fill, in: Capsule())
    }
}
