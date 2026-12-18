import AuthenticationServices
#if os(macOS)
import AppKit
#else
import UIKit
#endif

final class KakaCredentialProviderViewController: ASCredentialProviderViewController {
    override func loadView() {
        #if os(macOS)
        view = NSView(frame: .zero)
        #else
        view = UIView(frame: .zero)
        #endif
    }

    // Until the main app publishes verified credentials, fail closed on every request.
    override func prepareCredentialList(for serviceIdentifiers: [ASCredentialServiceIdentifier]) {
        cancelUnavailableRequest()
    }

    override func provideCredentialWithoutUserInteraction(for credentialIdentity: ASPasswordCredentialIdentity) {
        cancelUnavailableRequest()
    }

    override func prepareInterfaceToProvideCredential(for credentialIdentity: ASPasswordCredentialIdentity) {
        cancelUnavailableRequest()
    }

    @available(iOS 17.0, macOS 14.0, *)
    override func provideCredentialWithoutUserInteraction(for credentialRequest: any ASCredentialRequest) {
        cancelUnavailableRequest()
    }

    @available(iOS 17.0, macOS 14.0, *)
    override func prepareInterfaceToProvideCredential(for credentialRequest: any ASCredentialRequest) {
        cancelUnavailableRequest()
    }

    private func cancelUnavailableRequest() {
        extensionContext.cancelRequest(withError: NSError(
            domain: ASExtensionErrorDomain,
            code: ASExtensionError.failed.rawValue
        ))
    }
}
