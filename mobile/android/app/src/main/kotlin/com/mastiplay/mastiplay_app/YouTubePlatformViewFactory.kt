package com.mastiplay.mastiplay_app

import android.content.Context
import android.graphics.Color
import android.view.View
import android.view.ViewGroup
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class YouTubePlatformViewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    companion object {
        @Volatile
        var activeWebView: WebView? = null

        fun setVideoFullscreen(fullscreen: Boolean) {
            val web = activeWebView ?: return
            web.post {
                val js = if (fullscreen) {
                    """
                    (function(){
                      try {
                        var btn = document.querySelector('.ytm-fullscreen-button, button.fullscreen-icon, button[aria-label*="Full screen" i], button[aria-label*="Fullscreen" i], .ytp-fullscreen-button');
                        if (btn) { btn.click(); return; }
                        var v = document.querySelector('video');
                        if (v) {
                          if (v.requestFullscreen) { v.requestFullscreen().catch(function(){}); }
                          else if (v.webkitEnterFullscreen) { v.webkitEnterFullscreen(); }
                        }
                      } catch(e) {}
                    })();
                    """.trimIndent()
                } else {
                    """
                    (function(){
                      try {
                        if (document.fullscreenElement && document.exitFullscreen) {
                          document.exitFullscreen().catch(function(){});
                        }
                        var v = document.querySelector('video');
                        if (v && v.webkitExitFullscreen) { v.webkitExitFullscreen(); }
                      } catch(e) {}
                    })();
                    """.trimIndent()
                }
                web.evaluateJavascript(js, null)
            }
        }

        fun setAudioLanguage(langCode: String, langName: String) {
            val web = activeWebView ?: return
            web.post {
                val safeCode = langCode.replace("'", "")
                val safeName = langName.replace("'", "")
                val js = """
                    (function(){
                      try {
                        var now = Date.now();
                        localStorage.setItem('yt-player-caption-display-settings', JSON.stringify({
                          data: JSON.stringify({ trackLanguage: '$safeCode' }),
                          expiration: now + 31536000000,
                          creation: now
                        }));
                        var p = document.getElementById('movie_player');
                        if (p && p.setOption) {
                          try { p.loadModule('captions'); p.setOption('captions', 'track', { languageCode: '$safeCode' }); } catch(e1) {}
                        }
                        var v = document.querySelector('video');
                        if (v && v.audioTracks && v.audioTracks.length > 1) {
                          for (var i = 0; i < v.audioTracks.length; i++) {
                            var t = v.audioTracks[i];
                            var match = (t.language || '').toLowerCase().indexOf('$safeCode'.toLowerCase()) >= 0 ||
                                        (t.label || '').toLowerCase().indexOf('$safeName'.toLowerCase()) >= 0;
                            t.enabled = match;
                          }
                        }
                        if (v && v.textTracks) {
                          for (var j = 0; j < v.textTracks.length; j++) {
                            var tt = v.textTracks[j];
                            tt.mode = ((tt.language || '').toLowerCase().indexOf('$safeCode'.toLowerCase()) >= 0) ? 'showing' : 'disabled';
                          }
                        }
                      } catch(e) {}
                    })();
                """.trimIndent()
                web.evaluateJavascript(js, null)
            }
        }
    }

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val params = args as? Map<*, *>
        val initialUrl = params?.get("url")?.toString()?.takeIf { it.isNotBlank() }
            ?: "https://m.youtube.com"
        return YouTubePlatformView(context, initialUrl)
    }
}

class YouTubePlatformView(context: Context, initialUrl: String) : PlatformView {
    private val rootContainer: FrameLayout = FrameLayout(context).apply {
        setBackgroundColor(Color.BLACK)
        layoutParams = ViewGroup.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        )
    }

    private var customVideoView: View? = null
    private var customViewCallback: WebChromeClient.CustomViewCallback? = null

    private val webView: WebView = WebView(context).apply {
        setBackgroundColor(Color.BLACK)
        setLayerType(View.LAYER_TYPE_HARDWARE, null)
        layoutParams = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT
        )
        settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            databaseEnabled = true
            mediaPlaybackRequiresUserGesture = false
            mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
            useWideViewPort = true
            loadWithOverviewMode = true
            allowFileAccess = true
            cacheMode = WebSettings.LOAD_DEFAULT
            builtInZoomControls = false
            displayZoomControls = false
        }

        webChromeClient = object : WebChromeClient() {
            override fun onShowCustomView(view: View?, callback: CustomViewCallback?) {
                if (view == null) return
                if (customVideoView != null) {
                    callback?.onCustomViewHidden()
                    return
                }
                customVideoView = view
                customViewCallback = callback
                this@apply.visibility = View.GONE
                rootContainer.addView(
                    view,
                    FrameLayout.LayoutParams(
                        FrameLayout.LayoutParams.MATCH_PARENT,
                        FrameLayout.LayoutParams.MATCH_PARENT
                    )
                )
            }

            override fun onHideCustomView() {
                val view = customVideoView ?: return
                rootContainer.removeView(view)
                customVideoView = null
                customViewCallback?.onCustomViewHidden()
                customViewCallback = null
                this@apply.visibility = View.VISIBLE
            }
        }

        webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                val keepAliveAndStripScript = """
                    (function() {
                      try {
                        var now = Date.now();
                        localStorage.setItem('yt-player-quality', JSON.stringify({
                          data: JSON.stringify({ quality: 480, previousQuality: 480 }),
                          expiration: now + 31536000000,
                          creation: now
                        }));
                        document.querySelectorAll('a[href*="playit"], a[href*="play.google"], [class*="playit"], [id*="playit"]').forEach(function(el) {
                          el.style.display = 'none';
                        });
                        if (!window.__mastiVideoGuardInstalled) {
                          window.__mastiVideoGuardInstalled = true;
                          document.addEventListener('click', function(ev) {
                            var v = document.querySelector('video');
                            if (v && v.dataset) {
                              v.dataset.lastTouch = String(Date.now());
                            }
                          }, true);
                          setInterval(function() {
                            var v = document.querySelector('video');
                            if (!v) return;
                            if (!v.dataset.mastiWired) {
                              v.dataset.mastiWired = '1';
                              v.setAttribute('playsinline', 'true');
                              v.addEventListener('pause', function() {
                                var sinceTouch = Date.now() - Number(v.dataset.lastTouch || 0);
                                // If paused within 1.5s of user click/tap, respect manual pause.
                                v.dataset.userPaused = (sinceTouch < 1500) ? '1' : '';
                              });
                              v.addEventListener('play', function() {
                                v.dataset.userPaused = '';
                              });
                            }
                            if (v.paused && !v.ended && v.dataset.userPaused !== '1' && v.readyState >= 3) {
                              v.play().catch(function(){});
                            }
                          }, 1200);
                        }
                      } catch (e) {}
                    })();
                """.trimIndent()
                view?.evaluateJavascript(keepAliveAndStripScript, null)
            }

            override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                val url = request?.url?.toString() ?: return false
                val lower = url.lowercase()
                if (lower.contains("playit") || lower.contains("play.google.com") || lower.contains("shareit")) {
                    return true
                }
                if (url.startsWith("http://") || url.startsWith("https://")) {
                    return false
                }
                return true
            }
        }
        onResume()
        resumeTimers()
        loadUrl(initialUrl)
    }

    init {
        rootContainer.addView(webView)
        YouTubePlatformViewFactory.activeWebView = webView
    }

    override fun getView(): View = rootContainer

    override fun dispose() {
        if (YouTubePlatformViewFactory.activeWebView === webView) {
            YouTubePlatformViewFactory.activeWebView = null
        }
        customViewCallback?.onCustomViewHidden()
        customVideoView = null
        webView.stopLoading()
        webView.destroy()
    }
}
