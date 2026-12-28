import SwiftUI

struct KakaTerms: View {
    @EnvironmentObject private var nav: KakaNavigator

    @ObservedObject private var store = KakaStore.shared

    var body: some View {
        VStack(spacing: 16) {
            KakaPanel {
                KakaRow(KakaL("文件与应用锁", "Files and App Lock"), icon: "lock.doc.fill", color: nav.theme.accent,
                        detail: KakaL("应用锁只限制此设备上的访问。保险库文件使用随应用提供的通用密钥加密，请勿将文件交给不信任的人。",
                                      "App Lock only controls access on this device. Vault files use a shared key included in the app. Share files only with people you trust."))
            }
            KakaSection(KakaL("专业版方案", "Pro plans")) {
                ForEach(KakaProPlan.allCases) { plan in
                    if let title = store.title(plan), let price = store.price(plan) {
                        KakaRow(title, icon: plan == .annual ? "calendar" : "bag.fill", color: nav.theme.accent,
                                detail: plan == .annual ? store.billing(plan) : price + " · " + store.billing(plan))
                        KakaDivider()
                    }
                }
                KakaRow(KakaL("恢复购买", "Restore purchases"), icon: "arrow.clockwise", color: KakaTheme.primary,
                        detail: KakaL("使用原购买所用的 Apple 账户核对权益。恢复购买不会恢复保险库资料。",
                                      "Use the original Apple Account to check your purchases. Restoring purchases doesn’t recover vault data."))
            }
            KakaPanel {
                KakaRow(KakaL("资料与备份", "Data and backups"), icon: "externaldrive.fill", color: KakaTheme.primary,
                        detail: KakaL("请自行保管导出的备份，换机前确认新设备能打开文件。",
                                      "Keep exported backups safe. Make sure you can open the file before switching devices."))
                KakaDivider()
                KakaRow(KakaPage.dataPrivacy.title, icon: "hand.raised.fill", color: nav.theme.accent) { nav.go(.dataPrivacy) }
            }
            KakaHint(String(format: KakaL("购买问题请联系 %@", "Purchase questions? Contact %@"),
                            KakaBrand.supportEmail))
        }.task { await store.load() }
    }
}
