# ADManagerKit

[![Codacy Badge](https://app.codacy.com/project/badge/Grade/aea97462a1924fdda297948974da4f58)](https://app.codacy.com/gh/GeorgeAGomes/ADManagerKit/dashboard?utm_source=gh&utm_medium=referral&utm_content=&utm_campaign=Badge_grade)

A Swift package that provides an abstraction layer for multiple ad providers, simplifying:

* SDK configuration and initialization for Google Mobile Ads (AdMob)
* Integration of additional providers via a unified protocol
* Runtime switching between providers—you can use AdMob now and swap to another later
* A SwiftUI `BannerAdView` component with lifecycle callbacks and retry logic

---

## Why ADManagerKit

* **Provider abstraction**: implement `AdProvider` once and support any ad SDK
* **Plug-and-play**: AdMob is ready out of the box; add others without changing your UI code
* **Easy provider switching**: change providers by updating configuration only
* **SwiftUI-friendly**: built-in `BannerAdView` with predefined sizes and callbacks

---

## Requirements

* iOS 13.0+
* Swift 5.5+
* Xcode 13+
* Google Mobile Ads SDK (>= 9.0) for the default AdMob provider

---

## Installation

### Swift Package Manager

In Xcode, go to *File → Swift Packages → Add Package Dependency* and enter:

```text
https://github.com/GeorgeAGomes/ADManagerKit
```

1. Add your AdMob IDs to your app's Info.plist either by specifying the values directly:

```xml
<key>ADMOB_APP_ID</key>
<string>ca-app-pub-xxxxxxxxxxxxxxxx~xxxxxxxxxx</string>
<key>BANNER_AD_UNIT_ID</key>
<string>ca-app-pub-xxxxxxxxxxxxxxxx/xxxxxxxxxx</string>
<key>GADApplicationIdentifier</key>
<string>ca-app-pub-xxxxxxxxxxxxxxxx~xxxxxxxxxx</string>
```

or by creating a custom `.xcconfig` file and referencing it in your build settings:

```text
// Config.xcconfig
ADMOB_APP_ID         = ca-app-pub-xxxxxxxxxxxxxxxx~xxxxxxxxxx
BANNER_AD_UNIT_ID    = ca-app-pub-xxxxxxxxxxxxxxxx/xxxxxxxxxx
```

and then using those variables in your Info.plist:

```xml
<key>ADMOB_APP_ID</key>
<string>$(ADMOB_APP_ID)</string>
<key>BANNER_AD_UNIT_ID</key>
<string>$(BANNER_AD_UNIT_ID)</string>
<key>GADApplicationIdentifier</key>
<string>$(ADMOB_APP_ID)</string>
```

2. Initialize the Google Mobile Ads SDK early in your app lifecycle (e.g., in your App initializer or AppDelegate):

```swift
import ADManagerKit

@main
struct MyApp: App {
    init() {
        ADManagerKit().start { status in
            // SDK initialization completed
            print("Ad SDK adapters: \(status.adapterStatusesByClassName)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
```

---

## Usage

### SwiftUI Banner Ad

1. Use `BannerAdView` in your SwiftUI view:

```swift
import SwiftUI
import ADManagerKit

struct ContentView: View {
   @StateObject private var adState = BannerAdState()

   var body: some View {
       VStack {
           BannerAdView(
               state: adState,
               retryLimit: 3,
               didLoad: { print("Ad loaded") },
               didError: { error in print("Ad error: \(error.localizedDescription)") },
               didClick: { print("Ad clicked") },
               didRecordImpression: { print("Impression recorded") },
               willPresentScreen: { print("Will present full-screen") },
               willDismissScreen: { print("Will dismiss full-screen") },
               didDismissScreen: { print("Did dismiss full-screen") }
           )
           .sized(.medium)
       }
   }
}
```

Predefined sizes:

* `.small` – 320×50
* `.medium` – 320×100
* `.large` – 300×250

---

### Rewarded Ad

Add the ad unit ID to your Info.plist under `REWARDED_AD_UNIT_ID`, then:

```swift
@StateObject private var rewarded = RewardedAdManager()

Button("Watch an ad") {
    Task {
        // Consent form first if needed (EEA/UK), then load and show.
        await rewarded.showWhenReady { grantReward() }   // runs only when the reward is earned
    }
}
.disabled(rewarded.isPreparing || rewarded.state == .loading)
.onAppear { rewarded.preload() }
```

`state` is `.idle`, `.loading`, `.ready` or `.failed`; the next ad loads as soon as one closes. Set `onError` to log failures.

### Consent (GDPR / UMP)

`AdConsent.shared` wraps Google's User Messaging Platform. Set up the message in AdMob under **Privacy & messaging** (European regulations).

* `ADManagerKit().start` only checks consent, without showing anything, and starts the SDK once ads may be requested.
* The form is shown the first time the person asks for an ad: `RewardedAdManager.showWhenReady` calls `AdConsent.shared.gather()`, which shows it only to people in the EEA/UK who have not answered yet. `preload()` never shows it and loads nothing until consent allows.
* When `AdConsent.shared.isPrivacyOptionsRequired` is true, show a settings row that calls `await AdConsent.shared.presentPrivacyOptions()` so the person can change their choice.
* Testing outside Europe: set `AdConsent.shared.debugRegion = .eea` (and `testDeviceIdentifiers` on a device) before `start`, and `AdConsent.shared.reset()` to see the form again.
* `BannerAdView` does not check consent itself: in a banner app, call `await AdConsent.shared.gather()` before showing banners.

## Customization

* **Retry Logic**: Set `retryLimit` when initializing `BannerAdView` to control how many times a failed load retries (with exponential back-off).
* **Test Devices**: To customize test device IDs:

  ```swift
  MobileAds.shared.requestConfiguration.testDeviceIdentifiers = ["YOUR_TEST_DEVICE_ID_1", "YOUR_TEST_DEVICE_ID_2"]
  ```

---

## Contributing

Contributions, issues, and feature requests are welcome! Feel free to open a pull request.

---

## License

This project is released under the MIT License. See the `LICENSE` file for details.

---

## Releasing

Releases are made locally, without GitHub Actions. Needs the GitHub CLI (`brew install gh`, then `gh auth login`).

1. Move the `[Unreleased]` entries in `CHANGELOG.md` under `## [X.Y.Z] - YYYY-MM-DD` and commit.
2. Run `make bump`, `make bump-minor` or `make bump-major` (or the `-beta` / `-alpha` variants). It creates the tag, pushes it and creates the GitHub Release with that changelog section.

`make version` shows the latest stable tag.
