import SwiftUI

struct KakaTransparencyPages: View {
    let page: KakaPage
    @EnvironmentObject private var nav: KakaNavigator
    private var accent: Color { nav.theme.accent }

    private var imageLoadingNotice: String {
        #if os(macOS)
        return KakaL("此页面从 Apple 加载应用信息和图片，保险库内容留在本机。", "This page loads app information and images from Apple. Your vault stays on this device.")
        #else
        return KakaL("用于加载图片，预览版不下载远程图片。", "For image loading. The preview doesn’t download remote images.")
        #endif
    }

    var body: some View {
        VStack(spacing: 16) {
            switch page {
            case .transparency: overview
            case .sourceCode: source
            case .thirdParty: components
            case .encryption: encryption
            case .dataPrivacy: privacy
            default: EmptyView()
            }
        }
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    private var overview: some View {
        VStack(spacing: 16) {
            VStack(spacing: 13) {
                Button { nav.go(.sourceCode) } label: {
                    VStack(spacing: 8) {
                        KakaSourceArtwork()
                        HStack(spacing: 8) {
                            Text(KakaBrand.sourcePublished ? KakaPage.sourceCode.title : KakaL("开源计划", "Open source"))
                                .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                            Image(systemName: "info.circle").font(.body.weight(.medium)).foregroundColor(accent)
                        }
                        if !KakaBrand.sourcePublished {
                            publicationNote
                        }
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(KakaPressStyle(pressedScale: 0.99))
                .accessibilityIdentifier("transparency.source")
                repository
            }
            .padding(14)
            .background(RadialGradient(colors: [KakaTheme.selection.opacity(0.22), .clear],
                                       center: UnitPoint(x: 0.5, y: 0.16), startRadius: 1, endRadius: 185))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .kakaSurface(22)

            let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 12),
                                count: typeSize.isAccessibilitySize ? 1 : 2)
            LazyVGrid(columns: columns, spacing: 12) {
                topic(.dataPrivacy, "internaldrive.fill", KakaL("本地存储", "On device"), 0x19B492)
                topic(.encryption, "lock.shield.fill", "AES-256-GCM", 0x6184F9)
            }
            KakaPanel {
                KakaRow(KakaPage.thirdParty.title, icon: "shippingbox.fill", color: accent,
                        value: "4") { nav.go(.thirdParty) }
                KakaDivider()
                KakaRow(KakaPage.help.title, icon: "questionmark.bubble.fill", color: accent) { nav.go(.help) }
            }
        }
    }

    private var publicationNote: some View {
        Text(KakaL("GitHub 仓库目前为私有，计划在 3.0 提交审核时公开源码。",
                   "The GitHub repository is private. We plan to publish the code when we submit version 3.0 for review."))
            .font(.subheadline).foregroundColor(KakaTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 390)
    }

    private var repository: some View {
        HStack(spacing: 0) {
            Link(destination: KakaBrand.sourceURL) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Image(systemName: KakaBrand.sourcePublished ? "globe" : "lock.fill")
                        Text(verbatim: "GitHub")
                        Image(systemName: "arrow.up.right").font(.caption2.bold())
                    }
                    .font(.subheadline.weight(.semibold)).foregroundColor(accent)
                    Text(verbatim: KakaBrand.repository)
                        .font(.system(.subheadline, design: .monospaced).weight(.medium))
                        .foregroundColor(KakaTheme.primary)
                        .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                        .environment(\.layoutDirection, .leftToRight)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 14).padding(.vertical, 11).contentShape(Rectangle())
            }
            .accessibilityIdentifier("transparency.github")
            .help(KakaBrand.sourceURL.absoluteString)
            Rectangle().fill(KakaTheme.line).frame(width: 1, height: 28)
            Button {
                nav.toast(KakaClipboard.copy(KakaBrand.sourceURL.absoluteString)
                          ? KakaL("已复制", "Copied") : KakaL("复制失败", "Couldn’t copy"))
            } label: {
                Image(systemName: "doc.on.doc").font(.body.weight(.medium))
                    .foregroundColor(accent).frame(width: 48, height: 48).contentShape(Rectangle())
            }
            .accessibilityIdentifier("transparency.copy")
            .accessibilityLabel(Text(KakaL("复制链接", "Copy link")))
            .help(KakaL("复制链接", "Copy link"))
        }
        .background(accent.opacity(0.095), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func topic(_ route: KakaPage, _ symbol: String, _ subtitle: String, _ color: Int) -> some View {
        Button { nav.go(route) } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Image(systemName: symbol)
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(LinearGradient(colors: [KakaTheme.rgb(color), KakaTheme.rgb(color).opacity(0.77)],
                                                        startPoint: .top, endPoint: .bottom))
                        .shadow(color: KakaTheme.rgb(color).opacity(0.2), radius: 6, y: 3)
                    Spacer()
                    Image(systemName: "chevron.forward").font(.caption.bold()).foregroundColor(KakaTheme.muted)
                }.frame(height: 30).padding(.bottom, 4)
                Text(route.title).font(.headline)
                Text(subtitle).font(.subheadline).foregroundColor(KakaTheme.secondary)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(15).kakaSurface().contentShape(Rectangle())
        }
        .buttonStyle(KakaPressStyle())
        .accessibilityIdentifier("transparency." + route.rawValue)
    }

    @ViewBuilder private var source: some View {
        VStack(spacing: 12) {
            if !KakaBrand.sourcePublished { publicationNote.multilineTextAlignment(.center) }
            repository
        }
        KakaPanel {
            KakaRow(KakaL("本地文件", "Local files"), icon: "doc", color: accent,
                    detail: KakaL("查看登录项、笔记和图片怎样写入 .passlock 文件。", "Follow how logins, notes and photos are written to .passlock files."))
            KakaDivider()
            KakaRow(KakaL("加密与校验", "Encryption and verification"), icon: "lock.shield", color: accent,
                    detail: KakaL("核对加密流程，以及文件损坏时的处理方式。", "Inspect how encryption works and how the app handles damaged files."))
            KakaDivider()
            KakaRow(KakaL("网络请求", "Network requests"), icon: "network", color: accent,
                    detail: KakaL("检查哪些操作会联网，以及对外发送哪些信息。", "Check which actions use the network and what information is sent."))
        }
        KakaAction(KakaL("查看第三方许可证", "View third-party licenses"), icon: "doc.text", primary: false) {
            nav.go(.thirdParty)
        }
        KakaHint(KakaL("公开范围不包括个人资料、私有密钥和签名证书。", "Personal data, private keys and signing certificates stay out of the public repository."))
    }

    @ViewBuilder private var privacy: some View {
        KakaSection(KakaL("你的保险库", "Your vault")) {
            KakaRow(KakaL("保存在本机", "Stored locally"), icon: "internaldrive", color: accent,
                    detail: KakaL("3.0 将密码、笔记和图片保存在本机。新内容不会自动同步到 iCloud。", "Version 3.0 keeps passwords, notes and photos on this device. New items don’t automatically sync to iCloud."))
            KakaDivider()
            KakaRow(KakaL("手动备份", "Manual backups"), icon: "square.and.arrow.up", color: accent,
                    detail: KakaL("你可以导出 .passlock 备份。选用云盘时，文件会交给你选择的服务商。", "You can export a .passlock backup. If you choose cloud storage, the file goes to that provider."))
        }
        KakaSection(KakaL("什么时候会联网？", "When is the network used?")) {
            #if os(macOS)
            KakaRow(KakaPage.downloadIOS.title, icon: "iphone", color: accent, detail: imageLoadingNotice)
            KakaDivider()
            #endif
            KakaRow(KakaL("导入旧版资料", "Importing legacy data"), icon: "icloud.and.arrow.down", color: accent,
                    detail: KakaL("经你确认才读取旧版 iCloud 资料，不修改原件。", "Reading legacy iCloud data requires your confirmation. The originals stay intact."))
            KakaDivider()
            KakaRow(KakaL("购买与恢复", "Purchases and restores"), icon: "bag", color: accent,
                    detail: KakaL("核对购买权益需要联网，无需提交保险库里的账号、密码或图片。", "Verifying purchases requires a connection. It doesn’t require usernames, passwords or photos from your vault."))
        }
        KakaHint(KakaL("卸载可能清除本机资料。请提前导出备份，确认能恢复后再卸载。删除应用不会清除已导出的副本。", "Uninstalling may remove local data. Export a backup and verify that it works first. Copies you’ve exported will remain."))
        KakaPanel {
            KakaRow(KakaL("隐私咨询", "Privacy questions"), icon: "envelope", color: accent, detail: KakaBrand.supportEmail)
        }
    }

    @ViewBuilder private var encryption: some View {
        KakaPanel {
            KakaRow("AES-256-GCM", icon: "lock.shield", color: accent,
                    detail: KakaL("AES 使用 256 位密钥加密内容。打开时，GCM 会校验密文，帮助发现损坏或篡改。", "AES encrypts data with a 256-bit key. When you open it, GCM checks the ciphertext for damage or tampering."))
        }
        KakaSection(KakaL("保护范围", "What this protects")) {
            KakaRow(KakaL("记录与图片", "Records and photos"), icon: "photo.on.rectangle", color: accent,
                    detail: KakaL("项目、备注、历史密码和图片一起加密，文件名在系统中可见。", "Items, notes, password history and photos are encrypted together. The filename remains visible."))
            KakaDivider()
            KakaRow(KakaL("密钥与设备", "Keys and devices"), icon: "key", color: accent,
                    detail: KakaL("应用内置通用密钥。拿到文件的人可以用另一台设备上的本应用打开它。屏幕密码只保护本机界面，请妥善保管文件和备份。", "The app includes a shared key. Anyone with your file can open it in the app on another device. App Lock protects only this device. Keep files and backups private."))
        }
    }

    @ViewBuilder private var components: some View {
        KakaHint(KakaL("以下组件用于主应用。点按组件可离线阅读许可证原文。", "These components are included in the main app. Select one to read its license offline."))
        KakaPanel {
            KakaNotice(name: "SmartCodable", version: "7.0.1", icon: "curlybraces", color: accent,
                       purpose: KakaL("在本机解析旧版记录。", "Parses legacy records locally."),
                       copyright: "Copyright (c) 2023 iAmMccc.")
            KakaDivider()
            KakaNotice(name: "RevenueCat", version: "5.91.0", icon: "bag", color: accent,
                       purpose: KakaL("用于购买和恢复权益，预览版未连接购买服务。", "For purchases and restores. The preview doesn’t connect to the purchase service."),
                       copyright: "Copyright (c) 2024 RevenueCat, Inc.")
            KakaDivider()
            KakaNotice(name: "Kingfisher", version: "8.17.1", icon: "photo", color: accent,
                       purpose: imageLoadingNotice,
                       copyright: "Copyright (c) 2019 Wei Wang")
            KakaDivider()
            KakaNotice(name: "SwiftCSV", version: "0.10.0", icon: "tablecells", color: accent,
                       purpose: KakaL("用于本机解析 CSV，预览版未开放导入。", "For local CSV parsing. Import is unavailable in the preview."),
                       copyright: "Copyright (c) 2014 Naoto Kaneko.\nCopyright (c) 2019 SwiftCSV Contributors.")
        }
    }
}

/// A small code window with branching traces. All geometry is drawn locally.
private struct KakaSourceArtwork: View {
    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                traces
                traces.scaleEffect(x: -1, y: 1)
            }
            .frame(width: 296, height: 100)
            .mask(LinearGradient(colors: [.clear, .black, .black, .clear], startPoint: .leading, endPoint: .trailing))
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            shape.fill(KakaTheme.tint.opacity(0.20))
                .overlay(shape.strokeBorder(KakaTheme.tint.opacity(0.45)))
                .frame(width: 103, height: 75).rotationEffect(.degrees(-12)).offset(x: -3, y: -3)
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle().fill(.white.opacity(0.92 - Double(i) * 0.24)).frame(width: 5, height: 5)
                    }
                    Spacer()
                }.padding(.leading, 11).frame(height: 19)
                Rectangle().fill(.white.opacity(0.24)).frame(height: 1)
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .foregroundColor(.white).shadow(color: .black.opacity(0.14), radius: 2, y: 2)
                    .frame(maxHeight: .infinity)
            }
            .frame(width: 98, height: 76)
            .background(LinearGradient(colors: [KakaTheme.rgb(0xC9B2FF), KakaTheme.rgb(0x8856FE),
                                                 KakaTheme.rgb(0x5425CB)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(shape)
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.78), .white.opacity(0.16)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 1.3))
            .shadow(color: KakaTheme.selection.opacity(0.48), radius: 13, y: 7)
            .rotationEffect(.degrees(5)).offset(x: 3, y: 3)
        }
        .frame(minWidth: 0, maxWidth: .infinity).frame(height: 108)
        .accessibilityHidden(true)
    }

    private var traces: some View {
        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 50))
                path.addLine(to: CGPoint(x: 124, y: 50))
                for side: CGFloat in [-1, 1] {
                    path.move(to: CGPoint(x: 48, y: 50 + side * 28))
                    path.addLine(to: CGPoint(x: 73, y: 50 + side * 28))
                    path.addLine(to: CGPoint(x: 93, y: 50 + side * 8))
                    path.addLine(to: CGPoint(x: 114, y: 50 + side * 8))
                }
            }
            .stroke(KakaTheme.tint.opacity(0.6), style: StrokeStyle(lineWidth: 1.3, lineJoin: .round))
            ForEach([22, 50, 78], id: \.self) { y in
                Circle().fill(KakaTheme.tint).frame(width: 7, height: 7)
                    .position(x: y == 50 ? 28 : 48, y: CGFloat(y))
            }
        }.frame(width: 148, height: 100)
    }
}

private struct KakaNotice: View {
    let name: String
    let version: String
    let icon: String
    let color: Color
    let purpose: String
    let copyright: String
    @State private var expanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            Text(verbatim: "MIT License\n\n" + copyright + "\n\n" + Self.license)
                .font(.footnote).foregroundColor(KakaTheme.secondary)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 10)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                KakaGlyph(icon, color: color, size: 34)
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: name).font(.headline)
                    Text(verbatim: version + "   ·   MIT").font(.caption).foregroundColor(color)
                    Text(purpose).font(.subheadline).foregroundColor(KakaTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }.contentShape(Rectangle()).onTapGesture { expanded.toggle() }
        }.padding(16)
    }

    // All four pinned LICENSE files have identical terms, apart from line wrapping.
    private static let license = """
    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """
}
