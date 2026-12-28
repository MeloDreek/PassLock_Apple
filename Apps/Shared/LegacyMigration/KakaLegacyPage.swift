import SwiftUI
import CloudKit
import PassLockKit

struct KakaLegacyPage: View {
    static var title: String { KakaL("迁移旧版数据", "Import from PassLock 2") }
    static var symbol: String { "tray.and.arrow.down" }
    @EnvironmentObject private var nav: KakaNavigator
    @EnvironmentObject private var session: KakaLockSession
    @State private var source: KakaLegacyImport?
    @State private var review: KakaLegacyImport.Review?
    @State private var selected = Set<Data>()
    @State private var output: [String] = []
    @State private var message: String?
    @State private var pin = ""
    @State private var confirming = false
    @State private var operation: Task<Void, Never>?
    @State private var writing = false
    @State private var readingCloud = false

    private var unavailable: String {
        KakaL("部分项目无法验证。请核对账号和原文件后重试。", "Some items couldn’t be verified. Check the account and original files, then try again.")
    }
    private var cloudError: String {
        KakaL("无法读取 iCloud。请检查网络和 iCloud 账号后重试。", "Couldn’t read iCloud. Check your connection and iCloud account, then try again.")
    }
    private var cloudButton: String { KakaL("预览 iCloud 数据", "Preview in iCloud") }
    private var accent: Color { nav.theme.accent }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { close() } label: {
                    Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 32, height: 32)
                        .background(KakaTheme.tint.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel(KakaL("关闭", "Close"))
                .accessibilityIdentifier("legacy.close")
                .disabled(writing)
                Spacer()
            }
            .overlay {
                Text(Self.title).font(.headline).multilineTextAlignment(.center)
                    .padding(.horizontal, 42).accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            Divider()
            ScrollView {
                LazyVStack(spacing: 16) {
                    if !output.isEmpty {
                        results
                    } else if let review {
                        preview(review)
                    } else {
                        sources
                    }
                    if let message {
                        Text(message).font(.callout).foregroundColor(KakaTheme.secondary)
                            .multilineTextAlignment(.center).accessibilityIdentifier("legacy.message")
                    }
                }.padding(18)
            }
            .disabled(operation != nil)
            .overlay {
                if operation != nil {
                    ProgressView().padding(20).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            if review != nil && !writing {
                HStack {
                    Button { clear() } label: {
                        Label(KakaL("返回", "Back"), systemImage: "chevron.backward").frame(minHeight: 44)
                    }
                    .buttonStyle(.plain).foregroundColor(accent).accessibilityIdentifier("legacy.back")
                    KakaAction(KakaL("导入所选项目", "Import selected items") + " · " + selected.count.formatted(),
                               icon: "tray.and.arrow.down.fill") { commit() }
                        .disabled(selected.isEmpty).accessibilityIdentifier("legacy.commit")
                }.padding(16)
            }
        }
        .background(KakaBackdrop())
        .foregroundColor(KakaTheme.primary)
        .interactiveDismissDisabled(writing || (!output.isEmpty && nav.requiresName))
        .alert(cloudButton, isPresented: $confirming) {
            Button(KakaL("继续", "Continue")) { load(cloud: true) }
            Button(KakaL("取消", "Cancel"), role: .cancel) { }
        } message: {
            Text(KakaL("读取当前 iCloud 账号中的旧版保险库？不会上传或删除任何数据。", "Read your old vaults from the current iCloud account? Nothing will be uploaded or deleted."))
        }
        .onAppear { prepare() }
        .onDisappear { clear() }
        .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged)) { _ in
            if readingCloud && output.isEmpty { clear(); message = cloudError }
        }
        .onChange(of: session.screen) { if $0 != .open { clear() } }
        #if os(iOS)
        .overlay { KakaPrivacyCover() }
        #else
        .frame(minWidth: 450, idealWidth: 540, maxWidth: 620, minHeight: 450, idealHeight: 620)
        #endif
        .kakaAppearance()
    }

    private var sources: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle().fill(KakaTheme.brandGradient).frame(width: 84, height: 84)
                    .shadow(color: accent.opacity(0.24), radius: 14, y: 7)
                Image(systemName: "tray.and.arrow.down.fill").foregroundColor(.white).font(.system(size: 36))
            }
            .accessibilityHidden(true).padding(.top, 16)
            Text(KakaL("先预览，再将所选项目存入本机的新保险库。旧版数据会保留。", "Preview your old items, then save the ones you choose in new vaults on this device. Your originals stay untouched."))
                .foregroundColor(KakaTheme.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let source {
                if source.requiresPIN && !session.enabled {
                    Text(KakaL("请先在新版设置应用锁，继续保护旧版保险库。", "To protect your old vaults, set up App Lock in this version first."))
                    KakaAction(KakaL("设置应用锁", "Set up App Lock"), icon: "lock.shield") {
                        session.beginSetup()
                    }
                } else {
                    if source.requiresPIN {
                        SecureField(KakaL("旧版应用密码", "PassLock 2 passcode"), text: $pin)
                            .textFieldStyle(.plain).padding(16).kakaSurface(14)
                            .accessibilityIdentifier("legacy.pin")
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                    }
                    KakaPanel {
                        KakaRow(KakaL("预览本机数据", "Preview on this device"), icon: "internaldrive", color: accent) {
                            load(cloud: false)
                        }.accessibilityIdentifier("legacy.local")
                        KakaDivider()
                        KakaRow(cloudButton, icon: "icloud.and.arrow.down", color: accent) {
                            confirming = true
                        }.accessibilityIdentifier("legacy.cloud")
                    }
                    .disabled(source.requiresPIN && ![4, 6].contains(pin.count))
                }
            } else {
                Button(KakaL("重试", "Try again")) { prepare() }
            }
        }
    }

    @ViewBuilder private func preview(_ review: KakaLegacyImport.Review) -> some View {
        let plan = review.preview
        let rows = plan.groups.flatMap(\.rows)
        Label(KakaL("导入预览", "Import Preview"), systemImage: review.account == nil ? "internaldrive" : "icloud")
            .font(.title2.bold()).accessibilityIdentifier("legacy.preview")
        if plan.duplicates > 0 {
            Text(KakaL("重复", "Duplicates") + " · " + plan.duplicates.formatted())
                .foregroundColor(KakaTheme.secondary)
        }
        if plan.imported > 0 {
            Text(KakaL("已迁移", "Already imported") + " · " + plan.imported.formatted())
                .foregroundColor(KakaTheme.secondary).accessibilityIdentifier("legacy.skipped")
        }
        if plan.failures > 0 {
            Label(unavailable + " (\(plan.failures.formatted()))", systemImage: "exclamationmark.triangle.fill")
                .font(.callout).foregroundColor(.orange).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("legacy.unverified")
        } else if rows.isEmpty && plan.skipped == 0 {
            Text(KakaL("未找到旧版数据", "No previous data found")).foregroundColor(KakaTheme.secondary)
        }
        if rows.contains(where: \.conflict) {
            KakaHint(KakaL("默认跳过冲突项。选中后会单独另存，保留原有版本。", "Conflicting versions are skipped by default. Select one to save a separate copy."))
        }
        ForEach(plan.groups) { group in
            let ids = Set(group.rows.map(\.id))
            let all = selected.isSuperset(of: ids)
            Button {
                if all { selected.subtract(ids) } else { selected.formUnion(ids) }
            } label: {
                HStack {
                    Image(systemName: all ? "checkmark.circle.fill" : "circle").foregroundColor(accent)
                    if review.account != nil {
                        Image(systemName: group.rows.first?.fromCloud == true ? "icloud" : "internaldrive")
                    }
                    Text(verbatim: group.name).multilineTextAlignment(.leading)
                    Spacer()
                    Text(verbatim: "\(ids.intersection(selected).count.formatted()) / \(ids.count.formatted())")
                        .monospacedDigit()
                }
                .font(.headline).padding(.top, 8).frame(minHeight: 40).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityAddTraits(all ? .isSelected : [])
            ForEach(group.rows) { row in
                let on = selected.contains(row.id)
                Button {
                    if on { selected.remove(row.id) } else { selected.insert(row.id) }
                } label: {
                    HStack(spacing: 12) {
                        KakaGlyph(row.kind.symbol, color: row.kind.tint, size: 34)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: row.title).font(.body.weight(.medium)).lineLimit(2)
                            HStack(spacing: 9) {
                                Text(row.kind.title)
                                if row.attachmentCount > 0 {
                                    Label(row.attachmentCount.formatted(), systemImage: "photo")
                                }
                                if row.historyCount > 0 {
                                    Label(row.historyCount.formatted(), systemImage: "clock.arrow.circlepath")
                                }
                            }.font(.caption).foregroundColor(KakaTheme.secondary)
                            if row.conflict {
                                HStack {
                                    Text(KakaL("冲突", "Conflicts"))
                                    Text(row.updatedAt, style: .date)
                                    Text(row.updatedAt, style: .time)
                                }.font(.caption).foregroundColor(.orange)
                            }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .font(.title3).foregroundColor(on ? accent : KakaTheme.muted)
                    }
                    .multilineTextAlignment(.leading).padding(13).kakaSurface(14).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private var results: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 55)).foregroundColor(.green)
                .padding(.top, 22)
            Text(KakaL("已导入所选项目", "Selected items imported")).font(.title2.bold())
                .multilineTextAlignment(.center).accessibilityIdentifier("legacy.success")
            KakaSection(KakaL("打开保险库", "Open Vault")) {
                ForEach(output, id: \.self) { name in
                    if name != output.first { KakaDivider() }
                    KakaRow(name + KakaVaultStore.suffix, icon: "lock.shield", color: accent) {
                        nav.openVault(name)
                        close()
                    }.accessibilityIdentifier("legacy.result." + String(output.firstIndex(of: name) ?? 0))
                }
            }
        }
    }

    private func prepare() {
        message = nil
        do { source = try KakaLegacyImport() }
        catch { message = unavailable }
    }

    private func clear() {
        operation?.cancel()
        operation = nil
        writing = false
        readingCloud = false
        review = nil
        selected = []
        output = []
        pin = ""
        message = nil
    }

    private func close() {
        if nav.requiresName, nav.vaultName.isEmpty, let first = output.first {
            nav.openVault(first)
        }
        clear()
        nav.showingLegacy = false
    }

    private func load(cloud: Bool) {
        guard let source, operation == nil else { return }
        message = nil
        defer { pin = "" }
        let authorized: KakaLegacyImport.Authorization
        do { authorized = try source.authorize(pin) }
        catch KakaLegacyError.incorrectPasscode {
            message = KakaL("密码不正确，请重试。", "Incorrect passcode. Try again.")
            return
        } catch KakaLegacyImport.Failure.retry(let delay) {
            message = String(format: KakaL("尝试次数过多，请在 %lld 秒后重试。", "Too many attempts. Try again in %lld seconds."), Int64(delay))
            return
        } catch { message = unavailable; return }
        readingCloud = cloud
        operation = Task { @MainActor in
            defer { if !Task.isCancelled { operation = nil } }
            do {
                let view = try await authorized.review(cloud: cloud)
                try Task.checkCancellation()
                guard session.screen == .open else { return }
                selected = Set(view.preview.groups.filter { !$0.auxiliary }.flatMap(\.rows).filter { !$0.conflict }.map(\.id))
                review = view
            } catch {
                guard !Task.isCancelled else { return }
                message = cloud ? cloudError : unavailable
            }
        }
    }

    private func commit() {
        guard let review, let source, operation == nil, session.screen == .open else { return }
        writing = true
        let selection = selected
        let reserved = nav.vaultNames
        operation = Task { @MainActor in
            defer {
                if !Task.isCancelled { operation = nil; writing = false }
                nav.library.refresh()
            }
            do {
                let names = try await source.commit(review, selected: selection, excluding: reserved)
                try Task.checkCancellation()
                output = names
                self.review = nil
                selected = []
                readingCloud = false
            } catch {
                guard !Task.isCancelled else { return }
                self.review = nil
                selected = []
                message = error is CKError ? cloudError :
                    KakaL("迁移已暂停。请重新预览后继续，已保存的项目会自动跳过。", "Import paused. Preview again to continue. Saved items will be skipped.")
            }
        }
    }
}

struct KakaLegacyLink: View {
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        Button(action: nav.showLegacy) {
            Label(KakaLegacyPage.title, systemImage: KakaLegacyPage.symbol)
                .font(.callout.weight(.medium)).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundColor(nav.theme.accent)
        .accessibilityIdentifier("legacy.open")
    }
}
