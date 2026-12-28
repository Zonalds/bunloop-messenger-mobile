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

## Handle Inbox actions

Enable Inbox in Messenger navigation and use a hosted widget release that
supports Inbox routing to mobile. The callback runs on the main thread. Resolve
the key through your authorized route map and call `complete` with the result.

```kotlin
val messenger = BunloopMessengerView(this, supportPageUrl) { key, complete ->
    complete(key == "billing" && canViewBilling() && openBilling())
}
```

For an asynchronous router, call `complete(true)` after it accepts the route
or `complete(false)` if it cannot. Messenger keeps the notification readable
when the route is unavailable.
