package com.bunloop.messenger

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.webkit.WebMessage
import android.webkit.WebMessagePort
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import org.json.JSONObject
import java.util.UUID

/** Resolve the key against the host's authorized routes and complete with the result. */
typealias BunloopInboxRouteHandler = (routeKey: String, complete: (Boolean) -> Unit) -> Unit

/** Displays the Messenger installation on the application's own HTTPS page. */
class BunloopMessengerView internal constructor(
    activity: Activity,
    private val page: Uri,
    private val onInboxNavigate: BunloopInboxRouteHandler? = null,
) : FrameLayout(activity) {
    constructor(activity: Activity, page: String) : this(activity, page, null)

    constructor(activity: Activity, page: String, onInboxNavigate: BunloopInboxRouteHandler?) : this(activity, Uri.parse(page).also {
        require(it.scheme == "https" && !it.host.isNullOrBlank() && it.userInfo == null) {
            "Use the HTTPS page that installs Bunloop Messenger."
        }
    }, onInboxNavigate)

    private val browser = WebView(activity)
    private val main = Handler(Looper.getMainLooper())
    private var inboxPort: WebMessagePort? = null
    private var inboxPageGeneration = 0
    private var destroyed = false

    init {
        browser.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
        }
        browser.webViewClient = object : WebViewClient() {
            override fun onPageStarted(view: WebView, url: String, favicon: Bitmap?) {
                inboxPageGeneration++
                clearInboxPort()
            }

            override fun onPageFinished(view: WebView, url: String) {
                if (url == page.toString() && onInboxNavigate != null && inboxPort == null) connectInbox()
            }

            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                if (!request.isForMainFrame || request.url == page) return false
                if (request.hasGesture() && request.url.scheme == "https") {
                    try {
                        activity.startActivity(Intent(Intent.ACTION_VIEW, request.url))
                    } catch (_: ActivityNotFoundException) {
                        // Keep Messenger open if this device has no browser.
                    }
                }
                return true
            }
        }
        addView(browser, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
        browser.loadUrl(page.toString())
    }

    fun open() = browser.evaluateJavascript("window.Bunloop?.open()", null)
    fun close() = browser.evaluateJavascript("window.Bunloop?.close()", null)

    private fun clearInboxPort() {
        inboxPort?.close()
        inboxPort = null
    }

    private fun connectInbox() {
        val navigate = onInboxNavigate ?: return
        val generation = inboxPageGeneration
        val target = page.toString()
        val handshake = "bunloop-inbox-" + UUID.randomUUID()
        browser.evaluateJavascript(
            """
            (() => {
                if (window !== window.top || location.href !== ${JSONObject.quote(target)}) return false;
                const receive = (event) => {
                    if (event.data !== '$handshake' || !event.ports[0]) return;
                    window.removeEventListener('message', receive);
                    const port = event.ports[0];
                    let nextId = 0;
                    window.__bunloopMessengerNavigateInbox = (key) => new Promise((resolve) => {
                        if (typeof key !== 'string' || !/^[a-z][a-zA-Z0-9]{0,79}$/.test(key)) {
                            resolve(false);
                            return;
                        }
                        const id = ++nextId;
                        const settle = (ok) => {
                            clearTimeout(timer);
                            port.removeEventListener('message', reply);
                            resolve(ok);
                        };
                        const reply = (event) => {
                            if (event.data === id + ':true') settle(true);
                            if (event.data === id + ':false') settle(false);
                        };
                        const timer = setTimeout(() => settle(false), 30000);
                        port.addEventListener('message', reply);
                        port.postMessage(id + ':' + key);
                    });
                    port.start();
                };
                window.addEventListener('message', receive);
                return true;
            })()
            """.trimIndent()
        ) { ready ->
            if (ready != "true" || destroyed || generation != inboxPageGeneration || browser.url != target) {
                return@evaluateJavascript
            }
            clearInboxPort()
            val (port, pagePort) = browser.createWebMessageChannel()
            inboxPort = port
            var lastId = 0
            port.setWebMessageCallback(object : WebMessagePort.WebMessageCallback() {
                override fun onMessage(source: WebMessagePort, message: WebMessage) {
                    if (inboxPort !== port || browser.url != target) return
                    val parts = message.data?.split(':', limit = 2) ?: return
                    val id = parts.first().toIntOrNull() ?: return
                    val key = parts.getOrNull(1) ?: return
                    if (id <= lastId || !inboxRouteKey.matches(key)) return
                    lastId = id
                    var settled = false
                    val complete: (Boolean) -> Unit = { accepted ->
                        main.post {
                            if (!settled && inboxPort === port && browser.url == target) {
                                settled = true
                                port.postMessage(WebMessage("$id:$accepted"))
                            }
                        }
                    }
                    try {
                        navigate(key, complete)
                    } catch (_: Exception) {
                        complete(false)
                    }
                }
            })
            val origin = page.buildUpon().path(null).clearQuery().fragment(null).build()
            browser.postWebMessage(WebMessage(handshake, arrayOf(pagePort)), origin)
        }
    }

    /** Wait for success before signing in another account. */
    fun reset(onComplete: (Boolean) -> Unit) {
        val channel = browser.createWebMessageChannel()
        val request = "bunloop-reset-" + java.util.UUID.randomUUID()
        var finished = false
        fun finish(ok: Boolean) {
            if (finished) return
            finished = true
            channel[0].close()
            onComplete(ok)
        }
        browser.postDelayed({ finish(false) }, 30_000)
        channel[0].setWebMessageCallback(object : WebMessagePort.WebMessageCallback() {
            override fun onMessage(port: WebMessagePort, message: WebMessage) {
                finish(message.data == "true")
            }
        })
        browser.evaluateJavascript(
            """
            (() => {
                if (!window.Bunloop || location.href !== ${org.json.JSONObject.quote(page.toString())}) return false
                const receive = (event) => {
                    if (event.data !== '$request' || !event.ports[0]) return
                    window.removeEventListener('message', receive)
                    const port = event.ports[0]
                    Promise.resolve().then(() => window.Bunloop.reset())
                        .then(ok => port.postMessage(String(ok === true)), () => port.postMessage('false'))
                }
                window.addEventListener('message', receive)
                return true
            })()
            """.trimIndent()
        ) { ready ->
            if (ready == "true" && !finished) {
                val origin = page.buildUpon().path(null).clearQuery().fragment(null).build()
                browser.postWebMessage(WebMessage(request, arrayOf(channel[1])), origin)
            } else {
                channel[1].close()
                finish(false)
            }
        }
    }

    fun destroy() {
        destroyed = true
        clearInboxPort()
        removeView(browser)
        browser.destroy()
    }

    private companion object {
        val inboxRouteKey = Regex("[a-z][a-zA-Z0-9]{0,79}")
    }
}
