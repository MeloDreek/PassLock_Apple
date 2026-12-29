import SwiftUI
import PassLockKit
import UniformTypeIdentifiers

struct KakaWorkspace: View {
    @EnvironmentObject private var nav: KakaNavigator
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var widthClass
    #endif
    @State private var addSheetWidth: CGFloat = 580

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    private enum KakaStage { case chooser, introduction, creation, premium, workspace }
    private var stage: KakaStage {
        if nav.showingWelcome { return .chooser }
        switch nav.section {
        case .welcome: return .introduction
        case .createVault: return .creation
        case .premium: return .premium
        default: return .workspace
        }
    }

    private var stageTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let offset: CGFloat = direction == .leftToRight ? 1 : -1
        return .asymmetric(insertion: .offset(x: 44 * offset).combined(with: .opacity),
                           removal: .offset(x: -32 * offset).combined(with: .opacity))
    }

    var body: some View {
        ZStack {
            if nav.showingWelcome {
                #if os(macOS)
                KakaMacWelcome()
                    .transition(stageTransition)
                    .sheet(isPresented: $nav.creatingFromWelcome) {
                        KakaStack(root: .createVault, path: .constant([]))
                            .frame(minWidth: 478, idealWidth: 510, minHeight: 540, idealHeight: 635)
                            .modifier(KakaOfferPresenter(active: nav.creatingFromWelcome))
                            .kakaAppearance()
                    }
                #endif
            } else if nav.inFlow {
                KakaStack(root: nav.section, path: nav.stack(for: nav.section))
                    .id(nav.section)
                    .transition(stageTransition)
            } else {
                mainWorkspace.transition(stageTransition)
            }
        }
        .disabled(nav.saving)
        .overlay { if nav.saving { ProgressView().padding(18).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14)) } }
        .background(KakaTheme.base.ignoresSafeArea())
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.32), value: stage)
        #if os(macOS)
        .background {
            GeometryReader { parent in
                let width = min(580, max(440, parent.size.width - 44))
                Color.clear.onAppear { addSheetWidth = width }
                    .onChange(of: width) { addSheetWidth = $0 }
            }
        }
        #endif
        .sheet(isPresented: $nav.showingLegacy) {
            KakaLegacyPage()
        }
        .sheet(isPresented: $nav.showingAdd, onDismiss: nav.didCloseAdd) {
            KakaAddItemSheet(width: addSheetWidth)
        }
        .sheet(item: $nav.reviewing, onDismiss: { nav.didCloseReview() }) { file in
            KakaDocumentSheet(title: KakaL("导入预览", "Import Preview")) {
                KakaImportPreview(file: file)
            }
        }
        .modifier(KakaOfferPresenter(active: !nav.showingAdd && !nav.creatingFromWelcome))
        .modifier(KakaVaultPrompts(inAddSheet: false))
        .modifier(KakaReviewPrompt())
        .tint(nav.theme.accent)
        .overlay(alignment: .bottom) {
            ZStack {
                notification.transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 12)))
            }.animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: nav.message)
        }
    }

    private var mainWorkspace: some View {
        Group {
            #if os(iOS)
            if widthClass == .compact || UIDevice.current.userInterfaceIdiom == .phone {
                TabView(selection: Binding(get: { nav.tab }, set: nav.activateTab)) {
                    ForEach(KakaPage.tabs) { tab in
                        let sidebarRoot = tab == .vault && !KakaPage.tabs.contains(nav.section)
                        KakaStack(root: tab, path: nav.stack(for: sidebarRoot ? nav.section : tab,
                                                           skipping: sidebarRoot ? 0 : 1))
                            .tabItem {
                                Label(tab == .authenticator ? KakaL("验证器", "Authenticator tab") : tab.title,
                                      systemImage: tab.tabIcon)
                            }.tag(tab)
                    }
                }
            } else { KakaSplitWorkspace() }
            #else
            KakaSplitWorkspace()
            #endif
        }
    }

    @ViewBuilder private var notification: some View {
        if let message = nav.message {
            Text(message).font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
                .padding(.horizontal, 22).padding(.vertical, 13)
                .background(.thickMaterial, in: Capsule()).overlay(Capsule().strokeBorder(KakaTheme.line))
                .padding(.horizontal, 18).padding(.bottom, nav.inFlow ? 20 : 80).allowsHitTesting(false)
        }
    }
}

/// Present errors and file pickers on the active surface, including a failed draft save.
private struct KakaVaultPrompts: ViewModifier {
    @EnvironmentObject private var nav: KakaNavigator
    let inAddSheet: Bool

    func body(content: Content) -> some View {
        let active = nav.showingAdd == inAddSheet
        let picking = Binding(get: { active && nav.pickingVault }, set: { if active { nav.pickingVault = $0 } })
        let failed = Binding(get: { active && nav.fileError != nil }, set: { if active && !$0 { nav.fileError = nil } })
        content
            .fileImporter(isPresented: picking,
                          allowedContentTypes: nav.pickerCSVFormat == nil
                              ? [UTType(filenameExtension: "passlock") ?? .data] : [.commaSeparatedText, .plainText],
                          onCompletion: nav.handleFile)
            .alert(KakaL("保险库操作失败", "Vault operation failed"), isPresented: failed) {
                Button(KakaL("知道了", "OK")) { nav.fileError = nil }
            } message: { Text(nav.fileError ?? "") }
    }
}

private struct KakaAddItemSheet: View {
    @EnvironmentObject private var nav: KakaNavigator
    let width: CGFloat

    var body: some View {
        Group {
            #if os(macOS)
            VStack(spacing: 0) {
                header
                Divider()
                KakaMacDetail(routes: nav.addPath)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(minWidth: min(500, width), idealWidth: width, maxWidth: width,
                   minHeight: 460, idealHeight: 660)
            .background(KakaBackdrop())
            .background(KakaMenuAnchor(navigator: nav).frame(width: 0, height: 0))
            #else
            KakaStack(root: .add, path: nav.addStack)
            #endif
        }
        .tint(nav.theme.accent)
        .disabled(nav.saving)
        .overlay { if nav.saving { ProgressView().padding(18).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14)) } }
        .interactiveDismissDisabled(nav.saving || nav.addPath.contains(.newItem))
        .modifier(KakaOfferPresenter(active: nav.showingAdd))
        .modifier(KakaVaultPrompts(inAddSheet: true))
        #if os(iOS)
        .overlay { KakaPrivacyCover() }
        #endif
        .kakaAppearance()
    }

    #if os(macOS)
    private var header: some View {
        HStack {
            HStack {
                if nav.page == .add {
                    Button(action: nav.back) {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .semibold))
                            .frame(width: 28, height: 28)
                            .background(KakaTheme.primary.opacity(0.09), in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityLabel(Text(KakaL("关闭", "Close")))
                    .help(KakaL("关闭", "Close"))
                    .accessibilityIdentifier("document.cancel")
                } else {
                    Button(action: nav.back) {
                        Label(KakaL("返回", "Back"), systemImage: "chevron.backward")
                    }
                    .keyboardShortcut("[", modifiers: .command)
                    .accessibilityIdentifier("navigation.back")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(nav.page.title).font(.headline).accessibilityAddTraits(.isHeader)
            HStack(spacing: 12) {
                if nav.page.isEditor {
                    KakaEditorFavorite().buttonStyle(.plain)
                    KakaSaveItemButton()
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 56)
    }
    #endif
}

/// Present from the topmost sheet so trying Pro never closes an unsaved draft.
private struct KakaOfferPresenter: ViewModifier {
    @EnvironmentObject private var nav: KakaNavigator
    let active: Bool

    func body(content: Content) -> some View {
        let flow = Binding(get: { active ? nav.presentedFlow : nil },
                           set: { if active { nav.presentedFlow = $0 } })
        #if os(iOS)
        content.fullScreenCover(item: flow) { start in
            KakaPresentedFlow(start: start, owner: nav)
                .overlay { KakaPrivacyCover() }
        }
        #else
        content.sheet(item: flow) { start in
            KakaPresentedFlow(start: start, owner: nav)
                .frame(minWidth: 480, idealWidth: 520, minHeight: 530, idealHeight: 735)
        }
        #endif
    }
}

/// A separate stack preserves the caller's list position and tab history.
private struct KakaPresentedFlow: View {
    @StateObject private var session: KakaNavigator
    init(start: KakaPage, owner: KakaNavigator) {
        _session = StateObject(wrappedValue: KakaNavigator(start: start) { [weak owner] in
            owner?.presentedFlow = nil
        })
    }
    var body: some View {
        KakaWorkspace().environmentObject(session)
            .kakaAppearance(session.windowAppearance)
    }
}

private struct KakaStack: View {
    let root: KakaPage
    @Binding var path: [KakaPage]
    var embedded = false

    var body: some View {
        #if os(macOS)
        if embedded {
            // Keep the native split view fixed. Only its detail stack should slide.
            KakaMacDetailStack(root: root, path: $path)
        } else {
            standalone
        }
        #else
        standalone
        #endif
    }

    @ViewBuilder private var standalone: some View {
        if #available(iOS 16, macOS 13, *) {
            NavigationStack(path: $path) {
                KakaScreen(route: root, root: true)
                    .navigationDestination(for: KakaPage.self) { route in
                        KakaScreen(route: route, root: false)
                    }
            }
        } else {
            #if os(iOS)
            KakaLegacyNavigation(root: root, path: $path, embedded: embedded)
            #else
            KakaMacDetailStack(root: root, path: $path)
            #endif
        }
    }
}

private struct KakaSplitWorkspace: View {
    #if os(macOS)
    @Environment(\.kakaWindowScheme) private var windowScheme
    #endif
    @EnvironmentObject private var nav: KakaNavigator
    private var showsItems: Bool { nav.section == .vault && !nav.items.isEmpty }
    private var selectedInList: Bool { nav.path.dropFirst().first?.isRecord == true }

    var body: some View {
        if #available(iOS 16, macOS 13, *) {
            if showsItems {
                NavigationSplitView {
                    KakaSidebar().navigationSplitViewColumnWidth(min: 170, ideal: 210, max: 280)
                } content: {
                    vaultList.navigationSplitViewColumnWidth(min: 290, ideal: 350)
                } detail: {
                    record
                }.navigationSplitViewStyle(.balanced)
            } else {
                NavigationSplitView {
                    KakaSidebar().navigationSplitViewColumnWidth(min: 170, ideal: 210, max: 280)
                } detail: {
                    section
                }.navigationSplitViewStyle(.balanced)
            }
        } else {
            if showsItems {
                NavigationView {
                    KakaSidebar()
                    vaultList
                    record
                }
            } else {
                NavigationView {
                    KakaSidebar()
                    section
                }
            }
        }
    }

    private var vaultList: some View {
        KakaScreen(route: .vault, root: true, column: true)
            #if os(macOS)
            .frame(minWidth: 290, idealWidth: 350)
            .environment(\.colorScheme, windowScheme)
            #endif
    }
    private var record: some View {
        KakaStack(root: .record, path: nav.stack(for: .vault, skipping: selectedInList ? 2 : 1),
                  embedded: true)
            #if os(macOS)
            .environment(\.colorScheme, windowScheme)
            #endif
    }
    private var section: some View {
        KakaStack(root: nav.section, path: nav.stack(for: nav.section), embedded: true)
            .id(nav.section)
            #if os(macOS)
            .environment(\.colorScheme, windowScheme)
            #endif
    }
}

private struct KakaSidebar: View {
    @EnvironmentObject private var nav: KakaNavigator
    #if os(macOS)
    @Environment(\.kakaWindowScheme) private var windowScheme
    #endif

    var body: some View {
        #if os(macOS)
        sidebarList
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: 10) {
                    KakaMark(size: 30)
                        .shadow(color: KakaTheme.tint.opacity(0.25), radius: 9, y: 3)
                    Text(verbatim: KakaBrand.name)
                        .font(.system(size: 18, weight: .bold)).tracking(-0.5)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .accessibilityAddTraits(.isHeader)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.vertical, 8)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !nav.hasProAccess { upgrade }
            }
            .frame(minWidth: 170, idealWidth: 210, maxWidth: 280)
            .background((windowScheme == .dark ? KakaTheme.rgb(0x201E36) : KakaTheme.rgb(0xEFEDF8)).ignoresSafeArea())
            .environment(\.colorScheme, windowScheme)
        #else
        tabletList
            .tint(KakaTheme.tint)
            .navigationTitle(KakaBrand.name)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button { nav.go(.lock) } label: {
                    Label(KakaL("立即锁定", "Lock now"), systemImage: "lock.fill")
                        .frame(maxWidth: .infinity, minHeight: 42).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundColor(nav.theme.accent).padding(.bottom, 9)
            }
        #endif
    }

    private var items: some View {
        List(selection: Binding<KakaPage?>(get: { nav.section }, set: { route in
            if let route = route, route != nav.section { nav.switchTab(route) }
        })) {
            #if os(macOS)
            Section(header: Text(KakaL("工具", "Tools"))) {
                row(.vault, "lock.shield")
                row(.authenticator, "checkmark.shield")
                row(.generator, "dice")
                row(.transparency, "eye")
            }
            Section(header: Text(KakaL("其他", "Other"))) {
                row(.downloadIOS, "iphone")
                row(.settings, "gearshape")
            }
            #else
            Section(header: Text(KakaL("我的资料", "My data"))) {
                row(.vault, "lock.shield")
                row(.authenticator, "checkmark.shield")
                row(.search, "magnifyingglass")
                row(.manageVaults, "folder.fill")
            }
            Section(header: Text(KakaL("工具", "Tools"))) {
                row(.health, "heart.text.square.fill")
                row(.autofill, "keyboard")
                row(.backup, "externaldrive.fill")
            }
            Section(header: Text(KakaL("其他", "Other"))) {
                row(.transparency, "eye")
                row(.settings, "gearshape")
            }
            #endif
        }
        .listStyle(.sidebar)
    }

    #if os(macOS)
    @ViewBuilder private var sidebarList: some View {
        let list = items.tint(KakaTheme.tint)
        if #available(macOS 13, *) {
            list.scrollContentBackground(.hidden)
        } else {
            list
        }
    }

    private var upgrade: some View {
        Button { nav.go(.premium) } label: {
            HStack(spacing: 9) {
                Image(systemName: "crown.fill").font(.title3).foregroundColor(KakaTheme.tint).accessibilityHidden(true)
                Text(KakaL("升级到高级版", "Upgrade to PassLock Pro"))
                    .font(.headline).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.caption.bold()).accessibilityHidden(true)
            }
            .foregroundColor(KakaTheme.primary)
            .padding(.horizontal, 12).padding(.vertical, 14)
            .background(KakaTheme.tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(KakaTheme.tint.opacity(0.28)))
            .contentShape(Rectangle())
        }
        .buttonStyle(KakaPressStyle(pressedScale: 0.98))
        .padding(12)
        .accessibilityIdentifier("sidebar.upgrade")
    }
    #endif

    private func row(_ item: KakaPage, _ icon: String) -> some View {
        #if os(macOS)
        let selected = nav.section == item
        return Label {
            Text(verbatim: item.title).foregroundColor(selected ? .white : KakaTheme.primary)
        } icon: {
            Image(systemName: icon).symbolRenderingMode(.monochrome)
                .foregroundColor(selected ? .white : KakaTheme.tint)
        }
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .listRowBackground(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(selected ? KakaTheme.tint : .clear)
            .padding(.horizontal, 10))
        .tag(item)
        .accessibilityIdentifier(item == .downloadIOS ? "sidebar.ios" : "sidebar." + item.rawValue)
        #else
        Label {
            Text(item.title).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(sidebarInk(for: item))
        } icon: {
            Image(systemName: icon).symbolRenderingMode(.monochrome)
                .foregroundStyle(sidebarInk(for: item))
        }
        .tag(item)
        .accessibilityIdentifier("sidebar." + item.rawValue)
        .contentShape(Rectangle())
        .onTapGesture { nav.switchTab(item) }
        #endif
    }

    #if os(iOS)
    @ViewBuilder private var tabletList: some View {
        if #available(iOS 16, *) {
            items.scrollContentBackground(.hidden).background(KakaBackdrop())
        } else {
            items
        }
    }

    private func sidebarInk(for item: KakaPage) -> Color {
        // iOS 15 doesn't draw List selection outside edit mode.
        if #available(iOS 16, *), nav.section == item { return KakaTheme.onBrand }
        return nav.theme.accent
    }
    #endif
}

struct KakaScreen: View {
    @EnvironmentObject private var nav: KakaNavigator
    let route: KakaPage
    let root: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var column = false
    var hostedDetail = false

    var body: some View {
        if hostedDetail {
            // The split view owns this toolbar, including while a parent is cached.
            pageBody
        } else if route == .createVault && nav.creatingFromWelcome {
            page.toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(KakaL("取消", "Cancel")) { nav.creatingFromWelcome = false }
                }
            }
        } else if route.isIntroduction {
            KakaIntroductionPager()
        } else if route == .premium {
            pageBody
                #if os(iOS)
                .navigationBarHidden(true)
                #endif
        } else if route == .manageVaults {
            page.toolbar {
                ToolbarItem(placement: .primaryAction) { KakaNewVaultButton() }
            }
        } else if route == .transparency {
            page.toolbar {
                ToolbarItem(placement: .primaryAction) { KakaTransparencyHelp() }
            }
        } else if route == .vault {
            // The middle column's principal item would anchor Save next to the split divider.
            page.modifier(KakaVaultToolbar(visible: !nav.page.isEditor && nav.page != .manageVaults))
        } else {
            #if os(iOS)
            if #available(iOS 16, *), route.isEditor {
                page.toolbar(.hidden, for: .tabBar)
            } else {
                page
            }
            #else
            page
            #endif
        }
    }

    private var scrollBody: some View {
        content(route, column: column)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, column ? 14 : 18)
            .padding(.top, column ? 5 : (route.isEditor ? 8 : 13))
            #if os(macOS)
            .padding(.bottom, 28)
            #else
            .padding(.bottom, route.isEditor ? 6 : 28)
            #endif
            .frame(maxWidth: .infinity)
            .foregroundColor(KakaTheme.primary)
            .buttonStyle(.plain)
    }

    private var emptyVault: Bool {
        route == .vault && nav.items.isEmpty
    }

    private var pageBody: some View {
        Group {
            if route == .add {
                KakaAddItemList()
                    #if os(iOS)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(KakaL("取消", "Cancel"), action: nav.back)
                                .accessibilityIdentifier("document.cancel")
                        }
                    }
                    #endif
            } else if route == .passwordImport {
                KakaPasswordImport()
            } else if route == .generator {
                KakaGenerator()
            } else if route == .authenticator {
                KakaAuthenticator()
            } else if route == .premium {
                KakaPaywall(onboarding: false, dismiss: nav.home)
            } else if route == .vault && !emptyVault {
                // Cover gaps and the unused viewport below short result lists. Putting
                // this behind the content leaves buttons, menus and scrolling intact.
                GeometryReader { viewport in
                    ScrollView {
                        scrollBody
                            .frame(minHeight: viewport.size.height, alignment: .top)
                            .background {
                                if nav.passwordFilter != nil {
                                    Button {
                                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                                            nav.applyPasswordFilter(nil)
                                        }
                                    } label: {
                                        Color.clear.contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    #if os(macOS)
                                    .focusable(false)
                                    #endif
                                    .accessibilityHidden(true)
                                }
                            }
                    }
                }
            } else if route.isIntroduction || route == .createVault || emptyVault {
                GeometryReader { viewport in
                    ScrollView {
                        scrollBody.frame(minHeight: max(0, viewport.size.height - 4))
                    }
                }
            } else {
                #if os(iOS)
                if route.isEditor {
                    VStack(spacing: 0) {
                        ScrollViewReader { proxy in
                            ScrollView { scrollBody }
                                .onPreferenceChange(KakaSuggestionAnchor.self) { field in
                                    guard let field else { return }
                                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                                        proxy.scrollTo(field, anchor: .top)
                                    }
                                }
                        }
                        KakaSaveItemButton().padding(.horizontal, 18).padding(.vertical, 9)
                    }
                } else {
                    ScrollView { scrollBody }
                }
                #else
                ScrollView { scrollBody }
                #endif
            }
        }
        .background {
            if route == .lock {
                KakaLockBackdrop()
            } else if hostedDetail {
                // The AppKit detail stack draws the background behind all of its pages.
                Color.clear
            } else {
                KakaBackdrop(column: column)
            }
        }
    }

    private var page: some View {
        pageBody.navigationTitle(route == .vault ? "" : route.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(root && route != .vault && route != .add && !route.isRecord && !nav.inFlow ? .large : .inline)
        #endif
    }

    @ViewBuilder private func content(_ route: KakaPage, column: Bool) -> some View {
        switch route {
        case .vault,.search,.manageVaults,.createVault,.renameVault:
            KakaVaultPages(page: route, column: column)
        case .record,.history,.newItem,.editItem:
            KakaDetailPages(page: route).id(route.isEditor ? nav.draft.id : nav.selected?.id)
        #if os(macOS)
        case .downloadIOS: KakaDownloadIOS()
        #endif
        case .health,.weak,.reused,.settings,.privacy,.help,.about:
            KakaSecurityPages(page: route)
        case .lock:
            EmptyView()
        case .premium,.welcome,.introFill,.introBackup,.introOffer,.generator,.add,.passwordImport,.authenticator:
            // These pages own their scrolling and measure the available viewport.
            EmptyView()
        case .terms:
            KakaTerms()
        case .transparency:
            KakaTransparencyPage()
        case .dataPrivacy:
            KakaPrivacyNotice()
        case .backup,.autofill:
            KakaTransferPages(page: route)
        }
    }
}

