# Bunloop Messenger for iOS and Android

Add Bunloop Messenger to your mobile app so customers can contact your team and see replies in the same conversation. Messenger uses the design, launcher, and navigation you configure in Bunloop. Your team replies from Bunloop Inbox.

[Explore Bunloop](https://bunloop.com/) · [Bunloop Help Center](https://bunloop.com/help)

## Prepare your support page

1. Sign in to [Bunloop](https://app.bunloop.com/) and select your website in the workspace switcher. Select **Widget** in the sidebar, choose **Chat widget**, then open **Install**.
2. Expand **Website connection**, enable the widget, and save. If you restrict allowed origins, add the exact HTTPS origin of your support page. Select **Copy** beside **App ID**.
3. Put the snippet below on an HTTPS page controlled by your app. Use this page's URL when constructing the Messenger view.

[See where to copy your App ID](https://bunloop.com/help/install-the-web-widget#find-your-app-id).

```html
<meta name="viewport" content="width=device-width, initial-scale=1">
<script async src="https://app.bunloop.com/widget/v1/bunloop.js"
  data-app-id="YOUR_APP_ID" data-track-page-visits="false"></script>
```

## iOS

In Xcode, choose **File → Add Package Dependencies** and enter `https://github.com/Zonalds/bunloop-messenger-mobile`. Select version `0.2.0` and add the `BunloopMessenger` product to your app target. This preview supports iOS 16 and later.

```swift
import BunloopMessenger
import UIKit

final class SupportViewController: UIViewController {
    override func loadView() {
        let page = URL(string: "https://example.com/mobile-support")!
        guard let messenger = BunloopMessengerView(page: page) else {
            view = UIView()
            return
        }
        view = messenger
    }
}
```

## Android

The Android library supports Android 8.0 (API 26) and later. Include `mavenCentral()` in your Gradle repositories and add the dependency to your app module.

```kotlin
dependencies {
    implementation("com.bunloop:messenger:0.2.0")
}
```

[Android API guide](android/messenger/README.md) · [Maven Central package](https://central.sonatype.com/artifact/com.bunloop/messenger/0.2.0)

## Verify your integration

Open the launcher, send a message, and reply from Bunloop Inbox. With the panel closed and the app in the foreground, send another reply and check the launcher badge or preview selected in your widget settings. The live preview uses the widget connection while the view is running. Background push is outside this preview.

For signed-in visitors, follow the website widget's existing identity flow. Use the public App ID in the page and keep server credentials on your server. Wait for a successful `reset()` before changing accounts.

In the initial iOS preview, focusing the message field can zoom the hosted widget and move **Send** offscreen. The keyboard layout fix will arrive through the hosted widget.

## Handle Inbox actions

Enable Inbox in your Messenger navigation. Use the route key defined in App
Inbox with your app's authorized route map. The native SDK passes only the key
through the current support page. Use a hosted Messenger version that supports
Inbox routing to mobile.

```swift
let messenger = BunloopMessengerView(page: supportURL) { key in
    guard key == "billing", canViewBilling() else { return false }
    return await showBilling()
}
```

An Android host returns the same result through its completion callback.
See the [Android API guide](android/messenger/README.md#handle-inbox-actions).

Open a test notification from the launcher preview. Check that the notification
opens first. Select its action and verify that an authorized destination opens
and an unavailable destination leaves the message readable.

## License

The mobile SDK source in this repository is licensed under [Apache License 2.0](LICENSE).
