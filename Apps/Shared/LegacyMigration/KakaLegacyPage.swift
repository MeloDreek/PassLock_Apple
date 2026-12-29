import SwiftUI
import CloudKit
import PassLockKit

private enum KakaLegacyStep: Hashable {
    case sources, local, cloud

    var title: String {
        switch self {
        case .sources: return KakaLegacyPage.title
        case .local: return KakaL("预览本机数据", "Preview on this device")
        case .cloud: return KakaL("预览 iCloud 数据", "Preview in iCloud")
        }
    }
}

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
    @State private var step = KakaLegacyStep.sources
    @State private var operation: Task<Void, Never>?
    @State private var writing = false

    private var unavailable: String {
        KakaL("部分项目无法验证。请核对账号和原文件后重试。", "Some items couldn’t be verified. Check the account and original files, then try again.")
    }
    private var cloudError: String {
        KakaL("无法读取 iCloud。请检查网络和 iCloud 账号后重试。", "Couldn’t read iCloud. Check your connection and iCloud account, then try again.")
    }
    private var accent: Color { nav.theme.accent }

    var body: some View {
        navigation
            .tint(accent)
            .foregroundColor(KakaTheme.primary)
            .interactiveDismissDisabled(writing || (!output.isEmpty && nav.requiresName))
            .onDisappear { clear() }
            .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged)) { _ in
                guard step == .cloud, output.isEmpty, operation != nil || review != nil else { return }
                clear()
                message = cloudError
            }
            .onChange(of: session.screen) { if $0 != .open { clear() } }
            #if os(iOS)
            .overlay { KakaPrivacyCover() }
            #else
            .frame(minWidth: 450, idealWidth: 540, maxWidth: 620, minHeight: 450, idealHeight: 620)
            #endif
            .kakaAppearance()
    }

    // Navigation belongs to this sheet. Back cancels the current read without
    // dismissing the chooser or changing the caller's navigation stack.
    @ViewBuilder private var navigation: some View {
        #if os(iOS)
        let presented = Binding(get: { step != .sources }, set: { if !$0 { back() } })
        if #available(iOS 16, *) {
            NavigationStack {
                screen(.sources)
                    .navigationDestination(isPresented: presented) { screen(step) }
            }
        } else {
            NavigationView {
                screen(.sources)
                    .background {
                        NavigationLink(isActive: presented) {
                            screen(step)
                        } label: { EmptyView() }
                        .isDetailLink(false)
                        .accessibilityHidden(true)
                    }
            }.navigationViewStyle(.stack)
        }
        #else
        VStack(spacing: 0) {
            HStack {
                if step != .sources && output.isEmpty {
                    Button(action: back) {
                        Label(KakaL("返回", "Back"), systemImage: "chevron.backward")
                    }
                    .disabled(writing)
                    .keyboardShortcut("[", modifiers: .command)
                    .accessibilityIdentifier("legacy.back")
                } else {
                    closeButton
                }
                Spacer(minLength: 8)
                Text(step.title).font(.headline).multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if step != .sources && output.isEmpty { closeButton }
                else { Color.clear.frame(width: 32, height: 32) }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            Divider()
            KakaLegacySlide(step: step, content: AnyView(screen(step).environmentObject(nav)
                .environmentObject(session).tint(accent)), onBack: writing || !output.isEmpty ? nil : back)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(KakaBackdrop())
        #endif
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                #if os(macOS)
                .font(.body.weight(.semibold)).frame(width: 32, height: 32)
                .background(KakaTheme.tint.opacity(0.12), in: Circle())
                #endif
        }
        #if os(macOS)
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        #endif
        .accessibilityLabel(KakaL("关闭", "Close"))
        .accessibilityIdentifier("legacy.close")
        .disabled(writing)
    }

    private func screen(_ route: KakaLegacyStep) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: 16) {
                    if route == .sources {
                        sources
                    } else if !output.isEmpty {
                        results
                    } else if let review {
                        preview(review)
                    } else if operation == nil {
                        access(route)
                    }
                    if route != .sources, let message {
                        Text(message).font(.callout).foregroundColor(KakaTheme.secondary)
                            .multilineTextAlignment(.center).accessibilityIdentifier("legacy.message")
                    }
                }.padding(18)
            }
            .disabled(operation != nil)
            .overlay {
                if route != .sources && operation != nil {
                    ProgressView().padding(20).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            if route != .sources, let review, review.preview.groups.contains(where: { !$0.rows.isEmpty }) {
                KakaAction(KakaL("导入所选项目", "Import selected items") + " · " + selected.count.formatted(),
                           icon: "tray.and.arrow.down.fill") { commit() }
                    .disabled(selected.isEmpty || operation != nil)
                    .accessibilityIdentifier("legacy.commit")
                    .padding(16)
            }
        }
        #if os(iOS)
        .background(KakaBackdrop())
        .navigationTitle(route.title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(writing || !output.isEmpty)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) { closeButton }
        }
        #endif
    }

    private func badge(_ icon: String) -> some View {
        ZStack {
            Circle().fill(KakaTheme.brandGradient).frame(width: 84, height: 84)
                .shadow(color: accent.opacity(0.24), radius: 14, y: 7)
            Image(systemName: icon).foregroundColor(.white).font(.system(size: 36))
        }
        .accessibilityHidden(true).padding(.top, 16)
    }

    private var sources: some View {
        VStack(spacing: 20) {
            badge("tray.and.arrow.down.fill")
            Text(KakaL("先预览，再将所选项目存入本机的新保险库。旧版数据会保留。", "Preview your old items, then save the ones you choose in new vaults on this device. Your originals stay untouched."))
                .foregroundColor(KakaTheme.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            KakaPanel {
                KakaRow(KakaLegacyStep.local.title, icon: "internaldrive", color: accent) {
                    open(.local)
                }.accessibilityIdentifier("legacy.local")
                KakaDivider()
                KakaRow(KakaLegacyStep.cloud.title, icon: "icloud.and.arrow.down", color: accent) {
                    open(.cloud)
                }.accessibilityIdentifier("legacy.cloud")
            }
        }
    }

    @ViewBuilder private func access(_ route: KakaLegacyStep) -> some View {
        badge(route == .cloud ? "icloud.and.arrow.down" : "internaldrive")
        if let source {
            if source.requiresPIN && !session.enabled {
                Text(KakaL("请先在新版设置应用锁，继续保护旧版保险库。", "To protect your old vaults, set up App Lock in this version first."))
                KakaAction(KakaL("设置应用锁", "Set up App Lock"), icon: "lock.shield") {
                    session.beginSetup()
                }
            } else {
                if route == .cloud {
                    Text(KakaL("读取当前 iCloud 账号中的旧版保险库？不会上传或删除任何数据。", "Read your old vaults from the current iCloud account? Nothing will be uploaded or deleted."))
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                if source.requiresPIN {
                    SecureField(KakaL("旧版应用密码", "PassLock 2 passcode"), text: $pin)
                        .textFieldStyle(.plain).padding(16).kakaSurface(14)
                        .accessibilityIdentifier("legacy.pin")
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                }
                KakaAction(KakaL("继续", "Continue"), icon: "arrow.forward") {
                    load(route)
                }
                .disabled(source.requiresPIN && ![4, 6].contains(pin.count))
                .accessibilityIdentifier("legacy.continue")
            }
        } else {
            Button(KakaL("重试", "Try again")) { prepare(route) }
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

    private func open(_ route: KakaLegacyStep) {
        guard step == .sources, session.screen == .open else { return }
        step = route
        prepare(route)
    }

    private func prepare(_ route: KakaLegacyStep) {
        guard step == route, operation == nil else { return }
        message = nil
        do {
            let candidate = try KakaLegacyImport()
            source = candidate
            // The cloud route always waits for an explicit Continue action.
            if route == .local && !candidate.requiresPIN { load(route) }
        } catch { message = unavailable }
    }

    private func clear() {
        operation?.cancel()
        operation = nil
        writing = false
        source = nil
        review = nil
        selected = []
        output = []
        pin = ""
        message = nil
    }

    private func back() {
        guard !writing, output.isEmpty, step != .sources else { return }
        clear()
        step = .sources
    }

    private func close() {
        guard !writing else { return }
        let imported = !output.isEmpty
        if nav.requiresName, nav.vaultName.isEmpty, let first = output.first {
            nav.openVault(first)
        }
        clear()
        nav.showingLegacy = false
        if imported { nav.reviewMilestone.send() }
    }

    private func load(_ route: KakaLegacyStep) {
        guard route == step, route != .sources, let source, operation == nil, session.screen == .open else { return }
        let cloud = route == .cloud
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
        operation = Task { @MainActor in
            defer { if !Task.isCancelled { operation = nil } }
            do {
                let view = try await authorized.review(cloud: cloud)
                try Task.checkCancellation()
                guard session.screen == .open, step == route else { return }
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

#if os(macOS)
/// Use the same AppKit push and pop transitions as the main detail column.
private struct KakaLegacySlide: NSViewControllerRepresentable {
    let step: KakaLegacyStep
    let content: AnyView
    let onBack: (() -> Void)?

    func makeNSViewController(context: Context) -> KakaMacDetailController<KakaLegacyStep> {
        KakaMacDetailController()
    }

    func updateNSViewController(_ controller: KakaMacDetailController<KakaLegacyStep>, context: Context) {
        controller.onBack = onBack
        let routes: [KakaLegacyStep] = step == .sources ? [.sources] : [.sources, step]
        let screen = content.environment(\.colorScheme, context.environment.kakaWindowScheme)
            .foregroundColor(KakaTheme.primary)
        controller.show(routes, content: AnyView(screen), reduceMotion: context.environment.accessibilityReduceMotion)
    }
}
#endif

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
