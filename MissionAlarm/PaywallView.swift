import StoreKit
import SwiftUI

struct PaywallView: View {
    @EnvironmentObject private var model: AppModel
    var welcome = false
    let close: () -> Void

    private var proPrice: String? {
        #if DEBUG
        if StoreScreenshotFixtures.isEnabled {
            switch Locale.current.region?.identifier {
            case "US": return "$4.99"
            case "CN": return "¥30.00"
            case "JP": return "¥800"
            case "TW": return "NT$150"
            default: return nil
            }
        }
        #endif
        return model.proProduct?.displayPrice
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PremiumHero(title: L.t("解锁高级版"), subtitle: L.t("更多闹钟，更灵活的起床任务"))
                if model.entitlement.purchasedPro {
                    Label(L.t("已解锁高级版"), systemImage: "checkmark.seal.fill").font(.headline)
                } else if model.legacyDaysRemaining > 0 {
                    Text(L.f("高级功能还剩 %@ 天", String(model.legacyDaysRemaining)))
                        .font(.subheadline).foregroundStyle(Palette.accent)
                }
                features
                comparison
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Spacer()
                Button(action: close) {
                    Label(L.t(welcome && !model.entitlement.purchasedPro ? "继续用免费版" : "关闭"),
                          systemImage: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 13)
                        .frame(minHeight: 44)
                        .background(Palette.raised, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("closePaywall")
            }
            .padding(.horizontal, 22)
            .padding(.top, 4)
            .background(Palette.background)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { checkout }
        .background(Palette.background.ignoresSafeArea())
        .task { await model.loadProducts() }
    }

    private var features: some View {
        VStack(alignment: .leading, spacing: 16) {
            feature("不限闹钟", "工作日和休息日都能单独安排", icon: "alarm.fill", color: Palette.accent)
            feature("闹钟分组", "把上班、上学和周末闹钟分开管理", icon: "folder", color: Palette.sky)
            feature("走步与扫码任务", "走起来，或到指定地点扫码停铃", icon: "figure.walk", color: Palette.mint)
            feature("提前与多次提醒", "在闹钟响前按所选时间收到通知", icon: "bell.badge", color: Palette.peach)
            feature("历史、图表与导出", "回顾起床习惯，保存打卡记录", icon: "chart.bar.xaxis", color: Palette.sky)
            feature("主题配色与锁屏早起卡", "换种颜色，在锁屏查看下次闹钟", icon: "lock.rectangle", color: Palette.mint)
        }
        .alarmCard()
    }

    private func feature(_ title: String, _ detail: String, icon: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .frame(width: 39, height: 39)
                .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(L.t(title)).font(.subheadline.bold())
                Text(L.t(detail)).font(.footnote).foregroundStyle(Palette.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var comparison: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
            GridRow {
                Text(L.t("功能"))
                Text(L.t("免费版"))
                Text(L.t("高级版")).foregroundStyle(Palette.accent)
            }
            .font(.caption.bold())
            Divider()
            comparisonRow("闹钟", "最多 3 个", "不限")
            comparisonRow("早起记录", "近期记录", "完整历史")
            comparisonRow("起床任务", "算术和摇手机", "全部任务")
        }
        .alarmCard()
    }

    private func comparisonRow(_ feature: String, _ basic: String, _ pro: String) -> some View {
        GridRow {
            Text(L.t(feature)).foregroundStyle(Palette.text)
            Text(L.t(basic)).foregroundStyle(Palette.secondary)
            Text(L.t(pro)).foregroundStyle(Palette.text)
        }
        .font(.caption)
    }

    private var checkout: some View {
        VStack(spacing: 6) {
            if !model.entitlement.purchasedPro {
                if let proPrice {
                    Button {
                        Task { await model.purchasePro() }
                    } label: {
                        VStack(spacing: 3) {
                            Label(L.f("一次买断 %@", proPrice), systemImage: "lock.open.fill")
                                .font(.headline)
                            Text(L.t("一次买断 · 永久使用")).font(.caption.weight(.semibold))
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .foregroundStyle(Palette.background)
                        .background(Palette.accent, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .disabled(model.purchasing)
                    .accessibilityIdentifier("buyPremium")
                } else if model.productLoadFailed {
                    Button(L.t("重新加载")) { Task { await model.loadProducts() } }
                        .buttonStyle(SecondaryButton())
                }
            }
            if model.loading || model.purchasing { ProgressView() }
            if let message = model.message {
                Text(message).font(.caption).foregroundStyle(Palette.secondary)
            }
            Text(L.t("无订阅、无广告")).font(.caption).foregroundStyle(Palette.secondary)
            Button {
                Task { await model.restore() }
            } label: {
                Text(L.t("恢复购买")).font(.subheadline.weight(.medium))
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .disabled(model.purchasing)
            .accessibilityIdentifier("restorePurchases")
        }
        .padding(.horizontal, 22)
        .padding(.top, 9)
        .background(Palette.background)
    }
}

struct PremiumHero: View {
    let title: String
    let subtitle: String
    var compact = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 7) {
                Text(title).font(compact ? .headline : .title.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle).font(.subheadline).foregroundStyle(Palette.background.opacity(0.86))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: compact ? "chevron.right" : "alarm.fill")
                .font(.system(size: compact ? 16 : 40, weight: .semibold))
                .frame(width: compact ? 30 : 68, height: compact ? 30 : 68)
                .background(Palette.background.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
                .accessibilityHidden(true)
        }
        .padding(compact ? 16 : 20)
        .foregroundStyle(Palette.background)
        .background {
            RoundedRectangle(cornerRadius: 19)
                .fill(LinearGradient(colors: [Palette.accent, Color(red: 1, green: 0.82, blue: 0.51)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }
}
