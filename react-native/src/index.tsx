import { forwardRef, useEffect, useImperativeHandle, useRef } from 'react';
import { Platform, Pressable, StyleSheet, Text, View } from 'react-native';
import type { StyleProp, ViewStyle } from 'react-native';
import { URL } from 'react-native-url-polyfill';
import { WebView } from 'react-native-webview';
import type { WebViewMessageEvent } from 'react-native-webview';

export type BunloopInboxRouteHandler = (routeKey: string) => boolean | Promise<boolean>;

export interface BunloopMessengerProps {
  /** The app-owned HTTPS page that installs the Bunloop website widget. */
  pageUrl: string;
  style?: StyleProp<ViewStyle>;
  /** Handles HTTPS links opened by the page. Links stay outside the Messenger view. */
  onExternalLink?: (url: string) => void;
  /** Resolves an Inbox action against the host app's authorized routes. */
  onInboxNavigate?: BunloopInboxRouteHandler;
}

export interface BunloopMessengerHandle {
  open(): void;
  close(): void;
  /** Wait for true before changing the host application's signed-in account. */
  reset(): Promise<boolean>;
}

function httpsUrl(value: string): URL | null {
  try {
    const url = new URL(value);
    return url.protocol === 'https:' && url.hostname && !url.username && !url.password ? url : null;
  } catch {
    return null;
  }
}

const MessengerPage = forwardRef<BunloopMessengerHandle, BunloopMessengerProps>(
  function MessengerPage({ pageUrl, style, onExternalLink, onInboxNavigate }, ref) {
    const browser = useRef<WebView>(null);
    const nextRequest = useRef(0);
    const pending = useRef(new Map<number, (ok: boolean) => void>()).current;

    useEffect(() => () => {
      for (const settle of pending.values()) settle(false);
    }, [pending]);

    const openOrClose = (operation: 'open' | 'close') => {
      browser.current?.injectJavaScript(`
        if (location.href === ${JSON.stringify(pageUrl)}) window.Bunloop?.${operation}();
        true;
      `);
    };

    useImperativeHandle(ref, () => ({
      open: () => openOrClose('open'),
      close: () => openOrClose('close'),
      reset: () => new Promise<boolean>((resolve) => {
        if (!browser.current) { resolve(false); return; }
        const id = ++nextRequest.current;
        const timer = setTimeout(() => pending.get(id)?.(false), 30_000);
        pending.set(id, (ok) => {
          clearTimeout(timer);
          pending.delete(id);
          resolve(ok);
        });
        browser.current.injectJavaScript(`
          (() => {
            if (location.href !== ${JSON.stringify(pageUrl)}) return;
            const reply = (ok) => window.ReactNativeWebView.postMessage(JSON.stringify({
              type: 'bunloop-reset', id: ${id}, ok: ok === true
            }));
            Promise.resolve().then(() => window.Bunloop?.reset()).then(reply, () => reply(false));
          })();
          true;
        `);
      }),
    }));

    const receive = async ({ nativeEvent: { url, data } }: WebViewMessageEvent) => {
      // Android's origin-aware bridge reports an origin. The legacy bridge
      // reports the top-level page URL even for messages sent by an iframe.
      const expected = Platform.OS === 'android' ? httpsUrl(pageUrl)?.origin : pageUrl;
      if (url !== expected) return;
      try {
        const result = JSON.parse(data);
        if (result?.type === 'bunloop-reset') pending.get(result.id)?.(result.ok === true);
        if (result?.type !== 'bunloop-inbox-route' ||
            typeof result.id !== 'string' || !/^[a-f0-9]{32}$/.test(result.id) ||
            typeof result.key !== 'string' || !/^[a-z][a-zA-Z0-9]{0,79}$/.test(result.key)) return;
        const { id, key } = result;
        let accepted = false;
        try {
          accepted = await onInboxNavigate?.(key) === true;
        } catch {
          // Messenger keeps the notification open when its destination is unavailable.
        }
        browser.current?.injectJavaScript(`
          if (location.href === ${JSON.stringify(pageUrl)}) {
            window.__bunloopMessengerInboxResult?.(${JSON.stringify(id)}, ${accepted});
          }
          true;
        `);
      } catch {
        // The page can send messages unrelated to Messenger.
      }
    };

    const external = (value: string) => {
      const url = httpsUrl(value);
      if (url) onExternalLink?.(url.href);
    };

    return (
      <WebView
        ref={browser}
        style={[styles.browser, style]}
        source={{ uri: pageUrl }}
        originWhitelist={['*']}
        onShouldStartLoadWithRequest={(request) => {
          if (request.isTopFrame === false || httpsUrl(request.url)?.href === pageUrl) return true;
          if (Platform.OS === 'android' || request.navigationType === 'click') external(request.url);
          return false;
        }}
        onOpenWindow={({ nativeEvent }) => external(nativeEvent.targetUrl)}
        onMessage={receive}
        injectedJavaScript={`
          (() => {
            if (window !== window.top || location.href !== ${JSON.stringify(pageUrl)} ||
                window.__bunloopMessengerNavigateInbox) return;
            const requests = new Map();
            window.__bunloopMessengerInboxResult = (id, accepted) => {
              requests.get(id)?.(accepted === true);
            };
            window.__bunloopMessengerNavigateInbox = (key) => new Promise((resolve) => {
              if (typeof key !== 'string' || !/^[a-z][a-zA-Z0-9]{0,79}$/.test(key)) {
                resolve(false);
                return;
              }
              const id = Array.from(crypto.getRandomValues(new Uint8Array(16)),
                (byte) => byte.toString(16).padStart(2, '0')).join('');
              const settle = (ok) => {
                clearTimeout(timer);
                requests.delete(id);
                resolve(ok);
              };
              const timer = setTimeout(() => settle(false), 30000);
              requests.set(id, settle);
              try {
                window.ReactNativeWebView.postMessage(JSON.stringify({ type: 'bunloop-inbox-route', id, key }));
              } catch {
                settle(false);
              }
            });
          })();
          true;
        `}
        javaScriptEnabled
        domStorageEnabled
        mixedContentMode="never"
        allowFileAccess={false}
        allowFileAccessFromFileURLs={false}
        allowUniversalAccessFromFileURLs={false}
        startInLoadingState
        renderLoading={() => (
          <View accessibilityLabel="Loading Messenger" style={styles.overlay}>
            <View style={styles.launcherSkeleton} />
          </View>
        )}
        renderError={() => (
          <View style={[styles.overlay, styles.error]}>
            <Text accessibilityRole="alert">Messenger is unavailable.</Text>
            <Pressable accessibilityRole="button" onPress={() => browser.current?.reload()}>
              <Text style={styles.retry}>Try again</Text>
            </Pressable>
          </View>
        )}
      />
    );
  },
);

/** Displays the configured Bunloop website widget inside a React Native app. */
export const BunloopMessenger = forwardRef<BunloopMessengerHandle, BunloopMessengerProps>(
  function BunloopMessenger({ pageUrl, ...props }, ref) {
    const url = httpsUrl(pageUrl);
    if (!url) throw new Error('Use the HTTPS page that installs Bunloop Messenger.');
    return <MessengerPage key={url.href} ref={ref} pageUrl={url.href} {...props} />;
  },
);

const styles = StyleSheet.create({
  browser: { flex: 1 },
  overlay: { ...StyleSheet.absoluteFillObject, backgroundColor: '#f5f6f8' },
  launcherSkeleton: { position: 'absolute', bottom: 16, right: 16, width: 52, height: 48, borderRadius: 16, backgroundColor: '#dce0e5' },
  error: { alignItems: 'center', justifyContent: 'center', gap: 12, padding: 16 },
  retry: { color: '#1649a5', fontWeight: '600', padding: 8 },
});
