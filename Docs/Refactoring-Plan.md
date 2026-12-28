# PassLock 3.0.0 refactoring plan

**Current priorities are encrypted file round trips in Step 2 and item workflows in Step 5.** Keep the upgrade checks in Steps 0 and 1 active. After verifying local reads and writes, continue with legacy migration and system AutoFill. Record code integration, simulator results and physical device results separately as you complete each step.

PassLock is an offline password manager with multiple photo attachments, AutoFill, no account requirement and backups users can keep themselves. Both apps use StoreKit 2 for optional Pro upgrades. The project plans to release its source code. A solo developer should be able to maintain the stable product with one or two routine updates per year. Address data loss, unauthorized access and critical compatibility issues promptly.

The [technical specification](Technical-Specification.md) defines constraints, the [architecture and product scope](Architecture.md) describes screens and modules, and the [migration guide](Data-Migration.md) covers data sources, decoding and tests. Follow the order below.

## Milestones

| Step | Expected outcome |
|---|---|
| 0 → 1. Upgrade preparation | Save fictional accounts in 2.7.0. Install each new host app in place and locate the original data. |
| 2 → 3. Documents and migration | Transfer a login with photos in both directions and verify the four imported legacy vaults item by item. |
| 4. First demo | After the host closes, AutoFill on both platforms can supply the updated password. |
| 5 → 6. Everyday use | Add, search, copy, change passwords, lock and back up a whole vault. Restore after reinstalling. |
| 7. Purchases | Restore prior purchases. Offer an annual subscription or individual lifetime purchase to new users. Preserve data retrieval offline and after refunds. |
| 8 → 9. Release | Complete device, localization, open-source and store reviews. Track upgrade quality and actual proceeds. |

**Simulator and Mac results.** An isolated iOS simulator and a native Mac test app each exported and exchanged full vaults containing fictional records for 14 item types. Both opened the files independently and identified five new items, five duplicates and four conflicts. After merging all conflicts, each reopened vault contained 19 items. The login retained five past passwords and two photos. Repeating the import skipped all 14 items.

**System file transfer.** The iOS simulator imported a Mac sample through the system file picker. The test selected four new items and merged one conflict, then used **Save a Copy to Files** at the root of **On My iPhone**. The Mac reopened this copy with 18 items, five past passwords for the login and two photos. Launching directly from Files also allowed users to confirm or cancel the preview.

**Next test.** Repeat the exchange with all 14 types on physical devices. Open an iOS export independently on Mac, change a login password, reorder the photos, export and send it back to iOS. Check the duplicate and conflict counts. Exercise **Keep Both** and **Merge** separately. Confirm that history and attachments survive and a second import skips duplicates. Keep separate originals for the legacy upgrade experiment. Begin by detecting sources in read-only mode.

## Decisions and deadlines

| Decision | Direction | Checkpoint |
|---|---|---|
| App identity | Keep the existing store record and ratings. Test an in-place upgrade to the signed native Mac app. | Verify identities before Step 1. If the upgrade fails, validate a transition path first. |
| Icon and appearance | Keep the titanium-black and gold P-shaped key logo. Both apps use the [purple theme](Technical-Specification.md#purple-theme) with appearance-specific tones. | Confirmed. Default to dark mode. Keep the user’s chosen appearance across launches. |
| Vault key | Debug and Release host apps on both platforms bundle the original 32-byte AES key. Use AES-256-GCM without an additional master password. Keep App Lock independent. | Confirmed. Reassess backup exposure from sharing the key across all users before release. |
| Legacy decryption | Use the original key for both the compatibility reader and new vaults. Use a separate key and synthetic data for public tests. | Verify the entire legacy workflow in Step 3. |
| Pricing and prior entitlements | StoreKit supplies localized prices for annual and lifetime Pro. Keep existing data accessible after expiry. | Verify legacy grants, product availability and restoration before release. |

**Implementation status.** Both platforms support local encrypted files, 13 templates, existing Standalone Password records, photo attachments, password history, whole-vault export and per-item import previews. Local synthetic fixtures exist for the old UIKit app. Password AutoFill is implemented on both platforms. A signed iPhone test covered account selection and updates with synthetic logins. The UIKit import passed an isolated simulator upgrade. Safari on Mac, production CloudKit, signed device upgrades and real purchases still need verification. See [project setup](../README.md) for build instructions.

**Protection boundary.** Anyone who obtains a file and the host app’s shared key can decrypt the whole vault offline without the local app passcode. Stolen backups remain a risk. Release security requirements still need review. Run round-trip tests in a controlled environment with fictional data.

## Step 0. Preserve the existing upgrade path

- [x] Check the public iOS record `1669178334`, the old extension identifier and both development teams. Verify host and extension identifiers in Debug and Release products on both platforms.
- [ ] Confirm the upgrade identity from Mac Catalyst to native Mac, prior signatures, build numbers and signed entitlements. Check old App Groups, Keychain, CloudKit, KVS and extension identities against Section 2 of the migration guide. Inspect configuration without changing production.
- [ ] Use the entitlement table below to record active subscriptions, historical products and promised services. Reconcile StoreKit transactions with independent RevenueCat grants.
- [ ] Retain a reinstallable 2.7.0 build in isolation. Create three fictional data sets for local-only, legacy cloud-only and conflicting records. Include a family vault, an account with two password revisions, two photos, a note, a standalone photo set and the old screen lock. Keep the originals and install the upgrade without uninstalling first.
- [x] Run the following local checks from the project root. Keep private fixtures on the local machine. Public tests use independent keys and synthetic data.

```sh
cd LocalOnly/Legacy-2.7.0
shasum -a 256 -c SHA256SUMS
swift KakaVerify.swift
```

**Acceptance.** All 39 fixtures pass verification. The platform identity table, entitlement table and expected legacy inventory are available. Mark inaccessible production records as pending. Test identities can support prototyping, but a simulated result cannot verify an in-place upgrade.

## Step 1. Create the projects and test the first upgrade

- [x] Add `Apps/iOS/PassLock-iOS.xcodeproj` and `Apps/macOS/PassLock-macOS.xcodeproj` to `PassLock.xcworkspace`. Each project contains a host and an AutoFill extension. Both use the same local Swift package and compatibility tests. The current version is 3.0.0 (25).
- [ ] Add host and UI tests for both projects. Confirm the build number against actual App Store Connect (ASC) uploads.
- [x] Set SwiftUI deployment targets to iOS/iPadOS 15 and native macOS 12. Create `Packages/PassLockKit` and the legacy decryption entry point.
- [x] Keep the prototypes in an offline design archive. Remove the page browser, sample vault, simulated import results and debug navigation shortcuts from the app. Connect normal navigation to local files.
- [x] Build four swipeable onboarding pages, a standalone paywall and a native Transparency page with inline third-party notices. Give the legacy import chooser priority on upgrades with local traces and no current vaults.
- [x] Use native navigation and tab bars. The iPhone simulator passed interactive back gestures, back buttons, tab changes and subpage restoration. Check the system split layout and child screens on wide iPad and native Mac.
- [x] Support immediate swiping, Continue and the legacy legal links on the first onboarding page. On the iPhone simulator, verify the AutoFill demo, swiping back, returning from setup instructions, and reaching vault creation and the home screen.
- [x] Keep the icon and brand static above the Mac sidebar. Tools contains Vault, Authenticator, Password Generator and Transparency. Other contains Download for iOS and Settings. The download page loads the live Apple listing, including iPhone and iPad screenshots, and generates the App Store QR code locally. The toolbar filename opens Switch Vault, with file management and export actions. Only free users see Upgrade to Pro below the sidebar.
- [ ] Retest transitions on minimum OS versions and physical devices. Check Split View, narrow windows, accessibility and keyboard use.
- [x] Keep legacy cloud import capabilities in host apps. Give extensions no cloud entitlements.
- [x] Configure all four targets with [ASC locales](https://developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations/) and string catalogs from the first screen. Track the 50 entries in the specification and document each string’s screen and action.
- [ ] Use a diagnostic view showing counts only for in-place iOS and Catalyst-to-native Mac upgrades. Check the App Group container, Documents fallback, preferences, lock state and extension status. If native Mac cannot read old files, first verify a compatibility build retaining old permissions or an encrypted export from the old app. Cover users who skip intermediate versions.

**Acceptance.** Both apps launch and the system recognizes both extensions. An in-place installation can locate local-only records without altering the originals. Also test a fresh installation on macOS 12. Unresolved access to an old container blocks release on the affected platform.

## Step 2. Encrypted documents and cross-device round trips

- [x] Implement creation, opening, switching, renaming, pinning and duplicate name checks. Add the Mac welcome window, document type declarations and system file selection on both platforms. Create encrypted documents immediately. Upgrade earlier empty 3.0 vaults on first item save while preserving the UUID.
- [x] Move empty iOS vaults into Documents and register the open-file handler. On Mac, let the user choose a location with the save panel, reopen the original by bookmark and accept files from Finder. Offer App Lock after vault creation. Use a ten-key keypad for setup, confirmation and unlock, support physical number keys and Backspace, and keep optional biometric recovery.
- [x] On the iOS 27.3 simulator, verify that the app’s folder appears under On My iPhone. [Find an empty vault](../Design/PassLock-3/Pages/iPhone/filesVault.jpg) in search and tap to open the corresponding vault. The default App Lock timeout is five minutes. Verify Never, manual locking, cold launch, immediate locking and passcode changes.
- [x] On the iOS 27.3 simulator, save a copy to the root of On My iPhone and tap it to open. Verify the correct vault on return to the foreground and authentication before opening on a locked cold launch. Identical copies with the same name must not duplicate items. An isolated build with 120 fictional records (12,176 bytes) and three control apps containing only plain text all reproduced the container browsing issue below. No test data entered production vaults.
- [x] On macOS, verify the system document icon, Control-click and right-click menus, removal from Recents and reopening. Unit tests use an isolated directory as Trash and cover removal failures and same-name file replacement.
- [ ] On physical devices, navigate in Files through **On My iPhone / iPad → PassLock** and open a vault. Direct browsing on the iOS 27.3 simulator shows “Content Unavailable.” DocumentManager reports a missing cache domain for the app container. Check the legacy UIKit Documents fallback risk before an in-place installation.
- [ ] Test biometric enrollment, cancellation, enrollment changes, lockout and forgotten passcode reset on Face ID and Touch ID hardware.
- [x] Load the [local legacy key resource](../Apps/Shared/KakaVaultKey.swift). Both hosts use the same key in Debug and Release. Extensions exclude it. Reject creation and opening if the resource is missing or the length is wrong. Keep the key out of Git.
- [x] The [single-file format](../Packages/PassLockKit/Sources/PassLockKit/KakaVaultArchive.swift) includes a format version, vault UUID, ciphertext length, random nonce and authentication tag. The body contains items, history, notes, favorites and ordered photos. Authentication covers the header.
- [x] Before saving, compare the file on disk against the open snapshot. Use file coordination and atomic replacement. Refuse conflicting overwrites. Add [shared package regression tests](../Packages/PassLockKit/Tests/PassLockKitTests/KakaVaultArchiveTests.swift) for empty-vault upgrades, password changes and restoration, wrong keys, truncation, attachment limits and stale snapshots.
- [x] Open the same test vault in both directions with an isolated iPhone simulator and a native Mac test app. Mac read six past passwords and two photos, swapped the photos, wrote back and verified the original bytes. After restart, iPhone showed the new order, the original images and the password history. A test utility copied this file. This run did not cover the system export UI or physical devices.
- [x] [Shared package import tests](../Packages/PassLockKit/Tests/PassLockKitTests/KakaImportPlanTests.swift) save one fictional item of each of the 14 types with two photos. Change each supported password once. Export the encrypted data, reopen and import into another vault. Reverse comparison marks all items as duplicates. Also test matching names with different accounts, matching IDs with different types, stale previews and rollback when attachment or vault limits are exceeded.
- [ ] Verify complete reads, writes and backup recovery on physical devices and in Finder. Cover low storage, interrupted writes, external renames, simultaneous edits in multiple windows and lost bookmark authorization. Abort writes if either file changes during import preview.

**Acceptance.** Export from iPhone, open offline on a clean Mac with the same build key, make changes and import back to iPhone. Compare each item’s history and photo bytes. Incorrect keys and truncated or corrupt documents must leave usable vaults intact. Recover the last successful save after low storage or forced termination.

## Step 3. Legacy upgrade and read-only import

- [x] Preview each source, choose groups or individual records, and create separate local vaults with encrypted retry receipts. Check a simulated in-place upgrade and independently compare the four output files with the 48 fictional UIKit items.

- [ ] Verify the [legacy reader entry point](../Apps/Shared/KakaVaultKey.swift) in a signed build against old directories, past passwords and attachments. Legacy data needs the original key. Neither the screen PIN nor a public test key can recover it. Test direct upgrades, reinstallations and legacy cloud-only users separately. Avoid promising automatic migration before verification.
- [x] Detect legacy traces at launch. Verify the old lock and ownership first. Support offline local migration and a separate choice to import legacy iCloud data read-only. Make no cloud requests before confirmation. Offer manual access on a new device.
- [ ] Reconcile all four vaults and three legacy object types, attachments, history, favorites and settings as described in the migration guide. Retain originals, allow missing images to be retried and avoid duplicates on rerun. Show counts for imported, duplicate, pending review and failed items. Stop cloud tasks on completion.

**Acceptance.** An offline upgrade recovers old passwords and original images. Declining cloud import causes zero reads. Accepting causes zero writes. Canceled imports can resume. Use isolated accounts to test signed builds, real cloud pagination and CKAsset downloads. Record synthetic tests and live service results separately.

## Step 4. System AutoFill

- [x] Implement enablement, matching, authentication, selection, return and cancellation in both credential providers. The host maintains a minimal encrypted credential snapshot and a system identity index. Keep the vault key, password history, photos and notes inaccessible to the extensions.
- [ ] In Safari and apps supporting system AutoFill, test lookalike domains, multiple accounts per site, vault switches, locking, password changes, deletion and import. Require interactive confirmation whenever safe selection is uncertain.

**First demo.** After an in-place upgrade, locate an old family vault login, view its two photos, change the password and close the host app. Fill only the new password, then restore from a file on another device. Test both directions between iOS and Mac.

## Step 5. Password manager workspace

- [x] Use purple for primary actions on both platforms, with an indigo gradient and translucent cards in dark mode. Keep the titanium-black and gold P-shaped key logo and metal safe illustration. Store the System, Light or Dark choice from **Settings → Appearance** on this device.
- [x] Use a fixed dark appearance for the [standalone paywall and final onboarding page](../Apps/Shared/KakaPaywall.swift), App Lock and Mac welcome window. Show benefits as native list rows. The sidebar, lists and item details follow the selected appearance.
- [x] Display the full filename including extension in the vault toolbar. Use [AppKit push and back navigation](../Design/PassLock-3/Pages/Mac-Push.mp4) throughout the Mac detail column. Restore the parent page when navigating back.
- [ ] Test both system appearances, manual overrides and returning to System on minimum OS versions and physical devices. Check App Lock, sheets, multiple Mac windows and persistence after relaunch. After leaving the Mac welcome window, verify that the selected sidebar row keeps white text on purple whether focused or unfocused, and the detail toolbar follows the selected appearance.
- [x] Use four system tabs on iPhone and compact iPad layouts for Vault, Authenticator, Transparency and Settings. Wide iPad layouts put Authenticator under My Data in the sidebar. Open Strong Password Generator from the upper-left corner of Vault on iOS and iPadOS, or from the Mac sidebar.
- [x] Implement offline TOTP, QR enrollment and per-device keychain storage. Explain recovery before removal and exclude secrets from vault backups.
- [x] Remove the branded cover when Mac loses focus and keep the App Lock timer. Keep the multitasking privacy cover on iOS and iPadOS.
- [ ] Complete Split View, keyboard support, opening from Finder, drag and drop, menus, multiple windows and locking across windows.
- [x] On both platforms, the upper-right plus button presents Add Item. Use a single column of Settings-style rows and keep the editor and generator in that sheet until the new item is saved or the user cancels. Place the `.passlock` import first at every width. Group color-coded icons and descriptions by purpose and retain third-party export instructions.
- [x] Share [entry and detail views](../Apps/Shared/KakaDetailPages.swift) across [14 item types](../Apps/Shared/KakaItemPresentation.swift). Offer 13 templates for new items, including Login with an optional username and Private Photos. Retain editing, import and history for previously saved Standalone Password items. Edit the original item from the top of its detail view. Use the Photo Attachments menu to select, view, reorder and remove multiple images.
- [x] With Pro, logins, standalone passwords, Wi-Fi networks, email accounts and servers retain the previous password and replacement time. View, copy or explicitly restore an earlier value. Changes to notes, attachments, titles or favorites alone create no history entries. Restoration updates only the local vault.
- [x] Store website and password version objects in schema 3. Read older scalar and multi-address files, preserve history, and match login imports across associated hosts. Verify encrypted round trips, password restoration and record identities.
- [x] Filter the current vault by type and favorites. Sort by name, creation date or modification date. Search titles, types, summaries and website hosts. Exclude passwords, history, notes, tokens and card numbers.
- [x] Connect the generator, editor insertion, local weak and reused password checks and clipboard cleanup settings. Use the Security Check pie chart or its legend to filter the vault in place. Tap the same selection again or tap a blank area of the list to restore all items. Count items matching both checks only once in the affected total. The Transparency page links to GitHub, explains the shared key and local storage, and lists all four dependencies.
- [ ] Retest copy and timed cleanup, app switching, editor cancellation, reopening after locking, concurrent window changes and offline use on physical devices. Verify limits of 12 photos per item, 8 MiB per image and 64 MiB per vault.

**Acceptance.** New users can create a vault and enter data immediately. Returning users can quickly find their old content. A login saved with two photos remains editable. Copying the latest password leaves its history unchanged. Locking hides sensitive information in every window.

## Step 6. Backups, recovery and onboarding

- [x] Use system file pickers on iOS and Mac to save a full copy of a selected vault from Switch Vault or Manage Vaults. Backup & Restore exports the current vault. Include saved attachments and password history. Mac can also reveal the original in Finder. Copies do not update automatically.
- [x] Show a [preview](../Apps/Shared/KakaImportPreview.swift) before opening an external `.passlock` file. Open it separately or select individual items for an existing vault. Preselect only new items. Skip duplicates automatically. For conflicts, keep both or confirm a merge on an unambiguous match.
- [ ] Add single-item and multi-item export. Explain the scope and sensitive fields and test recovery from an off-device backup.
- [ ] Show the last successful export, outstanding changes and optional reminders in Settings. Distinguish a successful local export from a successful cloud upload. Preserve prior status on cancellation or failure.
- [ ] On fresh installations, offer creation, opening a backup and legacy iCloud import. Show upgrading users their migration results and recommend a first full backup. Rehearse recovery with fictional data and no access to the original device.

**Acceptance.** Using only exported files and a host app with the same key, restore all four vaults, photos and password history on a blank device. Reimporting produces no duplicates. Conflicts never silently overwrite data. Test Files, Finder and AirDrop.

## Step 7. Purchases, offline access and returning users

- [x] Keep the local storage, AutoFill and backup pages in the selected appearance. End with the annual offer. Show the free period only after checking both the offer and account eligibility. Allow closing to continue free or opening the full Pro sheet with lifetime selected. Include an appearance switch, expandable benefits and persistent checkout.
- [x] Share [StoreKit 2](../Apps/Shared/KakaStore.swift) across windows on each platform. Use verified entitlements, transaction updates and user-initiated restoration. Reuse live products for one hour and localized display labels for up to 24 hours within the same storefront and locale.
- [x] Apply the [free and Pro limits](Technical-Specification.md#storekit-and-entitlements) to new vaults, added photos and automatic history. Preserve existing data and drafts. Cover password changes, retained photos and history recovery in [package tests](../Packages/PassLockKit/Tests/PassLockKitTests/KakaVaultArchiveTests.swift).
- [ ] Test upgrades, subscription expiry and refunds on both platforms with multiple vaults, photos and prior revisions. Confirm users can edit, change passwords, recover history and export offline.

| Customer status | Expected behavior and tests |
|---|---|
| Lifetime access | Verify `lifetimePremium` and `lifetimeOffer` separately. Restore paid features without additional charges. Check original transactions and restoration on both platforms. |
| Active or canceled but still valid | Check `yearly`, historical monthly and quarterly products, expiry and renewal state. Honor access through the paid term. Assess whether a one-time conversion to long-term access is feasible after checking coverage and cost. |
| Expired, refunded, offline or store unavailable | After expiry or refund, adjust only future paid capabilities. Preserve verifiable valid access offline. If a transaction is temporarily unavailable, allow later restoration. Always permit migration, reading, copying and export. Never delete local or cloud data. |
| Multiple products, grants or inconsistent records | Lifetime access takes precedence. Reconcile RevenueCat `premium`, special grants and store discrepancies. Treat the legacy VIP cache as a clue only and offer a support contact. |

- [ ] Old paywalls explicitly offered cloud sync. **Manual backup cannot reproduce automatic synchronization.** Before launch, verify outstanding commitments and active subscriber numbers. Decide transition benefits, notification methods and future renewal arrangements. Explain feature changes, migration and backup risks. Hold updates affecting those users until these issues are resolved. Removing the purchase button leaves existing subscriptions active.
- [x] Add [isolated StoreKit tests](../Tests/StoreKit/KakaStoreTests.swift) for product metadata, cache reuse, network failures, trial eligibility, cancellation, pending approvals, restoration, expiry, refunds and a retired lifetime product.
- [ ] Verify localized products, introductory offer settings and prices in App Store Connect. Exercise purchases and cross-device restoration in sandbox and TestFlight. Check production purchase records and legacy product mappings independently, including accounts with separate RevenueCat grants. Confirm the restore entry point and review notes before submission. See [Apple’s in-app purchase guidelines](https://developer.apple.com/app-store/review/guidelines/#in-app-purchase).

**Acceptance.** Record results for every customer group. Do not double-charge existing customers. Transaction logic must never invoke old refund code that deletes cloud records. Keep purchase UI out of extensions, unlock, migration and export.

**Reference material.** In the old repository, inspect `LocalSDK/AppGroupKit/Classes/Model/PurchargeID.swift`, `PassLock/Base/Core/Purcharge/AppStoreKitManager.swift`, `PassLock/Business/ProfileModule/Controller/PurchaseViewController.swift` and `PassLock/Business/AddModule/Common/AddAccountPassDelegate.swift`. The source lists annual and two lifetime products. The [US listing](https://apps.apple.com/us/app/password-manager-passlock/id1669178334) also showed monthly and quarterly options when checked. Use backend records for current products and actual orders.

## Step 8. Localization, device testing and public source review

- [x] Complete 55 language and region variants for four-step onboarding, vault creation and renaming. Verify compiled resources and string placeholders on both platforms.
- [ ] Deliver translations with each step. Review all 50 ASC locales, legacy variants, store metadata and purchase copy together. Pay particular attention to long strings, right-to-left layouts, Dynamic Type, VoiceOver, permissions and errors. Preserve password text, spaces and Unicode across languages.
- [ ] Record iPhone, iPad and Mac results separately for the minimum and current OS versions. Cover fresh installations, direct and skipped-version upgrades, retries, reinstalls, AutoFill on both platforms and purchase restoration. Separate simulator, device, test cloud and production evidence. Start with dedicated accounts containing no real data.
- [ ] Confirm the project license and rights to third-party assets and trademarks. Verify a clean checkout builds with an independent test key and document compatibility limits for files using the original key. Check the source, Git history, logs and public archives for real keys, private fixtures, signing material and user data. Both distributed hosts include a shared key. Assess extraction risk and user notices separately. Confirm that the [repository](https://github.com/MeloDreek/PassLock_Apple) and the linked source are accessible while signed out before submission.

**Acceptance.** TestFlight covers new, returning free, paying and multi-device users. Unexplained data loss, data crossing account boundaries, incorrect AutoFill, lost entitlements or exposure of sensitive information blocks release.

## Step 9. Store release and ongoing maintenance

- [ ] Keep the original store record and ratings. The [China listing](https://apps.apple.com/cn/app/id1669178334) showed 4.9 from 14 ratings when checked. That is a useful reputation signal, but the sample is too small to predict paid conversion. See [Apple’s guidance on resetting ratings](https://developer.apple.com/help/app-store-connect/monitor-ratings-and-reviews/reset-an-app-overview-rating/).
- [ ] Use the first three screenshots for a login with photos, website AutoFill and offline backup and recovery on another device. State pricing and the limits of legacy cloud import. Review old store claims about automatic sync, encryption, breach detection and source availability. Describe 3.0 as open source only after the repository is public.
- [ ] Check privacy disclosures, encryption export declarations, support access and the App Review demo. Roll out in phases. Pause expansion if migration or AutoFill issues arise. Preserve legacy data and new files and ship a fix that reads the current format. Avoid downgrading over new files.
- [ ] On day 7, review upgrade failures and refunds. On day 30, review impressions, product page conversion, downloads and purchases by region. On day 90, review actual proceeds and maintenance time. The reference target of CNY 3,000 in annual developer proceeds averages about CNY 250 per month. Use store reports and keep behavioral tracking out of the vault.

**Scope limits.** Identity documents and passports use structured items. The first release excludes OCR, NAS integration and automatic cloud sync. Google, Microsoft Edge, Apple Passwords, 1Password and generic CSV have export guidance and manual entry. Batch CSV parsing, field mappings and conflict review for third-party sources remain pending.

## Historical design archive

[Four-screen overview](../Design/PassLock-3/Pages/Overview.png) · [iPhone vault](../Design/PassLock-3/Pages/iPhone/vault.jpg) · [iPad vault](../Design/PassLock-3/Pages/iPad/vault.jpg) · [Mac vault](../Design/PassLock-3/Pages/Mac/vault.jpg)

[Onboarding](../Design/PassLock-3/Pages/Onboarding.png) · [Standalone paywall](../Design/PassLock-3/Pages/iPhone/premium.jpg) · [Transparency](../Design/PassLock-3/Pages/Transparency.png) · [Light and dark comparison](../Design/PassLock-3/Pages/Appearance.png)

The archive preserves earlier colors and layouts. Some images still contain sample items or controls that have since been removed. Use the [purple theme specification](Technical-Specification.md#purple-theme) for color acceptance. Start actual tests with a normal launch, a new vault and manually entered fictional items. Additional references include the [offline gallery for all three devices](../Design/PassLock-3/Pages/index.html), [Mac welcome window](../Design/PassLock-3/Pages/Mac/macWelcome.jpg) and [membership and vault creation comparison](../Design/PassLock-3/Pages/Membership.png).

The brand name comes from InfoPlist localizations. Simplified Chinese uses “密码卫士” and all other locales use “PassLock.” Support is available at support@kakainc.com. All 55 name resources were checked for both hosts and extensions in Debug and unsigned Release builds. Store metadata has not been changed.
