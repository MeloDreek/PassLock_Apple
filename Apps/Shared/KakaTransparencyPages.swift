import SwiftUI

struct KakaTransparencyHelp: View {
    @EnvironmentObject private var nav: KakaNavigator

    var body: some View {
        Button { nav.go(.help) } label: {
            Label(KakaPage.help.title, systemImage: "questionmark.circle").labelStyle(.iconOnly)
        }
        .help(KakaPage.help.title)
        .accessibilityIdentifier("transparency.help")
    }
}

struct KakaTransparencyPage: View {
    @Environment(\.kakaSpacious) private var spacious
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 32) {
            source
            Divider()
            protection
            Button { nav.go(.dataPrivacy) } label: {
                Label(KakaPage.dataPrivacy.title, systemImage: "hand.raised")
                    .font(.headline).frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .foregroundColor(KakaTheme.tint)
            .accessibilityIdentifier("transparency.privacy")
            Divider()
            KakaComponents()
        }
        .frame(maxWidth: .infinity)
    }

    private var source: some View {
        VStack(spacing: 12) {
            KakaSourceArtwork()
                .scaleEffect(spacious ? 1.3 : 1)
                .padding(.vertical, spacious ? 28 : 0)
            Text(KakaL("开源代码", "Open source"))
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Link(destination: KakaBrand.sourceURL) {
                HStack(spacing: 9) {
                    Text(KakaL("在 GitHub 查看源码", "View the source on GitHub"))
                        .font(.headline)
                    Image(systemName: "arrow.up.right").font(.subheadline.bold())
                }
                .fixedSize(horizontal: false, vertical: true)
                .foregroundColor(.white)
                .padding(.horizontal, 24).padding(.vertical, 11)
                .frame(minHeight: 44)
                .background(KakaTheme.brandGradient, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.24)))
                .shadow(color: KakaTheme.selection.opacity(0.25), radius: 12, y: 6)
                .contentShape(Capsule())
            }
            .buttonStyle(KakaPressStyle())
            .accessibilityIdentifier("transparency.github")
            .help(KakaBrand.sourceURL.absoluteString)

            Button {
                nav.toast(KakaClipboard.copy(KakaBrand.sourceURL.absoluteString)
                          ? KakaL("已复制", "Copied") : KakaL("复制失败", "Couldn’t copy"))
            } label: {
                HStack(spacing: 8) {
                    Text(verbatim: KakaBrand.sourceURL.absoluteString.replacingOccurrences(of: "https://", with: ""))
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundColor(KakaTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "doc.on.doc")
                        .font(.subheadline.weight(.medium)).foregroundColor(KakaTheme.tint)
                }
                .environment(\.layoutDirection, .leftToRight)
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(Text(KakaL("复制链接", "Copy link")))
            .accessibilityValue(Text(verbatim: KakaBrand.sourceURL.absoluteString))
            .accessibilityIdentifier("transparency.copy")
            .help(KakaL("复制链接", "Copy link"))
            .padding(.vertical, -8)
        }
        .multilineTextAlignment(.center)
        .padding(.top, 8)
        .frame(maxWidth: .infinity)
        .background {
            Ellipse().fill(KakaTheme.tint.opacity(0.14))
                .frame(maxWidth: 258, maxHeight: 125).blur(radius: 42).offset(y: -51)
        }
    }

    @ViewBuilder private var protection: some View {
        if #available(iOS 16, macOS 13, *), !typeSize.isAccessibilitySize {
            ViewThatFits(in: .horizontal) {
                VStack(spacing: 24) {
                    HStack(alignment: .top, spacing: 38) {
                        encryption.frame(minWidth: 276, idealWidth: 276, maxWidth: .infinity)
                        storage.frame(minWidth: 276, idealWidth: 276, maxWidth: .infinity)
                    }
                    keyNotice
                }
                .frame(minWidth: 590, idealWidth: 590, maxWidth: .infinity)
                stackedProtection
            }
        } else {
            stackedProtection
        }
    }

    private var stackedProtection: some View {
        VStack(spacing: 16) {
            encryption
            keyNotice
            storage.padding(.top, 14)
        }
    }

    private var encryption: some View {
        VStack(spacing: 10) {
            KakaKeySpaceArt()
            Text(KakaL("加密与密钥", "Encryption & Keys")).font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            Text(KakaL("AES-256-GCM 加密保险库，并在打开时检查内容是否被篡改。",
                       "AES-256-GCM encrypts your vault and checks for tampering."))
                .foregroundColor(KakaTheme.secondary)
        }
        .lineSpacing(3).multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("transparency.encryption")
    }

    private var storage: some View {
        VStack(spacing: 10) {
            KakaStorageArt()
            Text(KakaL("本地存储", "On device")).font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            Text(KakaL("密码、笔记和图片保存在 .passlock 文件里，存放位置和备份时间由您决定。",
                       "Passwords, notes and photos stay in your .passlock file. You choose where to keep it and when to back it up."))
                .foregroundColor(KakaTheme.secondary)
        }
        .lineSpacing(3).multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("transparency.storage")
    }

    private var keyNotice: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "key.fill").font(.title3).foregroundColor(KakaTheme.tint)
                .accessibilityHidden(true)
            Text(KakaL("应用使用通用密钥。拿到文件的人可以用密码卫士打开它。应用锁只保护本机。",
                       "The app uses a shared key. Anyone with your file can open it in PassLock. App Lock only protects this device."))
                .font(.callout).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(KakaTheme.tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityIdentifier("transparency.sharedKey")
    }
}

private struct KakaKeySpaceArt: View {
    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: "2²⁵⁶")
                .accessibilityLabel(Text(verbatim: "2^256"))
                .font(.system(size: 61, weight: .bold, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [KakaTheme.rgb(0x69B8FF), KakaTheme.tint],
                                                startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: KakaTheme.tint.opacity(0.3), radius: 12, y: 4)
                .environment(\.layoutDirection, .leftToRight)
            Text(KakaL("256 位密钥的可能组合", "Possible 256-bit keys"))
                .font(.footnote.weight(.medium)).foregroundColor(KakaTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 110)
        .background {
            // Sixteen columns of sixteen dots echo the key length.
            Canvas { context, size in
                for index in 0..<256 {
                    let x = CGFloat(index % 16) * 15 + 2
                    let y = CGFloat(index / 16) * 7 + 1
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)),
                                 with: .color(KakaTheme.tint.opacity(0.5)))
                }
            }
            .frame(width: 232, height: 110)
            .mask(RadialGradient(colors: [.clear, .black, .clear], center: .center, startRadius: 47, endRadius: 130))
        }
        .accessibilityElement(children: .combine)
    }
}

private struct KakaStorageArt: View {
    private let mint = KakaTheme.rgb(0x45E9CF)
    private let ink = KakaTheme.rgb(0x133B58)

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [mint, KakaTheme.rgb(0x2476BF)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 95, height: 72)
                .rotationEffect(.degrees(-13)).offset(x: -9, y: -5)
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(LinearGradient(colors: [.white, mint], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 53, height: 67)
                .overlay(Image(systemName: "lock.fill").font(.system(size: 19, weight: .semibold)).foregroundColor(ink).offset(y: -5))
                .rotationEffect(.degrees(13)).offset(x: 19, y: -16)
            Capsule()
                .fill(LinearGradient(colors: [KakaTheme.rgb(0x26667C), ink, KakaTheme.rgb(0x071627)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 119, height: 36)
                .overlay(Capsule().strokeBorder(mint.opacity(0.75), lineWidth: 1.3))
                .overlay {
                    HStack {
                        Capsule().fill(mint.opacity(0.55)).frame(width: 39, height: 4)
                        Spacer()
                        Circle().fill(mint).frame(width: 8, height: 8).shadow(color: mint, radius: 4)
                    }.padding(.horizontal, 16)
                }
                .offset(y: 26)
        }
        .shadow(color: mint.opacity(0.2), radius: 10, y: 5)
        .frame(height: 110)
        .accessibilityHidden(true)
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

private struct KakaComponents: View {
    var body: some View {
        VStack(spacing: 18) {
            Text(KakaL("第三方组件", "Third-Party Components"))
                .font(.title2.bold()).multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            KakaPanel {
                component("SmartCodable", "7.0.1", "iAmMccc/SmartCodable", "curlybraces", KakaTheme.tint,
                          KakaL("旧版数据解析", "Legacy data parsing"), "Copyright (c) 2023 iAmMccc.")
                KakaDivider()
                component("RevenueCat", "5.91.0", "RevenueCat/purchases-ios", "bag.fill", .pink,
                          KakaL("购买与恢复", "Purchases and restores"), "Copyright (c) 2024 RevenueCat, Inc.")
                #if os(macOS)
                KakaDivider()
                component("Kingfisher", "8.17.1", "onevcat/Kingfisher", "photo.fill", .blue,
                          KakaL("图片加载", "Image loading"), "Copyright (c) 2019 Wei Wang")
                #endif
                #if os(iOS)
                Group {
                    KakaDivider()
                    component("IQKeyboardManagerSwift", "8.0.3", "hackiftekhar/IQKeyboardManager", "keyboard", .indigo,
                              nil, "Copyright (c) 2013-2023 Iftekhar Qurashi\nCopyright (c) 2024 Mohd Iftekhar Qurashi\nCopyright (c) 2024 hackiftekhar <ideviftekhar@gmail.com>")
                    ForEach(Self.keyboardModules, id: \.name) { module in
                        KakaDivider()
                        component(module.name, module.version, "hackiftekhar/" + module.name)
                    }
                }
                #endif
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: "MIT License").font(.footnote.bold())
                Text(verbatim: Self.license).font(.caption).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .environment(\.layoutDirection, .leftToRight)
            .foregroundColor(KakaTheme.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    #if os(iOS)
    private static let keyboardModules: [(name: String, version: String)] = [
        ("IQKeyboardToolbarManager", "1.1.6"),
        ("IQKeyboardToolbar", "1.1.5"),
        ("IQKeyboardReturnManager", "1.0.6"),
        ("IQKeyboardCore", "1.0.9"),
        ("IQKeyboardNotification", "1.0.7"),
        ("IQTextInputViewNotification", "1.0.9"),
        ("IQTextView", "1.0.5")
    ]
    #endif

    private func component(_ name: String, _ version: String, _ repository: String,
                           _ icon: String? = nil, _ color: Color = KakaTheme.tint,
                           _ purpose: String? = nil, _ copyright: String? = nil) -> some View {
        let url = URL(string: "https://github.com/" + repository)!
        return Link(destination: url) {
            HStack(alignment: .top, spacing: 12) {
                if let icon { KakaGlyph(icon, color: color, size: 36) }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: name).font(icon == nil ? .subheadline : .headline)
                        Spacer(minLength: 0)
                        Text(verbatim: version).font(.footnote.monospacedDigit())
                            .foregroundColor(KakaTheme.secondary)
                        Image(systemName: "arrow.up.right").font(.footnote.bold())
                            .foregroundColor(KakaTheme.tint).accessibilityHidden(true)
                    }
                    if let purpose { Text(purpose).font(.subheadline) }
                    if let copyright {
                        Text(verbatim: copyright).font(.caption).foregroundColor(KakaTheme.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundColor(KakaTheme.primary)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16)
            .padding(.vertical, icon == nil ? 8 : 16)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(KakaPressStyle(pressedScale: 0.99))
        .accessibilityIdentifier("transparency.component." + name)
        .help(url.absoluteString)
    }

    // The components above share the MIT license text.
    private static let license = """
    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """
}

// Onboarding also links to the offline privacy notice before a vault exists.
struct KakaPrivacyNotice: View {
    private let accent = KakaTheme.tint

    var body: some View {
        VStack(spacing: 16) { privacy }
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
            KakaRow(KakaPage.downloadIOS.title, icon: "iphone", color: accent, detail: KakaL("此页面从 Apple 加载应用信息和图片，保险库内容留在本机。", "This page loads app information and images from Apple. Your vault stays on this device."))
            KakaDivider()
            #endif
            KakaRow(KakaWebsiteIconText.title, icon: "globe", color: accent, detail: KakaWebsiteIconText.detail)
            KakaDivider()
            KakaRow(KakaL("导入旧版资料", "Importing legacy data"), icon: "icloud.and.arrow.down", color: accent,
                    detail: KakaL("经你确认才读取旧版 iCloud 资料，不修改原件。", "Reading legacy iCloud data requires your confirmation. The originals stay intact."))
            KakaDivider()
            KakaRow(KakaL("购买与恢复", "Purchases and restores"), icon: "bag", color: accent,
                    detail: KakaL("RevenueCat 核对您的购买权益，并通过 Apple AdServices 统计广告带来的安装次数。我们不会共享您的保险库内容。",
                                  "RevenueCat checks which features your purchases unlock and uses Apple AdServices to count installs from ads. We don’t share the contents of your vault."))
        }
        KakaHint(KakaL("卸载可能清除本机资料。请提前导出备份，确认能恢复后再卸载。删除应用不会清除已导出的副本。", "Uninstalling may remove local data. Export a backup and verify that it works first. Copies you’ve exported will remain."))
        KakaPanel {
            KakaRow(KakaL("隐私咨询", "Privacy questions"), icon: "envelope", color: accent, detail: KakaBrand.supportEmail)
        }
    }
}
