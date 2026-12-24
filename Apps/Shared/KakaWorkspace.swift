import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#endif

struct KakaWorkspace: View {
    @EnvironmentObject private var nav: KakaNavigator
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var widthClass
    #endif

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
        .sheet(isPresented: $nav.showingAdd, onDismiss: nav.didCloseAdd) {
            KakaDocumentSheet(title: KakaPage.add.title) {
                KakaScreen(route: .add, root: false, hostedDetail: true)
            }
        }
        .sheet(item: $nav.reviewing, onDismiss: { nav.didCloseReview() }) { file in
            KakaDocumentSheet(title: KakaL("导入预览", "Import Preview")) {
                KakaImportPreview(file: file)
            }
        }
        #if os(iOS)
        .fullScreenCover(item: $nav.presentedFlow) { start in
            KakaPresentedFlow(start: start, owner: nav)
        }
        #else
        .sheet(item: $nav.presentedFlow) { start in
            KakaPresentedFlow(start: start, owner: nav)
                .frame(minWidth: 480, idealWidth: 520, minHeight: 530, idealHeight: 735)
        }
        #endif
        .fileImporter(isPresented: $nav.pickingVault,
                      allowedContentTypes: [UTType(filenameExtension: "passlock") ?? .data],
                      onCompletion: nav.handleFile)
        .alert(KakaL("保险库操作失败", "Vault operation failed"),
               isPresented: Binding(get: { nav.fileError != nil }, set: { if !$0 { nav.fileError = nil } })) {
            Button(KakaL("知道了", "OK")) { nav.fileError = nil }
        } message: { Text(nav.fileError ?? "") }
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
        #if os(macOS)
        .background {
            if !nav.page.isStandalone {
                Group {
                    Button(KakaPage.add.title) { nav.go(.add) }.keyboardShortcut("n", modifiers: [.command, .shift])
                    Button(KakaPage.search.title) {
                        if nav.section != .vault { nav.switchTab(.vault) }
                        nav.go(.search)
                    }.keyboardShortcut("f")
                    Button(KakaL("打开已有保险库…", "Open Existing Vault…"), action: nav.chooseVaultFile).keyboardShortcut("o")
                    Button(KakaPage.settings.title) { nav.switchTab(.settings) }.keyboardShortcut(",")
                    Button(KakaPage.lock.title) { nav.go(.lock) }.keyboardShortcut("l")
                }.frame(width: 0, height: 0).clipped().accessibilityHidden(true)
            }
        }
        #endif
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
                    vaultList.navigationSplitViewColumnWidth(min: 290, ideal: 350, max: 480)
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
                    Text(verbatim: KakaBrand.name)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .accessibilityAddTraits(.isHeader)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.vertical, 10)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !nav.hasProAccess { upgrade }
            }
            .frame(minWidth: 170, idealWidth: 210, maxWidth: 280)
            .background {
                KakaTheme.sidebar
                    .overlay {
                        // The native toggle uses the window's light appearance even on this dark column.
                        if windowScheme == .light {
                            LinearGradient(colors: [KakaTheme.violet.opacity(0.55), .clear],
                                           startPoint: .topTrailing, endPoint: UnitPoint(x: 0.62, y: 0.14))
                        }
                    }
                    .ignoresSafeArea()
            }
            // A local scheme keeps the detail and its toolbar on the user's appearance.
            .environment(\.colorScheme, .dark)
        #else
        tabletList
            .tint(KakaTheme.selection)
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
            Section(header: Text(KakaL("工具", "Tools")).foregroundStyle(.white.opacity(0.68))) {
                row(.vault, "lock.shield")
                row(.authenticator, "checkmark.shield")
                row(.generator, "dice")
                row(.transparency, "eye")
            }
            Section(header: Text(KakaL("其他", "Other")).foregroundStyle(.white.opacity(0.68))) {
                Link(destination: KakaBrand.iOSStoreURL) {
                    Label {
                        Text(KakaL("下载 iOS", "Download for iOS"))
                            .foregroundStyle(.white)
                            .lineLimit(2).minimumScaleFactor(0.8)
                    } icon: {
                        Image(systemName: "iphone").foregroundColor(KakaTheme.sidebarIcon)
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("sidebar.ios")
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
        let list = items.tint(KakaTheme.selection)
        if #available(macOS 13, *) {
            list.scrollContentBackground(.hidden)
        } else {
            list
        }
    }

    private var upgrade: some View {
        Button { nav.go(.premium) } label: {
            HStack(spacing: 9) {
                Image(systemName: "crown.fill").font(.title3).foregroundColor(KakaTheme.violet).accessibilityHidden(true)
                Text(KakaL("升级到高级版", "Upgrade to PassLock Pro"))
                    .font(.headline).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.caption.bold()).accessibilityHidden(true)
            }
            .foregroundColor(.white)
            .padding(.horizontal, 12).padding(.vertical, 14)
            .background(KakaTheme.violet.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(KakaTheme.violet.opacity(0.28)))
            .contentShape(Rectangle())
        }
        .buttonStyle(KakaPressStyle(pressedScale: 0.98))
        .padding(12)
        .accessibilityIdentifier("sidebar.upgrade")
    }
    #endif

    private func row(_ item: KakaPage, _ icon: String) -> some View {
        Label {
            Text(item.title)
                #if os(macOS)
                .lineLimit(2)
                .foregroundStyle(.white)
                #else
                .lineLimit(1)
                .foregroundStyle(sidebarInk(for: item))
                #endif
                .minimumScaleFactor(0.8)
        } icon: {
            Image(systemName: icon).symbolRenderingMode(.monochrome)
                #if os(iOS)
                .foregroundStyle(sidebarInk(for: item))
                #else
                .foregroundStyle(nav.section == item ? KakaTheme.onBrand : KakaTheme.sidebarIcon)
                #endif
        }
        .padding(.vertical, 5)
        #if os(macOS)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .background {
            if nav.section == item {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(KakaTheme.selection)
            }
        }
        .background(KakaSidebarSelectionStyle().allowsHitTesting(false).accessibilityHidden(true))
        .contentShape(Rectangle())
        #endif
        .tag(item)
        .accessibilityIdentifier("sidebar." + item.rawValue)
        #if os(iOS)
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

#if os(macOS)
/// Keep List’s selection, keyboard handling and VoiceOver. Only replace the
/// native highlight on this sidebar's own table.
private struct KakaSidebarSelectionStyle: NSViewRepresentable {
    final class KakaMarker: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil, let table = enclosingScrollView?.documentView as? NSTableView else { return }
            table.selectionHighlightStyle = .none
        }
    }

    func makeNSView(context: Context) -> KakaMarker { KakaMarker() }
    func updateNSView(_ view: KakaMarker, context: Context) {}
}
#endif

struct KakaScreen: View {
    @EnvironmentObject private var nav: KakaNavigator
    let route: KakaPage
    let root: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var slideOnly = false
    var column = false
    var hostedDetail = false

    var body: some View {
        if slideOnly {
            scrollBody
        } else if hostedDetail {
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
            page.modifier(KakaOfferToolbar())
        } else if route == .vault {
            page.modifier(KakaVaultToolbar())
        } else {
            page
        }
    }

    private var scrollBody: some View {
        content(route, column: column)
            .frame(maxWidth: column ? 480 : (route.isIntroduction ? 490 : 610), alignment: .leading)
            .padding(.horizontal, column ? 14 : 18)
            .padding(.top, column ? 5 : 13)
            #if os(macOS)
            .padding(.bottom, slideOnly ? 8 : 28)
            #else
            .padding(.bottom, 28)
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
            if route == .premium {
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
                ScrollView { scrollBody }
            }
        }
        .background {
            if route == .lock {
                KakaLockBackdrop()
            } else if hostedDetail && route != .add {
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
        .navigationBarTitleDisplayMode(root && route != .vault && !route.isRecord && !nav.inFlow ? .large : .inline)
        #endif
    }

    @ViewBuilder private func content(_ route: KakaPage, column: Bool) -> some View {
        switch route {
        case .vault,.search,.vaults,.manageVaults,.createVault,.renameVault:
            KakaVaultPages(page: route, column: column)
        case .record,.history,.add,.newItem,.editItem:
            KakaDetailPages(page: route).id(route == .newItem || route == .editItem ? nav.draft.id : nav.selected?.id)
        case .authenticator: KakaAuthenticator()
        case .generator,.health,.weak,.reused,.settings,.privacy,.appearance,.help,.about:
            KakaSecurityPages(page: route)
        case .lock:
            EmptyView()
        case .passwordImport:
            KakaPasswordImport()
        case .premium,.introOffer:
            // The paywall has its own List and never enters the shared ScrollView.
            EmptyView()
        case .welcome,.introFill,.introBackup:
            KakaIntroduction(page: route) {
                guard route == nav.introductionPage else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                    nav.moveIntroduction(by: 1)
                }
            }
        case .terms:
            KakaTerms()
        case .transparency,.thirdParty,.sourceCode,.encryption,.dataPrivacy:
            KakaTransparencyPages(page: route)
        case .migration,.backup,.autofill:
            KakaTransferPages(page: route)
        }
    }
}

