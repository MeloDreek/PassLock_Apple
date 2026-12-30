# PassLock 3.0.0 architecture and product scope

**PassLock manages passwords offline. Users can move their data between iPhone, iPad and Mac by transferring an encrypted `.passlock` file.** Everyday use requires no account. New users can stay on the free tier or upgrade to Pro with an annual subscription or an individual lifetime purchase. Migration and data recovery remain available regardless of purchase status. The only use of the old iCloud store is a read-only import that the user explicitly approves. New passwords, notes, photos, settings and revision history stay local.

Both host apps offer 13 templates and retain support for existing Standalone Password items. Each encrypted local vault stores items, password history and ordered photos. They can export an entire vault, preview an incoming file and import selected items. See [Local files and offline access](Technical-Specification.md#1-local-files-and-offline-access) for the format, supported fields and size limits. System Password AutoFill uses the last explicitly opened vault. The [PassLock 2 importer](../Apps/Shared/LegacyMigration) previews local or cloud records before writing separate vaults. The [GitHub repository](https://github.com/MeloDreek/PassLock_Apple) contains both apps and the shared Swift package.

The [technical specification](Technical-Specification.md) defines the requirements. This document describes product scope and engineering responsibilities. Follow the [refactoring plan](Refactoring-Plan.md) for implementation order and [data migration guide](Data-Migration.md) for source formats, locations, field mappings and verification. The legacy analysis is based on commit `9bd46e1` of the adjacent `PassLock - UIKit` project, version 2.7.0 (24). That snapshot cannot establish every format shipped in earlier releases. The scenarios below describe acceptance targets, with device testing still required.

## 1. Verify two complete workflows first

1. **Upgrade in place.** In a nondefault vault in 2.x, create a local-only login with two password revisions, notes and several photos. Install 3.0.0 over it while offline. Authenticate using the old lock and complete local migration during onboarding. Check the current password, the order of past passwords and every photo. Change the password, restart and unlock. System AutoFill must return only the new password.
2. **Move to another device.** On iPhone, create a fictional item from each of the 13 templates, include a Standalone Password from a test fixture and export the entire vault. On a clean Mac with no iCloud sign-in or source-device keychain, preview the file and open it as a separate vault. Change passwords on both devices, then transfer the Mac export back to iPhone. Verify duplicate, conflict and new item counts. Exercise both **Keep Both** and **Merge**, then repeat in the opposite direction.

These workflows protect local-only items most at risk during an upgrade and test whether a vault is truly portable. Complete a minimal working implementation of both before adding more screens.

### First launch

| What the app finds | User experience | Data protection |
|---|---|---|
| Existing 3.0 vault | iOS opens the last vault used. Mac shows the welcome window and recent files. External files open in a preview. Users can cancel and choose another file. | Open the last fully committed version. Repeating an action must not produce duplicate copies. |
| Legacy files, preferences or App Lock | Show migration guidance automatically. Explain the local sources, required space and estimated workload. Offer to migrate local data now or later. | Hide sensitive content until the old lock has been verified. If the lock is damaged or ownership is uncertain, offer recovery instead of treating the vault as empty. |
| Possible legacy iCloud data | Offer a separate import from legacy iCloud. Explain the read-only scope and ask for confirmation. | Make no CloudKit, attachment or key-value store (KVS) requests before confirmation. Local use continues if the user skips, cancels or goes offline. |
| Fresh device with no legacy traces | The last onboarding page selects the annual plan by default, with a three-day free trial for eligible users. Users can also buy an individual lifetime license or continue for free. Require a named new vault or an existing file before entering the workspace. Keep the legacy iCloud import available in Settings. | Skip automatic cloud checks and account registration. |
| Pending items or photos | Show imported, duplicate, conflicting, missing and failed counts. Let users inspect the reasons, retry or exit safely. | Keep originals and missing references. Commit only verified contents. Never report an unfinished source as empty. |

Legacy users could work offline, opt into upload per item and delete individual cloud copies. A cloud copy must never silently overwrite a local item. Only the host app’s compatibility module may import legacy iCloud data. After verifying ownership, it reads the private database in pages and fetches attachments and the strictly necessary KVS preferences. It stops when finished or canceled. Only the user can start another check. Leave old cloud records untouched, even if both versions remain in use.

## 2. Release scope and acceptance criteria

| Feature | Version 3.0.0 target | Verify |
|---|---|---|
| Vaults and categories | Users name their own vaults. Migrate old vault names, order, pins and selection. Support switching, renaming, filtering by type, favorites and an alphabetical index. | Every vault accepts all 14 stored item types, including older Standalone Password records. Restoring old data requires no prior purchase restoration. |
| Logins | Title, username, multiple websites, notes, multiple photos, reveal and hide, copy, edit, delete, password history and insertion from the generator. | Distinguish current and previous values. Preserve the original order, timestamps, device information, surrounding spaces and Unicode. |
| Secure notes and photos | Note title and body, Private Photos items and captions. Preview, add, remove and reorder photos. Choose from Photos or Files. Offer scanning on supported mobile devices. | Keep original image bytes and source photos intact. Existing attachments always remain retrievable. Follow the plan for new attachment limits. Explain storage and format restrictions in advance. |
| Search | Search the current vault by title, type, list summary and every valid website host. Exclude passwords, history, notes, tokens, sensitive numbers and attachments. | Clear results and decrypted caches when locked. Keep sensitive data out of logs and system search indexes. |
| Authenticator | Scan or import a TOTP setup QR code, or enter the key manually. | Generate codes locally from the host app’s private device keychain. Switching or exporting vaults leaves these accounts on the original device. |
| Password Generator | Random passwords, memorable passwords and numeric PINs. Support length and character rules, regeneration, copy and insertion into the editor. Keep copied and inserted values in the device keychain for up to one month. Let users review and clear them. | Use the system’s secure random source. Display grouping must preserve the underlying value. Keep generator copy history separate from each account’s password revisions. |
| Security Check and reminders | Check current passwords locally for weakness and reuse. Let users filter the vault in place by weak, reused or unflagged passwords, review affected accounts and edit them. Provide optional review reminders. | Count an affected item only once in the total, even if it matches both checks. Reminders must omit account details, titles and passwords. Cancel stale reminders after deletion or a password change. |
| App Lock and privacy | Verify the old lock on upgrade and set up device protection. Use the same ten-key keypad for setup and unlock. Support a six-digit app passcode, Face ID or Touch ID for unlock and reset, manual lock, automatic timeout and timed clipboard clearing. | Keep the iOS app switcher privacy cover. Mac windows keep showing their content on focus loss, then lock together at timeout. Recheck authorization after sleep or system lock. Clear only unchanged clipboard content written by this app. |
| Files and recovery | Export the full encrypted `.passlock` file. Preview before opening separately or importing selected items. Single-item and multi-item export are pending. | Recover offline without the old device’s keychain. Skip duplicates and ask the user about conflicts. Corruption, unknown versions and wrong keys must leave working data intact. |
| Password AutoFill | Separate AuthenticationServices credential provider extensions for iOS/iPadOS and native macOS. Support setup guidance, matching each host in the same login, system suggestions, manual search, verification, selection and cancellation. | Work offline with the host closed. Reject outdated credentials after locking, editing, deletion, import or a vault switch. Never supply a historical password. |
| Appearance | Default to dark mode. Preserve explicit System default, Light mode and Dark mode choices in **Settings → Appearance**. Both apps share a [purple theme](Technical-Specification.md#purple-theme), with an indigo gradient and translucent cards in dark mode. Keep the titanium-black and gold P-shaped key logo, color-coded item icons and metal safe illustration. | Persist overrides across launches. Resume live system changes immediately when selected. App Lock, paywalls and the Mac welcome window stay dark. The Mac sidebar and detail pane use the same selected appearance. Preserve original photo colors. |
| Settings and support | Vault management and export, Security Check, Password Generator, AutoFill, privacy, help, feedback, entitlement status and purchase restoration. | Verify past entitlements. Preserve data access without a store sign-in, offline, after a refund and during transaction verification. Let users retry failed purchases. |
| Localization and accessibility | Configure both host apps and both extensions for the 50 App Store Connect (ASC) locales in the project baseline and keep additional regional variants. Ship translations with each feature. | Cover migration, files, menus, permissions, system extensions, errors and VoiceOver. Never translate or reformat passwords or user content. |

### Navigation and file handling

| Platform | Interaction |
|---|---|
| iPhone, iOS 15.0 and later | Four tabs for Vault, Authenticator, Transparency and Settings. The dice on the left opens Strong Password Generator. The central `.passlock` filename opens Manage Vaults. The plus button on the right presents Add Item. Use Files to open or save a copy of a complete vault. |
| iPad, iPadOS 15.0 and later | Compact layouts use the iPhone tabs. Wide layouts use a sidebar, list and detail column, with Authenticator under My Data. Both layouts use the iPhone vault toolbar. Support hardware keyboards, file selection and Split View. Preserve drafts through layout changes. |
| Native Mac, macOS 12.0 and later | Show a static icon and brand above the sidebar. Tools contains Vault, Authenticator, Password Generator and Transparency. Other contains [Download for iOS](../Apps/macOS/KakaDownloadIOS.swift) and Settings. [Apple Lookup](../Apps/macOS/KakaStoreListing.swift) receives the public app ID and region only when the download page opens or refreshes. Kingfisher loads public artwork from Apple into memory. Only free users see Upgrade to Pro at the bottom. Click the `.passlock` filename to push the vault list or the plus button to present Add Item. Keep two columns. An item opens in place of the list. Use the native navigation stack on macOS 13 and later. The system handles gestures. The back button and ⌘[ return to the previous page. Support Finder, drag and drop, menus, toolbars, preferences and multiple windows. The [menu bar](../Apps/macOS/KakaMacCommands.swift) routes commands to the key window. Use ⌘F for search, ⇧⌘N to create a vault, ⌥⌘N to add an item, ⌘S to save, ⌘O to open and ⌘L to lock. |
| Both extensions | A system controller handles requests. SwiftUI shows only authentication, suggestions, search and selection. If no valid snapshot exists, direct the user to migrate or unlock in the host app first. |

Both apps share the [item entry and detail views](../Apps/Shared/KakaDetailPages.swift). **Add Item** includes 13 color-coded templates grouped by purpose, `.passlock` import and external import sources. The sheet uses a single column of grouped Settings rows with room for multiline template descriptions. Its navigation path is independent of the presenting window. The editor, password generator and import instructions use this same sheet. Open a saved item and choose **Edit** to update it in place. The **Photo Attachments** menu supports Photos and Files. macOS 12 supports files only.

**Transparency** links directly to [MeloDreek/PassLock_Apple](https://github.com/MeloDreek/PassLock_Apple) and lets readers copy its address. The page presents encryption, shared-key limitations, local storage, dependencies and the MIT notices inline. Help & Feedback is in the toolbar. The privacy notice remains available during onboarding. Settings and onboarding share the same Pro plans and benefits.

Under the [StoreKit entitlements](Technical-Specification.md#storekit-and-entitlements), the free tier includes one vault with unlimited logins and secure notes. App Lock, AutoFill, the generator, basic checks, migration, backups and export are free. Pro unlocks all templates, additional vaults, photo attachments and automatic password history. After expiry, users can still edit existing data, change passwords, read retained history and export everything. The hosts share one [purchase service](../Apps/Shared/KakaStore.swift) per process. RevenueCat handles checkout, restoration and Apple Ads attribution. A verified RevenueCat entitlement for this environment or a verified current StoreKit purchase grants access. Cached titles and prices are for display only.

A vault name grants no access to other people. Chrome, Microsoft Edge, Apple Passwords, 1Password and Bitwarden CSV exports use the [local importer](../Packages/PassLockKit/Sources/PassLockKit/KakaCSVImport.swift) and the shared preview and merge flow. The selected provider determines how to validate column names and map each row to a login. External breach checks, passkeys, HOTP, arbitrary documents and SSH templates require separate evaluation. Legacy enums, links and demonstration branches alone do not establish feature completeness.

## 3. The .passlock document

The proposed workflow follows Screenshot Studio’s document model. Freeze the format only after verifying round trips on both platforms.

- **Storage.** Each vault is a single, user-named `.passlock` file. Authenticated encryption covers its content and photos together. Generated password history stays in the host app’s device-only keychain. Recent searches stay in memory for the current vault. Both are excluded from exports. Rebuild system indexes and caches from files. On iOS, keep vaults in the app’s Documents directory and exclude them from system backups. On Mac, users choose where to store the original. Their directory may already use system backups or cloud sync. PassLock initiates no cloud writes for new data.
- **Export.** Both platforms use one document type. Choose the source in **Manage Vaults**. **Backup & Restore** uses the current vault. Verify the selected snapshot and preserve the active vault and recent file order. Include saved items, favorites, notes, ordered photos and password history at the time of export. The user chooses the destination. Future single-item and multi-item exports must show their scope clearly to avoid including unrelated records.
- **Open and import.** Validate external files before preview. For a separate vault, iOS copies the file locally and Mac opens it in place. When importing into an existing vault, filter new items, duplicates and conflicts. Only new items are selected by default. Skip conflicts or keep both copies. A unique match of the same type also allows an explicitly confirmed merge. Recheck the files before committing. See [Item imports and conflict resolution](Technical-Specification.md#item-imports-and-conflict-resolution).
- **Edit and delete.** Validate the draft and on-disk snapshot before atomically replacing the destination. Deleting an item also removes its past passwords and photos. Edits update a Mac file opened in place. Previously exported copies stay unchanged.
- **Transfer.** Saving an export to a personal cloud drive is an explicit user action. Version 3.0.0 has no background transfer or automatic merge. Keep file transfer interfaces, stable IDs, revisions and conflict rules suitable for a future personal drive or NAS. No network service, sync job or upload queue is required now.

### Keys and recovery

The legacy app’s primary code path reconstructs an AES-256-GCM key from fixed material in the app bundle. The legacy screen PIN controls access. The compatibility module must verify the legacy lock and ciphertext separately. Handle unknown origins, uncertain ownership and failed authentication as separate cases.

New files use AES-256-GCM with the same bundled key. No separate master password or cross-device key synchronization is required. **App Lock protects the local interface only.** Anyone who obtains a file can read its entire contents with a compatible copy of the app on another device. Keep originals and backups private. Users may manually save a vault copy to iCloud Drive. PassLock does not sync it automatically.

## 4. Workspace and module boundaries

Keep the current workspace. Use version 3.0.0 for both host apps and both extensions, and advance the build number according to actual store uploads. The proposed structure is shown below.

```text
PassLock.xcworkspace
Apps/iOS/PassLock-iOS.xcodeproj       iPhone, iPad, iOS AutoFill and tests
Apps/macOS/PassLock-macOS.xcodeproj   Native Mac, macOS AutoFill and tests
Packages/PassLockKit/                 Local Swift package shared by the projects
Config/                               Versions, signing, file types and capabilities
Docs/                                 Specifications, migration and acceptance records
```

| Proposed module | Responsibilities |
|---|---|
| VaultDomain | Pure Swift models, stable IDs, revisions, conflicts, password generation and checks. Keep UI, CloudKit and storage implementations separate. |
| VaultSecurity | Authenticated encryption, file validation, local authentication, sessions and locking. Fail explicitly when locked or when the key is missing. |
| VaultFiles | Read and write `.passlock` items and archives. Handle compatibility, staging, atomic commits, import preflight, deduplication and rebuildable indexes. Only the host app may write. |
| LegacyImport | Host app only. Read legacy sandbox files, preferences and authorized cloud data without modifying them. Check ownership, retry incrementally and keep a migration ledger. Keep legacy formats out of new writes. |
| Purchases and entitlements | The host app handles transactions, restoration, past product mappings and offline status. Extensions initiate no purchases or online entitlement checks. |
| CredentialAccess | The host publishes a minimal encrypted snapshot and maintains the system credential index. Extensions have read-only access with separate permissions and access keys. Keep the full vault key out of extensions. |
| SwiftUI features and platform integration | Share forms, state, copy and workflows. Use UIKit and AppKit for system entry points, file grants, drag and drop, windows and extension integration. Keep transaction state separate from data recovery rights. |

**Minimum OS support.** Use `ObservableObject`, `@StateObject`, `@MainActor` and structured concurrency. On iOS 15 and macOS 12, use `NavigationView` or a native split view bridge. Adopt `NavigationStack` and `NavigationSplitView` where available. See [Apple’s SwiftUI navigation migration guide](https://developer.apple.com/documentation/swiftui/migrating-to-new-navigation-types). Avoid core dependencies on SwiftData or other newer-only APIs. Do not carry over the UIKit project, local SDKs or CocoaPods directly. Reconcile old RevenueCat entitlements with store records before choosing a compatibility path.

**Write sequence.** Validate the draft and session → stage and verify the new ciphertext → invalidate affected credentials → atomically commit the file and revision → refresh rebuildable indexes → publish a new credential snapshot. Preserve the previous file and draft if writing fails. Pause affected AutoFill suggestions if snapshot publication fails, then allow rebuilding. Use immutable snapshots and version checks across processes. A host-only actor cannot coordinate them all.

**Before returning credentials.** Index only user-approved domains, usernames and stable identifiers. Tell users which identifiers the system receives. Check the requested service, authorized vault, session and snapshot revision. Match parsed hostnames. When verification requires interaction, return `userInteractionRequired` per [Apple’s credential provider flow](https://developer.apple.com/documentation/authenticationservices/ascredentialproviderviewcontroller/providecredentialwithoutuserinteraction%28for%3A%29-3mo23). The extension must never read legacy caches or cloud data, notes, photos or password history.

## 5. Implementation order and release criteria

Begin with Step 0 of the [refactoring plan](Refactoring-Plan.md). Verify each step before proceeding. Keep reusable tests and reproduction notes.

**Localize each feature as it ships.** Maintain the project’s 50 locales against [App Store Connect’s locale list](https://developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations/) and track additions. Maintain and map app localizations and store metadata separately. Provide context, variable definitions and action consequences in the string catalog and InfoPlist strings. Distinguish app passcodes, login passwords, recovery credentials and vaults. Check placeholders, plurals, dates, numbers, long strings, right-to-left layouts such as Arabic, missing translations and VoiceOver. Never read hidden passwords aloud.

**Review before making the repository public.** The legacy repository contains signing material, code related to the shared key and RSA resources. Check the purpose and exposure of each before bringing over any files. Both Debug and Release host apps bundle the legacy key from a local resource. Keep it out of extensions and public sources. The bundled key is recoverable from the app. Explain how sharing it affects both old and new files. Use independent synthetic keys and fictional data in public tests. Review source, Git history, resources, logs and archives. Exclude administrative entry points, automated feedback reporting and real user data. Rehearse a complete migration and verify the backup risk notice before release.

## 6. Legacy implementation references

Unless stated otherwise, paths are relative to the legacy `PassLock/` directory. The [migration guide](Data-Migration.md) covers ciphertext, containers and fields.

| Legacy behavior | Source locations |
|---|---|
| Phone and split navigation, three item creation paths | `FirstApp/SceneDelegate.swift:25–52`, `Base/Tabbar/iOS/HomeTabbarViewController+UI.swift:16–33` and its neighboring `+Add.swift:15–38`, `Base/Tabbar/macOS/HomeSplitViewController+Add.swift:15–32` |
| Four vaults, offline data and cloud copies | `Business/ProfileModule/Controller/SwitchPassViewController.swift:153–202,247–292`, `Business/PasswordModule/Welcome/WelcomeFirsterViewController+Login.swift:21–60`, `Business/PasswordModule/Cloud/SelectItemsViewController.swift:169–227` |
| Login history and photos | `Business/AddModule/Controller/Password/AddAccountPassViewController+Delegate.swift:75–129`, `Business/AddModule/Controller/Photos/AddPrivateFileViewController.swift:14` and its neighboring `+Document`, `+Library` and `+Scan` files |
| Generator and password checks | `Business/CreaterModule/View/GeneratePassTableCell+Create.swift:69–125`, `Business/CreaterModule/Controller/PassCreaterViewController+Data.swift:64–72`, `Business/PasswordModule/Password/Model/PasswordViewModel.swift:57–157` |
| App Lock, extension and localization | `Business/ProfileModule/Controller/SafetyViewController.swift:33–49`, `PasswordAutoFillExtension/Main/CredentialProviderViewController.swift:45–90` and `AllPasswordListController.swift:56–78` under the legacy repository root, `FirstApp/Localizable.xcstrings` with English source and 17 translated locales |
