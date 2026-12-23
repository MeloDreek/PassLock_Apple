import PassLockKit
import SwiftUI

struct KakaTransferPages: View {
    let page: KakaPage
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        VStack(spacing: 16) {
            switch page {
            case .migration:
                KakaPanel {
                    KakaRow(KakaL("旧版数据迁移尚未开放", "Legacy import isn’t available yet"),
                            icon: "icloud.and.arrow.down.fill", color: nav.theme.accent,
                            detail: KakaL("请保留旧设备上的资料和 iCloud 原件。此版本不会读取或修改这些数据。",
                                          "Keep your old device’s data and the originals in iCloud. This version won’t read or change them."))
                }
            case .backup: backup
            case .autofill:
                KakaPanel {
                    KakaRow(KakaL("自动填充尚未开放", "AutoFill isn’t available yet"),
                            icon: "key.fill", color: nav.theme.accent,
                            detail: KakaL("目前请从保险库复制用户名和密码，再粘贴到对应的 App 或网站。",
                                          "For now, copy your username and password from the vault and paste them into the matching app or website."))
                }
            default: EmptyView()
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var backup: some View {
        if !nav.vaultName.isEmpty {
            KakaSection(KakaL("当前保险库", "Current vault")) {
                KakaRow(nav.vaultName + KakaVaultStore.suffix, icon: "lock.shield.fill", color: nav.theme.accent,
                        detail: KakaL("副本包含已保存的项目、附件和历史密码。之后的修改需要重新备份。",
                                      "The copy includes saved items, attachments and password history. Make a new copy after changes."))
                KakaDivider()
                #if os(iOS)
                KakaExportVaultButton().frame(maxWidth: .infinity)
                #else
                KakaRow(KakaL("在访达中显示", "Show in Finder"), icon: "folder.fill", color: nav.theme.accent,
                        detail: KakaL("在访达中复制这份文件，粘贴到备份位置。",
                                      "Copy this file in Finder and paste it in your backup location.")) {
                    do {
                        _ = try nav.exportCurrentVault()
                        try nav.library.showInFinder(nav.vaultName)
                    }
                    catch { nav.fileError = KakaVaultLibrary.explanation(error) }
                }
                #endif
            }
        }
        KakaHint(KakaL("请妥善保管副本。拿到文件的人可以在另一台设备上用本应用打开它。",
                       "Keep your backup private. Anyone with the file can open it in the app on another device."))
        KakaSection(KakaL("恢复资料", "Restore data")) {
            KakaRow(KakaL("打开已有保险库…", "Open Existing Vault…"), icon: "folder.badge.plus", color: nav.theme.accent,
                    detail: KakaL("选择一份 .passlock 文件。已有的同名保险库会保留。",
                                  "Choose a .passlock file. Existing vaults with the same name are kept.")) {
                nav.chooseVaultFile()
            }
        }
        KakaHint(KakaL("卸载或换机前，请把每个保险库的副本保存在应用外，并确认可以打开。",
                       "Before uninstalling or switching devices, save a copy of each vault outside the app and make sure you can open it."))
    }
}
