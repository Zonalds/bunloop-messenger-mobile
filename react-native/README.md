# Bunloop Messenger for React Native

Give customers a place to ask for help inside your iOS and Android app. Bunloop Messenger uses the launcher, tabs, inbox, and Help Center you configure in Bunloop. Your team replies from Bunloop Inbox, and customers can see live replies while the app is in the foreground.

[Explore Bunloop](https://bunloop.com/) · [Find your App ID](https://bunloop.com/help/install-the-web-widget#find-your-app-id)

## Install

```sh
npm install @bunloop/messenger-react-native react-native-webview
```

For Expo, use `npx expo install react-native-webview` to match your Expo SDK. For a bare React Native iOS app, install the WebView's CocoaPods dependencies with `npx pod-install`, then rebuild your app. This preview targets iOS 16+ and Android 8.0 (API 26)+.

## Set up Messenger

1. In [Bunloop](https://app.bunloop.com/), select your website, then open **Widget → Chat widget → Install**. Expand **Website connection**, enable the widget, and save. Copy the public **App ID**.
2. On an HTTPS page you control, add the snippet below. If you restrict allowed origins, add the exact HTTPS origin of this page in **Website connection**.

```html
<meta name="viewport" content="width=device-width, initial-scale=1">
<script async src="https://app.bunloop.com/widget/v1/bunloop.js"
  data-app-id="YOUR_APP_ID" data-track-page-visits="false"></script>
```

3. Mount the Messenger view inside a screen with available space. Supply the page URL and handle external links if you want them to open in the device browser.

```tsx
import { Linking, View } from 'react-native';
import { BunloopMessenger } from '@bunloop/messenger-react-native';

export function SupportScreen() {
  return (
    <View style={{ flex: 1 }}>
      <BunloopMessenger
        pageUrl="https://example.com/mobile-support"
        onExternalLink={(url) => { void Linking.openURL(url).catch(console.warn); }}
      />
    </View>
  );
}
```

Open Messenger and send a message, then reply from Bunloop Inbox. Close the panel and send another reply to check the launcher badge or message preview. Keep the screen mounted for foreground replies. Background push is outside this preview.

An optional `ref` of type `BunloopMessengerHandle` exposes `open()`, `close()`, and `reset()`. For signed-in visitors, use the existing website identity flow on the support page. Await `reset()` and require `true` before switching accounts. Keep server credentials on your server.

## Handle Inbox actions

Enable Inbox in Messenger and use a hosted widget release that supports Inbox
routing to mobile. Use the recipient's permissions to resolve each key.
Return a boolean or a promise of a boolean.

```tsx
<BunloopMessenger
  pageUrl="https://example.com/mobile-support"
  onInboxNavigate={async (key) => {
    if (key !== 'billing' || !canViewBilling()) return false;
    return await openBilling();
  }}
/>
```

The notification remains readable when the destination is unavailable.

[Installation and troubleshooting](https://bunloop.com/help/install-the-web-widget) · [Apache 2.0 license](LICENSE)
