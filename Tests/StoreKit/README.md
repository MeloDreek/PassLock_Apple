# Local StoreKit regression tests

The test target compiles the app's `KakaStore.swift` in a disposable iOS or native macOS host. The host uses a separate bundle identifier and the local `PassLock.storekit` catalog. The prices in this fixture are deliberately different from the App Store. The production apps and schemes never load this file.

## Run on macOS

Use Xcode, Ruby and the `xcodeproj` gem. The iOS tests need an iOS 17 or newer simulator runtime. The native tests need macOS 14 or newer. Run either or both commands from the repository root.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
ruby Tests/StoreKit/run.rb
ruby Tests/StoreKit/run.rb --macos
```

If Homebrew installed CocoaPods, its bundled gem also works.

```sh
GEM_HOME="$(brew --prefix cocoapods)/libexec" "$(brew --prefix ruby)/bin/ruby" Tests/StoreKit/run.rb
```

By default the script creates and removes its own iPhone 17 Pro simulator. To choose another supported model, set `DEVICE_TYPE` to a device type identifier from `xcrun simctl list devicetypes`. With `--macos` the script launches an ad hoc signed Mac test host instead. Both runs use temporary Xcode projects. No Apple Account, vault, signing keys or payment method are required.

## Coverage

The runner creates temporary catalog variants to remove the annual introductory offer, disable Family Sharing or simulate historical monthly and quarterly subscriptions. Each catalog scenario runs in a fresh process so previous products and transaction listeners cannot carry over.

- Fetch localized titles and prices, reuse cached products, then simulate an offline refresh. Cached labels stay visible while checkout is disabled.
- Restore with no purchases, start an eligible three-day trial, verify the Xcode transaction and restore access. Expire the subscription and confirm the trial cannot be claimed again.
- Load the annual plan with no introductory offer configured. Check its title and price, confirm the store reports no trial, and verify a successful annual purchase without an offer.
- Cancel checkout and restore, purchase each lifetime plan, check the product IDs and issue a refund.
- Decline one Ask to Buy request and approve another. Verify that pending and declined requests leave Pro locked.
- With sharing disabled, verify that the family plan cannot be purchased through the app and that an existing purchase still restores access.
- Start with a paid `monthly` or `seasonly` subscription that has renewal turned off. Check access at launch, after restoration and after the paid term expires.
- Simulate delayed entitlement delivery after verified checkout. Check the retry limit, cancellation and unverified results. Check for a single successful individual purchase in the local transaction history.

The simulator checks transaction updates directly. The Mac test service can cache entitlements after a forced expiry, refund or approval, so the Mac tests verify these changes through Restore Purchases. App Store Connect availability, live prices, cross-device restore and access from a second Family Sharing account require separate checks.
