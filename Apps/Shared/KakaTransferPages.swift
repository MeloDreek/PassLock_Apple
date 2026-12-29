import AuthenticationServices
import PassLockKit
import SwiftUI

struct KakaTransferPages: View {
    let page: KakaPage
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        VStack(spacing: 16) {
            switch page {
            case .backup: backup
            case .autofill: KakaAutoFillSetup()
            default: EmptyView()
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var backup: some View {
        if !nav.vaultName.isEmpty {
            KakaSection(KakaL("当前保险库", "Current vault")) {
                KakaRow(nav.vaultName + KakaVaultStore.suffix, icon: "lock.shield", color: nav.theme.accent,
                        detail: KakaL("副本包含已保存的项目、附件和历史密码。之后的修改需要重新备份。",
                                      "The copy includes saved items, attachments and password history. Make a new copy after changes."))
                KakaDivider()
                KakaCloudBackupHint().padding([.horizontal, .top], 16)
                KakaExportVaultButton().frame(maxWidth: .infinity)
                #if os(macOS)
                KakaDivider()
                KakaRow(KakaL("在访达中显示", "Show in Finder"), icon: "folder", color: nav.theme.accent,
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

private extension KakaFillPublisher.Status {
    var statusTitle: String {
        switch self {
        case .checking: return ""
        case .disabled, .manual: return KakaL("账号推荐未开启", "Account suggestions are off")
        case .ready, .noVault: return KakaL("自动填充已开启", "AutoFill is on")
        case .failed: return KakaL("无法更新自动填充数据", "Couldn’t update AutoFill.")
        }
    }
}

struct KakaAutoFillRow: View {
    @ObservedObject private var autofill = KakaFillPublisher.shared
    @EnvironmentObject private var nav: KakaNavigator
    @State private var showManualSteps = false
    @State private var offerSettings = false

    var body: some View {
        HStack(spacing: 0) {
            KakaRow(KakaPage.autofill.title, icon: "key", color: nav.theme.accent, indicator: "info.circle") {
                nav.go(.autofill)
            }
            .accessibilityIdentifier("settings.autofill")
            Toggle(KakaPage.autofill.title, isOn: Binding(
                get: { autofill.suggestionsEnabled == true },
                set: requestChange
            ))
            .labelsHidden().toggleStyle(.switch).tint(KakaTheme.tint)
            .disabled(autofill.suggestionsEnabled == nil || autofill.changingSettings)
            .accessibilityIdentifier("settings.autofill.switch")
            .padding(.trailing, 16)
        }
        .task { await autofill.observeSettings() }
        .alert(KakaPage.autofill.title, isPresented: $showManualSteps) {
            if #available(iOS 17, macOS 14, *), offerSettings {
                Button(KakaL("打开自动填充设置", "Open AutoFill settings")) {
                    Task {
                        do { try await ASSettingsHelper.openCredentialProviderAppSettings() }
                        catch {
                            offerSettings = false
                            showManualSteps = true
                        }
                    }
                }
                Button(KakaL("取消", "Cancel"), role: .cancel) { }
            } else {
                Button(KakaL("知道了", "OK"), role: .cancel) { }
            }
        } message: {
            if autofill.suggestionsEnabled == true {
                Text(KakaL("在系统的自动填充设置中取消勾选「密码卫士」。",
                           "Deselect PassLock in your device’s AutoFill settings."))
            } else {
                Text(KakaL("在系统设置中找到“密码自动填充”，勾选“密码卫士”。",
                           "Choose PassLock in your device’s Password AutoFill settings."))
            }
        }
    }

    private func requestChange(_ enabled: Bool) {
        Task {
            let result = await autofill.requestAutoFill(enabled)
            guard result != .handled else { return }
            offerSettings = result == .offerSettings
            showManualSteps = true
        }
    }
}

private struct KakaAutoFillSetup: View {
    @ObservedObject private var autofill = KakaFillPublisher.shared
    @State private var showManualSteps = false

    private var instructions: String {
        KakaL("在系统设置中找到“密码自动填充”，勾选“密码卫士”。",
              "Choose PassLock in your device’s Password AutoFill settings.")
    }

    private var illustration: KakaFillIllustration.State {
        switch autofill.status {
        case .disabled, .checking: return .setup
        case .noVault, .ready(0), .manual(0): return .empty
        case .ready, .manual: return .enabled
        case .failed: return .locked
        }
    }

    private var statusDetail: String {
        switch autofill.status {
        case .checking: return ""
        case .disabled: return instructions
        case .ready(0), .manual(0):
            return KakaL("请在密码卫士中保存包含网址、用户名和密码的登录项。",
                         "Save a login with a website, username and password in PassLock.")
        case .manual(let count): return KakaL("登录项", "Login") + " · " + count.formatted()
        case .ready(let count): return KakaL("推荐登录项", "Suggested logins") + " · " + count.formatted()
        case .noVault, .failed:
            return KakaL("请在密码卫士中打开保险库，更新自动填充数据。",
                         "Open your vault in PassLock to refresh AutoFill.")
        }
    }

    private var offersManualCopy: Bool {
        switch autofill.status {
        case .disabled, .manual, .failed: return true
        default: return autofill.keepManualCopy
        }
    }

    private var showsVault: Bool {
        switch autofill.status {
        case .ready, .manual: return true
        default: return false
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            KakaPanel {
                VStack(spacing: 8) {
                    KakaFillIllustration(state: illustration)
                    Text(autofill.status.statusTitle).font(.title2.bold())
                    if showsVault, let name = autofill.selectedName {
                        Text(verbatim: name + KakaVaultStore.suffix)
                            .font(.subheadline.weight(.medium)).foregroundColor(KakaTheme.tint)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    if illustration == .empty && showsVault {
                        Text(KakaL("暂无可自动填充的登录项", "No logins to fill")).font(.headline)
                    }
                    if !statusDetail.isEmpty {
                        Text(statusDetail).font(.subheadline).foregroundColor(KakaTheme.secondary)
                    }
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(16)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("autofill.status")
                .overlay(alignment: .topTrailing) {
                    if case .checking = autofill.status {
                        ProgressView().controlSize(.small).padding()
                    } else {
                        KakaCircleButton("arrow.clockwise", KakaL("刷新", "Refresh")) { autofill.refresh() }
                            .accessibilityIdentifier("autofill.refresh")
                            .padding(8)
                    }
                }
                if #available(iOS 17, macOS 14, *) {
                    KakaAction(KakaL("打开自动填充设置", "Open AutoFill settings"), icon: "gearshape") {
                        Task {
                            do { try await ASSettingsHelper.openCredentialProviderAppSettings() }
                            catch { showManualSteps = true }
                        }
                    }
                    .accessibilityIdentifier("autofill.settings")
                    .padding([.horizontal, .bottom], 16)
                }
            }
            if offersManualCopy {
                KakaPanel {
                    KakaToggle(KakaL("保留副本供手动选取", "Keep a copy for manual selection"),
                               icon: "person.badge.key.fill", color: KakaTheme.tint, isOn: $autofill.keepManualCopy)
                        .accessibilityIdentifier("autofill.manual")
                    Text(KakaL("即使未开启账号推荐，也在本机保留这些登录项的加密副本。如需手动选取，请在系统自动填充设置中启用“密码卫士”。",
                               "Keep an encrypted copy of these logins on this device even when suggestions are off. To select them, enable PassLock in AutoFill settings."))
                        .font(.footnote).foregroundColor(KakaTheme.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding([.horizontal, .bottom], 16)
                }
            }
            KakaPanel {
                KakaRow(KakaL("网址", "Website"), icon: "globe", color: KakaTheme.tint,
                        detail: KakaL("可填写 example.com 或完整网址。只匹配当前保险库中完全相同的域名。",
                                      "Enter example.com or a full URL. Only exact domain matches in the current vault are suggested."))
                KakaDivider()
                KakaRow(KakaL("登录项", "Login"), icon: "key.fill", color: KakaTheme.tint,
                        detail: KakaL("登录 App 或网站时，选中系统推荐的账号，用户名和密码就会一起填好。",
                                      "Choose a suggested account when signing in to an app or website. AutoFill enters both your username and password."))
                KakaDivider()
                KakaRow(KakaL("安全与隐私", "Security & Privacy"), icon: "lock.shield", color: KakaTheme.tint,
                        detail: KakaL("系统会获取当前保险库中的域名和用户名，用于推荐账号。每次填充前都需要验证身份。选择“立即锁定”后，需解锁密码卫士才能继续填充。",
                                      "The system receives domains and usernames from the current vault for suggestions. Your device verifies your identity each time you fill. Lock now pauses AutoFill until you unlock PassLock."))
            }
        }
        .task {
            autofill.refresh()
            await autofill.observeSettings()
        }
        .alert(KakaPage.autofill.title, isPresented: $showManualSteps) {
            Button(KakaL("知道了", "OK"), role: .cancel) { }
        } message: { Text(instructions) }
    }
}
