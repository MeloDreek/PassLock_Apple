# PassLock for iPhone, iPad and Mac

[Download on the App Store](https://apps.apple.com/us/app/password-manager-passlock/id1669178334) · [中国大陆 App Store](https://apps.apple.com/cn/app/id1669178334) · [Website](https://kakainc.com/en/passlock/) · [Support](mailto:support@kakainc.com)

PassLock keeps your passwords, secure notes and photos in local `.passlock` files. Fill a login in Safari, generate a password or copy a two-factor code without creating a PassLock account. You decide where to keep your files and when to back them up.

This repository covers PassLock 3. If you’re moving from PassLock 2, [preview your old data](#moving-from-passlock-2) before making changes.

> [!IMPORTANT]
> **Keep your vault files and backups private.** PassLock uses AES-256-GCM with a shared key built into the app. Anyone with a copy of a file can open it in a compatible version of PassLock on another device. App Lock protects access on your device. It adds no separate password to the file.

## Screenshots

The Mac vault shows the sidebar and the item list. Select a login to open its details in the same pane.

![PassLock on macOS with a security summary and a list of example logins](Design/PassLock-3/macOS-Vault.png)

<p align="center">
  <img src="Design/PassLock-3/iOS-Vault.png" width="32%" alt="Vault and password checks on iPhone">
  <img src="Design/PassLock-3/iOS-Generator.png" width="32%" alt="Random password generator on iPhone">
  <img src="Design/PassLock-3/iOS-Authenticator.png" width="32%" alt="Authenticator setup on iPhone">
</p>

## Get started

1. Create a vault or open a `.passlock` file. On iPhone and iPad, find your vault in **Files → On My iPhone / iPad → PassLock**. On Mac, choose a folder in Finder.
2. Choose **+ → Login**. Enter a username, password and website such as `example.com`, or [import passwords](#import-passwords-from-another-password-manager) from another app.
3. Turn on [Password AutoFill](#password-autofill) in Settings. Check the [security summary](#security-check) for weak and reused passwords.
4. [Save a backup](#export-import-and-merge) in a private location outside the app’s folder. PassLock 3 doesn’t automatically sync vaults. Check that you can open the backup before changing devices or deleting the app.

The free plan includes one vault with unlimited logins and secure notes. [PassLock Pro](#passlock-pro) adds more vaults, all 13 item types, photo attachments and automatic password history.

## Moving from PassLock 2

Choose **Import from PassLock 2** in Vault or Settings. Preview local records offline, or confirm access to your old iCloud data. Select whole vaults or individual items. PassLock saves the selection in new local files and leaves the originals in place. You can return later to import more. See the [migration guide](Docs/Data-Migration.md) for details.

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

## Using PassLock

### Manage your vaults

Select the vault filename or open **Settings → Manage Vaults**. Switch vaults, rename a file or choose **+** to create another vault. On Mac, click a path to reveal the file in Finder. Removing an entry from Recents leaves the file in place.

### Save and edit items

Choose **Add Item** in an empty vault or **+** in the vault toolbar. Select a template and fill in the fields marked with an asterisk. **Login** requires a title, username and password. Add a website if you want Password AutoFill to suggest the login. Choose **Back** to discard the draft and pick another template. Saving closes the sheet and returns you to the page you started from. You can still edit existing **Standalone Password** items.

Choose **Private Photos** for one or more related images, such as scans of a contract. The vault stores a copy of each image and leaves the original in place. Every item can include notes. Adding photos requires Pro, with up to 12 photos per item. Each photo may be up to 8 MiB. The complete file, including format overhead, must fit within 64 MiB. Choose photos from Photos or Files. On macOS 12, use the file picker.

Select **Username** or **Email address** to see up to three [frequently used entries](Packages/PassLockKit/Sources/PassLockKit/KakaUsernameSuggestions.swift) from the current vault. Email fields suggest saved addresses, including usernames that look like email addresses. Type to narrow the list, then choose an entry to fill the field. PassLock keeps these suggestions in memory while you edit.

Choose **Add website** to keep several addresses with one item. Choose **Save** or press **⌘S** on Mac. In item details, select a website to open it or use the adjacent button to copy its address. Editing an address preserves its original creation date.

**Compatibility.** Update both devices before editing a shared file. Older versions may not be able to open an updated file. Keep a backup if you need to go back.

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

1. Select the filename in the toolbar or open **Settings → Manage Vaults**. Select a row to switch vaults, the pencil to rename or pin one, or **+** to create a vault. To export without switching, choose the source under **Backups & New Devices**. Select **Back Up a Copy to iCloud** and choose a private folder in iCloud Drive in the system save panel. You can also choose another location. Check that the file appears on your other device before removing the original. The Mac menu bar also offers **Backup & Restore** for the current vault. The export contains all saved records, history and photos at that time. The suggested filename includes the date and time so you can open the backup alongside the original. Export again after changes.
2. Open the file from Files, Finder or **Open Existing Vault**. To import into the current vault, choose **+** and select **Import from .passlock** under **Import Passwords**. Changing the destination recalculates matches and clears previous decisions.
3. Review new items, conflicts and duplicates. New items start selected. Exact duplicates are skipped. Conflicts start skipped. Keep both copies or merge when one matching record of the same type exists.
4. Confirm any merges. Nonempty incoming fields take precedence. Notes, photos and password histories from both records are preserved. A replaced local password goes into history. Only the destination changes.

Opening a vault separately preserves its contents. On iOS and iPadOS, the app copies the external file into local storage. A byte-identical file with the same name can be reused. A different file with the same name cannot overwrite it. Mac opens the selected file in place. If another window or tool changes the file, reopen it before saving.

### App Lock

Use the [six-digit keypad](Apps/Shared/KakaLockScreen.swift) after vault creation or enable App Lock in **Settings → Security & Privacy**. One passcode covers all windows and vaults on the device. The default delay is five minutes after leaving the app. Other options include immediately, 10 minutes, 30 minutes, one hour and never. Cold starts and manual locking still require authentication when set to never.

If enabled in advance, Face ID or Touch ID can authorize a passcode reset while the original biometric enrollment remains valid. On Mac, an inactive window stays visible until the timeout. Press **⌘L** to lock immediately. iPhone and iPad cover the content in the app switcher.

The [local preference store](Packages/PassLockKit/Sources/PassLockKit/KakaAppLockDefaults.swift) keeps a salted verifier in UserDefaults in both configurations. Users with an earlier 3.0 Keychain-based lock may see a one-time migration prompt. They must still authenticate after migration. The app does not read the old UIKit lock, credentials or iCloud data at launch.

### Appearance and navigation

iPhone and iPad share four tabs. Each tab remembers its place as you switch tabs or resize the window. The vault’s dice button opens the [password generator](Apps/Shared/KakaGenerator.swift). Choose Random, Memorable or PIN. Numbers and symbols use different colors. Copying a password or inserting it in an item preserves the exact characters across line breaks.

**Recently generated** lists only passwords you copied or used in the editor. PassLock masks them by default and keeps them in the device keychain for up to one month from their last use. You can clear the list at any time. Vault backups and AutoFill exclude this list.

Mac uses a [two-column split view](Apps/Shared/KakaWorkspace.swift). Select the vault filename to manage vaults. On Mac, use the system back button or **⌘[** to return to the list.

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

Choose **Settings → Explore Pro** to compare annual and lifetime access. Prices, trial eligibility and Family Sharing options come from the App Store. Use **Restore purchases** with the Apple Account you used to buy Pro. To recover vault contents, [open a backup](#export-import-and-merge).

[RevenueCat](https://github.com/RevenueCat/purchases-ios) handles checkout and restoration with the App Store. PassLock also checks purchases on your device so existing App Store access can work offline.

## Privacy and source code

Open **Transparency** to see how vaults work and visit the GitHub repository of each included component. The [vault format](Packages/PassLockKit/Sources/PassLockKit/KakaVaultArchive.swift) leaves the filename, format version, vault identifier and length visible. [Authenticator](#authenticator) accounts and [recently generated passwords](#appearance-and-navigation) stay on the device and are excluded from vault exports.

The iOS and Mac apps use RevenueCat for subscription and purchase information. They send Apple’s AdServices token to RevenueCat to measure installs from Apple Ads. RevenueCat can receive device and storefront information. These requests contain no vault contents. Neither AutoFill extension includes RevenueCat.

[Privacy Policy](https://kakainc.com/en/passlock/legal/app-store/privacy/) · [Terms of Service](https://kakainc.com/en/passlock/legal/app-store/terms/)

## Build and run

Open [PassLock.xcworkspace](PassLock.xcworkspace/contents.xcworkspacedata) in Xcode. The workspace was tested with Xcode 27.3. Swift Package Manager resolves the [pinned dependencies](PassLock.xcworkspace/xcshareddata/swiftpm/Package.resolved).

| Shared scheme | Minimum OS | Targets |
| --- | --- | --- |
| `PassLock-iOS` | iOS and iPadOS 15 | SwiftUI app, launch screen and credential provider |
| `PassLock-macOS` | macOS 12 | Native SwiftUI and AppKit app with a split view and credential provider |

Both host apps require a local **32-byte binary key** at `LocalOnly/Legacy-2.7.0/Key/legacy-aes256.key` in Debug and Release. The file is intentionally excluded from Git. For an isolated development build, use a separate test key at that path. Keep it stable while testing. Never overwrite an existing key. A build with a different key cannot open the original app’s vaults. The extensions do not bundle this resource.

To enable checkout, set `PASSLOCK_REVENUECAT_API_KEY` to your project’s public Apple SDK key in `LocalOnly/RevenueCat.xcconfig`. Attach the products to the `premium` entitlement in RevenueCat. Leave the setting empty for a local build without checkout or attribution. Never put a server API secret or a signing key in the app.

Both build configurations use `com.SecretVault.www` and append `.PasswordAutoFillExtension` for the extension. Installing a debug build with those identifiers can replace the existing app. Use a dedicated simulator or override `PRODUCT_BASE_IDENTIFIER` and use separate App Group and Keychain identifiers for isolated UI tests.

### Run the tests

The [Swift package](Packages/PassLockKit/Package.swift) tests run independently of the host apps. From the repository root, run

```sh
swift test --package-path Packages/PassLockKit
```

The self-contained tests use synthetic data and temporary keys. They cover [AutoFill matching and revocation](Packages/PassLockKit/Tests/PassLockKitTests/KakaAutoFillTests.swift), [password checks](Packages/PassLockKit/Tests/PassLockKitTests/KakaPasswordCheckTests.swift), [import decisions and rollback](Packages/PassLockKit/Tests/PassLockKitTests/KakaImportPlanTests.swift), file handling, history and App Lock. Tests requiring private migration fixtures skip automatically when the environment variable is absent. If you have those synthetic fixtures locally, run

```sh
PASSLOCK_FIXTURES="$PWD/LocalOnly/Legacy-2.7.0" swift test --package-path Packages/PassLockKit
```

The [StoreKit tests](Tests/StoreKit/KakaStoreTests.swift) run in a separate host with a local product catalog. With Xcode, an iOS 17 or later simulator runtime and the Ruby `xcodeproj` gem installed, run `ruby Tests/StoreKit/run.rb`. For the Mac tests, run `ruby Tests/StoreKit/run.rb --macos`. Set `DEVICE_TYPE` to an installed simulator device type identifier if the default iPhone 17 Pro is unavailable. No App Store account is needed.

## Documentation and support

[Architecture](Docs/Architecture.md) · [Technical specification](Docs/Technical-Specification.md) · [Migration guide](Docs/Data-Migration.md)

Open **Settings → Help & Feedback** for answers about AutoFill, App Lock, backups, authenticator accounts and older iCloud data. On Mac, all answers appear in a single list. Choose any question to collapse or expand its answer. You can also draft a message or copy [support@kakainc.com](mailto:support@kakainc.com). Leave out passwords, verification codes, setup keys, private photos and vault files.
