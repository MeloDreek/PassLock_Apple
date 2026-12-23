#if os(macOS)
import AppKit
import PassLockKit
import SwiftUI
import UniformTypeIdentifiers

/// Shown before choosing a document. Opening one hands the window to the split workspace.
struct KakaMacWelcome: View {
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @State private var selection: String?
    @FocusState private var listFocused: Bool
    @State private var trashTarget: KakaMacVaultFiles.TrashTarget?
    @State private var actionError: String?

    private static let documentIcon = NSWorkspace.shared.icon(for: UTType(exportedAs: "com.kakainc.passlock.vault", conformingTo: .data))
    private var trashLabel: String { KakaL("移到废纸篓", "Move to Trash") }
    private let ink = KakaTheme.glacier
    private let selectedFill = Color(red: 0.14, green: 0.31, blue: 0.33)
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "3.0.0"
    }

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.width < 730
            let margin: CGFloat = compact ? 16 : min(48, proxy.size.width * 0.04)
            HStack(spacing: margin) {
                startPane(compact: compact)
                    .frame(maxWidth: .infinity)
                recentPane
                    .frame(width: min(proxy.size.width * 0.45, 500))
            }
            .padding(.horizontal, margin)
            .padding(.vertical, min(margin, 28))
            .frame(maxWidth: 1100, maxHeight: 735)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(blueprint.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .navigationTitle(KakaL("欢迎使用", "Welcome"))
        .onAppear {
            selection = nav.recentVaults.first
            listFocused = selection != nil
        }
        .onChange(of: nav.recentVaults) { names in
            if !names.contains(where: { $0 == selection }) { selection = names.first }
        }
        .alert(String(format: KakaL("要将“%@”移到废纸篓吗？", "Move “%@” to the Trash?"),
                      trashTarget?.url.lastPathComponent ?? ""),
               isPresented: Binding(get: { trashTarget != nil }, set: { if !$0 { trashTarget = nil } }),
               presenting: trashTarget) { target in
            Button(KakaL("取消", "Cancel"), role: .cancel) {}
            Button(trashLabel, role: .destructive) {
                perform { try nav.library.moveToTrash(target) }
            }
        } message: { target in
            Text(verbatim: KakaL("保险库文件将被移到废纸篓。", "The vault file will be moved to the Trash.") + "\n" + target.url.path)
        }
        .alert(actionError ?? "", isPresented: Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })) {
            Button(KakaL("知道了", "OK"), role: .cancel) {}
        }
    }

    private func startPane(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            KakaMark(size: compact ? 74 : 100)
                .shadow(color: .black.opacity(0.38), radius: 14, y: 7)
                .padding(.bottom, compact ? 18 : 26)
            Text(verbatim: KakaBrand.name)
                .font(.system(size: compact ? 32 : 45, weight: .bold))
                .lineLimit(1).minimumScaleFactor(0.78)
                .foregroundColor(KakaTheme.primary)
                .accessibilityAddTraits(.isHeader)
            Text(KakaL("管理您的密码和图片附件，使用 AES-256 加密，离线存储。",
                       "Manage your passwords and image attachments offline with AES-256 encryption."))
                .font(.system(size: compact ? 14 : 16))
                .fixedSize(horizontal: false, vertical: true)
                .foregroundColor(KakaTheme.secondary)
                .padding(.top, 8)
            Text(KakaL("版本", "Version") + " " + version)
                .font(.callout).foregroundColor(KakaTheme.muted)
                .padding(.top, 9)

            VStack(spacing: 11) {
                command(KakaL("新建保险库…", "New Vault…"), symbol: "plus.square",
                        shortcut: compact ? nil : "⇧⌘N", action: nav.beginVaultCreation)
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                command(KakaL("打开已有保险库…", "Open Existing Vault…"), symbol: "folder",
                        shortcut: compact ? nil : "⌘O", action: nav.chooseVaultFile)
                    .keyboardShortcut("o")
            }
            .padding(.top, compact ? 30 : 44)
        }
        .frame(maxWidth: 390, alignment: .leading)
    }

    private func command(_ title: String, symbol: String, shortcut: String?,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 18, weight: .medium))
                    .frame(width: 22).foregroundColor(ink)
                Text(title).font(.system(size: 14, weight: .medium))
                    .lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                    .foregroundColor(KakaTheme.primary)
                Spacer(minLength: 0)
                if let shortcut = shortcut {
                    Text(verbatim: shortcut).foregroundColor(KakaTheme.muted).accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(panel(radius: 15))
    }

    private var recentPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(KakaL("最近使用", "Recent"))
                .font(.title2.bold()).foregroundColor(KakaTheme.primary)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 20).padding(.top, 21).padding(.bottom, 17)
            KakaDivider()
            if nav.recentVaults.isEmpty {
                VStack(spacing: 12) {
                    KakaGlyph("clock", color: ink, size: 54)
                    Text(KakaL("暂无最近使用的保险库", "No recent vaults"))
                        .font(.headline)
                    Text(KakaL("新建或打开保险库后，就能在这里再次打开。", "Vaults you create or open will appear here."))
                        .foregroundColor(KakaTheme.secondary)
                        .frame(maxWidth: 235)
                }
                .multilineTextAlignment(.center).padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                recentList
                    .focused($listFocused)
                    .padding(8)
                    .background {
                        Button(KakaL("打开保险库", "Open vault")) {
                            if let name = selection { nav.openVault(name) }
                        }
                        .keyboardShortcut(.defaultAction)
                        .disabled(selection == nil)
                        .frame(width: 0, height: 0).clipped().accessibilityHidden(true)
                    }
            }
        }
        .frame(maxHeight: .infinity)
        .background(panel(radius: 23))
    }

    @ViewBuilder private var recentList: some View {
        let list = List(nav.recentVaults, id: \.self, selection: $selection) { name in
            let location = nav.library.location(name)
            HStack(spacing: 10) {
                Image(nsImage: Self.documentIcon)
                    .resizable().scaledToFit().frame(width: 38, height: 38)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: name).font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KakaTheme.primary)
                    Text(verbatim: location)
                        .font(.callout)
                        .foregroundStyle(Color(white: 0.86))
                }
                .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                Button { nav.openVault(name) } label: {
                    Image(systemName: "arrow.right.circle").font(.system(size: 17))
                        .foregroundStyle(ink)
                        .frame(width: 26, height: 30).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(KakaL("打开保险库", "Open vault") + " " + name))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 9)
            .background(selection == name ? selectedFill : Color.clear,
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
            .help(Text(verbatim: location))
            .simultaneousGesture(TapGesture(count: 2).onEnded { nav.openVault(name) })
            .contextMenu { recentActions(for: name) }
            .tag(name)
        }
        .listStyle(.sidebar)
        .tint(selectedFill)
        if #available(macOS 13, *) {
            list.scrollContentBackground(.hidden)
        } else {
            list
        }
    }

    /// A Control-click can target a different row from the keyboard selection.
    @ViewBuilder private func recentActions(for name: String) -> some View {
        Button {
            perform { try nav.library.showInFinder(name) }
        } label: {
            Label(KakaL("在访达中显示", "Show in Finder"), systemImage: "folder")
        }
        Button {
            nav.library.removeFromRecents(name)
        } label: {
            Label(KakaL("从最近使用中移除", "Remove from Recents"), systemImage: "minus.circle")
        }
        Divider()
        Button(role: .destructive) {
            perform { trashTarget = try nav.library.trashTarget(for: name) }
        } label: {
            Label(trashLabel, systemImage: "trash")
        }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() }
        catch {
            nav.refreshVaults()
            actionError = KakaVaultLibrary.explanation(error)
        }
    }

    private func panel(radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return shape.fill(LinearGradient(
            colors: opaque ? [KakaTheme.surface, KakaTheme.surface] :
                [.white.opacity(0.09), .white.opacity(0.04)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        ))
        .overlay(shape.strokeBorder(Color.white.opacity(0.15), lineWidth: 1))
    }

    /// The document chooser keeps its own cool drafting-grid background.
    private var blueprint: some View {
        let graphite = [Color(red: 0.14, green: 0.14, blue: 0.17),
                        Color(red: 0.09, green: 0.09, blue: 0.11),
                        Color(red: 0.055, green: 0.059, blue: 0.075)]
        let glow = Color(red: 0, green: 0.55, blue: 0.61)
        return ZStack {
            LinearGradient(colors: graphite, startPoint: .top, endPoint: .bottom)
            LinearGradient(colors: [glow.opacity(0.13), .clear],
                           startPoint: .top, endPoint: .center)
            RadialGradient(colors: [glow.opacity(0.27), .clear],
                           center: UnitPoint(x: 0.88, y: -0.07), startRadius: 0, endRadius: 470)
            RadialGradient(colors: [glow.opacity(0.065), .clear],
                           center: UnitPoint(x: 0, y: 0.48), startRadius: 0, endRadius: 410)
            grid
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private var grid: some View {
        Canvas { context, size in
            var grid = Path()
            for x in stride(from: CGFloat.zero, to: size.width, by: 28) {
                grid.move(to: CGPoint(x: x, y: 0))
                grid.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: CGFloat.zero, to: size.height, by: 28) {
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: size.width, y: y))
            }
            let origin = CGPoint(x: size.width * 0.15, y: size.height * 0.21)
            context.stroke(grid, with: .radialGradient(Gradient(colors: [ink.opacity(0.16), .clear]),
                                                        center: origin, startRadius: 0, endRadius: size.width * 0.48),
                           lineWidth: 0.65)
        }
    }
}
#endif
