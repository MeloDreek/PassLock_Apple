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
    var thumbnail: Data?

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
        preferredContentSize = NSSize(width: 490, height: 560)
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
            let icons = store.thumbnails(for: snapshot.generation)
            var choices = snapshot.entries.compactMap { entry -> KakaFillChoice? in
                guard var choice = KakaFillChoice(entry: entry, snapshot: snapshot, services: services) else { return nil }
                choice.thumbnail = icons[choice.host]
                return choice
            }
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

    private var accent: Color {
        scheme == .dark ? Color(red: 0.72, green: 0.61, blue: 1) : Color(red: 0.40, green: 0.22, blue: 0.80)
    }

    var body: some View {
        container
            .tint(accent)
    }

    @ViewBuilder private var container: some View {
        #if os(iOS)
        if #available(iOS 16, *) {
            NavigationStack {
                page.toolbar {
                    if #available(iOS 26, *) {
                        ToolbarItem(placement: .navigationBarLeading) { brand }
                            .sharedBackgroundVisibility(.hidden)
                    } else {
                        ToolbarItem(placement: .navigationBarLeading) { brand }
                    }
                    if !configuring {
                        ToolbarItem(placement: .navigationBarTrailing) { closeButton }
                    }
                }
            }
        } else {
            NavigationView {
                page.toolbar {
                    ToolbarItem(placement: .navigationBarLeading) { brand }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        if !configuring { closeButton }
                    }
                }
            }.navigationViewStyle(.stack)
        }
        #else
        VStack(spacing: 0) {
            HStack {
                brand
                Spacer()
                if !configuring { closeButton }
            }
            .padding([.horizontal, .top], 18)
            .padding(.bottom, 14)
            content
        }
        .background(backdrop)
        #endif
    }

    #if os(iOS)
    private var page: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(backdrop)
            .navigationBarTitleDisplayMode(.inline)
    }
    #endif

    private var configuring: Bool {
        if case .configuration = model.phase { return true }
        return false
    }

    private var backdrop: some View {
        LinearGradient(colors: scheme == .dark
                       ? [Color(red: 0.13, green: 0.10, blue: 0.28), Color(red: 0.06, green: 0.06, blue: 0.12)]
                       : [Color(red: 0.94, green: 0.92, blue: 1), Color(red: 0.98, green: 0.98, blue: 1)],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }

    private var brand: some View {
        HStack(spacing: 10) {
            Image("BrandMark")
                .resizable()
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8.5, style: .continuous).strokeBorder(.white.opacity(0.16)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "PassLock")
                    .font(.headline).foregroundStyle(Color.primary)
                if case .ready(_, let services) = model.phase, let host = services.first {
                    Text(verbatim: host).truncationMode(.middle).privacySensitive()
                } else {
                    Text("Password AutoFill")
                }
            }
            .font(.caption)
            .foregroundStyle(Color.primary.opacity(0.72))
            .lineLimit(1)
            .frame(maxWidth: 195, alignment: .leading)
        }
        .fixedSize(horizontal: true, vertical: false)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var closeButton: some View {
        Button(action: cancel) {
            Image(systemName: "xmark")
                .font(.body.weight(.semibold))
                .frame(minWidth: 24, minHeight: 24)
                .contentShape(Circle())
        }
        #if os(macOS)
        .buttonStyle(.plain)
        .background(.secondary.opacity(0.12), in: Circle())
        #endif
        .accessibilityLabel("Cancel")
        .accessibilityIdentifier("autofill.cancel")
        .keyboardShortcut(.cancelAction)
    }

    @ViewBuilder private var content: some View {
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
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        searchableList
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

    @ViewBuilder private var searchableList: some View {
        #if os(iOS)
        list
            .listStyle(.insetGrouped)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search"))
            .textInputAutocapitalization(.never)
            .disableAutocorrection(true)
        #else
        // The extension has no window toolbar. Keep search outside the scrolling list.
        VStack(spacing: 8) {
            KakaFillSearchField(text: $query)
                .frame(maxWidth: .infinity).frame(height: 30)
                .padding(.horizontal, 18)
            list.listStyle(.inset)
        }
        #endif
    }

    private var list: some View {
        let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let matches = terms.isEmpty ? choices : choices.filter { choice in
            terms.allSatisfy { term in
                choice.title.localizedStandardContains(term) || choice.username.localizedStandardContains(term)
                    || choice.hosts.contains { $0.localizedStandardContains(term) }
            }
        }
        return List {
            group("Suggested logins", matches.filter(\.suggested), suggested: true)
            group(services.isEmpty ? "All Items" : "Other", matches.filter { !$0.suggested }, suggested: false)
        }
        .modifier(KakaFillListSurface())
        .overlay {
            if matches.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.largeTitle.weight(.medium))
                        .foregroundStyle(accent)
                    Text("No matches").font(.headline)
                    Text("Try another search in this vault.").font(.subheadline).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .padding()
                .allowsHitTesting(false)
            }
        }
    }

    private func rowColor(_ suggested: Bool) -> Color {
        suggested ? accent.opacity(scheme == .dark ? 0.18 : 0.12)
                  : Color.white.opacity(scheme == .dark ? 0.075 : 0.9)
    }

    #if os(macOS)
    // macOS has no insetGrouped list style. Round the outside edges of each
    // native section while keeping individual rows interactive and lazy.
    private func macBackground(_ suggested: Bool, first: Bool, last: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return shape.fill(rowColor(suggested))
            .overlay(shape.strokeBorder(Color.primary.opacity(0.10)))
            .padding(.top, first ? 0 : -16)
            .padding(.bottom, last ? 0 : -16)
            .clipped()
            .padding(.horizontal, 18)
    }
    #endif

    @ViewBuilder private func group(_ title: LocalizedStringKey, _ rows: [KakaFillChoice],
                                    suggested: Bool) -> some View {
        if !rows.isEmpty {
            let heading = HStack(spacing: 6) {
                if suggested {
                    Image(systemName: "checkmark.shield.fill").accessibilityHidden(true)
                }
                Text(title)
                Text(rows.count, format: .number).monospacedDigit()
            }
            .foregroundStyle(suggested ? accent : Color.secondary)
            .accessibilityElement(children: .combine)
            Section {
                #if os(macOS)
                // Scroll headings with their cards so a pinned, transparent
                // table header can never overlap a login underneath it.
                heading.font(.subheadline.bold())
                    .padding(.top, 8).padding(.bottom, 4)
                    .accessibilityAddTraits(.isHeader)
                    .modifier(KakaInsetSeparator(last: true))
                #endif
                ForEach(rows) { choice in
                    Button {
                        if choice.suggested { choose(choice) } else { pending = choice }
                    } label: {
                        KakaFillRow(choice: choice)
                    }
                    .buttonStyle(.plain)
                    .privacySensitive()
                    #if os(macOS)
                    .modifier(KakaInsetSeparator(last: choice.id == rows.last?.id))
                    .listRowBackground(macBackground(suggested, first: choice.id == rows.first?.id,
                                                     last: choice.id == rows.last?.id))
                    #else
                    .listRowBackground(rowColor(suggested))
                    #endif
                }
            } header: {
                #if os(iOS)
                heading
                #endif
            }
        }
    }
}

#if os(macOS)
private struct KakaInsetSeparator: ViewModifier {
    let last: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 13, *) {
            content.listRowSeparator(.hidden)
                .overlay(alignment: .bottom) {
                    if !last { Divider().padding(.leading, 70).padding(.trailing, 12) }
                }
        } else {
            content
        }
    }
}
#endif

private struct KakaFillListSurface: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 16, macOS 13, *) {
            #if os(iOS)
            content.scrollContentBackground(.hidden).scrollDismissesKeyboard(.interactively)
            #else
            content.scrollContentBackground(.hidden)
            #endif
        } else {
            content
        }
    }
}

private struct KakaFillRow: View {
    let choice: KakaFillChoice
    @ScaledMetric(relativeTo: .body) private var scaledSize: CGFloat = 40
    private var iconSize: CGFloat { min(scaledSize, 48) }

    // Keep the fallback color stable across logins for the same host.
    private var color: Color {
        let palette: [Color] = [.indigo, .blue, .teal, .purple, .pink, .orange]
        let index = choice.host.utf8.reduce(0) { ($0 * 31 + Int($1)) % palette.count }
        return palette[index]
    }

    var body: some View {
        let title = choice.title.isEmpty ? choice.host : choice.title
        HStack(spacing: 12) {
            KakaWebsiteLogo(host: choice.host, thumbnail: choice.thumbnail, size: iconSize) {
                Text(verbatim: String(title.prefix(1)).uppercased())
                    .font(.system(size: iconSize * 0.48, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: iconSize, height: iconSize)
                    .background(
                        LinearGradient(colors: [color, color.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: iconSize * 0.28, style: .continuous)
                    )
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: title).font(.body.weight(.semibold))
                Text(verbatim: choice.username).font(.subheadline).foregroundStyle(Color.primary.opacity(0.9))
                if title.caseInsensitiveCompare(choice.host) != .orderedSame {
                    Text(verbatim: choice.host).font(.caption).foregroundStyle(Color.primary.opacity(0.68))
                }
            }
            .lineLimit(1)
            .truncationMode(.middle)
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        #if os(macOS)
        .padding(.horizontal, 16).padding(.vertical, 10)
        #else
        .padding(.vertical, 5)
        #endif
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

#if os(macOS)
private struct KakaFillSearchField: NSViewRepresentable {
    @Binding var text: String

    func makeNSView(context: Context) -> NSSearchField {
        let search = NSSearchField()
        search.placeholderString = String(localized: "Search")
        search.controlSize = .large
        search.sendsSearchStringImmediately = true
        search.delegate = context.coordinator
        search.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return search
    }

    func updateNSView(_ search: NSSearchField, context: Context) {
        if search.stringValue != text { search.stringValue = text }
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        let text: Binding<String>
        init(text: Binding<String>) { self.text = text }
        func controlTextDidChange(_ notification: Notification) {
            guard let search = notification.object as? NSSearchField else { return }
            text.wrappedValue = search.stringValue
        }
    }
}
#endif
