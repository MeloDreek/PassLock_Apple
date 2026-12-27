import AuthenticationServices
import KakaAutoFillKit
import LocalAuthentication
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

private extension ASCredentialServiceIdentifier {
    var websiteHost: String? {
        guard type == .domain || type == .URL else { return nil }
        if type == .domain, identifier.contains(where: { "/?#@".contains($0) }) { return nil }
        if type == .URL, !identifier.contains("://") { return nil }
        return KakaFillHost.normalize(identifier)
    }
}

// The picker holds only display metadata. A selection is resolved against the
// latest snapshot, even when the user has kept the picker open for a while.
private struct KakaFillChoice: Identifiable, Sendable {
    let id: String
    let username: String
    let host: String
    let title: String
    let hosts: [String]
    let suggested: Bool

    init?(identity: ASPasswordCredentialIdentity) {
        guard let record = identity.recordIdentifier, let host = identity.serviceIdentifier.websiteHost else { return nil }
        id = record
        username = identity.user
        self.host = host
        title = ""
        hosts = [host]
        suggested = true
    }

    init?(entry: KakaFillEntry, snapshot: KakaFillSnapshot, services: [String]) {
        let match = services.first(where: entry.hosts.contains)
        guard let host = match ?? entry.hosts.first else { return nil }
        id = snapshot.recordIdentifier(for: entry, host: host)
        username = entry.username
        self.host = host
        title = entry.title
        hosts = entry.hosts
        suggested = match != nil
    }
}

private final class KakaFillModel: ObservableObject {
    enum Phase {
        case configuration, busy, locked, unavailable, empty
        case ready([KakaFillChoice], [String])
    }

    @Published var phase = Phase.busy
}

@MainActor
final class KakaCredentialProviderViewController: ASCredentialProviderViewController {
    private enum Request: Sendable {
        case list([String])
        case selected(KakaFillChoice)
    }

    private enum Response: Sendable {
        case list([KakaFillChoice], [String])
        case credential(username: String, password: String)
    }

    private let model = KakaFillModel()
    private var request: Request?
    private var visible = false
    private var challenge: LAContext?
    private var operation: Task<Void, Never>?
    private var authorization: (id: UUID, expiry: Date)?

    override func loadView() {
        let picker = KakaFillPicker(model: model, finishSetup: { [weak self] in
            self?.extensionContext.completeExtensionConfigurationRequest()
        }, cancel: { [weak self] in self?.cancel(.userCanceled) },
                                    retry: { [weak self] in self?.authenticate() },
                                    choose: { [weak self] in self?.choose($0) })
        #if os(macOS)
        let child = NSHostingController(rootView: picker)
        preferredContentSize = NSSize(width: 480, height: 520)
        view = NSView(frame: NSRect(origin: .zero, size: preferredContentSize))
        #else
        let child = UIHostingController(rootView: picker)
        view = UIView(frame: .zero)
        #endif
        addChild(child)
        view.addSubview(child.view)
        child.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            child.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            child.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            child.view.topAnchor.constraint(equalTo: view.topAnchor),
            child.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        #if os(iOS)
        child.didMove(toParent: self)
        NotificationCenter.default.addObserver(self, selector: #selector(suspendRequests),
                                               name: .NSExtensionHostDidEnterBackground, object: nil)
        #else
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(suspendRequests),
                                                         name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        #endif
    }

    #if os(macOS)
    override func viewDidAppear() {
        super.viewDidAppear()
        appeared()
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        disappeared()
    }
    #else
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        appeared()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        disappeared()
    }
    #endif

    override func prepareInterfaceForExtensionConfiguration() {
        // Settings has just enabled PassLock. No vault access or authentication is needed here.
        reset()
        request = nil
        model.phase = .configuration
    }

    override func prepareCredentialList(for serviceIdentifiers: [ASCredentialServiceIdentifier]) {
        begin(.list(serviceIdentifiers.compactMap(\.websiteHost)))
    }

    override func provideCredentialWithoutUserInteraction(for credentialIdentity: ASPasswordCredentialIdentity) {
        cancel(.userInteractionRequired)
    }

    override func prepareInterfaceToProvideCredential(for credentialIdentity: ASPasswordCredentialIdentity) {
        guard let choice = KakaFillChoice(identity: credentialIdentity) else {
            cancel(.credentialIdentityNotFound)
            return
        }
        begin(.selected(choice))
    }

    @available(iOS 17.0, macOS 14.0, *)
    override func provideCredentialWithoutUserInteraction(for credentialRequest: any ASCredentialRequest) {
        cancel(credentialRequest.type == .password ? .userInteractionRequired : .failed)
    }

    @available(iOS 17.0, macOS 14.0, *)
    override func prepareInterfaceToProvideCredential(for credentialRequest: any ASCredentialRequest) {
        guard credentialRequest.type == .password,
              let identity = credentialRequest.credentialIdentity as? ASPasswordCredentialIdentity else {
            cancel(.failed)
            return
        }
        prepareInterfaceToProvideCredential(for: identity)
    }

    private func begin(_ request: Request) {
        reset()
        self.request = request
        if visible { authenticate() }
    }

    private func appeared() {
        visible = true
        authenticate()
    }

    private func disappeared() {
        visible = false
        if case .configuration = model.phase { return }
        reset()
    }

    @objc private func suspendRequests() {
        guard request != nil else { return }
        reset()
        model.phase = .locked
    }

    private func reset() {
        operation?.cancel()
        operation = nil
        challenge?.invalidate()
        challenge = nil
        authorization = nil
        model.phase = .busy
    }

    private func cancel(_ code: ASExtensionError.Code) {
        reset()
        request = nil
        extensionContext.cancelRequest(withError: NSError(domain: ASExtensionErrorDomain, code: code.rawValue))
    }

    private func authenticate() {
        guard visible, let request else { return }
        reset()
        let context = LAContext()
        challenge = context
        operation = Task { [weak self] in
            let marker = await Task.detached(priority: .userInitiated) { try? KakaFillStore().authorizationID() }.value
            guard !Task.isCancelled else { return }
            guard let marker else {
                self?.unavailable(request)
                return
            }
            let reason = String(localized: "Verify your identity to fill passwords.")
            do {
                let success = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
                guard !Task.isCancelled, let self else { return }
                guard success else {
                    self.model.phase = .locked
                    return
                }
                await self.load(request, marker: marker)
            } catch {
                guard !Task.isCancelled else { return }
                if let failure = error as? LAError, [.userCancel, .appCancel, .systemCancel].contains(failure.code) {
                    self?.cancel(.userCanceled)
                } else {
                    self?.model.phase = .locked
                }
            }
        }
    }

    private func unavailable(_ request: Request) {
        switch request {
        case .list: model.phase = .unavailable
        case .selected: cancel(.credentialIdentityNotFound)
        }
    }

    // Keep the decrypted snapshot and the work of building choices off the UI thread.
    private nonisolated static func read(_ request: Request, marker: UUID) -> Response? {
        let store = KakaFillStore()
        guard (try? store.authorizationID()) == marker, let snapshot = try? store.read() else { return nil }
        switch request {
        case .selected(let choice):
            guard let entry = snapshot.resolve(recordIdentifier: choice.id, username: choice.username,
                                               host: choice.host) else { return nil }
            return .credential(username: entry.username, password: entry.password)
        case .list(let services):
            var choices = snapshot.entries.compactMap { KakaFillChoice(entry: $0, snapshot: snapshot, services: services) }
            // Apple orders service identifiers from most to least specific.
            if services.count > 1 {
                choices.sort { (services.firstIndex(of: $0.host) ?? .max) < (services.firstIndex(of: $1.host) ?? .max) }
            }
            return .list(choices, services)
        }
    }

    private func load(_ request: Request, marker: UUID) async {
        let response = await Task.detached(priority: .userInitiated) { Self.read(request, marker: marker) }.value
        guard !Task.isCancelled, visible else { return }
        // A lock or a concurrent publication invalidates the pending interaction,
        // even while the device prompt is on screen or the file is being read.
        guard let response, (try? KakaFillStore().authorizationID()) == marker else {
            unavailable(request)
            return
        }
        switch response {
        case let .credential(username, password):
            reset()
            self.request = nil
            let credential = ASPasswordCredential(user: username, password: password)
            extensionContext.completeRequest(withSelectedCredential: credential, completionHandler: nil)
        case let .list(choices, services):
            guard !choices.isEmpty else {
                model.phase = .empty
                return
            }
            model.phase = .ready(choices, services)
            authorization = (marker, Date().addingTimeInterval(60))
            operation = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                guard !Task.isCancelled else { return }
                self?.suspendRequests()
            }
        }
    }

    private func choose(_ choice: KakaFillChoice) {
        guard case .ready = model.phase else { return }
        guard let authorization, authorization.expiry > Date() else {
            authenticate()
            return
        }
        reset()
        operation = Task { [weak self] in await self?.load(.selected(choice), marker: authorization.id) }
    }
}

private struct KakaFillPicker: View {
    @ObservedObject var model: KakaFillModel
    let finishSetup: () -> Void
    let cancel: () -> Void
    let retry: () -> Void
    let choose: (KakaFillChoice) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let accent = scheme == .dark ? Color(red: 0.70, green: 0.56, blue: 1) : Color(red: 0.45, green: 0.25, blue: 0.84)
        VStack(spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "key.fill")
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                Text("Password AutoFill").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if case .configuration = model.phase {
                    EmptyView()
                } else {
                    Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                }
            }
            .padding([.horizontal, .top])

            switch model.phase {
            case .configuration:
                message(.enabled, "AutoFill is on", "Open your vault in PassLock to refresh AutoFill.")
            case .busy:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .locked:
                message(.locked, "Verify your identity to fill passwords.")
            case .unavailable:
                message(.empty, "No logins to fill", "Open your vault in PassLock to refresh AutoFill.")
            case .empty:
                message(.empty, "No logins to fill", "Save a login with a website, username and password in PassLock.")
            case .ready(let choices, let services):
                KakaLoginList(choices: choices, services: services, accent: accent, choose: choose)
            }
        }
        .background(
            LinearGradient(colors: scheme == .dark
                           ? [Color(red: 0.13, green: 0.10, blue: 0.29), Color(red: 0.06, green: 0.06, blue: 0.12)]
                           : [Color(red: 0.94, green: 0.92, blue: 1), .white],
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea()
        )
        .tint(accent)
    }

    private func message(_ state: KakaFillIllustration.State, _ title: LocalizedStringKey,
                         _ detail: LocalizedStringKey? = nil) -> some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 12) {
                    KakaFillIllustration(state: state)
                    Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    if let detail {
                        Text(detail).foregroundStyle(.secondary)
                    }
                    if case .configuration = model.phase {
                        Button(action: finishSetup) {
                            Text("Done").font(.headline).frame(minWidth: 154, minHeight: 30)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0.43, green: 0.24, blue: 0.93))
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("autofill.setup.done")
                        .padding(.top, 8)
                    } else if state == .locked {
                        Button("Try again", action: retry).buttonStyle(.bordered)
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
                .padding()
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
        }
    }
}

private struct KakaLoginList: View {
    let choices: [KakaFillChoice]
    let services: [String]
    let accent: Color
    let choose: (KakaFillChoice) -> Void
    @State private var query = ""
    @State private var pending: KakaFillChoice?

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = choices.filter { choice in
            term.isEmpty || choice.title.localizedCaseInsensitiveContains(term)
                || choice.username.localizedCaseInsensitiveContains(term)
                || choice.hosts.contains { $0.localizedCaseInsensitiveContains(term) }
        }
        VStack(spacing: 12) {
            if !services.isEmpty {
                Text(verbatim: services.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search", text: $query).textFieldStyle(.plain).disableAutocorrection(true)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel("Clear search")
                }
            }
            .padding(12)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            if matches.isEmpty {
                Text("No matches").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        group("Suggested logins", matches.filter(\.suggested))
                        group(services.isEmpty ? "All Items" : "Other", matches.filter { !$0.suggested })
                    }
                    .padding(.bottom)
                }
            }
        }
        .padding(.horizontal)
        .alert("This login doesn’t match the current site or app. Fill anyway?",
               isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
               presenting: pending) { choice in
            Button("Use this password", role: .destructive) { choose(choice) }
            Button("Cancel", role: .cancel) { }
        } message: { choice in
            Text(verbatim: choice.username + "\n" + choice.host +
                 (services.isEmpty ? "" : "\n→ " + services.joined(separator: " · ")))
        }
    }

    @ViewBuilder
    private func group(_ title: LocalizedStringKey, _ rows: [KakaFillChoice]) -> some View {
        if !rows.isEmpty {
            Text(title).font(.subheadline.weight(.semibold)).padding(.vertical, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(rows) { choice in
                Button {
                    if choice.suggested { choose(choice) } else { pending = choice }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: choice.suggested ? "checkmark.shield.fill" : "globe")
                            .font(.title3).foregroundStyle(accent)
                            .frame(width: 34, height: 34)
                            .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: choice.title.isEmpty ? choice.host : choice.title)
                                .font(.body.weight(.semibold))
                            Text(verbatim: choice.username).font(.subheadline)
                            Text(verbatim: choice.host).font(.caption).foregroundStyle(.secondary)
                        }
                        .lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .privacySensitive()
            }
        }
    }
}
