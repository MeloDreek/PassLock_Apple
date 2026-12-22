import SwiftUI
import UniformTypeIdentifiers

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
                            .preferredColorScheme(.dark)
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
        .background(KakaTheme.base.ignoresSafeArea())
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.32), value: stage)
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
        .sheet(item: $nav.previewRoute) { route in
            KakaSampleScreen(start: route).preferredColorScheme(.dark)
        }
        .fileImporter(isPresented: $nav.pickingVault,
                      allowedContentTypes: [UTType(filenameExtension: "passlock") ?? .data],
                      onCompletion: nav.handleFile)
        .alert(KakaL("无法打开保险库", "Cannot open vault"),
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

/// Browsing mock screens must never create or rename files in a real vault.
private struct KakaSampleScreen: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var session: KakaNavigator
    init(start: KakaPage) {
        _session = StateObject(wrappedValue: KakaNavigator(start: start))
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(KakaL("页面预览", "Page Gallery")).font(.headline)
                Spacer()
                Button(KakaL("完成", "Done")) { dismiss() }.frame(minHeight: 44)
            }.padding(.horizontal, 18)
            KakaWorkspace().environmentObject(session)
        }
        #if os(macOS)
        .frame(minWidth: 720, idealWidth: 970, minHeight: 560, idealHeight: 740)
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
        KakaWorkspace().environmentObject(session).preferredColorScheme(.dark)
    }
}

private struct KakaStack: View {
    let root: KakaPage
    @Binding var path: [KakaPage]
    var embedded = false

    var body: some View {
        if #available(iOS 16, macOS 13, *) {
            NavigationStack(path: $path) {
                KakaScreen(route: root, root: true)
                    .navigationDestination(for: KakaPage.self) { route in
                        KakaScreen(route: route, root: false)
                    }
            }
        } else {
            KakaLegacyNavigation(root: root, path: $path, embedded: embedded)
        }
    }
}

private struct KakaSplitWorkspace: View {
    @EnvironmentObject private var nav: KakaNavigator
    private var showsItems: Bool { nav.section == .vault && nav.showsSamples }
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
            #endif
    }
    private var record: some View {
        KakaStack(root: nav.selectedRecord, path: nav.stack(for: .vault, skipping: selectedInList ? 2 : 1),
                  embedded: true)
    }
    private var section: some View {
        KakaStack(root: nav.section, path: nav.stack(for: nav.section), embedded: true)
            .id(nav.section)
    }
}

private struct KakaSidebar: View {
    @EnvironmentObject private var nav: KakaNavigator
    var body: some View {
        List(selection: Binding<KakaPage?>(get: { nav.section }, set: { route in
            if let route = route, route != nav.section { nav.switchTab(route) }
        })) {
            #if os(macOS)
            Section(header: Text(KakaL("工具", "Tools"))) {
                row(.vault, "lock.shield.fill")
                row(.authenticator, "checkmark.shield.fill")
                row(.generator, "dice.fill")
                row(.transparency, "eye.fill")
            }
            Section(header: Text(KakaL("其他", "Other"))) {
                Link(destination: KakaBrand.iOSStoreURL) {
                    Label {
                        Text(KakaL("下载 iOS", "Download for iOS"))
                            .lineLimit(2).minimumScaleFactor(0.8)
                    } icon: {
                        Image(systemName: "iphone").foregroundColor(nav.theme.accent)
                    }
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("sidebar.ios")
                row(.settings, "gearshape.fill")
            }
            #else
            Section(header: Text(KakaL("我的资料", "My data"))) {
                row(.vault, "lock.shield.fill")
                row(.authenticator, "checkmark.shield.fill")
                row(.search, "magnifyingglass")
                row(.manageVaults, "folder.fill")
            }
            Section(header: Text(KakaL("工具", "Tools"))) {
                row(.health, "heart.text.square.fill")
                row(.autofill, "keyboard")
                row(.backup, "externaldrive.fill")
            }
            Section(header: Text(KakaL("其他", "Other"))) {
                row(.transparency, "eye.fill")
                row(.settings, "gearshape.fill")
                row(.review, "rectangle.stack")
            }
            #endif
        }
        .listStyle(.sidebar)
        .tint(nav.theme.accent)
        #if os(macOS)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: 10) {
                KakaMark(size: 30)
                Text(verbatim: KakaBrand.name)
                    .font(.system(size: 18, weight: .bold))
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
        #else
        .navigationTitle(KakaBrand.name)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button { nav.go(.lock) } label: {
                Label(KakaL("立即锁定", "Lock now"), systemImage: "lock.fill")
                    .frame(maxWidth: .infinity, minHeight: 42).contentShape(Rectangle())
            }.buttonStyle(.plain).foregroundColor(nav.theme.accent).padding(.bottom, 9)
        }
        #endif
    }

    #if os(macOS)
    private var upgrade: some View {
        Button { nav.go(.premium) } label: {
            HStack(spacing: 9) {
                Image(systemName: "crown.fill").font(.title3).accessibilityHidden(true)
                Text(KakaL("升级到高级版", "Upgrade to PassLock Pro"))
                    .font(.headline).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.caption.bold()).accessibilityHidden(true)
            }
            .foregroundColor(nav.theme.accent)
            .padding(.horizontal, 12).padding(.vertical, 14)
            .background(nav.theme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(nav.theme.accent.opacity(0.25)))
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
                #else
                .lineLimit(1)
                #endif
                .minimumScaleFactor(0.8)
        } icon: {
            Image(systemName: icon).symbolRenderingMode(.monochrome)
                .foregroundColor(nav.section == item ? .white : nav.theme.accent)
        }
        .padding(.vertical, 5)
        .tag(item)
        .accessibilityIdentifier("sidebar." + item.rawValue)
        #if os(iOS)
        .contentShape(Rectangle())
        .onTapGesture { nav.switchTab(item) }
        #endif
    }
}

struct KakaScreen: View {
    @EnvironmentObject private var nav: KakaNavigator
    let route: KakaPage
    let root: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var slideOnly = false
    var column = false

    var body: some View {
        if slideOnly {
            scrollBody
        } else if route == .createVault && nav.creatingFromWelcome {
            page.toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(KakaL("取消", "Cancel")) { nav.creatingFromWelcome = false }
                }
            }
        } else if route.isIntroduction {
            KakaIntroductionPager()
        } else if route == .premium {
            page.toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: nav.home) {
                        Image(systemName: "xmark").frame(minWidth: 28, minHeight: 30)
                    }.accessibilityLabel(Text(KakaL("关闭", "Close")))
                }
            }
        } else if route == .vault {
            page.toolbar {
                #if os(iOS)
                ToolbarItem(placement: .navigationBarLeading) {
                    KakaMark(size: 30)
                }
                #endif
                ToolbarItem(placement: .principal) {
                    Button { nav.go(.vaults) } label: {
                        HStack(spacing: 6) {
                            Text(verbatim: nav.vaultName)
                                .font(.headline).lineLimit(1).truncationMode(.middle)
                            Image(systemName: "chevron.down").font(.caption2.bold())
                        }.frame(maxWidth: 205, minHeight: 36).contentShape(Rectangle())
                    }
                    .accessibilityHint(Text(KakaPage.vaults.title))
                    .accessibilityIdentifier("vault.switch")
                }
                #if os(iOS)
                ToolbarItem(placement: .navigationBarTrailing) { KakaVaultActions() }
                #else
                ToolbarItem(placement: .primaryAction) { KakaVaultActions() }
                #endif
            }
        } else {
            page
        }
    }

    private var scrollBody: some View {
        content(route, column: column)
            .frame(maxWidth: column ? 480 : (route.isIntroduction || route == .premium ? 490 : 610), alignment: .leading)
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

    private var page: some View {
        Group {
            if route.isIntroduction || route == .premium || route == .createVault {
                GeometryReader { viewport in
                    ScrollView {
                        scrollBody.frame(minHeight: max(0, viewport.size.height - 4))
                    }
                }
            } else {
                ScrollView { scrollBody }
            }
        }
        .background(KakaBackdrop(theme: nav.theme))
        .navigationTitle(route == .vault ? "" : route.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(root && route != .vault && !route.isRecord && !nav.inFlow ? .large : .inline)
        #endif
    }

    @ViewBuilder private func content(_ route: KakaPage, column: Bool) -> some View {
        switch route {
        case .vault,.search,.vaults,.manageVaults,.createVault,.renameVault,.empty,.review:
            KakaVaultPages(page: route, column: column)
        case .login,.history,.add,.editLogin,.newLogin,.note,.editNote,.newNote,.photos,.editPhotos,
             .newPhotos,.photoPreview,.photoSource,.delete,.websites,.usernames:
            KakaDetailPages(page: route).id(nav.selected.id)
        case .authenticator: KakaAuthenticator()
        case .generator,.generatorHistory,.health,.weak,.reused,.settings,.privacy,.lock,.pin,
             .appearance,.help,.about,.reminders:
            KakaSecurityPages(page: route)
        case .passwordImport:
            KakaPasswordImport()
        case .premium,.introOffer:
            KakaPaywall(onboarding: route == .introOffer, dismiss: nav.home)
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
        case .migration,.cloud,.migrationReview,.migrationResult,.backup,.export,.importFile,.conflict,
             .backupReminder,.autofill,.provider,.providerLocked,.providerEmpty:
            KakaTransferPages(page: route)
        }
    }
}

