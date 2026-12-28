# Bunloop Messenger for Flutter

Give customers a place to ask for help inside your iOS and Android app. Bunloop Messenger uses the launcher, tabs, inbox, and Help Center you configure in Bunloop. Your team replies from Bunloop Inbox, and customers can see live replies while the app is in the foreground.

[Explore Bunloop](https://bunloop.com/) · [Find your App ID](https://bunloop.com/help/install-the-web-widget#find-your-app-id)

## Install

```sh
flutter pub add bunloop_messenger
```

This preview targets iOS 16+ and Android 8.0 (API 26)+. In Android, add `<uses-permission android:name="android.permission.INTERNET" />` directly under `<manifest>` in `android/app/src/main/AndroidManifest.xml` so release builds can load Messenger.

## Set up Messenger

1. In [Bunloop](https://app.bunloop.com/), select your website, then open **Widget → Chat widget → Install**. Expand **Website connection**, enable the widget, and save. Copy the public **App ID**.
2. On an HTTPS page you control, add the snippet below. If you restrict allowed origins, add the exact HTTPS origin of this page in **Website connection**.

```html
<meta name="viewport" content="width=device-width, initial-scale=1">
<script async src="https://app.bunloop.com/widget/v1/bunloop.js"
  data-app-id="YOUR_APP_ID" data-track-page-visits="false"></script>
```

3. Mount the Messenger view in your support screen.

```dart
import 'package:bunloop_messenger/bunloop_messenger.dart';
import 'package:flutter/material.dart';

class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: BunloopMessenger(
        pageUrl: Uri.parse('https://example.com/mobile-support'),
      ),
    ),
  );
}
```

Open Messenger and send a message, then reply from Bunloop Inbox. Close the panel and send another reply to check the launcher badge or message preview. Keep the screen mounted for foreground replies. Background push is outside this preview.

Pass `onExternalLink` to handle HTTPS links that leave the support page. A `BunloopMessengerController` exposes `open()`, `close()`, and `reset()`. For signed-in visitors, use the existing website identity flow on the support page. Await `reset()` and require `true` before switching accounts. Keep server credentials on your server.

## Handle Inbox actions

Enable Inbox in Messenger and use a hosted widget release that supports Inbox
routing to mobile. Resolve each route key against the current user's
permissions. Return a boolean or a future boolean.

```dart
BunloopMessenger(
  pageUrl: Uri.parse('https://example.com/mobile-support'),
  onInboxNavigate: (key) async {
    if (key != 'billing' || !canViewBilling()) return false;
    return await openBilling();
  },
)
```

The notification remains readable when the destination is unavailable.

[Installation and troubleshooting](https://bunloop.com/help/install-the-web-widget) · [Apache 2.0 license](LICENSE)
