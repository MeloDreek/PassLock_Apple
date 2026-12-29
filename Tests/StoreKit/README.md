# Local StoreKit regression tests

The test target compiles the app's `KakaStore.swift` in a disposable iOS host. The host uses a separate bundle identifier and the local `PassLock.storekit` catalog. The prices in this fixture are deliberately different from the App Store. The production apps and schemes never load this file.

## Run on macOS

Use Xcode with an iOS 17 or newer simulator runtime, Ruby and the `xcodeproj` gem. From the repository root, run

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
ruby Tests/StoreKit/run.rb
```

If Homebrew installed CocoaPods, its bundled gem also works.

```sh
GEM_HOME="$(brew --prefix cocoapods)/libexec" "$(brew --prefix ruby)/bin/ruby" Tests/StoreKit/run.rb
```

The script creates and removes its own iPhone simulator and temporary Xcode project. It defaults to iPhone 17 Pro. To choose another supported model, set `DEVICE_TYPE` to a device type identifier from `xcrun simctl list devicetypes`. No Apple Account, vault, signing keys or payment method are required.

## Coverage

The runner tests the original catalog and two temporary variants. One removes the annual introductory offer. The other disables Family Sharing on the family lifetime product. Each catalog runs in a separate host process on the disposable simulator, so the previous session's products and transaction listeners cannot carry over.

- Fetch localized titles and prices, reuse cached products, then simulate an offline refresh. Cached labels stay visible while checkout is disabled.
- Restore with no purchases, start an eligible three-day trial, verify the Xcode transaction and restore access. Expire the subscription and confirm the trial cannot be claimed again.
- Load the annual plan with no introductory offer configured. Check its title and price, confirm the store reports no trial, and verify a successful annual purchase without an offer.
- Cancel checkout, purchase each lifetime plan, check the product IDs, issue refunds and decline an Ask to Buy request.
- With sharing disabled, verify that the family plan cannot be purchased through the app and that an existing purchase still restores access.

This covers the local StoreKit transaction lifecycle. App Store Connect availability, real-world prices and sandbox account behavior require separate checks.
