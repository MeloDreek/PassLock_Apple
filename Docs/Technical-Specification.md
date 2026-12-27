# PassLock 3.0.0 technical specification

This specification covers both apps, both Password AutoFill extensions, the shared package, and the release process. The [refactoring plan](Refactoring-Plan.md) defines the implementation order and acceptance criteria. Details marked as proposals may change after prototype testing.

## Product and maintenance goals

PassLock 3.0.0 remains a password manager. Its priorities are offline access to local data, source transparency, multiple photo attachments per item, Password AutoFill, and localization. Identity documents and passports have dedicated vault templates. OCR, contract reminders, and a family document archive are outside the initial scope.

Prioritize upgrades for existing users, everyday sign-ins, and recovery after uninstalling. Once the app is stable, plan for one or two routine updates a year and address serious data or security issues promptly. Evaluate paid upgrades first, using annual revenue of about CNY 3,000 as a planning target. Measure results against store reports.

## Visual design and interaction in 3.0.0

Keep the original titanium-black and gold P-shaped key logo on both platforms. The app icon, launch screen, and in-app branding retain their original colors in both appearances. Use the [metal vault illustration](../Apps/Shared/Assets.xcassets/SteelVault.imageset/SteelVault.png) when creating, renaming, and switching vaults. Pair warning colors with text or symbols for errors and destructive actions. Keep the original colors of photo thumbnails and previews.

On iPhone and iPad, [LaunchScreen.storyboard](../Apps/iOS/LaunchScreen.storyboard) and the [first SwiftUI frame](../Apps/iOS/KakaLaunchView.swift) use the same dark background and 312 pt dial centered in the full window. Keep the logo stationary as the localized app name fades in. Reveal the lock screen or workspace once the initial lock check resolves. Skip the animation and its delay when Reduce Motion is enabled.

### Purple theme

The [shared design system](../Apps/Shared/KakaDesignSystem.swift) defines the palette, drawing on SpeedRace’s dark backgrounds and grouped cards. Both appearances use purple. There is no separate accent color picker.

| Element | Appearance |
| --- | --- |
| Dark background | On iPhone and iPad, fade from blue-violet `#21194A` at the top through `#181433` to midnight blue `#100F1F`. On Mac, fade `#21184D` from the top-right corner into the same midnight base. |
| Light background | Use pale lavender-gray `#F6F5FC` for the [canvas](../Apps/Shared/Assets.xcassets/Canvas.colorset/Contents.json), a hint of the accent color at the top, and white cards. |
| Grouped cards | In dark mode, use a translucent white fill with a thin border. Use an opaque fill when Reduce Transparency or Increase Contrast is on. Keep body text, secondary text, and disabled states distinguishable. |
| Navigation, links, and icons | [AccentColor](../Apps/Shared/Assets.xcassets/AccentColor.colorset/Contents.json) resolves to purple `#9663FF` in dark mode and deeper purple `#7340D5` in light mode. Item categories retain their distinct icon colors. |
| Primary actions and selection | Primary buttons use white labels and symbols over a gradient from `#6832F8` to `#8944ED`. Fill the selected Mac sidebar row with the same accent as the unselected icons. Native tab bars highlight the active tab in purple and retain system selection feedback. |

**Appearance preferences.** Selecting any part of the Appearance row opens a native menu with System default, Light mode, and Dark mode. Use the same row for Auto-lock, Clear clipboard, import source and vault destination. Start in dark mode on both platforms. Keep explicit choices across launches, including System default, which follows system changes immediately. [KakaAppearance](../Apps/Shared/KakaDesignSystem.swift) uses `@AppStorage` to store `system`, `light`, or `dark` under `PassLock.v3.appearance` on the current device. All windows share the preference. It stays outside the vault. Ignore older color preferences and fall back to dark mode for missing or invalid values.

**Adaptive screens.** The first three onboarding pages, workspace content, vault creation form, and import preview follow the selected appearance. After a change, check tab bars, sheets, selected rows, errors, and keyboard focus indicators for legibility.

**Always-dark screens.** All [App Lock](../Apps/Shared/KakaLockScreen.swift) screens, including setup, confirmation, unlocking, reset, biometric guidance, and migration prompts, use dark mode. So do the [Mac welcome window](../Apps/Shared/KakaMacWelcome.swift), the last onboarding page, and the standalone paywall. Include the system status bar or window title bar in this appearance. Keep the safe dial markings on the blue-violet lock screen, with lavender passcode dots and biometric controls and a purple gradient behind the lock badge. On the Mac welcome screen, filenames, paths, and selection must remain legible even when the window loses focus. Apply the override only to the current window. Restore the selected appearance on exit without changing the saved preference.

### Navigation and interaction

- **Native navigation.** [KakaWorkspace](../Apps/Shared/KakaWorkspace.swift) uses system navigation bars, back buttons, and toolbars. [KakaNavigator](../Apps/Shared/KakaNavigator.swift) manages paths. At compact widths, a native `TabView` presents Vault, Authenticator, Transparency, and Settings in that order. Security Check is accessible from Vault. Use `NavigationStack` for native pushes on iOS 16 and later, preserving the system back gesture.
- **Wide layouts and compatibility.** On wide iPads and Mac, use `NavigationSplitView` for the sidebar, list, and detail. Collapse columns as the window narrows. Push deeper pages within the current detail column where possible. Provide equivalent routes through compatible system navigation on iOS and iPadOS 15 and macOS 12. Mac sections share an [AppKit detail stack](../Apps/Shared/KakaLegacyNavigation.swift). Use native directional transitions for push and back while the sidebar and list stay in place. Show the current title and back button in the system toolbar. Support `⌘[` to go back. Disable sliding with Reduce Motion. Only iOS and iPadOS show a launch screen.
- **Vault navigation.** Center the filename, including `.passlock`, in the toolbar on both platforms. Truncate long names in the middle. Selecting the filename pushes [Switch Vault](../Apps/Shared/KakaVaultPages.swift). Center the vault illustration above the list, distinguish active and pinned vaults, place New and Open side by side, and put Manage in the list header. The top-left dice button opens Strong Password Generator on iPhone and iPad. On Mac, use the sidebar.
- **Security filters.** Use a [tappable pie chart and legend](../Apps/Shared/KakaSecurityFilters.swift) above the vault list. Count each password once in the chart. A separate sector represents items that are both weak and reused. Either corresponding filter includes these items. Tapping a sector or legend row filters the entire vault, clearing prior category and favorite restrictions. Tapping the same filter again, the result heading or an empty area of the list restores all items. Keep a link to the full Security Check. The [local checks](../Packages/PassLockKit/Sources/PassLockKit/KakaPasswordCheck.swift) cover only current, nonempty passwords. An unflagged password passed these two checks only.
- **Adding an item.** On both platforms, the [plus button](../Apps/Shared/KakaVaultActions.swift) presents Add Item in a system sheet. Use the same grouped rows as Settings, with a subtitle for each template. Limit the Mac sheet to 580 pt and show the close icon only at its root. Push the selected template onto the sheet’s own stack. Back from the generator keeps the draft. Back from the editor discards it and returns to the previous sheet page. Dismiss after a successful write and preserve the caller’s navigation, selection and filters. Report a failed write in the sheet and retain the draft. Import from .passlock opens the file picker. Group the 13 templates under Essentials, Identity & finances, and Accounts & technology. Give each a colored icon, name, and short description. List Google Password Manager, Microsoft Edge, Apple Passwords, 1Password, and other CSV files below the templates. Each source page explains how to export, identifies the destination vault, describes file risks, and offers manual entry. Bulk CSV import is pending.
- **Native lists.** Let SwiftUI manage list insets, separators, section headers and row spacing. Match SpeedRace on Mac with 5 pt of vertical padding on sidebar labels and adaptive purple symbols. Give two-line recent document rows a minimum content height of 58 pt. Keep the native selection and keyboard behavior.
- **iPad sidebar.** At wide widths, My data lists Vault, Authenticator, Search, and Manage Vaults. Tools includes Security Check, Password AutoFill, and Backup & Restore. Other includes Transparency and Settings.
- **Mac sidebar.** Follow the window appearance, including changes to the system setting. Selected rows must stay legible in both active and inactive windows. Preserve native keyboard navigation and VoiceOver selection feedback. The list, detail, and their toolbars follow the selected appearance consistently when opening a vault for the first time, returning from Welcome, and dismissing the paywall. The icon and brand name at the top are static. Use a native `List(selection:)` with two groups. Tools contains Vault, Authenticator, Password Generator, and Transparency. Other contains Download for iOS and Settings. Access Search and Security Check from Vault. Keep `⌘F` for search, `⌘O` for open, `⌘L` for lock, and `⌘,` for settings. Show Upgrade to PassLock Pro below the list only for free users.

- **Mac menu bar.** [Native commands](../Apps/macOS/KakaMacCommands.swift) follow the key window and recheck App Lock and modal state on invocation. Use ⇧⌘N for New Vault, ⌘O for Open, ⌥⌘O for Switch Vault, ⌥⌘N for Add Item and ⌘S for Save. Keep ⌘N for New Window. Tools uses ⌘1 through ⌘4 for Vault, Authenticator, Password Generator and Security Check. When editing, disable navigation that could replace a draft. Disable Save during attachment import or a pending write.
- **Download for iOS.** Opening the [Mac detail page](../Apps/macOS/KakaDownloadIOS.swift) or pressing Refresh requests the public listing for app ID `1669178334` through [Apple Lookup](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/iTuneSearchAPI/LookupExamples.html). Use the Mac locale’s two-letter region when available. Display the store title, artwork, developer, version, price, description and separate iPhone and iPad galleries. Use the validated product URL for the link, copy action and locally generated QR code. If the first request fails, offer Retry and the [region-neutral store link](https://apps.apple.com/app/id1669178334). Keep the previous result visible if a refresh fails. Send no vault data. Only the Mac host needs outbound network access for this page.
- **Settings.** Group Manage Vaults, Security Check and Password Generator together. Show the number of affected items when the current vault has flagged passwords. About shows the app identity and version above two groups. The first opens the localized privacy policy and user agreement. The second opens a support email draft and the App Store listing.
- **Authenticator.** [KakaAuthenticator](../Apps/Shared/KakaAuthenticator.swift) explains that the feature is unavailable. It accepts no account secrets and generates no TOTP codes.
- **Motion.** [Onboarding](../Apps/Shared/KakaIntroductionPager.swift) uses a horizontally paged `TabView` on iOS and `NSPageController` on macOS. Place progress dots immediately above Continue or the main paywall button and update them as the page changes. Support clickable dots and arrow keys on Mac and adjustable progress with VoiceOver. Push setup instructions and terms above the current page and return to the same page. Use short slides and fades between onboarding, vault creation, and the workspace. Give brief feedback for button presses, suggested names, illustrations, the AutoFill demo, plan selection, and notices. Respect Reduce Motion and avoid implicit animations across the whole navigation stack.
- **Apple conventions.** Follow Apple’s guidance for [tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars) and [sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars). Use system fonts and SF Symbols, respect safe areas, and leave room for scrolling. Follow the [accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility) and [typography](https://developer.apple.com/design/human-interface-guidelines/typography) guidelines. Aim for touch targets of at least 44 × 44 pt. Support Dynamic Type, VoiceOver, Reduce Motion, and Reduce Transparency. Mask sensitive values by default.
- **Current scope.** The [offline gallery](../Design/PassLock-3/Pages/index.html) preserves early prototypes. Its screenshots are historical references. Use the purple theme above for current visual reviews. The in-app screen browser and demo vault have been removed. The app works directly with the files users select. Import from third-party password managers, UIKit migration, system AutoFill, and real purchases are pending. The projects configure 55 locales. New item screens, errors, and accessibility text still need individual reviews.

### Onboarding, Pro, and Transparency

[Onboarding](../Apps/Shared/KakaIntroduction.swift) covers local storage and photos, a sample sign-in, manual backups and device changes, then the Pro offer. Allow swiping immediately. Omit the brand row, legacy import shortcut, and top Back and Skip buttons. Below Continue on the first page, keep the UIKit app’s [privacy and terms URLs](../Apps/Shared/KakaBrand.swift) for Simplified Chinese, Traditional Chinese, and other languages. Open them in the system browser only on request. The second page demonstrates password AutoFill in apps and on websites and explains how to enable it. Both Close and Continue for Free on the last page lead to vault setup for new users. Settings does not offer an onboarding replay. Once implemented, legacy user detection takes precedence over new-user onboarding. See [Apple’s onboarding guidance](https://developer.apple.com/design/human-interface-guidelines/onboarding).

The [standalone paywall](../Apps/Shared/KakaPaywall.swift) is available from Settings → Explore Pro and, for free users on Mac, the bottom of the sidebar. The last onboarding page and standalone paywall share the same crown artwork, plan selector and illustrated benefits. Keep checkout visible below the list when space permits. Include it in the scrollable list in short windows, landscape views and accessibility text sizes. Each benefit occupies one native SwiftUI `List` row. Add new benefits to `KakaProBenefit.items` with a stable ID, icon, and localized copy. Wrap long labels and stack plans vertically at larger text sizes. Show annual and individual lifetime options only, with annual selected by default. Selecting lifetime updates the price, button, and description, makes the one-time payment clear, and removes trial messaging. Both screens retain Restore Purchases, Close, terms, and privacy information. See [Apple’s in-app purchase guidance](https://developer.apple.com/design/human-interface-guidelines/apple-in-app-purchase).

[Transparency](../Apps/Shared/KakaTransparencyPages.swift) puts the [GitHub repository](https://github.com/MeloDreek/PassLock_Apple) first. Users can open or copy the URL. Show local storage, shared-key limitations and third-party components on the same page. Keep Help & Feedback in the toolbar. All text and illustrations work offline. When dependencies change, verify versions, purposes, copyrights and license terms against the pinned packages.

The key illustration represents the possible values of a 256-bit key defined by [FIPS 197](https://csrc.nist.gov/pubs/fips/197/final). [GCM](https://csrc.nist.gov/pubs/sp/800/38/d/final) authenticates encrypted contents and associated data. Explain the effect of the shared key separately. Anyone with the vault file can open it in another copy of the app. App Lock only restricts access on the local device.

## 1. Local files and offline access

Starting in 3.0.0, creation, editing, deletion, preferences, and attachment handling all run locally. The app does not create online accounts, upload in the background, or write new data to CloudKit, iCloud Drive, iCloud key-value storage, or the synchronizable keychain.

On iOS, apply complete file protection to every vault created or imported by the app and exclude each file from system backups. On Mac, users choose the location. Their chosen folder may participate in cloud sync or backups. Set and verify backup exclusions for the app’s private index and staging directories. Explain how device backups differ from manual exports. See [Apple’s backup exclusion documentation](https://developer.apple.com/documentation/foundation/urlresourcevalues/isexcludedfrombackup).

Users can transfer files manually between iPhone, iPad, and Mac through Files or Finder. When a user chooses cloud storage, the selected file provider controls uploads.

### Vault documents

**One file per vault.** Each vault has an independent `<name>.passlock` file. Its name is visible to the system, so keep passwords and account names out of filenames. The file contains items, images, notes, favorites, and password history. Vault identity is independent of the editable display name. Single-item sharing and multi-vault archives require separate designs. Both apps register `com.kakainc.passlock.vault` and use system file pickers to read selected files.

**Naming.** A fresh installation creates no default vaults. Users must name and create the first vault or open an existing file. Use the same [name form](../Apps/Shared/KakaVaultNameForm.swift) for the first vault, additional vaults, and renaming. Offer Personal, Family, Work, Travel, Study, and Finance as editable suggestions. Mark the selected suggestion with a checkmark and respect motion preferences. Show the vault’s door frame, hinges, and dial markings in the illustration and adapt its brightness to the current appearance.

Keep `.passlock` fixed on the right of the field. If the user pastes a valid full filename, show only the editable name. Normalize to NFC, trim surrounding whitespace, and strip one optional extension. Reject empty names, hidden names, path characters, control characters, and filenames over the limit. Check for duplicates case-insensitively. Show errors inline and disable submission. Check again when writing and prevent overwrites. On a conflict, keep both the user’s input and the existing file intact.

**Platform entry points.** On iPhone and iPad, reopen the latest valid vault at launch. Selecting the vault name opens the list for switching, managing, creating, or opening vaults. On Mac, show the [welcome window](../Apps/Shared/KakaMacWelcome.swift) after onboarding and present the name form when no vault exists. Subsequent launches show New, Open, and Recents before entering the system split view. Selecting the toolbar filename opens Switch Vault, with actions to create, manage, open or export a vault. Order recent vaults by when they were opened. Propagate renames to pins, the current selection, and other windows.

**iOS file access.** Use the app’s `Documents` directory as the primary storage location. Enable [UIFileSharingEnabled](https://developer.apple.com/documentation/bundleresources/information-property-list/uifilesharingenabled) and [LSSupportsOpeningDocumentsInPlace](https://developer.apple.com/documentation/bundleresources/information-property-list/lssupportsopeningdocumentsinplace) for access through Files. Refresh the directory when returning to the foreground. [Migrate](../Packages/PassLockKit/Sources/PassLockKit/KakaVaultMigration.swift) only valid empty vaults from the earlier 3.0 prototype. Preserve originals on name collisions and update recent and pinned entries.

**Saving a copy.** Select a source in [Switch Vault or Manage Vaults](../Apps/Shared/KakaVaultPages.swift). The default is the active vault. [Backup & Restore](../Apps/Shared/KakaTransferPages.swift) always uses the active vault. Check the active file against its last loaded bytes or validate an inactive file before exporting its original bytes. Keep the open document and recent file order unchanged. Users select the destination with Save a Copy to Files… on iOS or Export Vault Copy… on Mac. Mac users can also reveal the original in Finder. Changes to the original require a new backup.

**Opening an external file.** Wait until the window is in the foreground and the app is unlocked before processing system URLs. Validate files opened from a picker, Files, or Finder and show an [import preview](../Apps/Shared/KakaImportPreview.swift). Users can select an existing destination vault or Open as a separate vault. Previewing alone creates no file or bookmark. When opening separately, iOS copies the file to local storage. A byte-identical file with the same name reuses the existing vault. If the contents differ, refuse the overwrite. Mac opens the original in place.

**macOS file access.** Use `NSSavePanel` and the user-selected file read/write entitlement. Preserve input on cancellation. Require authorization to write to a location or replace a file. Follow [Apple’s sandbox file access guidance](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox) to store [security-scoped bookmarks](../Packages/PassLockKit/Sources/PassLockKit/KakaMacVaultFiles.swift). Check validity on restore, refresh stale bookmarks, and release access after use. Show the actual path. One offline file must not block other vaults. Keep compatibility with legacy sandbox locations.

**Finder and Recents.** Use [UTTypeIcons](https://developer.apple.com/documentation/bundleresources/information-property-list/utexportedtypedeclarations/uttypeicons) to specify the brand badge and file type label. Use the same [system document icon](../Design/PassLock-3/Pages/Mac/vaultDocument.png) in Finder and the list. Display the filename including `.passlock` above the containing folder. Show the full path on hover. Control-clicking or right-clicking targets the row under the pointer. Remove from Recents preserves the original, which reappears when reopened. Move to Trash requires confirmation of the name and full path, followed by checks of the bookmark, file identity, and content digest. On failure, keep the file and bookmark. Never fall back to permanent deletion.

### Item model and interface

The item model draws on 1Password’s [item categories](https://support.1password.com/item-categories/) and [password history](https://support.1password.com/item-history/). Add Item offers 13 templates. One column starts with .passlock import, followed by the template groups and external password sources. Lists expand to fit the detail pane. Login allows an empty username. Standalone Password stays available for existing items only. Private Photos groups related images and retains the stored identifier `photos`. [KakaVaultDocument](../Packages/PassLockKit/Sources/PassLockKit/KakaVaultDocument.swift) defines the data model. [KakaItemPresentation](../Apps/Shared/KakaItemPresentation.swift) supplies localized labels, icons, and list summaries. Each vault, item, attachment, website and password version has its own UUID. Persist types and fields using stable English identifiers so a locale change leaves user data intact.

| Category | Specific fields | Password history |
| --- | --- | --- |
| Login | Username, password, websites | Yes |
| Standalone Password (existing items only) | Password, websites | Yes |
| Secure Note | Note text | — |
| Credit or Debit Card | Name on card, card number, expiration date, security code, bank name | — |
| Wi-Fi | Network name, password, security mode | Yes |
| Private Photos | Ordered images | — |
| Identity Document | Name, ID number, date of birth, expiration date, phone, email, address | — |
| Passport | Name, passport number, issuing country or region, date of birth, expiration date | — |
| Bank Account | Bank name, account holder, account number, branch, websites | — |
| Membership | Organization, member name, membership number, expiration date, websites | — |
| Email Account | Email address, password, websites, host, port | Yes |
| Software License | Product name, license key, registered email, websites | — |
| Server | Host, port, username, password | Yes |
| API Credential | Organization, host, username, access token, expiration date | — |

**Viewing and editing.** The [item detail page](../Apps/Shared/KakaDetailPages.swift) shows the title, category, and vault at the top, flanked by Favorite and Edit. Group populated fields, password history where supported, notes or body text, and photos below. Editing creates a draft of the original item. Saving updates that same item. Center the category symbol above the template name and vault filename. Put Save at the upper right of the Mac toolbar with ⌘S and at the bottom center above the keyboard or safe area on iOS. Disable saving during photo import. Every item requires a title. Existing Standalone Password items require a password. Private Photos requires at least one image.

**Websites.** Store each supported item's ordered addresses as `websites: [KakaWebsite]`. Each object has `id`, `url`, `createdAt`, `updatedAt` and `createdAtIsEstimated`. Use the record ID for field focus and selection. On save, trim surrounding whitespace, discard blank rows and keep the first occurrence of each exact UTF-8 address. Retain distinct paths and queries. Editing an address preserves its ID and creation date. Reordering leaves timestamps intact. Each address can be copied separately. Search only normalized hostnames. The first-address accessor is a convenience for existing callers.

**Attachments.** Use a single full-width Photos menu with Choose from Files and Choose from Photos. Both sources are available on iPhone, iPad, and macOS 13 or later. Use the file picker on macOS 12. Tap to preview a square thumbnail. Hold and drag within the editor to reorder images. Releasing outside the grid cancels the move. Keep image data out of system drag sessions. Use a small corner button for removal and offer equivalent move actions to VoiceOver. Allow up to 12 images per item, up to 8 MiB each. The entire archive, including serialization and encryption overhead, must fit within 64 MiB.

**Password history.** Store both current and prior versions in `passwords: [KakaPassword]`. Each contains an `id`, the exact `password`, `createdAt`, `createdAtIsEstimated` and an optional `replacedAt`. At most one version is active. It must be first and have no replacement date. A cleared field may have only historical versions. The `password` and `history` accessors derive their values from this array. Password checks and future AutoFill lookups use only the active version.

On commit, compare UTF-8 bytes with the saved version. If different, close the previous version at the commit time, keeping its ID and start date. Start a new version only for a nonempty value. Discard intermediate drafts. Editing metadata or retyping the same value leaves all versions unchanged. A confirmed restore creates a fresh lifetime and retains the original historical record. It changes only this file. Show exact start and end times to the second where known. Deletion removes the item, versions and photos from the vault. Existing backups remain unchanged.

**Lists and search.** The [vault list](../Apps/Shared/KakaVaultPages.swift) supports category, favorite, and password check filters, with sorting by modification date, creation date, or name. Within the current vault, search titles, categories, summaries, and website hostnames. Depending on the category, summaries use only usernames, email addresses, bank names, network names, organizations, or product names. Exclude passwords, password history, notes, numbers, tokens, attachments, and URL parameters. Generate login icons locally from titles. Do not send domains to external icon services.

**Security tools.** The [generator](../Apps/Shared/KakaGenerator.swift) offers random passwords, memorable passwords and numeric PINs. Display numbers and symbols in distinct colors, keeping visual line breaks out of the copied or inserted value. Respect Reduce Motion when animating the [die](../Apps/Shared/KakaDieArtwork.swift). Limit [security checks](../Apps/Shared/KakaSecurityPages.swift) to current nonempty passwords in the open vault. Mark a password as weak if it has fewer than 12 characters or fewer than four distinct characters. Match reused passwords by identical UTF-8 bytes. An item can appear in both groups, but count it only once in the overall total of affected items. Clear the clipboard after 30 seconds by default. Additional choices are one minute, five minutes, or never. On iOS, request a local-only copy with an expiration time. While the Mac app is running, check the pasteboard change count before clearing to preserve newly copied content.

### File format and saving

[KakaVaultArchive](../Packages/PassLockKit/Sources/PassLockKit/KakaVaultArchive.swift) defines the single-file format. The filename and header are visible to the system. Keep secrets out of vault names.

| Order | Field | Format |
| --- | --- | --- |
| 1 | Magic bytes | `PassLock.Vault/1\n` ending in one newline byte |
| 2 | Vault UUID | 16 bytes, stable across renames |
| 3 | Remaining length | Unsigned 4-byte big-endian integer covering the nonce, ciphertext, and authentication tag |
| 4 | AES-256-GCM payload | A fresh 12-byte nonce generated by CryptoKit for each seal, followed by the ciphertext and a 16-byte authentication tag |

The first three fields form the GCM additional authenticated data. The payload encodes a binary property list containing the internal version, vault UUID, complete items, password history, and attachment bytes. On read, check the size, magic bytes, and length before authentication. Decode only after authentication, then verify the vault UUID, internal version, and item and attachment constraints.

New saves use payload schema 3 inside the existing encrypted envelope. All items encode both object arrays, even when empty. Reject mixed legacy fields, invalid record identities and multiple active passwords. Read schemas 1 and 2 through [the credential migration](../Packages/PassLockKit/Sources/PassLockKit/KakaCredentialRecords.swift). Map `values.website` or the older string array, `values.password` and `history` into the new records. Retain original revision IDs and end times. Derive missing IDs from the item ID and a stable slot, without including credential values. Estimate missing start times from the preceding replacement time or item creation time. Flag estimates and omit them from exact date displays. Opening alone leaves file bytes unchanged. The next successful write upgrades the payload and older clients must reject it. See the [schema migration](../Packages/PassLockKit/Tests/PassLockKitTests/KakaWebsiteTests.swift) and [record lifetime](../Packages/PassLockKit/Tests/PassLockKitTests/KakaCredentialRecordTests.swift) tests.

When opening a prototype `PassLock.Empty/1` file, create an empty document in memory with the original UUID. Upgrade the on-disk file only upon the first successful item save. UIKit data follows a separate migration path.

**Key management and limitations.** Debug and Release builds of both main apps read the same 32-byte AES key from the 2.7.0 project through a [local key resource](../Apps/Shared/KakaVaultKey.swift). There is no additional master password. The key is independent of App Lock. Neither sync the key between devices nor generate a substitute when it is missing. Reject creation and opening if the resource is missing or has the wrong length. Keep the key out of vault documents, preferences, and AutoFill extensions.

**Anyone with a vault file and the shared key distributed in the app can decrypt all contents, including password history and photos.** App Lock cannot protect a backup copied to another device. GCM can reveal damage and unauthorized changes, but anyone with the same key can also produce a valid file. Excluding the key from Git leaves this distribution risk in place. Review this limitation separately before release. See [MITRE CWE-321](https://cwe.mitre.org/data/definitions/321.html).

[KakaVaultStore](../Packages/PassLockKit/Sources/PassLockKit/KakaVaultStore.swift) accepts only regular files within the size limit. Creation must never overwrite a file of the same name. For updates, create a new encrypted snapshot. Use the system file coordinator to verify that the vault ID and disk bytes still match the opened file, then replace it atomically. Each item save updates its revision ID to keep stale drafts from overwriting newer changes, even with identical timestamps. If another window or external tool changed the file, report a conflict and require the user to reopen it for review. Also check the disk contents before exporting a copy to detect a different vault substituted under the same name. Refresh the bookmark after a successful replacement on Mac.

### Item imports and conflict resolution

- **Preview.** Imports from Add Item default to an [item-by-item comparison](../Packages/PassLockKit/Sources/PassLockKit/KakaImportPlan.swift) against the current vault. Open Existing Vault, Files, and Finder default to a separate preview, with the option to choose a destination. Changing destinations clears previous decisions and recomputes the plan. With no destination selected, preview the entire vault. All, New, Conflicts, and Duplicates filter only the display. Verify the total number of selected items before committing.
- **Duplicates and conflicts.** Skip identical content even when IDs differ. Filter duplicates within the source as well. Preselect only new items. Flag different content as a conflict when the item ID matches or a category-specific identifier matches within the same category. For logins, match the username and any shared exact hostname. Count distinct candidate items across all matching hostnames. Use the title and username only when there are no websites. For Standalone Password, Secure Note, and Private Photos, flag matching titles within the same category. Skip conflicts by default. Offer Keep both, assigning a new ID to the incoming item if needed. Offer Merge only with a unique destination of the same category.
- **Merging.** Ask for confirmation before committing. The [merge implementation](../Packages/PassLockKit/Sources/PassLockKit/KakaVaultDocument.swift) takes the incoming title and populated fields, retains other local fields, and keeps the favorite flag if either item was a favorite. Keep both notes. Preserve local website order and append distinct incoming addresses. If both sides edited the same address differently, keep both and assign the incoming copy a fresh ID. When an incoming history already closes a local password version, retain that original replacement time. A restored password may have the same bytes and a new start time. Preserve local image order and append new images, deduplicating by raw bytes. Compare password changes by UTF-8 bytes, retaining the previous nonempty password in history. Deduplicate history by password bytes and replacement time, then sort newest first. On a repeat import, treat a match that already contains all incoming content as a duplicate.
- **Commit.** Recheck source and destination snapshots before writing. Make a single atomic update to the destination only. If either side changed, selections are invalid, or the merged result exceeds capacity, abort the entire batch and preserve the originals. See the [import regression tests](../Packages/PassLockKit/Tests/PassLockKitTests/KakaImportPlanTests.swift).

**Backups and future work.** Before uninstalling or moving to another device, save each file outside the app directory and verify that it opens. Last-backup timestamps, change reminders, and single- or multi-item exports are pending. Sync with private cloud drives or NAS storage will require a separate design for versioning and conflict resolution.

### Device-level App Lock

All windows share one [lock session](../Apps/Shared/KakaLockSession.swift). When creating or first importing a vault, users who have no lock can enter and confirm a six-digit passcode or defer setup. Reopening a registered vault does not repeat the prompt.

Once enabled, require authentication on a cold launch, after manual locking, and when the background timeout expires. The default delay after leaving the app is five minutes. Available options are Immediately, 5 minutes, 10 minutes, 30 minutes, 1 hour, and Never. Never disables only the background timer. Retain the prototype’s one- and 15-minute settings until the user changes them.

On iOS and iPadOS, obscure the app switcher preview when the privacy cover or App Lock is enabled. On Mac, omit the branded overlay when the app loses focus. Keep the timer running and lock all windows when it expires. Pass URLs from Finder or Files to the document handler only after successful authentication. Authenticate before changing the passcode, disabling protection, changing the timeout, or toggling biometrics in Settings.

Use the [numeric keypad](../Apps/Shared/KakaLockScreen.swift) to set, confirm, enter, and reset the app passcode. Retain the UIKit app’s digits 0–9, backspace, and passcode dots. Accept mouse, touch, hardware number keys, and backspace. Advance automatically to confirmation or verification after the final digit. On the iOS unlock keypad, always show a biometric button beside zero, including on simulators. Use the Touch ID symbol on devices reporting a fingerprint sensor and Face ID otherwise. If unavailable or disabled, explain how to proceed after a tap and keep the keypad active. Only show passcode recovery after enrollment.

[App Lock](../Packages/PassLockKit/Sources/PassLockKit/KakaAppLock.swift) derives a verifier using an independent random salt and PBKDF2-HMAC-SHA256. In Debug and Release on both platforms, the [local store](../Packages/PassLockKit/Sources/PassLockKit/KakaAppLockDefaults.swift) writes the salt, verifier, passcode length, optional biometric enrollment state, and failure count to `UserDefaults.standard` under `PassLock.v3.appLock.record`. Never store the plaintext passcode. The app does not sync this record across devices or include it in `.passlock` files. After five failed attempts, wait 30 seconds. Double the delay after each further failure, up to 15 minutes.

Routine startup, verification, and settings changes do not query the keychain. The `PassLock.AppLock.Enabled` file under Application Support serves only as an enabled flag. If an earlier V3 build left an empty marker and local preferences have no record, remain locked. Read the previous keychain entry for this build only after the user selects Continue. The system may request authorization. After successful migration, retain the original entry and require normal unlocking. Stay locked and allow a retry if the user declines authorization, the record is corrupt, or the newer marker still exists but its record is missing.

[UserDefaults](https://developer.apple.com/documentation/foundation/userdefaults) preference files are unencrypted and may be restored by system backups. Anyone who obtains the file can try short passcodes offline, outside the app’s retry delays. App Lock limits interface access only. Keep the vault key, login items, and attachments out of preferences.

Offer Face ID or Touch ID on supported devices. Enable quick unlock and Forgot Passcode only after successful enrollment in the app. Use the system’s [biometrics-only policy](https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthenticationwithbiometrics), verify the original enrollment state, and disallow fallback to the device passcode. If enrollment changes, require the existing app passcode to set up biometrics again. There is no unauthenticated reset if the user forgets the passcode and has no working biometric option. App Lock is independent of document encryption and the legacy screen passcode.

## 2. Upgrades and read-only iCloud migration

The legacy reader is available for compatibility tests. The following flow is planned. The main apps do not currently collect UIKit or iCloud data automatically.

1. At launch, distinguish a completed migration, an in-place upgrade, a fresh installation, and an unconfirmed identity. Check local evidence such as the legacy container, preferences, and screen lock. Respect the old lock and data ownership. Recover any items that never uploaded as a separate local step. Offline use, signing out of iCloud, or declining a cloud import must not block local access.
2. Show migration guidance automatically for returning users. Explain the data sources, what will be retained, and required space. Read the old private iCloud database, attachments, and essential key-value configuration only after explicit consent. On a new device with no local traces, offer an entry point to import from legacy iCloud. Allow skipping, retrying later, and checking again manually.
3. Read the original data without modifying it. Decrypt, deduplicate, and review conflicts. Write the result to a local `.passlock` file using the selected encryption scheme. Read back every item and verify history, attachments, and counts. Report successes and outstanding items. Support resuming after interruption without creating duplicate records. Preserve originals and never write back, clear, or change legacy cloud data.
4. Restrict migration privileges to the main apps’ compatibility module. Stop automatic cloud tasks after migration. Extensions must not access iCloud. See the [migration and acceptance checklist](Data-Migration.md).

## 3. Pricing, existing purchases, and open source

### Proposed entitlements

Both paid options grant the same Pro features. The current preview enforces no plan limits, processes no transactions, and makes no charges. Every category currently supports multiple photos. All five categories with a password field retain history. Document capacity limits still apply.

| Plan | Features |
| --- | --- |
| Free | One vault, unlimited passwords, and one image per item. Includes Password Generator, App Lock, AutoFill, basic security checks, migration, backup, restore, and export. |
| Pro | Multiple vaults, multiple images per item, and automatic password history. |

**Existing data.** After migration or a subscription lapse, users must retain read and write access to existing vaults and items, including password changes, backup, and export, even above free limits. Keep all attachments and allow access to existing history. Check entitlements only when adding a vault, attaching more images than the free plan allows, or recording a new password revision.

**Illustrative prices.** The Simplified Chinese preview shows ¥48 per year or ¥88 for lifetime access. Other locales display US$6.99 per year or US$12.99 for lifetime access using local formatting. Final pricing, limits, and product IDs remain open.

Once purchases are integrated, load localized prices from the store. Verify subscription group eligibility following [Apple’s introductory offer guidance](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-introductory-offers-for-auto-renewable-subscriptions/). Eligible annual subscribers can try Pro free for three days. The plan then renews annually and can be canceled at any time. Clearly display renewal price, billing period, and cancellation instructions. Offer a trial only when eligibility is confirmed.

Review legacy lifetime purchases, active and past subscriptions, special grants, and earlier cloud sync commitments separately. Evaluate native StoreKit 2 first and decide how to cover compatibility gaps. Main apps handle purchases and restores. Transaction state must never cause cloud deletion, vault locking, or data loss. Migration, reading, copying, backup, and recovery remain available regardless of plan limits. No PassLock account is required. Daily local use works without online receipt checks. Store purchases, restores, and user-approved legacy cloud imports may use the network.

### Open-source scope

Before submission, confirm the project license, trademark terms and redistribution rights for all artwork, including the Wakemusic crown. Verify that the [PassLock repository](https://github.com/MeloDreek/PassLock_Apple) opens without signing in. The app ships the same repository link and release wording in every configuration.

Review source code, commit history, assets, build logs, and archives before making the repository public. Keep production keys, private fixtures, signing materials, and user files out of Git. Both main apps bundle the local build input `LocalOnly/Legacy-2.7.0/Key/legacy-aes256.key` in Debug and Release. Neither extension bundles this resource. Use an independent key for public tests. Public source alone cannot reproduce a build compatible with vaults created using the original key. Never distribute caches or app bundles containing the shared key as public test attachments.

## 4. Projects and platforms

Keep `PassLock.xcworkspace` with two separate Xcode projects at version 3.0.0. Use SwiftUI on iOS and iPadOS 15.0 or later and native macOS 12.0 or later. Bridge to AppKit as needed for windows, menus, file handling, drag and drop, and system extensions. Keep complete implementations for the minimum OS versions and guard newer APIs with availability checks.

The local Swift package shares models, file formats, cryptography, migration, and access policies. It pins [SmartCodable 7.0.1](https://github.com/iAmMccc/SmartCodable/releases/tag/7.0.1) through SwiftPM and uses `SmartDecodable` for legacy record preflight checks.

Prefix first-party types and Swift source filenames with `Kaka`. Keep the SwiftPM manifest `Package.swift` and third-party dependency names unchanged. Only iOS and iPadOS show a launch screen. Native macOS opens its window directly.

Both main apps link RevenueCat, Kingfisher, and SwiftCSV via SwiftPM. Keep these dependencies out of the AutoFill extensions. Use native pickers and ImageIO to handle photos. Purchases and bulk CSV import are pending. Avoid unrelated network requests at launch. Keep passwords, website lists, and attachments away from third-party services and private images out of unencrypted disk caches.

## 5. Localization

Use **密码卫士** for Simplified Chinese (`zh-Hans`) and **PassLock** everywhere else, including Traditional Chinese and Hong Kong variants. The main apps and extensions share `InfoPlist.xcstrings`. The launch screen uses the same display name. Use support@kakainc.com for all locales.

Use the [App Store Connect localization list](https://developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations/) as the reference for coverage. The checklist below includes 50 languages and regional variants. Track additions, enable all supported locales in both apps and extensions, maintain store metadata separately, and retain extra regional variants from earlier releases.

The checklist uses BCP 47 language and region tags. English source strings can map to US English. Provide separate regional translations where required. Explicitly map project codes to those accepted by App Store Connect at submission.

```text
ar     bn     ca     zh-Hans  zh-Hant  hr     cs     da     nl     en-AU
en-CA  en-GB  en-US  fi       fr       fr-CA  de     el     gu     he
hi     hu     id     it       ja       kn     ko     ms     ml     mr
nb     or     pl     pt-BR    pt-PT    pa     ro     ru     sk     sl
es-MX  es-ES  sv     ta       te       th     tr     uk     ur     vi
```

Localize each feature during implementation. Cover string catalogs, Info.plist descriptions, file opening and migration errors, permission prompts, accessibility labels, AutoFill, and menus. Give translators screen context, the action behind each button, variable meanings, and security consequences. Distinguish the app passcode, login passwords, recovery credentials, and vaults. Translate for context. Test placeholders, plurals, date and number formats, long labels, right-to-left layouts such as Arabic, VoiceOver, and missing translations. Never translate or reformat passwords or user content.

## 6. Password AutoFill

Each project contains an AuthenticationServices Credential Provider extension. The extensions do not yet supply credentials. Planned support includes setup instructions, service matching, system suggestions, manual search, authentication, selection, and cancellation.

Use each distinct HTTP or HTTPS hostname in `KakaItem.websiteHosts` as an exact service candidate for the same login. Never infer related domains. Remove stale associations when an address changes. The main app will publish a minimal encrypted credential snapshot locally and maintain the system identity index. The extension will have read-only access and no root key for the full vault. Release only the current password after authorization. Exclude history, images, and notes. Keep lock policies consistent between the main app and extension. Require interaction when silent verification is unavailable.

Test invalidation after creating an item, changing a password, deleting data, importing, switching vaults, and locking. Test offline use, a terminated main app, first launch before migration, similar domains, the same site in multiple vaults, and the oldest supported OS on each platform. Reject stale credentials whenever the index is out of date.

## 7. Release acceptance criteria

- An in-place upgrade preserves existing data. Declining import triggers no legacy cloud reads. Approved migration is read-only and stops automatic iCloud writes afterward.
- A clean Mac can restore an iPhone export with photos. The reverse transfer also works.
- Authorized local features work offline. Users can retrieve all their data even when purchase status is unknown.
- Both platforms recognize existing entitlements and restore purchases correctly.
- AutoFill respects App Lock.
- All features ship with their localizations.
- The public repository and distribution builds pass the sensitive-material review.
