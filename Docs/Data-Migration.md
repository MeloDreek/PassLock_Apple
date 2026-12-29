# PassLock 3.0.0 legacy data migration and release checks

The [technical specification](Technical-Specification.md) takes precedence. See also the [architecture overview](Architecture.md) and the [refactoring plan](Refactoring-Plan.md) for the implementation order.

**Migration writes only to the local device.** On upgrade, the app checks for legacy directories and preferences and offers an import before new-user onboarding. Users can import local data independently. Reading legacy iCloud data requires explicit confirmation and the matching iCloud account. Save the results in encrypted `.passlock` files and keep all originals. Version 3.0.0 does not sync automatically. Migration requires neither a purchase nor an App Store sign-in.

This report covers commit `9bd46e1` of the legacy repository, marked as version 2.7.0 (24). The UIKit project has since received fixes for package references and Xcode 27 deployment targets. Source locations refer to the original snapshot.

## Using the importer

Open **Import from PassLock 2** in Vault or Settings. The first vault screen and Mac welcome window also provide access. Choose the local preview to work offline. The iCloud preview requests confirmation before any cloud operation. A protected legacy installation requires App Lock in version 3 and verification of the old PIN. The importer never copies the old PIN into the new lock.

Review each group and select individual records or whole groups. The preview shows titles, item types and attachment and revision counts. Passwords stay hidden. Conflicts, saved website bookmarks, copied passwords and locally recovered records tied to a previously missing profile require explicit selection. Select a conflicting record to keep a separate copy. Open a resulting vault to use it with AutoFill.

**What changes on disk.** The [host](../Apps/Shared/LegacyMigration) owns consent, access to the App Group, preferences and private CloudKit database. The [package](../Packages/PassLockKit/Sources/PassLockKit/LegacyMigration) validates the encrypted source, converts entries, detects repeats and creates local vaults without overwriting existing files. Each output has its own identity. An encrypted write-ahead journal in Application Support tracks verified outputs across retries, edits and renames. Moving an output outside the local library or deleting it makes the source eligible for import again. No active sync runs after migration.

**Limits.** Each source can hold up to 128 MiB of encrypted record text and 2 GiB of encrypted images. The image buffer keeps at most 16 MiB of ciphertext in memory and spills the rest to an anonymous temporary file. Large groups split into separate archives. An item must fit one 64 MiB archive with at most 12 photos of 8 MiB each. Unreadable items and items with missing or unsupported attachments stay in the original source and trigger a preview warning. Old theme colors, sync flags, profile settings and website icon caches remain in the originals.

**Verification scope.** An isolated iOS simulator installed the new host over a test host using UIKit 2.7.0 storage code and the original bundle identifier. An independent reader compared 4 output vaults, 48 items, 16 login URLs, 32 prior passwords, 12 favorites and 48 ordered images. All 96 source files and the vault metadata remained identical. A second import skipped all 48 items. A separate upgrade with a synthetic four-digit lock required a new App Lock and rejected an incorrect old passcode before showing any item titles. To run the corresponding optional package test, set `PASSLOCK_FIXTURES` to the private synthetic compatibility fixture root and `PASSLOCK_UPGRADE_FIXTURE` to the generated 48-item directory containing `Local` and `GroupDefaults`. Keep both outside Git.

**Physical upgrade.** On an iPhone, a separate test app used the UIKit 2.7.0 storage code to create the same mix of fictional records in its own Documents directory. Installing the 3.0 test host over it preserved all 96 source files byte for byte. A separate reader verified the converted fields, timestamps and image order. After relaunch the importer skipped all 48 items. The Mac reopened all four vaults and a separate Mac backup survived a round trip through the iPhone unchanged.

**CloudKit.** Synthetic records covered account mismatches, field validation, server dates, missing files and attachment reads. A signed iPhone test build also read the development and production private databases. It verified the account, previewed the records, restored the selection in temporary local storage, reopened the archives, checked for duplicate imports and removed the temporary output. No cloud records were changed.

Some legacy bookmarks omit `recordWebId` or store a short placeholder. Only the private CloudKit website importer substitutes the verified server record name in these cases. An unrelated full ID, a mismatched owner or a missing URL and host still fails validation. Bookmarks remain opt-in and do not supply credentials to AutoFill.

## 1. Verified encryption paths

The main app, extension and shared library use the same path in the reviewed source. `UserInfoManager.init` calls `StringEncoder.aesKey()`, decodes the Base64 result and passes a `SymmetricKey` to `CryptoHelper`. The app reconstructs the same key from bundled material for every user and vault. Someone with the matching key material and a copy of the ciphertext may be able to read its contents. Changes in later versions cannot revoke access to copies already made.

| Data | Legacy encoding | Compatible reader |
|---|---|---|
| Strings for items, cached profiles, lock settings, vault configuration, websites and clipboard history | JSON → UTF-8 → AES-256-GCM → `combined` → Base64 text | Strictly decode Base64. Authenticate with `AES.GCM.SealedBox(combined:)` and `AES.GCM.open`, then validate UTF-8, raw JSON fields and structure. |
| Login attachments and private images | Original file bytes → AES-256-GCM → raw `combined` bytes | Open the binary data directly. Skip Base64 and defer image decoding or re-encoding until after decryption. |
| Standard preferences, avatars and some CloudKit fields | Some are plain JSON, JPEG or structured fields | Read each source in its known format. Do not assume every file in a legacy directory is encrypted. |

The legacy writer supplied no additional authenticated data. In testing, `combined` was 28 bytes longer than the plaintext. It contained a 12-byte nonce, the ciphertext and a 16-byte authentication tag, in that order. Encrypting the same data twice can produce different bytes. Compare the underlying records when identifying duplicates. See [Apple’s definition of combined](https://developer.apple.com/documentation/cryptokit/aes/gcm/sealedbox/combined).

### Three cases that need special handling

1. **Alternative key storage.** `AES256Manager.readSymmetricKey` accesses the synchronizable Keychain and iCloud key-value store (KVS) per user, attempts RSA unwrapping and creates and saves a key if one is missing. The review found a deletion call during sign-out but no call to this reader in the active data path. It also found no evidence that the separate Objective-C `KakaAESUtils` handles primary records. Choose a decoder based on historical builds and fixtures. If these confirm another format, add a dedicated read-only decoder. Report missing keys directly and never call a reader that creates replacement keys.
2. **App Lock.** Encrypted settings store the screen PIN. The active setup and verification flows mostly use four digits. The model also declares six-digit and other optional fields. Face ID and Touch ID provide local authentication. **The legacy AES key is independent of the PIN.** Enforce the original access controls before granting access, even if the app can decrypt the data. If an existing lock record is corrupt, remain locked and start recovery. Never default to an unlocked state.
3. **Missing keys and plaintext.** The old `CryptoHelper` passes through its input when the key is absent and returns `nil` when authentication fails with a supplied key. The review found no confirmed plaintext user vaults. Parse known plaintext sources separately. Set aside potential plaintext items until historical evidence, structure and ownership all check out. Never retry a failed authenticated read as plaintext or overwrite an original with an empty model.

### First verification pass with isolated legacy source

The test compiled the legacy `StringEncoder.m`, `RandomNumberKey.m`, `CryptoHelper.swift` and the bundled SmartCodable 4.1.10 in a temporary directory. It extracted the persistent model fields and omitted UIKit presentation, ignored fields and CloudKit methods. All test data was synthetic. The test did not output keys or user content.

| Check | Result | Implementation requirement |
|---|---|---|
| Read text and binary data written by legacy tools with both CryptoKit and the old reader | Both readers agreed. The key was 256 bits. | Native CryptoKit can implement the compatible reader. |
| Wrong key, modified authentication tag and truncated ciphertext | All three were rejected. | Report unreadable data, retain the original and never count it as a successful import or an empty vault. |
| Write with no key | Both strings and binary data passed through unchanged. | New writes require a valid key. On failure, write nothing to disk. |
| Logins, notes and images across four vaults | All 12 samples passed the selected checks for record IDs, raw enum values, notes and attachment order. Login samples also covered two password versions, devices and Unicode bytes. | Separate storage from presentation. Preserve whitespace, password order and the original Unicode representation. |
| Serialize the four default vaults | All four `recordId` values were empty. | Use the owner’s namespace and `recordType` to distinguish vaults. |
| Lock structure and unknown enum values | The lock switch and synthetic PIN survived a round trip. The legacy library mapped unknown vault and item types to `recordType_password` and `password`. | Check raw enum values before permissive decoding and retain unknown records separately. |

These tests did not exercise signed sandboxes, historical on-disk samples, CKAsset downloads on hardware, complete migrations or extension calls. Before release, generate reproducible fictional accounts with each shipped format. Record the source version, expected fields and attachment verification results. Keep actual user vaults, decryption keys and signing keys out of the test repository.

### Second verification pass with the repaired UIKit build

Xcode 27.3 built version 2.7.0 (24) and its AutoFill extension. An isolated iPhone 17 simulator reached the Chinese welcome screen. A simulator test program linked that build’s AppGroupKit, SmartCodable and dependencies. It generated fixtures using the legacy models and encryption methods, wrote records and images to a dedicated directory using the original disk layout, and read them back successfully with the legacy reader. It avoided entry points that could write to the cloud or reset an existing vault.

To build the legacy project, open `PassLock - UIKit/PassLock.xcworkspace` and select the `PassLock` scheme. Keep the checked-in LocalSDK and Pods. The workspace’s `Package.resolved` pins external Swift package sources and versions. The 27-series SDK build uses an iOS 15 deployment target. The Mac Catalyst Debug build compiled without launching or accessing local user vaults. The AutoFill extension built and embedded successfully. System AutoFill still needs end-to-end testing.

The local `LocalOnly/Legacy-2.7.0/` fixtures include 12 items across the four vaults and three item types, 12 images, six simulated cloud records, seven configuration and extension cache files, one website and one password generator copy event. The cloud fixtures reproduce fields and attachment references without exporting production data. The standalone `KakaVerify.swift` uses only system frameworks. It verified raw bytes, history order, image decoding, metadata links and rejection of incorrect keys, tampering and truncation. Exclude this directory from the public repository. Both main apps bundle only `Key/legacy-aes256.key` from this directory in Debug and Release. Neither bundles the fixtures. The AutoFill extensions omit the key.

## 2. Preserve upgrade identity

The iOS app identifier was checked against [Apple’s public listing](https://itunes.apple.com/lookup?id=1669178334&country=us). The extension identifier was checked against the UIKit project and its built extension. Both platforms inherit the same base identifier from `Config/Shared.xcconfig` in Debug and Release. Build checks covered the iOS simulator and native macOS. The signed upgrade path from Mac Catalyst remains unverified.

The shared containers and access groups below come from the legacy app. Verify their configuration and signed entitlements in the new builds. A matching bundle ID alone does not establish [Keychain access group permissions](https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps).

| Identity | Legacy identifier or behavior | Preflight checks |
|---|---|---|
| Main app | `com.SecretVault.www` on iPhone, iPad and Mac Catalyst | Compare the store listing with the application identifier in historical signed builds. Check whether the old Mac app used a derived identifier. |
| Extension | `com.SecretVault.www.PasswordAutoFillExtension` | Verify the extension ID, embedding, AutoFill entitlement and system enablement on each platform. |
| App Group | `group.sharepassword.PassLock` | Confirm the main app and extension on each platform can read and write the same container. Resolve its URL using system APIs and avoid hard-coded sandbox paths. |
| Keychain | `$(TeamIdentifierPrefix)group.sharepassword.PassLock` | Check the expanded value in the signature, the group name supplied by the old reader and access on new devices. Test the data protection Keychain on Mac. |
| CloudKit | `iCloud.com.SecretVault.www` | Keep the old container association only in the main app for confirmed read-only imports. Check development and production separately, including the private database, default zone, indexes, record fields and role permissions. |
| iCloud KVS | `$(TeamIdentifierPrefix)com.SecretVault.www` | The main app’s compatibility module may read this on demand. Check the signed value, delayed delivery and disagreements between devices. |

Both projects can share a distribution plan. Whether an upgrade can replace an existing installation depends on the store record and signing. See [adding platforms in App Store Connect](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-platforms/), [App Groups](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups) and [macOS Keychain queries](https://developer.apple.com/documentation/security/ksecusedataprotectionkeychain).

**Native Mac release check.** Use an actual legacy Catalyst build to create local-only records, images in a nonpersonal vault, lock settings and extension credentials. Install the native Mac build over it, then verify the app container, group container, preferences and extension. The old Mac deployment target was 13.0. Separately test a clean install, offline file recovery and optional legacy cloud import on the new minimum of macOS 12.0. If the native app cannot read the old container, first provide encrypted export in a legacy build that still has access, or create a migration package readable by both apps. Verify the new app can import it. Never suggest uninstalling first or assume iCloud can recover local-only records.

## 3. Data sources and field mappings

### Local files and cloud records

**Check upgrades before enabling iOS file sharing.** The system exposes the entire Documents directory and cannot filter by filename extension. When the UIKit App Group was unavailable, Documents could contain the four `recordType_*` directories, `password_file`, `website`, `CopiedPasswords` and avatars in a user’s `UserConfig` directory. Test file visibility on an isolated in-place upgrade, including the interval before the first launch. If any legacy private content would be exposed, migrate it privately first or revise the release plan. Current automatic migration handles only empty vaults created by early builds of the new project. It leaves UIKit files in place.

The legacy `CoreData` directory primarily contains Swift models. Files and CloudKit records store the actual items. The app preferred the App Group container and fell back to Documents. Scan each location independently and record errors separately. Legacy path resolution and trailing slash handling differed before and after iOS 16. Verify actual file locations against each historical implementation and inspect only accessible directories.

| Source | Relative local path or preference key | Legacy private CloudKit database | Data to preserve |
|---|---|---|---|
| Items in all four vaults | `<recordType>/<recordId>.json`, usually Base64 text | The record type matches the vault type. `jsonDataKey` stores ciphertext. Outer fields include `storageType` and `userID`. | Original ID, type, owner, favorite state, title, notes, color, timestamps, account and attachment links. Retain sync status only as source metadata. |
| Images and attachments | `<recordType>/password_file/<fileID>`, without an extension | In `password_file`, **`jsonData`** holds encrypted metadata and **`assetModel`** holds the CKAsset. | The parent’s `assetIdArray` order, binary content, filename, type and sort metadata. |
| Website bookmarks and search information | `website/<recordWebId>` | `website.jsonDataKey` | Standalone bookmarks, original URL, site name, host, scheme, search engine, icon description and modification time. Keep these separate from websites embedded in logins. |
| Password generator copy history | `CopiedPasswords/<passwordID>.json` | `CopiedPasswords.jsonDataKey` | Copied value, ID, device and timestamp. Keep this history separate from login password versions. Some legacy subscribers may have cloud-only copies. |
| Profiles and avatars | Encrypted user cache plus `<userID>/UserConfig/<avatarID>.jpg` | `All_User` and `remote_avatar` | Keep only the local information needed to verify ownership. Skip legacy membership and avatar services. Never query the old public user table for decryption or authorization. |

The four legacy `recordType` values are `recordType_password` (personal), `recordType_family` (family), `recordType_company` (company) and `recordType_other` (other). Stored item types use `storageType` values `password`, `photoVault` and `secretNotes`. The UI uses `allItem` only for filtering. Personal vaults can also contain images and notes.

- **Password versions.** A login consists of `passwordModel.accountName`, `websiteModel` and `passwords[]`. Treat `passwords[0]` as current and retain the remaining entries in source order. Keep each `passwordID`, `password`, `createTime` and `deviceType`. Original device values include `iPhone`, `iPad` and `Mac`. Do not reorder entries using the local clock or substitute the migration time for missing dates.
- **Spaces in generated PINs.** The old `GeneratePassTableCell+Create.swift:35–46,116–127` added spaces to display numeric PINs and removed them for clipboard writes. The callback could still receive the formatted text. Preserve the stored password exactly. Never strip spaces from all passwords. The new generator should separate the underlying value from its presentation and use that same value for copying, saving, history and AutoFill.
- **Misplaced attachments.** When rebuilding attachment objects from files, the legacy code sometimes assigned only an ID and CKAsset. The model defaulted to the personal vault. If another vault lacks an image, first look for matching file IDs across the four local vaults of the same verified owner. After the user confirms a legacy cloud import, also check the cloud. Validate the parent reference, metadata and decrypted content. Retain ambiguous candidates, orphan files and unknown types for review. Similar file sizes are insufficient evidence of duplication.
- **Inconsistent identifiers and field comparisons.** Legacy item equality ignored fields such as favorite state. Saving a website could create another cloud record ID. Avoid relying on the old `==`, timestamps alone or website alone to identify duplicates. Record filenames, JSON IDs and CloudKit `recordName` values separately. Use only verifiable mappings to fill gaps and record conflicts.

### Preferences and derived caches

| Source | Key | Handling |
|---|---|---|
| iCloud KVS and App Group defaults | `kICloud_PassBooksKey` | Read the local value first. Read the encrypted KVS array only after confirmation. Preserve vault names, descriptions, order and selection. Never write defaults if delivery is pending, copies disagree or decryption fails. |
| App Group defaults | `PassLockUserInfo_Key` | Encrypted profile snapshot. The login flow hashes the UTF-8 bytes of the CloudKit user record name with SHA-256 and uses lowercase hex. Verify the current container identity only during legacy cloud import. |
| App Group defaults | `PassLock_Screen_LockKey` and `PassLock_Screen_EnterBackKey` | The first value is encrypted and the second is a timestamp. Enforce the lock throughout migration. Preserve timeout and privacy screen settings, then set up local authentication again. Do not copy the recoverable PIN. |
| App Group defaults | `PassLock_Sync_Config` | Encrypted. Ignore the sync switch and leave the original files uncompressed and intact. |
| App Group defaults | `SHA256(recordType + "_" + (userID ?? ""))` | Encrypted AutoFill login array. It may be stale or incomplete. Use it only to identify recovery candidates, then rebuild after verification. Never automatically restore deleted items. |
| Standard defaults | `Passbook_local_default_key` and `kaka_DiscountIAPkey` | The first is plain JSON containing theme and onboarding settings, among others. Skip the second, which contains encrypted legacy promotional data. |

The shared preferences initializer could fall back to standard defaults. Check for fallback copies and record their origin. The old `getPassbooks()` writes the four default vaults back when data is missing or decoding fails. `queryPrivateItemList` can clear system credential identities, update local files and skip network reads based on membership status and time. **Read raw sources directly in read-only mode. Avoid calling either business method during migration.**

## 4. Migration workflow

Track local migration and legacy cloud import independently. **Until the user opts in to cloud import, do not probe the iCloud account, CloudKit, legacy KVS or synchronizable Keychain.** The app must remain usable locally while offline or if the user declines or postpones cloud import. Show unreadable data as pending review. Never report an empty vault when a source could not be read.

| Stage | Action | On failure or cancellation |
|---|---|---|
| 1. Discover | The main app checks the last committed version, unfinished work, local legacy directories, preferences and lock state. When it detects a prior installation, show the available sources, data to retain and storage requirements. | Distinguish missing permissions, a locked device and absent files. Offer skip and retry without overwriting the original vault. |
| 2. Authenticate | Enforce the old lock. If there was no lock, verify device access and set up new protection. Check ownership against local snapshots and items. | Isolate records with uncertain ownership. Keep unverified data away from the extension. |
| 3. Select sources | Offer a local-only import and a separate “Import from legacy iCloud” option. Make the latter available on new devices too. After confirmation, verify the current account and page through the old private database, attachments and required KVS values in read-only mode. | Stop cloud reads on an account change, network loss or cancellation. Retain local progress and ask again before resuming. Never declare a source empty before reading every page. |
| 4. Inventory and preview | Record the source, owner, legacy vault, ID, fingerprint, cloud record version, target ID and retry status in an encrypted manifest. Verify items and attachments, then show counts, duplicates and conflicts. | Pause if space runs low. Preserve references to missing attachments and list unreadable originals separately. |
| 5. Write and read back | After preview confirmation, write encrypted `.passlock` files to a local staging area using the new format. Read back every field, password sequence and attachment byte, reconcile counts and verify key availability across launches. | Isolate failed records. Allow verified records to be committed separately and report partial completion. |
| 6. Commit and report | Atomically publish the local version and record the result. Rebuild the minimal encrypted snapshot and system index for verified logins. Stop all legacy cloud work. | After a forced quit, resume from the last commit. Rebuild a failed index separately, disable stale credentials and avoid repeating the import. |

**Ownership.** Legacy directories were organized by vault. Offline records may lack a `userID`, and files can remain after switching iCloud accounts. Successful decryption does not establish ownership. Keep different accounts separate. Records with an empty ID belong in a separate local namespace on the verified device. For uncertain ownership, display only a pending count until the user verifies the claim.

**Retries and rollback.** Use the owner’s namespace, legacy vault, object type and legacy ID to map objects consistently. Track source and version separately. Retry only unfinished work. The user can discard staged data before switching to the new vault. After the switch, protect new edits, the journal and keys. An old snapshot must never overwrite later edits.

| Case | Resolution |
|---|---|
| Local copy only | Keep it. The cloud copy may have been removed deliberately, sync disabled or an upload interrupted. |
| Legacy cloud copy only | Confirm the source and account before reading. Check local deletion records and previously imported versions. |
| Same ID and content | Verify favorites, history and attachments before merging the duplicate. Retain both source references. |
| Same ID with different content | Retain both versions and their histories. Offer a comparison. Suspend AutoFill for this item if the current password is unclear. |
| Same account and website with different IDs | Keep both and flag a possible duplicate. |
| Extension cache only, orphan attachment or unknown structure | List it for review. Allow the user to recover it only after verification. |
| Legacy device still writing, or item deleted locally | Let the user check for later changes manually. Never automatically recreate deleted records. |

## 5. Local files and cross-device recovery

- **File format.** Store each vault as a separate `<name>.passlock` file containing its items, images, notes and password history. Treat the four legacy vaults as migration sources only. A fresh install should not create them automatically. Ask the user to rename duplicate or invalid filenames and never overwrite an existing vault without confirmation. A batch archive should preserve the four-vault hierarchy, favorites, websites and copy history. Keep account and site names out of filenames. Limit the header to format, version and information needed to open the file. Bind the version, vault, object, purpose and attachment order to the authenticated data. Use a fresh nonce on every rewrite. See [Apple’s authenticated encryption API](https://developer.apple.com/documentation/cryptokit/aes/gcm/seal%28_%3Ausing%3Anonce%3Aauthenticating%3A%29).
- **Keys and local protection.** New files use AES-256-GCM with the fixed 2.7.0 key. App Lock stores its salted verifier in local `UserDefaults`. See [device-level App Lock](Technical-Specification.md#device-level-app-lock). The short PIN does not protect the data key. Clear sessions and plaintext caches on lock or when switching namespaces. Exclude the primary vault, index and staging area from system backups and automatic cloud storage. Limit the extension to a minimal encrypted snapshot of local credentials.
- **Manual export and restore.** Support periodic reminders and manual backups to iCloud Drive. Let users choose destinations, open files and share them. Import must work offline without the original device. Validate the version, size, counts, authentication tag and references before showing a preview. Obtain confirmation, read back the staged data and commit atomically. Check the external backup before uninstalling and verify that a fresh install can restore images, passwords and history.
- **Coexistence with earlier versions.** Promptly copy each CKAsset into protected staging and verify it. Legacy cloud access remains read-only. Do not create zones, write records, delete records, subscribe or poll in the background. Explain that the originals remain in place and the legacy fixed-key risk persists. Later edits in the old app require a separately confirmed import. Version 3.0.0 devices exchange changes through manual file transfers.

## 6. Release acceptance

**Reconcile counts.** Count objects by source, vault and type. The number discovered must equal the sum of imported objects, confirmed duplicates, objects awaiting review and failed objects. Assign every source object exactly one status. Separately count missing attachment references, incomplete cloud page reads and inaccessible sources. Report complete success only when all differences are explained. Log only counts and error categories. Store detailed mappings in the encrypted migration journal.

| Required scenario | Acceptance criteria |
|---|---|
| In-place iPhone and iPad upgrades, Catalyst to native Mac upgrades and fresh installs on the oldest supported systems | Verify actual signatures, group containers and Documents. Leave the old app installed during upgrades. The main app and extension see the same committed version. |
| Four vaults and three item types, renaming, pinning, duplicate sites, favorites, at least two password versions, attachments, notes, copy history and websites | Read back every field in order. Include leading and trailing spaces, line breaks, combining characters, Arabic, empty optional values and multiple password changes within the same second. |
| Lock enabled, absent or corrupt legacy lock records, canceled authentication, changed biometric enrollment and device restarts | Preserve the original level of protection. While locked, the main view, other windows and noninteractive AutoFill must reveal no data. |
| Missing or mixed accounts, unavailable or changed iCloud accounts, cloud-only records and local-only items | Keep vaults isolated. Local data remains fully usable offline, and cloud failures can be retried separately. |
| Truncated text, wrong keys, unknown enum values, potential legacy plaintext, duplicate IDs and missing or misplaced attachments | Report failures per item. Never turn errors into empty records. Make verified data recoverable and allow retries for unverified data. |
| Insufficient space, forced quits, network loss, repeated upgrades, interrupted pagination and partial attachment downloads | Interrupt and restart at every stage. No data loss, extra copies, cursor advances beyond failures or changes to the original files. |
| Legacy cloud import skipped, declined, confirmed or revoked, and a restart after completion | No cloud reads before confirmation. Only the main app reads the old cloud after confirmation. Stop after cancellation or completion. No cloud writes at any stage. |
| QuickType after a password change, same site in different vaults, similar domains, extension launched before the app, calls during upgrade and switching namespaces | Return only the current password for the correct site. Never return unauthorized, historical, deleted or invalid credentials. |
| Existing paying and free users, expired or refunded purchases and unknown transaction states | Migration, reading, copying, full backup and restoration work independently of purchase status. No item limit on migration and no cloud deletion. |
| Single-item file with multiple images, batch archive, wrong credentials, tampering, repeated imports and password changes on two devices | Verify offline recovery in both directions across iPhone, iPad and a clean Mac. Errors leave existing vaults intact and conflicts allow both copies to be kept. |

**Legacy refund handling.** The old refund handler contains a cloud deletion operation. The notification sender was commented out, so the review could not establish whether production ever ran it. Never reuse this deletion flow in 3.0.0. Verify previous lifetime purchases, active subscriptions and special RevenueCat entitlements separately. Purchase events should update entitlements only.

**Outstanding release checks.** Verify an upgrade from the shipped App Store binary to the distribution build, including the original App Group, and the Catalyst-to-native Mac container transition. The main apps bundle the same legacy key. Anyone with a vault file can open it using the matching app. App Lock does not protect copies outside the original device. Keep keys, signing material and actual user data out of public source code and test attachments. Rehearse with isolated accounts and separate test keys. Review guidance, errors and recovery prompts in every language. Pause release for any unexplained missing item, unauthorized access across identities or irreversible key replacement.

## 7. Source audit index

The legacy repository’s `PassLock.xcodeproj/project.pbxproj:1888–2052`, `PassLock/FirstApp/PassLock.entitlements` and `PasswordAutoFillExtension/System/PasswordAutoFillExtension.entitlements` establish the identity configuration. The first six rows use `LocalSDK/AppGroupKit/Classes/` as their base directory. The final two use the legacy repository root.

| Area | Relative source locations |
|---|---|
| Active key path and alternative implementation | `CoreManager/Manager/UserInfoManager.swift:20–33,42–89` and, in the same directory, `CryptoHelper.swift:16–91`, `AES256Manager.swift:18–72` and `RSAKeyManager.swift:15–58` |
| Lock and configuration | `CoreManager/Manager/ScreenLockManager.swift:24–154`, `CloudSyncManager.swift:36–50`, `AppLocalManager.swift:99–118` and `CoreManager/CloudKit/AppICloudManager+Books.swift:17–68` |
| Local storage | `CoreManager/Sandbox/SandboxFileManager.swift:26–45` and its extensions `+Items.swift:16–103`, `+Scan.swift:21–57`, `+Files.swift:56–124`, `+Website.swift:27–46`, `+Copied.swift:57–83` and `+Avatar.swift:14–52` |
| Types and fields | `CoreData/AppRecordType.swift:14–58`, `AppRecordTypeModel.swift:13–83`, `PrivateBaseItemModel.swift:19–102,196–217`, `PrivateAccountModel.swift:19–85`, `PrivateBaseModel+Password.swift:42–117` and `SingleFileModel.swift:36–59,104–112` |
| Sync, side effects and caches | `CoreManager/CloudKit/AppICloudManager+ItemQuery.swift:19–118` and `+ItemSave.swift:24–99`, `+ItemUpdate.swift:17–73`, `+ItemDelete.swift:20–68`, `+Autofill.swift:13–85`, `+User.swift:15–53` and `+FeedBack.swift:19–37` |
| Record names and membership | `Const/AppGroupConstKey.swift`, `Const/CloudRecordTypes.swift`, `Model/WebsiteInfoModel.swift:88–102`, `Model/UserInfoModel.swift:102–122` and `Model/PurchargeID.swift:13–27` |
| Key and account conversion | `LocalSDK/KakaObjcKit/Classes/UtilTools/StringEncoderTool/StringEncoder.m:25–27` and `LocalSDK/KakaFoundation/Classes/Extentions/String+Kaka.swift:277–287` |
| Extension and cloud operations | `PasswordAutoFillExtension/Main/CredentialProviderViewController.swift:45–90` with `+Search.swift:13–31` and `AllPasswordListController.swift:56–78` in the same directory, `PassLock/Business/PasswordModule/Cloud/SelectItemsViewController.swift:169–227` and `PassLock/Base/Tabbar/iOS/HomeTabbarViewController+Noti.swift:53–77,229–288` |
