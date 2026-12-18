import SwiftUI
import CryptoKit

struct KakaTransparencyPages: View {
    let page: KakaPage
    @EnvironmentObject private var nav: KakaNavigator
    private var accent: Color { nav.theme.accent }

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

    @ViewBuilder private var overview: some View {
        VStack(spacing: 9) {
            KakaTrustMark(theme: nav.theme)
            Text(KakaL("密码留在你的设备上", "Your passwords stay on your device"))
                .font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(KakaL("无需注册，离线也能用。由你决定何时备份、把备份存到哪里。", "No account required. Use your vault offline and choose when and where to back it up."))
                .font(.subheadline).foregroundColor(KakaTheme.secondary)
                .frame(maxWidth: 340)
        }.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity).padding(.bottom, 6)

        KakaPanel {
            KakaRow(KakaPage.sourceCode.title, icon: "chevron.left.forwardslash.chevron.right", color: accent,
                    value: KakaL("计划开源", "Planned")) { nav.go(.sourceCode) }
            KakaDivider()
            KakaRow(KakaPage.dataPrivacy.title, icon: "hand.raised.fill", color: KakaTheme.blue,
                    value: KakaL("本地存储", "On device")) { nav.go(.dataPrivacy) }
            KakaDivider()
            KakaRow(KakaPage.encryption.title, icon: "lock.shield.fill", color: KakaTheme.mint,
                    value: "AES-256-GCM") { nav.go(.encryption) }
        }
        KakaPanel {
            KakaRow(KakaPage.thirdParty.title, icon: "shippingbox.fill", color: KakaTheme.amber,
                    value: KakaL("4 个开源库", "4 libraries")) { nav.go(.thirdParty) }
            KakaDivider()
            KakaRow(KakaPage.help.title, icon: "questionmark.circle.fill", color: accent) { nav.go(.help) }
        }
    }

    @ViewBuilder private var source: some View {
        KakaPanel {
            KakaRow(KakaBrand.name + " 3.0", icon: "chevron.left.forwardslash.chevron.right", color: accent,
                    detail: KakaL("计划在 GitHub 开源。仓库和许可证确认后，会在这里公布。", "We plan to publish the source on GitHub. The repository and license will appear here when available."))
        }
        KakaSection(KakaL("开放源码后可以查什么？", "What will you be able to check?")) {
            KakaRow(KakaL("本地文件", "Local files"), icon: "doc.fill", color: KakaTheme.blue,
                    detail: KakaL("查看登录项、笔记和图片怎样写入 .passlock 文件。", "Follow how logins, notes and photos are written to .passlock files."))
            KakaDivider()
            KakaRow(KakaL("加密与校验", "Encryption and verification"), icon: "lock.shield.fill", color: KakaTheme.mint,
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
            KakaRow(KakaL("保存在本机", "Stored locally"), icon: "internaldrive.fill", color: accent,
                    detail: KakaL("3.0 将密码、笔记和图片保存在本机。新内容不会自动同步到 iCloud。", "Version 3.0 keeps passwords, notes and photos on this device. New items don’t automatically sync to iCloud."))
            KakaDivider()
            KakaRow(KakaL("手动备份", "Manual backups"), icon: "square.and.arrow.up", color: KakaTheme.blue,
                    detail: KakaL("你可以导出 .passlock 备份。选用云盘时，文件会交给你选择的服务商。", "You can export a .passlock backup. If you choose cloud storage, the file goes to that provider."))
        }
        KakaSection(KakaL("什么时候会联网？", "When is the network used?")) {
            KakaRow(KakaL("导入旧版资料", "Importing legacy data"), icon: "icloud.and.arrow.down.fill", color: KakaTheme.blue,
                    detail: KakaL("经你确认才读取旧版 iCloud 资料，不修改原件。", "Reading legacy iCloud data requires your confirmation. The originals stay intact."))
            KakaDivider()
            KakaRow(KakaL("购买与恢复", "Purchases and restores"), icon: "bag.fill", color: KakaTheme.amber,
                    detail: KakaL("核对购买权益需要联网，无需提交保险库里的账号、密码或图片。", "Verifying purchases requires a connection. It doesn’t require usernames, passwords or photos from your vault."))
        }
        KakaHint(KakaL("卸载可能清除本机资料。请提前导出备份，确认能恢复后再卸载。删除应用不会清除已导出的副本。", "Uninstalling may remove local data. Export a backup and verify that it works first. Copies you’ve exported will remain."))
        KakaPanel {
            KakaRow(KakaL("隐私咨询", "Privacy questions"), icon: "envelope.fill", color: accent, detail: KakaBrand.supportEmail)
        }
    }

    @ViewBuilder private var encryption: some View {
        KakaPanel {
            KakaRow("AES-256-GCM", icon: "lock.shield.fill", color: accent,
                    detail: KakaL("AES 使用 256 位密钥加密内容。打开时，GCM 会校验密文，帮助发现损坏或篡改。", "AES encrypts data with a 256-bit key. When you open it, GCM checks the ciphertext for damage or tampering."))
        }
        KakaIntegrityDemo()
        KakaSection(KakaL("保护范围", "What this protects")) {
            KakaRow(KakaL("记录与图片", "Records and photos"), icon: "photo.on.rectangle", color: KakaTheme.blue,
                    detail: KakaL("旧版加密记录和图片已支持本机解密校验。3.0 计划为 .passlock 文件沿用该算法。", "The app can decrypt and verify encrypted legacy records and photos locally. Version 3.0 plans to use the same algorithm for .passlock files."))
            KakaDivider()
            KakaRow(KakaL("密钥与设备", "Keys and devices"), icon: "key.fill", color: KakaTheme.amber,
                    detail: KakaL("同时拿到文件和密钥的人可以解密内容。应用锁保护打开应用的过程，请另外妥善保管导出的文件。", "Someone with both the file and its key can decrypt the contents. App lock controls access to the app. Keep exported files safe separately."))
        }
    }

    @ViewBuilder private var components: some View {
        KakaHint(KakaL("以下组件用于主应用。点按组件可离线阅读许可证原文。", "These components are included in the main app. Select one to read its license offline."))
        KakaPanel {
            KakaNotice(name: "SmartCodable", version: "7.0.1", icon: "curlybraces", color: accent,
                       purpose: KakaL("在本机解析旧版记录。", "Parses legacy records locally."),
                       copyright: "Copyright (c) 2023 iAmMccc.")
            KakaDivider()
            KakaNotice(name: "RevenueCat", version: "5.91.0", icon: "bag.fill", color: KakaTheme.amber,
                       purpose: KakaL("用于购买和恢复权益，预览版未连接购买服务。", "For purchases and restores. The preview doesn’t connect to the purchase service."),
                       copyright: "Copyright (c) 2024 RevenueCat, Inc.")
            KakaDivider()
            KakaNotice(name: "Kingfisher", version: "8.17.1", icon: "photo.fill", color: KakaTheme.blue,
                       purpose: KakaL("用于加载图片，预览版不下载远程图片。", "For image loading. The preview doesn’t download remote images."),
                       copyright: "Copyright (c) 2019 Wei Wang")
            KakaDivider()
            KakaNotice(name: "SwiftCSV", version: "0.10.0", icon: "tablecells", color: KakaTheme.mint,
                       purpose: KakaL("用于本机解析 CSV，预览版未开放导入。", "For local CSV parsing. Import is unavailable in the preview."),
                       copyright: "Copyright (c) 2014 Naoto Kaneko.\nCopyright (c) 2019 SwiftCSV Contributors.")
        }
    }
}

private struct KakaTrustMark: View {
    let theme: KakaTheme

    var body: some View {
        ZStack {
            Circle().fill(theme.glow.opacity(0.35)).frame(width: 112, height: 112).blur(radius: 23)
            ForEach(0..<3, id: \.self) { depth in
                Ellipse()
                    .stroke(theme.accent.opacity(0.38 - Double(depth) * 0.09),
                            style: StrokeStyle(lineWidth: 1, dash: depth == 2 ? [2, 5] : []))
                    .frame(width: 157 + CGFloat(depth) * 49, height: 44 + CGFloat(depth) * 17)
                    .offset(y: 33)
            }
            Image(systemName: "shield.fill").font(.system(size: 103))
                .foregroundStyle(theme.action).shadow(color: theme.glow.opacity(0.6), radius: 12, y: 9)
            Image(systemName: "shield.fill").font(.system(size: 91))
                .foregroundStyle(LinearGradient(colors: [theme.glow, KakaTheme.base],
                                                startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(systemName: "checkmark").font(.system(size: 36, weight: .bold))
                .foregroundStyle(theme.action).offset(y: -2)
            ForEach([-1, 1], id: \.self) { sign in
                Circle().fill(theme.accent).frame(width: 6, height: 6)
                    .shadow(color: theme.accent, radius: 5)
                    .offset(x: CGFloat(sign) * 89, y: 33 + CGFloat(sign) * 15)
            }
        }.frame(height: 150).accessibilityHidden(true)
    }
}

/// A tiny synthetic example. The temporary key and encrypted bytes never touch the vault or disk.
private struct KakaIntegrityDemo: View {
    @State private var modified = false

    private struct KakaSample {
        let bytes: Data
        let verified: Bool
    }

    private static let samples: [Bool: KakaSample] = {
        let key = SymmetricKey(size: .bits256)
        let original = Data("PassLock".utf8)
        do {
            let box = try AES.GCM.seal(original, using: key)
            guard try AES.GCM.open(box, using: key) == original else { return [:] }
            var changed = box.ciphertext
            changed[changed.startIndex] ^= 1
            let edited = try AES.GCM.SealedBox(nonce: box.nonce, ciphertext: changed, tag: box.tag)
            do {
                _ = try AES.GCM.open(edited, using: key)
                return [:]
            } catch CryptoKitError.authenticationFailure {
                return [false: KakaSample(bytes: box.ciphertext, verified: true),
                        true: KakaSample(bytes: changed, verified: false)]
            }
        } catch { return [:] }
    }()

    var body: some View {
        KakaSection(KakaL("试试改动密文", "Try changing the ciphertext")) {
            VStack(spacing: 16) {
                Picker(KakaL("示例密文", "Sample ciphertext"), selection: $modified) {
                    Text(KakaL("原始密文", "Original")).tag(false)
                    Text(KakaL("改动 1 字节", "Change 1 byte")).tag(true)
                }.labelsHidden().pickerStyle(.segmented)
                if let sample = Self.samples[modified] {
                    HStack(spacing: 5) {
                        ForEach(Array(sample.bytes.enumerated()), id: \.offset) { offset, byte in
                            let changed = modified && offset == 0
                            Text(verbatim: String(format: "%02X", byte))
                                .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                                .foregroundColor(changed ? KakaTheme.red : KakaTheme.primary)
                                .lineLimit(1).minimumScaleFactor(0.55)
                                .frame(maxWidth: .infinity, minHeight: 35)
                                .background(RoundedRectangle(cornerRadius: 8).fill(
                                    changed ? KakaTheme.red.opacity(0.18) : KakaTheme.line))
                        }
                    }.environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
                    Label(sample.verified ? KakaL("验证通过，可以解密", "Verified and decrypted") :
                            KakaL("验证失败，已拒绝解密", "Verification failed. Decryption blocked."),
                          systemImage: sample.verified ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.headline).foregroundColor(sample.verified ? KakaTheme.mint : KakaTheme.red)
                } else {
                    Text(KakaL("演示暂不可用", "Demo unavailable"))
                }
                KakaHint(KakaL("本机用 Apple CryptoKit 验证示例数据，不会读取你的保险库。", "This demo uses Apple CryptoKit on sample data. It never reads your vault."))
            }.padding(16)
        }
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
