package com.bunloop.messenger

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.webkit.WebMessage
import android.webkit.WebMessagePort
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout

/** Displays the Messenger installation on the application's own HTTPS page. */
class BunloopMessengerView internal constructor(activity: Activity, private val page: Uri) : FrameLayout(activity) {
    constructor(activity: Activity, page: String) : this(activity, Uri.parse(page).also {
        require(it.scheme == "https" && !it.host.isNullOrBlank() && it.userInfo == null) {
            "Use the HTTPS page that installs Bunloop Messenger."
        }
    })

    private val browser = WebView(activity)

    init {
        browser.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
        }
        browser.webViewClient = object : WebViewClient() {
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
        removeView(browser)
        browser.destroy()
    }

}
