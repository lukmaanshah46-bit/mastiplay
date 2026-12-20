package com.mastiplay.mastiplay_app

import android.content.Context
import android.view.View
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class YouTubePlatformViewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    companion object {
        @Volatile
        var activeWebView: WebView? = null
    }

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val params = args as? Map<*, *>
        val initialUrl = params?.get("url")?.toString()?.takeIf { it.isNotBlank() }
            ?: "https://m.youtube.com"
        return YouTubePlatformView(context, initialUrl)
    }
}

class YouTubePlatformView(context: Context, initialUrl: String) : PlatformView {
    private val webView: WebView = WebView(context).apply {
        settings.javaScriptEnabled = true
        settings.domStorageEnabled = true
        settings.mediaPlaybackRequiresUserGesture = false
        settings.mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
        settings.useWideViewPort = true
        settings.loadWithOverviewMode = true
        webChromeClient = WebChromeClient()
        webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                // Cap YouTube playback quality at 480p ("large") to save mobile data
                val capScript = """
                    (function() {
                      try {
                        var now = Date.now();
                        localStorage.setItem('yt-player-quality', JSON.stringify({
                          data: JSON.stringify({ quality: 480, previousQuality: 480 }),
                          expiration: now + 31536000000,
                          creation: now
                        }));
                        var p = document.getElementById('movie_player');
                        if (p && p.setPlaybackQualityRange) {
                          p.setPlaybackQualityRange('tiny', 'large');
                        }
                        // Strip any third-party PlayIt / app-install prompt overlays
                        document.querySelectorAll('a[href*="playit"], a[href*="play.google"], [class*="playit"], [id*="playit"]').forEach(function(el) {
                          el.style.display = 'none';
                        });
                      } catch (e) {}
                    })();
                """.trimIndent()
                view?.evaluateJavascript(capScript, null)
            }

            override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                val url = request?.url?.toString() ?: return false
                val lower = url.lowercase()
                if (lower.contains("playit") || lower.contains("play.google.com") || lower.contains("shareit")) {
                    return true
                }
                // Keep YouTube navigation inside MastiPlay instead of opening external YouTube app
                if (url.startsWith("http://") || url.startsWith("https://")) {
                    return false
                }
                return true
            }
        }
        loadUrl(initialUrl)
    }

    init {
        YouTubePlatformViewFactory.activeWebView = webView
    }

    override fun getView(): View = webView

    override fun dispose() {
        if (YouTubePlatformViewFactory.activeWebView === webView) {
            YouTubePlatformViewFactory.activeWebView = null
        }
        webView.stopLoading()
        webView.destroy()
    }
}
