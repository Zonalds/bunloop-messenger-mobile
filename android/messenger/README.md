# Bunloop Messenger for Android

`BunloopMessengerView` is an Android view that loads the Bunloop Messenger installation on a page owned by your app. It requires Android 8.0 (API 26) or later. Create and use the view on the main thread.

```kotlin
val messenger = BunloopMessengerView(this, "https://example.com/mobile-support")
setContentView(messenger)
```

- `open()` opens the panel after the hosted widget has initialized.
- `close()` closes the panel. The launcher can still show incoming replies while the app is in the foreground and the view is attached.
- `reset(onComplete)` clears the widget session. Wait for `onComplete(true)` before switching accounts. If it reports `false`, leave the current account in place and retry.
- `destroy()` releases the WebView. Call it when the Activity is destroyed or the view is permanently removed.

Serve the support page over HTTPS and include its origin in the widget's allowed origins when restrictions are enabled. Keep account credentials on your server and follow the Bunloop website identity flow for signed-in customers.
