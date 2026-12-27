import SwiftUI
import CoreImage.CIFilterBuiltins
import Kingfisher

struct KakaDownloadIOS: View {
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.locale) private var locale
    @State private var revision = 0
    @State private var listing: KakaStoreListing?
    @State private var failed = false
    @State private var loading = true
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let app = listing {
                header(app)
                if failed { errorMessage }
                if !app.phone.isEmpty || !app.tablet.isEmpty {
                    KakaStoreGallery(phone: app.phone, tablet: app.tablet)
                        .id(app.trackViewUrl)
                }
                if let description = app.description, !description.isEmpty {
                    let collapsible = description.count > 100 || description.components(separatedBy: .newlines).count > 4
                    VStack(alignment: .leading, spacing: 10) {
                        Text(verbatim: description)
                            .lineLimit(collapsible && !expanded ? 4 : nil)
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundColor(KakaTheme.secondary)
                            .textSelection(.enabled)
                        if collapsible {
                            Button(expanded ? KakaL("收起", "Show less") : KakaL("展开", "Show more")) {
                                expanded.toggle()
                            }.foregroundColor(KakaTheme.tint)
                        }
                    }
                    .padding(18).frame(maxWidth: .infinity, alignment: .leading).kakaSurface(16)
                }
            } else if failed {
                VStack(spacing: 18) {
                    errorMessage
                    KakaStoreCode(url: KakaBrand.iOSStoreURL)
                    storeLink(KakaBrand.iOSStoreURL)
                }
                .padding(28).frame(maxWidth: .infinity).kakaSurface(20)
            } else {
                ProgressView(KakaL("正在加载 App Store 信息…", "Loading App Store information…"))
                    .frame(maxWidth: .infinity, minHeight: 220)
            }
        }
        .task(id: locale.identifier + "-\(revision)") {
            loading = true
            failed = false
            do {
                let app = try await KakaStoreListing.load(region: locale.regionCode)
                guard !Task.isCancelled else { return }
                listing = app
                expanded = false
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
            }
            loading = false
        }
    }

    private var errorMessage: some View {
        VStack(spacing: 10) {
            Text(KakaL("暂时无法加载 App Store 信息。", "Couldn’t load App Store information."))
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Button(KakaL("重试", "Try again")) { revision += 1 }
                .buttonStyle(.bordered).accessibilityIdentifier("ios.retry")
        }.frame(maxWidth: .infinity)
    }

    private func header(_ app: KakaStoreListing) -> some View {
        Group {
            if #available(macOS 13, *) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 24) {
                        product(app).frame(minWidth: 310, idealWidth: 310, maxWidth: .infinity)
                        KakaStoreCode(url: app.trackViewUrl).frame(width: 164)
                    }
                    compactHeader(app)
                }
            } else {
                compactHeader(app)
            }
        }
        .padding(22)
        .background(
            RadialGradient(colors: [KakaTheme.selection.opacity(0.20), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 320),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .kakaSurface(20)
    }

    private func compactHeader(_ app: KakaStoreListing) -> some View {
        VStack(spacing: 20) {
            product(app)
            Divider()
            KakaStoreCode(url: app.trackViewUrl)
        }
    }

    private func product(_ app: KakaStoreListing) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 15) {
                if let icon = app.icon {
                    KakaStoreImage(url: icon)
                        .frame(width: 74, height: 74)
                        .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                        .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 7) {
                    Text(verbatim: app.trackName).font(.title.bold())
                        .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    Text(verbatim: [app.artistName, KakaL("版本", "Version") + " " + app.version, app.formattedPrice]
                        .compactMap { $0 }.joined(separator: "  ·  "))
                        .foregroundColor(KakaTheme.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                storeLink(app.trackViewUrl)
                Button {
                    let copied = KakaClipboard.copy(app.trackViewUrl.absoluteString)
                    nav.toast(copied ? KakaL("已复制", "Copied") : KakaL("复制失败", "Couldn’t copy"))
                } label: {
                    actionIcon("link")
                }
                .accessibilityLabel(Text(KakaL("复制链接", "Copy link")))
                .help(KakaL("复制链接", "Copy link"))
                .accessibilityIdentifier("ios.copy")
                Button { revision += 1 } label: {
                    if loading { ProgressView().controlSize(.small).frame(width: 36, height: 36) }
                    else { actionIcon("arrow.clockwise") }
                }
                .disabled(loading)
                .help(KakaL("刷新", "Refresh"))
                .accessibilityLabel(Text(KakaL("刷新", "Refresh")))
                .accessibilityIdentifier("ios.refresh")
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func actionIcon(_ name: String) -> some View {
        Image(systemName: name).font(.headline)
            .foregroundColor(KakaTheme.tint)
            .frame(width: 36, height: 36)
            .background(KakaTheme.tint.opacity(0.14), in: Circle())
            .contentShape(Circle())
    }

    private func storeLink(_ url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 6) {
                Text(KakaL("在 App Store 中查看", "View in App Store"))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Image(systemName: "arrow.up.right").accessibilityHidden(true)
            }
            .font(.headline).foregroundColor(KakaTheme.onBrand)
            .padding(.horizontal, 16).padding(.vertical, 11)
            .background(KakaTheme.brandGradient, in: Capsule())
            .contentShape(Capsule())
        }
        .accessibilityIdentifier("ios.store")
    }
}

private struct KakaStoreCode: View {
    let url: URL
    @State private var code: CGImage?

    var body: some View {
        VStack(spacing: 9) {
            if let code {
                // Long localized storefront URLs need more modules than the short app ID.
                let scale = max(1, 164 / (code.width + 8))
                Image(decorative: code, scale: 1)
                    .resizable().interpolation(.none)
                    .frame(width: CGFloat(code.width * scale), height: CGFloat(code.height * scale))
                    .padding(CGFloat(scale * 4))
                    .background(.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text(KakaL("用 iPhone 或 iPad 扫码下载", "Scan with your iPhone or iPad camera to download."))
                    .font(.subheadline).foregroundColor(KakaTheme.secondary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            } else {
                Color.clear.frame(width: 140, height: 164)
            }
        }
        .task(id: url) {
            let filter = CIFilter.qrCodeGenerator()
            filter.message = Data(url.absoluteString.utf8)
            filter.correctionLevel = "M"
            code = filter.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
        }
    }
}

private struct KakaStoreImage: View {
    let url: URL

    var body: some View {
        KFImage(url)
            .cacheMemoryOnly()
            .cancelOnDisappear(true)
            .retry(maxCount: 1, interval: .seconds(1))
            .placeholder { ProgressView().controlSize(.small) }
            .onFailureView { Image(systemName: "photo").font(.title2).foregroundColor(KakaTheme.secondary) }
            .resizable()
            .scaledToFit()
    }
}

private struct KakaStoreGallery: View {
    let phone: [URL]
    let tablet: [URL]
    @State private var useTablet = false
    @State private var selection: Int?
    private var isTablet: Bool { phone.isEmpty || (useTablet && !tablet.isEmpty) }
    private var images: [URL] { isTablet ? tablet : phone }
    private var title: String { KakaL("应用预览", "App preview") }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                if !phone.isEmpty && !tablet.isEmpty {
                    Picker(title, selection: $useTablet) {
                        Text(verbatim: "iPhone").tag(false)
                        Text(verbatim: "iPad").tag(true)
                    }
                    .labelsHidden().pickerStyle(.segmented).frame(width: 142)
                    .accessibilityIdentifier("ios.device")
                }
            }
            ScrollView(.horizontal) {
                LazyHStack(spacing: 14) {
                    ForEach(Array(images.enumerated()), id: \.element) { index, url in
                        Button { selection = index } label: {
                            KakaStoreImage(url: url)
                                .frame(height: 324)
                                .frame(minWidth: isTablet ? 243 : 182)
                                .background(KakaTheme.tint.opacity(0.06))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(KakaPressStyle(pressedScale: 0.98))
                        .accessibilityLabel(Text(verbatim: "\(title) \(index + 1) / \(images.count)"))
                        .accessibilityIdentifier("ios.preview.\(index)")
                    }
                }.padding(.bottom, 8)
            }.id(isTablet)
        }
        .sheet(isPresented: Binding(get: { selection != nil }, set: { if !$0 { selection = nil } })) {
            if let index = selection, images.indices.contains(index) {
                VStack(spacing: 12) {
                    HStack {
                        Text(verbatim: "\(title)   \(index + 1) / \(images.count)").font(.headline)
                        Spacer()
                        Button { selection = index - 1 } label: { Image(systemName: "chevron.backward") }
                            .disabled(index == 0).keyboardShortcut(.leftArrow, modifiers: [])
                        Button { selection = index + 1 } label: { Image(systemName: "chevron.forward") }
                            .disabled(index == images.count - 1).keyboardShortcut(.rightArrow, modifiers: [])
                        Button { selection = nil } label: {
                            Image(systemName: "xmark.circle.fill").font(.title2)
                        }
                        .accessibilityLabel(Text(KakaL("关闭", "Close")))
                        .buttonStyle(.plain).keyboardShortcut(.cancelAction)
                    }
                    KakaStoreImage(url: images[index])
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: isTablet ? 490 : 360,
                       height: min(720, (NSScreen.main?.visibleFrame.height ?? 700) - 150))
                .padding(18).background(KakaBackdrop()).kakaAppearance()
            }
        }
    }
}
