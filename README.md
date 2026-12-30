# PassLock for iPhone, iPad and Mac

PassLock is a password manager that works offline. Keep logins, notes, password history and photos together in a local `.passlock` file. You choose where to store each vault and when to move a copy to another device. No PassLock account is required.

**Version 3.0.0 is in development.** The project license is still under consideration.

> [!IMPORTANT]
> Use fictional data while testing. Both apps bundle the same legacy encryption key. Anyone with a copy of your vault can open it in a compatible build on another device. App Lock protects the interface on your device. It does not add a password to the file. Keep vaults, exports and backups private.

## Screenshots

The Mac vault shows the sidebar and the item list. Select a login to open its details in the same pane.

![PassLock on macOS with a security summary and a list of example logins](Design/PassLock-3/macOS-Vault.png)

<p align="center">
  <img src="Design/PassLock-3/iOS-Vault.png" width="32%" alt="Vault and password checks on iPhone">
  <img src="Design/PassLock-3/iOS-Generator.png" width="32%" alt="Random password generator on iPhone">
  <img src="Design/PassLock-3/iOS-Authenticator.png" width="32%" alt="Authenticator setup on iPhone">
</p>

## What works today

- Create and open local vaults, choose from [13 templates](Apps/Shared/KakaDetailPages.swift), edit older Standalone Password items, add photos, and restore previous passwords.
- Search by title, type, list subtitle or any associated website domain. Filter by category, favorites and [password checks](#security-check). Sort by name, creation date or last change.
- Export an entire vault and [preview an import](Apps/Shared/KakaImportPreview.swift) before opening it separately or merging selected records.
- Generate passwords, set up App Lock and review how PassLock stores data. **Transparency** links to the source on GitHub and explains local storage, encryption and the shared key. The same page lists the third-party components and their license.
- Generate [verification codes](#authenticator) offline on iPhone, iPad and Mac.
- Use [Password AutoFill](#password-autofill) with a verified account from the most recently opened vault.
- Buy an annual subscription or lifetime access through the App Store, or [restore a Pro purchase](#passlock-pro).

**Upgrading from PassLock 2.** Choose **Import from PassLock 2** in Vault or Settings. On an upgrade with local traces and no current vaults, the first launch opens the source chooser. Preview local data offline, or confirm access to the current iCloud account. Select whole vaults or individual items. Each selection is saved in new local files. The originals stay in place. Rerun the import to recover more items. See the [migration guide](Docs/Data-Migration.md) for coverage and outstanding device checks.

### Import passwords from another password manager

PassLock reads CSV exports from [Google Password Manager](https://support.google.com/chrome/answer/13068232), [Microsoft Edge](https://support.microsoft.com/en-us/edge/export-passwords-in-microsoft-edge), [Apple Passwords](https://support.apple.com/guide/passwords/mchl35b12625/mac), [1Password](https://support.1password.com/export/) and [Bitwarden](https://bitwarden.com/help/export-your-data/).

1. Open a vault and choose **Add Item → Import Passwords**. Select the source, check the destination vault and choose the CSV exported by that app.
2. Review the destination and the proposed logins. PassLock selects new logins and skips duplicates and conflicts by default. Choose **Keep both** or, for a unique match, **Merge**. Merging saves the previous password in history.
3. Choose **Import selected items**, check the saved logins, then delete the plaintext CSV when you no longer need it.

PassLock processes the file locally. It imports login names, websites, usernames, passwords and notes. It preserves favorites from 1Password and Bitwarden, skips archived 1Password entries and supports multiple websites in Bitwarden personal and organization exports.

Check the preview for skipped rows and omitted verification codes. Transfer authenticator accounts separately. Keep a copy in the original manager for attachments, tags, folders, custom fields and other data outside the login fields.

## Authenticator

1. In the account's security settings, choose an authenticator app for two-factor authentication. Keep the service's recovery codes somewhere safe.
2. Open **Authenticator**. For your first account, choose a service to see setup instructions and prefill its name. You can also use **Add account** for any compatible service.
3. On iPhone or iPad, scan the setup QR code or select a photo. All platforms accept a QR image from Files or Finder, a Base32 setup key or an `otpauth://totp` URI pasted into the key field.
4. Review the service and account name and save. Tap the current code to copy it, then enter it at the service to finish enrollment. If the code is rejected, check the device clock and the service's algorithm, digit count and interval.

Service search and icons work offline. Availability can depend on your account or organization. Data sourced from [2FA Directory](https://2fa.directory/) by [2factorauth](https://github.com/2factorauth). See [service and icon credits](Apps/Shared/AuthenticatorNotices.txt).

**Device only.** Authenticator accounts stay in the host app’s private device keychain. They remain available when switching vaults and are omitted from vault exports, password suggestions and iCloud sync. Before removing an account or retiring a device, confirm you can sign in another way. Removing an entry from PassLock leaves the service’s two-factor setting unchanged.

This version supports time-based codes (RFC 6238). It does not approve Duo Push requests or import HOTP counters or proprietary transfer codes.

## Password AutoFill

1. Open a vault. Save a **Login** or **Email Account** with a username, a current password and at least one website. Enter `example.com` or paste an HTTP or HTTPS URL. Add each additional hostname, including subdomains, to the same item.
2. In **Settings**, use the switch next to **Password AutoFill** and follow the device prompt. The switch reflects the system’s account suggestion setting. Select the row title to see the selected vault, eligible logins and setup instructions.
3. Choose a system suggestion or open PassLock from the password picker. Verify your identity on the device. A manual selection for a different or unknown site requires confirmation.

Some devices allow manual selection while the system suggestion store is unavailable. If needed, turn on **Keep a copy for manual selection** in PassLock. This opt-in keeps the encrypted local copy even when suggestions are off. To remove it, turn off the option and disable the system provider, then return to PassLock.

**Website icons.** PassLock uses bundled icons first. By default, the app asks each site directly for missing icons. The site can see your IP address. Requests use only the hostname from your saved address and omit the saved path, query and login details. To use only local icons, turn off **Settings → Security & Privacy → Download website icons**. AutoFill always uses local images.

The host gives the system domains, usernames and opaque record identifiers for suggestions. The [provider](Apps/AutoFill/KakaCredentialProviderViewController.swift) can work offline after the host closes. Each request requires device authentication. **Lock Now** pauses filling until you unlock PassLock. An automatic background lock expires any open picker and permits a fresh authenticated request.

The [shared module](Packages/PassLockKit/Sources/KakaAutoFillKit) stores a minimal encrypted copy under `group.sharepassword.PassLock` using a separate device-only key in the data protection Keychain. The two host apps and both extensions need matching AutoFill, App Group and Keychain Sharing entitlements. The extensions do not bundle the vault key or read the UIKit cache. See [the specification](Docs/Technical-Specification.md#6-password-autofill) for limits and device testing.

## Build and run

Open [PassLock.xcworkspace](PassLock.xcworkspace/contents.xcworkspacedata) in Xcode. The workspace was tested with Xcode 27.3. Swift Package Manager resolves the [pinned dependencies](PassLock.xcworkspace/xcshareddata/swiftpm/Package.resolved).

| Shared scheme | Minimum OS | Targets |
| --- | --- | --- |
| `PassLock-iOS` | iOS and iPadOS 15 | SwiftUI app, launch screen and credential provider |
| `PassLock-macOS` | macOS 12 | Native SwiftUI and AppKit app with a split view and credential provider |

Both host apps require a local **32-byte binary key** at `LocalOnly/Legacy-2.7.0/Key/legacy-aes256.key` in Debug and Release. The file is intentionally excluded from Git. For an isolated development build, use a separate test key at that path. Keep it stable while testing. Never overwrite an existing key. A build with a different key cannot open the original app’s vaults. The extensions do not bundle this resource.

Both build configurations use `com.SecretVault.www` and append `.PasswordAutoFillExtension` for the extension. Installing a debug build with those identifiers can replace the existing app. Use a dedicated simulator or override `PRODUCT_BASE_IDENTIFIER` and use separate App Group and Keychain identifiers for isolated UI tests. Earlier `.development` builds have separate containers. Distribution signing, access to legacy containers and upgrades with real accounts still require validation.

### Run the tests

The [Swift package](Packages/PassLockKit/Package.swift) tests run independently of the host apps. From the repository root, run

```sh
swift test --package-path Packages/PassLockKit
```

The self-contained tests use synthetic data and temporary keys. They cover [AutoFill matching and revocation](Packages/PassLockKit/Tests/PassLockKitTests/KakaAutoFillTests.swift), [password checks](Packages/PassLockKit/Tests/PassLockKitTests/KakaPasswordCheckTests.swift), [import decisions and rollback](Packages/PassLockKit/Tests/PassLockKitTests/KakaImportPlanTests.swift), file handling, history and App Lock. Tests requiring private migration fixtures skip automatically when the environment variable is absent. If you have those synthetic fixtures locally, run

```sh
PASSLOCK_FIXTURES="$PWD/LocalOnly/Legacy-2.7.0" swift test --package-path Packages/PassLockKit
```

The [StoreKit tests](Tests/StoreKit/KakaStoreTests.swift) use an isolated iPhone simulator and a local catalog. With Xcode, an iOS 17 or later simulator runtime and the Ruby `xcodeproj` gem installed, run `ruby Tests/StoreKit/run.rb`. Set `DEVICE_TYPE` to an installed simulator device type identifier if the default iPhone 17 Pro is unavailable. No App Store account is needed.

## Using PassLock

### Create a vault

After onboarding, name your first vault or open an existing one. The app adds the `.passlock` extension. You can rename the file from the vault manager.

- **iPhone and iPad** reopen the most recent vault. New vaults live in the app’s Documents folder. Find them in Files under **Browse → On My iPhone / iPad → PassLock**. The app can move valid empty vaults from the earlier 3.0 prototype folder at `Library/Application Support/Vaults`. It preserves both copies if names collide. Save backups outside the app’s folder before uninstalling.
- **Mac** opens the [Welcome window](Apps/Shared/KakaMacWelcome.swift) directly. Choose a location in Finder. The sandbox stores a security-scoped bookmark for subsequent access. Reconnect external drives or reopen a file if its authorization expires. Control-click a recent vault to reveal it in Finder, remove it from Recents or confirm moving it to the Trash. Removing a recent entry leaves the file in place. Vaults in the prototype sandbox remain accessible. On Mac, **Download for iOS** requests the current listing and screenshots from Apple. The request uses the public app ID and region. Vault access works offline.

### Save and edit items

Choose **Add Item** in an empty vault or **+** in the vault toolbar. Select a template and enter a title. Choose **Back** to discard the draft and pick another template. Saving closes the sheet and returns you to the page you started from. To save a password or PIN by itself, choose **Login** and leave the username blank. Existing **Standalone Password** items remain editable. Choose **Private Photos** for one or more related images, such as scans of a contract. The vault stores a copy of each image and leaves the original in place. Every item can include notes. Adding photos requires Pro, with up to 12 photos per item. Each photo may be up to 8 MiB. The complete file, including format overhead, must fit within 64 MiB. Choose photos from Photos or Files. On macOS 12, use the file picker.

Select **Username** or **Email address** to see up to three [frequently used entries](Packages/PassLockKit/Sources/PassLockKit/KakaUsernameSuggestions.swift) from the current vault. Email fields suggest saved addresses, including usernames that look like email addresses. Type to narrow the list, then choose an entry to fill the field. PassLock keeps these suggestions in memory while you edit.

Choose **Add website** to keep several addresses with one item. Choose **Save** or press **⌘S** on Mac. In item details, select a website to open it or use the adjacent button to copy its address. Editing an address preserves its original creation date.

**Compatibility.** Opening a vault from an earlier 3.0 test build leaves the file unchanged. The next successful save upgrades it to [schema 3](Docs/Technical-Specification.md). Update both devices before editing a shared file. Older builds cannot reopen upgraded files. Keep a copy if you need to return to an earlier build.

Open an item and select **Edit** to update its fields or add images. Tap a thumbnail to preview it. Press and hold, then drag it onto another thumbnail to change its position. Use the small × in the upper-right corner to remove an image from the draft. Save to keep the changes. Pro automatically records [password history](Apps/Shared/KakaDetailPages.swift) for logins, standalone passwords, Wi-Fi networks, email accounts and servers. Each password version records when it first became active and, once replaced or cleared, when it stopped being active. Older files may only have the replacement date. Editing metadata or photos leaves history untouched. Restoring a revision saves the current password if it differs and is nonempty. It changes the local record only. Change the password with the service separately.

Deleting an item removes its history and photos from the current file. Older backups retain their original contents.

### Search and favorites

Use the search field above the iPhone list or in the Mac toolbar (⌘F). Focus the empty field to repeat a recent search. PassLock remembers the last eight searches you submitted or used to open an item. These stay in memory until you clear them, lock the app or switch vaults. Use the item’s context menu to change its favorite status or copy its password.

### Security Check

An orange triangle marks a weak password. Blue loop arrows mark a reused password. A login can show both warnings. Select the row to open its details.

Select a slice of the [pie chart](Apps/Shared/KakaSecurityFilters.swift) or its label to filter the entire vault. This clears any category or favorites restriction. Select the same filter again, select the result heading or tap an empty part of the list to return to all items.

| Filter | What it shows |
| --- | --- |
| Weak | Fewer than 12 characters or fewer than four distinct characters |
| Reused | The same password appears in multiple items in this vault, even across categories |
| No flags | Neither of these two checks found a problem |
| Weak & reused | Both checks flagged the password. This slice appears only when there is an overlap |

The [local scanner](Packages/PassLockKit/Sources/PassLockKit/KakaPasswordCheck.swift) compares exact UTF-8 bytes for reuse. It excludes empty fields and password history. Each password occupies one slice. The Weak and Reused filters each include items that meet both criteria. Open **Security Check** to see the number of distinct affected items in the whole vault. These checks do not query breach databases or guarantee password strength.

### Export, import and merge

1. Select the filename in the toolbar or open **Settings → Manage Vaults**. Select a row to switch vaults, the pencil to rename or pin one, or **+** to create a vault. To export without switching, choose the source under **Backups & New Devices**. Select **Back Up a Copy to iCloud** and choose a private folder in iCloud Drive in the system save panel. You can also choose another location. Check that the file appears on your other device before removing the original. The Mac menu bar and the wide iPad sidebar also offer **Backup & Restore** for the current vault. The export contains all saved records, history and photos at that time. Export again after changes.
2. Open the file from Files, Finder or **Open Existing Vault**. To import into the current vault, choose **+** and select **Import from .passlock** under **Import Passwords**. Changing the destination recalculates matches and clears previous decisions.
3. Review new items, conflicts and duplicates. New items start selected. Exact duplicates are skipped. Conflicts start skipped. Keep both copies or merge when one matching record of the same type exists.
4. Confirm any merges. Nonempty incoming fields take precedence. Notes, photos and password histories from both records are preserved. A replaced local password goes into history. Only the destination changes.

Opening a vault separately preserves its contents. On iOS and iPadOS, the app copies the external file into local storage. A byte-identical file with the same name can be reused. A different file with the same name cannot overwrite it. Mac opens the selected file in place. If another window or tool changes the file, reopen it before saving.

### App Lock

Use the [six-digit keypad](Apps/Shared/KakaLockScreen.swift) after vault creation or enable App Lock in **Settings → Security & Privacy**. One passcode covers all windows and vaults on the device. The default delay is five minutes after leaving the app. Other options include immediately, 10 minutes, 30 minutes, one hour and never. Cold starts and manual locking still require authentication when set to never.

If enabled in advance, Face ID or Touch ID can authorize a passcode reset while the original biometric enrollment remains valid. On Mac, an inactive window stays visible until the timeout. Press **⌘L** to lock immediately. iPhone and iPad cover the content in the app switcher.

The [local preference store](Packages/PassLockKit/Sources/PassLockKit/KakaAppLockDefaults.swift) keeps a salted verifier in UserDefaults in both configurations. Users with an earlier 3.0 Keychain-based lock may see a one-time migration prompt. They must still authenticate after migration. The app does not read the old UIKit lock, credentials or iCloud data at launch.

### Appearance and navigation

Compact layouts have four tabs. The vault’s dice button opens the [password generator](Apps/Shared/KakaGenerator.swift). Choose Random, Memorable or PIN. Numbers and symbols use different colors. Copying a password or inserting it in an item preserves the exact characters across line breaks.

**Recently generated** lists only passwords you copied or used in the editor. PassLock masks them by default and keeps them in the device keychain for up to one month from their last use. You can clear the list at any time. Vault backups and AutoFill exclude this list.

Wide iPads and Macs use [native split views](Apps/Shared/KakaWorkspace.swift). Select the vault filename to manage vaults. On Mac, use the system back button or **⌘[** to return to the list. macOS handles navigation gestures.

On Mac, click a vault’s full path to select its file in Finder without switching vaults. The Mac menu bar acts on the current window. The File menu also offers Show in Finder and Backup & Restore.

| Action | Shortcut |
| --- | --- |
| New vault / Open vault / Manage vaults | ⇧⌘N / ⌘O / ⌥⌘O |
| Add item / Save | ⌥⌘N / ⌘S |
| Search / Settings | ⌘F / ⌘, |
| Vault / Authenticator / Password Generator / Security Check | ⌘1 / ⌘2 / ⌘3 / ⌘4 |
| Lock now or set up App Lock | ⌘L |

[Appearance](Docs/Technical-Specification.md#purple-theme) starts in dark mode. Select Light mode or System default in Settings to change it across all windows on this device. The Mac sidebar, vault, details and toolbar follow the selected appearance. App Lock and the Mac welcome window stay dark. Onboarding uses the PassLock gradient. The Pro sheet starts dark and has its own light and dark switch.

### PassLock Pro

The free plan includes one vault with unlimited logins and secure notes. Pro unlocks all 13 templates, photo attachments, additional vaults and automatic password history. If Pro expires, you can still open and edit existing vaults, change passwords, restore saved revisions and export everything. Existing photos and history stay in place.

The final onboarding page shows an annual offer. If StoreKit confirms an eligible free trial, the page shows how long it lasts and the renewal price. Otherwise it shows the annual rate and **Get started** to open the App Store purchase flow. Close the offer with **×** to continue for free in either case. **Get lifetime access** opens the [Pro sheet](Apps/Shared/KakaPaywall.swift) with the discounted individual lifetime plan selected. You can also open it from **Settings → Explore Pro**. When Family Sharing is available, use the link below the plans to switch between individual and family lifetime prices. All benefit descriptions start expanded.

Both apps use [StoreKit](Apps/Shared/KakaStore.swift) for localized product names, prices, purchases and restoration. Use **Restore purchases** with the original Apple Account. To recover vault contents, [import a backup](Apps/Shared/KakaImportPreview.swift).

## Project layout and compatibility

- [Shared UI](Apps/Shared/KakaPassLockApp.swift) contains the app entry point. Project-owned Swift types and source files use the `Kaka` prefix. The Swift package manifest keeps its required name, `Package.swift`.
- [PassLockKit](Packages/PassLockKit/Sources/PassLockKit) contains the [file store](Packages/PassLockKit/Sources/PassLockKit/KakaVaultStore.swift), [AES-256-GCM archive](Packages/PassLockKit/Sources/PassLockKit/KakaVaultArchive.swift), import logic and legacy reader. The filename, format version, vault identifier and length remain visible. Saving the first item upgrades an older 3.0 empty vault while preserving its UUID.
- [KakaVaultKey](Apps/Shared/KakaVaultKey.swift) rejects a missing or invalid key. The [host adapters and preview](Apps/Shared/LegacyMigration) call the [isolated migration code](Packages/PassLockKit/Sources/PassLockKit/LegacyMigration). The credential provider has no cloud entitlement. Verify [legacy Documents paths](Docs/Data-Migration.md) before release because iOS file sharing exposes the entire Documents directory.
- The main apps link RevenueCat 5.91.0, Kingfisher 8.17.1 and SwiftCSV 0.10.0. The iOS app also links IQKeyboardManagerSwift 8.0.3 and IQKeyboardToolbarManager 1.1.6. The shared package uses SmartCodable 7.0.1. Neither credential extension links these dependencies. Each host starts a StoreKit transaction listener at launch. RevenueCat remains uninitialized.
- The apps and AutoFill extensions share a [string catalog](Apps/Shared/Localizable.xcstrings) covering 55 language and region variants. The [localized app name](Apps/Shared/InfoPlist.xcstrings) is 密码卫士 in Simplified Chinese and PassLock elsewhere. Store metadata is maintained separately.

## Documentation and support

[Architecture](Docs/Architecture.md) · [Technical specification](Docs/Technical-Specification.md) · [Migration guide](Docs/Data-Migration.md)

Open **Settings → Help & Feedback** for answers about AutoFill, App Lock, backups, authenticator accounts and older iCloud data. On Mac, all answers appear in a single list. Choose any question to collapse or expand its answer. You can also draft a message or copy [support@kakainc.com](mailto:support@kakainc.com). Leave out passwords, verification codes, setup keys, private photos and vault files.
