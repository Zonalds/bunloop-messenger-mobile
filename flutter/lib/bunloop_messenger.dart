import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Resolve an Inbox action against the host app's authorized routes.
typedef BunloopInboxRouteHandler = FutureOr<bool> Function(String routeKey);

/// Host controls for one mounted [BunloopMessenger] view.
class BunloopMessengerController {
  _MessengerPageState? _view;

  /// Opens the panel after the hosted page has initialized Messenger.
  Future<void> open() async {
    await _view?._command('open');
  }

  /// Closes the panel while keeping the widget connected in the foreground.
  Future<void> close() async {
    await _view?._command('close');
  }

  /// Clears the widget session. Wait for `true` before switching accounts.
  Future<bool> reset() async => await _view?._reset() ?? false;
}

/// Displays the configured Bunloop website widget inside a Flutter app.
class BunloopMessenger extends StatelessWidget {
  /// [pageUrl] must point to the app-owned HTTPS page that installs Messenger.
  const BunloopMessenger({
    super.key,
    required this.pageUrl,
    this.controller,
    this.onExternalLink,
    this.onInboxNavigate,
  });

  final Uri pageUrl;
  final BunloopMessengerController? controller;

  /// Handles HTTPS links that leave the support page.
  final ValueChanged<Uri>? onExternalLink;
  final BunloopInboxRouteHandler? onInboxNavigate;

  @override
  Widget build(BuildContext context) {
    if (!_isHttps(pageUrl)) {
      throw ArgumentError(
        'Use the HTTPS page that installs Bunloop Messenger.',
      );
    }
    final page = _canonical(pageUrl);
    return _MessengerPage(
      key: ValueKey(page),
      page: page,
      controller: controller,
      onExternalLink: onExternalLink,
      onInboxNavigate: onInboxNavigate,
    );
  }
}

bool _isHttps(Uri uri) =>
    uri.scheme == 'https' &&
    uri.hasAuthority &&
    uri.host.isNotEmpty &&
    uri.userInfo.isEmpty;

Uri _canonical(Uri uri) =>
    (uri.path.isEmpty ? uri.replace(path: '/') : uri).normalizePath();

class _MessengerPage extends StatefulWidget {
  const _MessengerPage({
    super.key,
    required this.page,
    this.controller,
    this.onExternalLink,
    this.onInboxNavigate,
  });

  final Uri page;
  final BunloopMessengerController? controller;
  final ValueChanged<Uri>? onExternalLink;
  final BunloopInboxRouteHandler? onInboxNavigate;

  @override
  State<_MessengerPage> createState() => _MessengerPageState();
}

enum _Load { loading, loaded, failed }

class _MessengerPageState extends State<_MessengerPage> {
  final _browser = WebViewController();
  final _pending = <String, Completer<bool>>{};
  _Load _state = _Load.loading;
  String? _inboxChannel;
  int _lastInboxRequest = 0;
  static final _routeKey = RegExp(r'^[a-z][a-zA-Z0-9]{0,79}$');

  @override
  void initState() {
    super.initState();
    widget.controller?._view = this;
    unawaited(_initialize());
  }

  @override
  void didUpdateWidget(_MessengerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller?._view == this)
        oldWidget.controller?._view = null;
      widget.controller?._view = this;
    }
  }

  Future<void> _initialize() async {
    try {
      await _browser.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _browser.addJavaScriptChannel(
        'BunloopHost',
        onMessageReceived: _receive,
      );
      await _browser.setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) => _inboxChannel = null,
          onNavigationRequest: (request) {
            final url = Uri.tryParse(request.url);
            if (!request.isMainFrame ||
                (url != null && _canonical(url) == widget.page)) {
              return NavigationDecision.navigate;
            }
            if (url != null && _isHttps(url)) widget.onExternalLink?.call(url);
            return NavigationDecision.prevent;
          },
          onPageFinished: (value) {
            final url = Uri.tryParse(value);
            if (url != null && _canonical(url) == widget.page) {
              if (_state == _Load.loading) _setLoad(_Load.loaded);
              if (_state == _Load.loaded && _inboxChannel == null) {
                unawaited(_attachInbox());
              }
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame ?? true) _setLoad(_Load.failed);
          },
          onHttpError: (error) {
            final url = error.request?.uri;
            if (_state == _Load.loading &&
                url != null &&
                _canonical(url) == widget.page) {
              _setLoad(_Load.failed);
            }
          },
        ),
      );
      if (mounted) await _load();
    } catch (_) {
      _setLoad(_Load.failed);
    }
  }

  void _setLoad(_Load value) {
    if (mounted && _state != value) setState(() => _state = value);
  }

  Future<void> _load() async {
    _inboxChannel = null;
    _setLoad(_Load.loading);
    try {
      await _browser.loadRequest(widget.page);
    } catch (_) {
      _setLoad(_Load.failed);
    }
  }

  String get _pageCheck =>
      'location.href === ${jsonEncode(widget.page.toString())}';

  String _requestToken() {
    final random = Random.secure();
    return base64UrlEncode(List.generate(16, (_) => random.nextInt(256)));
  }

  Future<void> _attachInbox() async {
    // The WebView's message channel can also be called by embedded frames.
    // Give the current trusted top-level page its own channel token.
    final channel = _requestToken();
    _inboxChannel = channel;
    _lastInboxRequest = 0;
    try {
      await _browser.runJavaScript('''
        (() => {
          if (window !== window.top || !($_pageCheck)) return;
          const requests = new Map();
          let nextId = 0;
          window.__bunloopMessengerInboxResult = (channel, id, accepted) => {
            if (channel === ${jsonEncode(channel)}) requests.get(id)?.(accepted === true);
          };
          window.__bunloopMessengerNavigateInbox = (key) => new Promise((resolve) => {
            if (typeof key !== 'string' || !/^[a-z][a-zA-Z0-9]{0,79}\$/.test(key)) {
              resolve(false);
              return;
            }
            const id = ++nextId;
            const settle = (ok) => {
              clearTimeout(timer);
              requests.delete(id);
              resolve(ok);
            };
            const timer = setTimeout(() => settle(false), 30000);
            requests.set(id, settle);
            try {
              BunloopHost.postMessage(JSON.stringify({
                type: 'bunloop-inbox-route', channel: ${jsonEncode(channel)}, id, key
              }));
            } catch {
              settle(false);
            }
          });
        })();
      ''');
    } catch (_) {
      if (_inboxChannel == channel) _inboxChannel = null;
    }
  }

  Future<void> _command(String operation) async {
    if (_state != _Load.loaded) return;
    await _browser.runJavaScript(
      'if ($_pageCheck) window.Bunloop?.$operation();',
    );
  }

  Future<bool> _reset() async {
    if (_state != _Load.loaded) return false;
    // The JavaScript channel is also visible to embedded frames. Only the
    // injected top-level script receives this one-time reset identifier.
    final id = _requestToken();
    final response = Completer<bool>();
    _pending[id] = response;
    try {
      await _browser.runJavaScript('''
        (() => {
          if (!($_pageCheck)) return;
          const reply = (ok) => BunloopHost.postMessage(JSON.stringify({
            type: 'bunloop-reset', id: ${jsonEncode(id)}, ok: ok === true
          }));
          Promise.resolve().then(() => window.Bunloop?.reset()).then(reply, () => reply(false));
        })();
      ''');
      return await response.future.timeout(
        const Duration(seconds: 30),
        onTimeout: () => false,
      );
    } catch (_) {
      return false;
    } finally {
      _pending.remove(id);
    }
  }

  void _receive(JavaScriptMessage message) {
    final Object? data;
    try {
      data = jsonDecode(message.message);
    } on FormatException {
      return;
    }
    if (data case {'type': 'bunloop-reset', 'id': String id, 'ok': bool ok}) {
      _pending.remove(id)?.complete(ok);
    }
    if (data case {
      'type': 'bunloop-inbox-route',
      'channel': String channel,
      'id': int id,
      'key': String key,
    }) {
      if (channel != _inboxChannel ||
          id <= _lastInboxRequest ||
          !_routeKey.hasMatch(key))
        return;
      _lastInboxRequest = id;
      unawaited(_navigateInbox(channel, id, key));
    }
  }

  Future<void> _navigateInbox(String channel, int id, String key) async {
    var accepted = false;
    try {
      accepted = await widget.onInboxNavigate?.call(key) == true;
    } catch (_) {
      // Keep the notification readable if the host cannot open its route.
    }
    if (!mounted || _inboxChannel != channel) return;
    try {
      await _browser.runJavaScript('''
        if ($_pageCheck) {
          window.__bunloopMessengerInboxResult?.(${jsonEncode(channel)}, $id, $accepted);
        }
      ''');
    } catch (_) {
      // The view may close before the result can be returned.
    }
  }

  @override
  void dispose() {
    _inboxChannel = null;
    if (widget.controller?._view == this) widget.controller?._view = null;
    for (final response in _pending.values) {
      response.complete(false);
    }
    _pending.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      WebViewWidget(controller: _browser),
      if (_state == _Load.loading)
        Semantics(
          label: 'Loading Messenger',
          child: ColoredBox(
            color: const Color(0xfff5f6f8),
            child: Stack(
              children: [
                PositionedDirectional(
                  end: 16,
                  bottom: 16,
                  child: Container(
                    width: 52,
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0xffdce0e5),
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      if (_state == _Load.failed)
        ColoredBox(
          color: Theme.of(context).colorScheme.surface,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Messenger is unavailable.'),
                TextButton(onPressed: _load, child: const Text('Try again')),
              ],
            ),
          ),
        ),
    ],
  );
}
