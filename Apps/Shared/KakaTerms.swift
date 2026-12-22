import SwiftUI

/// Product copy for the preview. Store terms and entitlement rules are still pending.
struct KakaTerms: View {
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        VStack(spacing: 16) {
            KakaPanel {
                KakaRow(KakaL("体验版说明", "About this preview"), icon: "info.circle.fill", color: nav.theme.accent,
                        detail: KakaL("此版本使用示例资料，无法保存真实密码或完成交易。请勿输入真实凭据。",
                                      "This preview uses sample data and doesn’t save real passwords or process purchases. Don’t enter real credentials."))
            }
            KakaSection(KakaL("专业版方案", "Pro plans")) {
                KakaRow(KakaProPlan.annual.title, icon: "calendar", color: nav.theme.accent,
                        detail: KakaProPlan.annual.details)
                KakaDivider()
                KakaRow(KakaProPlan.lifetime.title, icon: "bag.fill", color: KakaTheme.mint,
                        detail: KakaProPlan.lifetime.details)
                KakaDivider()
                KakaRow(KakaL("价格与试用资格", "Prices and trial eligibility"), icon: "tag.fill", color: KakaTheme.amber,
                        detail: KakaL("当前价格和权益仅供预览。实际价格、试用资格及付款时间以 App Store 确认页为准。",
                                      "Prices and benefits shown here are examples. Check the App Store confirmation for final pricing, trial eligibility and billing dates."))
                KakaDivider()
                KakaRow(KakaL("恢复购买", "Restore purchases"), icon: "arrow.clockwise", color: KakaTheme.blue,
                        detail: KakaL("使用原购买所用的 Apple 账户核对权益。恢复购买不会恢复保险库资料。",
                                      "Use the original Apple Account to check your purchases. Restoring purchases doesn’t recover vault data."))
            }
            KakaPanel {
                KakaRow(KakaL("资料与备份", "Data and backups"), icon: "externaldrive.fill", color: KakaTheme.mint,
                        detail: KakaL("请自行保管导出的备份，换机前确认新设备能打开文件。",
                                      "Keep exported backups safe. Make sure you can open the file before switching devices."))
                KakaDivider()
                KakaRow(KakaPage.dataPrivacy.title, icon: "hand.raised.fill", color: nav.theme.accent) { nav.go(.dataPrivacy) }
            }
            KakaHint(KakaL("购买问题请联系 ", "Purchase questions? Contact ") + KakaBrand.supportEmail)
        }
    }
}
