import SwiftUI
import PassLockKit
import UniformTypeIdentifiers
#if os(iOS)
import PhotosUI
#endif

struct KakaAuthenticatorEditor: View {
    let existing: KakaTOTP?
    let service: KakaAuthenticatorService?
    let finished: () -> Void
    @State private var issuer: String
    @State private var account: String
    @State private var secret = ""
    @State private var algorithm: KakaTOTP.Algorithm = .sha1
    @State private var digits = 6
    @State private var period = 30
    @State private var scanned: KakaTOTP?
    @State private var filePicker = false
    #if os(iOS)
    @State private var camera = false
    @State private var photos = false
    #endif
    @State private var notice: String?
    @State private var work: Task<Void, Never>?

    init(existing: KakaTOTP?, service: KakaAuthenticatorService?, finished: @escaping () -> Void) {
        self.existing = existing
        self.service = service
        self.finished = finished
        _issuer = State(initialValue: existing?.issuer ?? service?.name ?? "")
        _account = State(initialValue: existing?.account ?? "")
    }

    private var manual: Bool { scanned == nil && existing == nil }
    private var add: Bool { existing == nil }
    private var invalidKey: String {
        KakaL("设置密钥无效。请输入 Base32 密钥或扫描 TOTP 二维码。",
              "Invalid setup key. Use a Base32 key or a TOTP QR code.")
    }
    private var scanTitle: String { KakaL("扫描二维码", "Scan QR code") }
    private var fieldTitle: String { KakaL("设置密钥", "Setup key") }

    var body: some View {
        KakaDocumentSheet(title: add ? KakaAuthenticatorText.add : KakaL("编辑", "Edit"),
                          beforeCancel: { secret = "" }) {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: service == nil ? 16 : 12) {
                        if add { importOptions }
                        KakaPanel {
                            field(KakaL("服务", "Service"), $issuer, id: "totp.issuer", optional: true)
                            KakaDivider()
                            field(KakaL("账号名称", "Account name"), $account, id: "totp.account")
                            if manual {
                                KakaDivider()
                                keyField
                            }
                        }
                        if manual { parameters }
                        if let token = existing ?? scanned {
                            Label(summary(token), systemImage: "checkmark.shield.fill")
                                .font(.subheadline.weight(.medium)).foregroundColor(KakaTheme.tint)
                        }
                        KakaHint(KakaAuthenticatorText.storage)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, service == nil ? 18 : 12)
                }
                if let notice {
                    Text(notice).font(.callout).foregroundColor(KakaTheme.red)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal).padding(.vertical, 6)
                        .accessibilityIdentifier("totp.error")
                }
                KakaAction(KakaL("保存", "Save"), icon: "checkmark", action: save)
                    .disabled(incomplete).opacity(incomplete ? 0.48 : 1)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .accessibilityIdentifier("totp.save")
            }
            .background(KakaBackdrop())
            .privacySensitive()
        }
        .disabled(work != nil)
        .interactiveDismissDisabled(work != nil || !secret.isEmpty)
        .overlay { if work != nil { ProgressView().padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)) } }
        .fileImporter(isPresented: $filePicker, allowedContentTypes: [.image]) { result in
            guard case let .success(url) = result else { return }
            readImage {
                try await Task.detached(priority: .userInitiated) { try KakaPhotoReader.read(url).data }.value
            }
        }
        #if os(iOS)
        .sheet(isPresented: $photos) {
            KakaPhotoPicker(limit: 1) { selection in
                photos = false
                guard let photo = selection.first else { return }
                readImage { try await KakaPhotoPicker.read(photo.itemProvider).data }
            }
        }
        .fullScreenCover(isPresented: $camera) {
            ZStack(alignment: .topTrailing) {
                KakaAuthenticatorScanner { result in
                    camera = false
                    if let result {
                        accept(result)
                    } else {
                        notice = KakaL("相机不可用。请在设置中允许使用相机，或选取二维码图片。",
                                      "Camera unavailable. Allow camera access in Settings or choose a QR code image.")
                    }
                }.ignoresSafeArea()
                Image(systemName: "viewfinder").font(.system(size: 220, weight: .ultraLight))
                    .foregroundStyle(.white.opacity(0.8)).shadow(radius: 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).allowsHitTesting(false)
                    .accessibilityHidden(true)
                Button { camera = false } label: {
                    Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .foregroundColor(.white).accessibilityLabel(KakaL("关闭", "Close")).padding()
                KakaPrivacyCover()
            }.preferredColorScheme(.dark)
        }
        #endif
        .onDisappear { work?.cancel() }
    }

    private var incomplete: Bool {
        account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            (manual && secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    @ViewBuilder private var importOptions: some View {
        if scanned == nil {
            if let service {
                HStack(spacing: 13) {
                    KakaServiceLogo(service: service, size: 42)
                    Text(verbatim: String(format: KakaL(
                        "在 %@ 的安全设置中开启双重验证，选择「验证器应用」，再用二维码或设置密钥在这里添加账号。",
                        "In the security settings for %@, turn on two-factor authentication and choose an authenticator app. Then add the QR code or setup key here."
                    ), service.name))
                    .font(.subheadline).foregroundColor(KakaTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 3)
            }
            KakaPanel {
                #if os(iOS)
                KakaRow(scanTitle, icon: "qrcode.viewfinder", color: KakaTheme.tint) { camera = true }
                    .accessibilityIdentifier("totp.scan")
                KakaDivider()
                KakaRow(KakaL("选取二维码图片", "Choose QR code image"), icon: "photo", color: KakaTheme.tint) { photos = true }
                    .accessibilityIdentifier("totp.photo")
                KakaDivider()
                KakaRow(KakaL("从文件中选取", "Choose from Files"), icon: "folder", color: KakaTheme.tint) {
                    filePicker = true
                }.accessibilityIdentifier("totp.file")
                #else
                KakaRow(KakaL("选取二维码图片", "Choose QR code image"), icon: "qrcode", color: KakaTheme.tint) {
                    filePicker = true
                }.accessibilityIdentifier("totp.file")
                #endif
            }
            Text(KakaL("输入设置密钥", "Enter setup key")).font(.headline).padding(.horizontal, 3)
        } else {
            Button {
                scanned = nil
                issuer = service?.name ?? ""
                account = ""
                notice = nil
            } label: {
                Label(KakaL("返回", "Back"), systemImage: "chevron.backward")
            }.buttonStyle(.plain).foregroundColor(KakaTheme.tint)
        }
    }

    private func field(_ title: String, _ binding: Binding<String>, id: String, optional: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption.weight(.medium)).foregroundColor(KakaTheme.secondary)
            TextField(optional ? KakaL("选填", "Optional") : KakaL("必填", "Required"), text: binding)
                .textFieldStyle(.plain).disableAutocorrection(true)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .textContentType(optional ? .organizationName : .nickname)
                #endif
                .accessibilityLabel(title).accessibilityIdentifier(id)
        }.padding(.horizontal, 16).padding(.vertical, 12)
    }

    private var keyField: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(fieldTitle).font(.caption.weight(.medium)).foregroundColor(KakaTheme.secondary)
            SecureField(KakaL("必填", "Required"), text: Binding(get: { secret }, set: { input in
                // Only switch to review when a complete URI is pasted in one step.
                if input.utf8.count > secret.utf8.count + 1, let token = try? KakaTOTP(uri: input) {
                    review(token)
                } else {
                    secret = input
                }
            }))
            .textFieldStyle(.plain).disableAutocorrection(true)
            .textContentType(.oneTimeCode)
            #if os(iOS)
            .keyboardType(.asciiCapable).textInputAutocapitalization(.never)
            #endif
            .accessibilityLabel(fieldTitle).accessibilityIdentifier("totp.secret")
        }.padding(.horizontal, 16).padding(.vertical, 12)
    }

    private func summary(_ value: KakaTOTP) -> String {
        [value.algorithm.rawValue, KakaL("位数", "Digits") + " " + String(value.digits), duration(value.period)]
            .joined(separator: " · ")
    }

    private func duration(_ seconds: Int) -> String {
        Measurement(value: Double(seconds), unit: UnitDuration.seconds)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided))
    }

    private var parameters: some View {
        KakaPanel {
            DisclosureGroup {
                Picker(KakaL("算法", "Algorithm"), selection: $algorithm) {
                    ForEach(KakaTOTP.Algorithm.allCases, id: \.self) { type in
                        Text(verbatim: type.rawValue).tag(type)
                    }
                }
                Picker(KakaL("位数", "Digits"), selection: $digits) {
                    ForEach([6, 8], id: \.self) { value in Text(verbatim: String(value)).tag(value) }
                }
                Picker(KakaL("刷新间隔", "Refresh interval"), selection: $period) {
                    ForEach([30, 60], id: \.self) { value in Text(duration(value)).tag(value) }
                }
            } label: {
                Text(verbatim: "TOTP  ·  " + algorithm.rawValue + "  ·  " + String(digits) + "  ·  " + duration(period))
                    .font(.subheadline.weight(.medium))
            }
            .pickerStyle(.menu)
            .padding(16)
        }
    }

    private func readImage(_ data: @escaping () async throws -> Data) {
        notice = nil
        work = Task {
            defer { work = nil }
            let bytes = try? await data()
            let result = await Task.detached(priority: .userInitiated) { bytes.flatMap(KakaAuthenticatorQR.read) }.value
            guard !Task.isCancelled else { return }
            if let result { accept(result) }
            else {
                notice = KakaL("未找到二维码。请选择一张仅含一个设置二维码的清晰图片。",
                              "No QR code found. Choose a clear image with one setup code.")
            }
        }
    }

    private func accept(_ uri: String) {
        guard let parsed = try? KakaTOTP(uri: uri) else { notice = invalidKey; return }
        review(parsed)
    }

    private func review(_ token: KakaTOTP) {
        issuer = token.issuer.isEmpty ? (service?.name ?? "") : token.issuer
        account = token.account
        secret = ""
        scanned = token
        notice = nil
    }

    private func save() {
        guard work == nil, !incomplete else { return }
        notice = nil
        work = Task {
            defer { work = nil }
            do {
                var token: KakaTOTP
                if var known = existing ?? scanned {
                    known.issuer = issuer.trimmingCharacters(in: .whitespacesAndNewlines)
                    known.account = account.trimmingCharacters(in: .whitespacesAndNewlines)
                    token = known
                } else {
                    token = try KakaTOTP(issuer: issuer, account: account, secret: secret,
                                         algorithm: algorithm, digits: digits, period: period)
                }
                try await KakaAuthenticatorStore.shared.save(token, replacing: existing)
                secret = ""
                finished()
            } catch KakaAuthenticatorStore.Failure.duplicate {
                secret = ""
                notice = KakaL("验证器中已有此账号。", "This account is already in Authenticator.")
            } catch is KakaTOTP.ValidationError {
                notice = invalidKey
            } catch {
                notice = KakaAuthenticatorText.keychain
            }
        }
    }
}
