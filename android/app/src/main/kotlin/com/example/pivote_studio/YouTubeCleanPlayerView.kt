package com.example.pivote_studio

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import android.view.View
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.ByteArrayInputStream
import java.net.URLEncoder

// ════════════════════════════════════════════════════════════════════════════
// YouTubeCleanPlayerView — Reproductor nativo WebView sin controles de YouTube
//
// Solución definitiva a Error 153 ("Error de configuración del reproductor"):
//   • En Chromium WebView moderno, `loadDataWithBaseURL` usa internamente un
//     documento `data:` que suele omitir el header HTTP `Referer` en iframes.
//   • Aquí el documento contenedor se sirve desde un origen HTTPS real de la app
//     (`https://<package-rfc3986>.app/pivote_yt_player.html`) interceptado con
//     `shouldInterceptRequest` + header `Referrer-Policy: strict-origin-when-cross-origin`
//     + `<iframe referrerpolicy="strict-origin-when-cross-origin">` + cookies de
//     terceros habilitadas + User-Agent genuino del WebView del sistema (mantiene
//     intacta la Android WebView Media Integrity API).
//   • Si el entorno de red igualmente devolviera Error 153, conmuta automáticamente
//     a `loadUrl(embedUrl, mapOf("Referer" to "$appOrigin/"))` con inyección CSS/JS
//     para mantener 0 controles de YouTube visibles.
// ════════════════════════════════════════════════════════════════════════════

class YouTubeCleanViewFactory(
    private val messenger: BinaryMessenger
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        YouTubeCleanPlatformView(context, viewId, messenger, args as? Map<*, *>)
}

@SuppressLint("SetJavaScriptEnabled", "ClickableViewAccessibility")
class YouTubeCleanPlatformView(
    context: Context,
    viewId: Int,
    messenger: BinaryMessenger,
    creationParams: Map<*, *>?
) : PlatformView, MethodChannel.MethodCallHandler {

    private val mainHandler = Handler(Looper.getMainLooper())
    private val methodChannel = MethodChannel(messenger, "pivote/yt_methods_$viewId")
    private val eventChannel = EventChannel(messenger, "pivote/yt_events_$viewId")

    // Origen HTTPS válido según RFC 3986 (sin guiones bajos) derivado del applicationId
    private val appHost: String =
        context.packageName.lowercase().replace('_', '-') + ".app"
    private val appOrigin: String = "https://$appHost"
    private val playerPagePath: String = "/pivote_yt_player.html"
    private val playerPageUrl: String = "$appOrigin$playerPagePath"

    private var eventSink: EventChannel.EventSink? = null
    private val pendingEvents = mutableListOf<Map<String, Any?>>()

    private var isDisposed = false
    private var currentSessionId = 0
    private var currentVideoId: String? = null
    private var currentMuted = false
    private var playerReady = false
    private var directEmbedFallbackActive = false
    private var triedDirectEmbedFallback = false
    private var pendingScript: String? = null

    private val handshakeTimeoutRunnable = Runnable {
        if (!isDisposed && !playerReady && !triedDirectEmbedFallback) {
            val vid = currentVideoId
            if (!vid.isNullOrEmpty()) {
                triggerDirectEmbedFallback(vid, currentMuted)
            }
        }
    }

    private val container = FrameLayout(context).apply {
        setBackgroundColor(Color.BLACK)
        layoutParams = ViewGroup.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        )
    }

    private val webView: WebView = WebView(context).apply {
        setBackgroundColor(Color.BLACK)
        isVerticalScrollBarEnabled = false
        isHorizontalScrollBarEnabled = false
        overScrollMode = View.OVER_SCROLL_NEVER
        layoutParams = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT
        )

        // Cookies de sesión y de terceros requeridas por el reproductor embebido de YouTube
        runCatching {
            val cm = CookieManager.getInstance()
            cm.setAcceptCookie(true)
            cm.setAcceptThirdPartyCookies(this, true)
        }

        settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            mediaPlaybackRequiresUserGesture = false
            useWideViewPort = true
            loadWithOverviewMode = true
            builtInZoomControls = false
            displayZoomControls = false
            setSupportZoom(false)
            mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
            cacheMode = WebSettings.LOAD_DEFAULT
            // Conservamos el User-Agent nativo del System WebView para no romper
            // la verificación Android WebView Media Integrity de YouTube.
        }

        // Impedir cualquier interacción directa sobre el iframe de YouTube
        setOnTouchListener { _, _ -> true }

        webChromeClient = object : WebChromeClient() {
            private val blackPoster: Bitmap by lazy {
                Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888).apply {
                    eraseColor(Color.BLACK)
                }
            }

            override fun getDefaultVideoPoster(): Bitmap = blackPoster
        }

        webViewClient = object : WebViewClient() {
            override fun shouldInterceptRequest(
                view: WebView?,
                request: WebResourceRequest?
            ): WebResourceResponse? {
                val uri = request?.url ?: return super.shouldInterceptRequest(view, request)
                if (uri.scheme.equals("https", ignoreCase = true) &&
                    uri.host.equals(appHost, ignoreCase = true)
                ) {
                    if (uri.path == playerPagePath) {
                        val vid = uri.getQueryParameter("v")
                            ?.replace(Regex("[^A-Za-z0-9_-]"), "")
                            ?: currentVideoId
                            ?: ""
                        val muted = uri.getQueryParameter("m") == "1"
                        val html = buildCleanPlayerHtml(vid, muted)
                        val responseHeaders = mapOf(
                            "Referrer-Policy" to "strict-origin-when-cross-origin",
                            "Cache-Control" to "no-store, no-cache, must-revalidate",
                            "Access-Control-Allow-Origin" to "*"
                        )
                        return WebResourceResponse(
                            "text/html",
                            "UTF-8",
                            200,
                            "OK",
                            responseHeaders,
                            ByteArrayInputStream(html.toByteArray(Charsets.UTF_8))
                        )
                    }
                    // Evitar lookups DNS innecesarios (ej. /favicon.ico) en el host local de la app
                    return WebResourceResponse(
                        "text/plain",
                        "UTF-8",
                        204,
                        "No Content",
                        emptyMap(),
                        ByteArrayInputStream(ByteArray(0))
                    )
                }
                return super.shouldInterceptRequest(view, request)
            }

            override fun shouldOverrideUrlLoading(
                view: WebView?,
                request: WebResourceRequest?
            ): Boolean {
                // Bloquear navegación externa (jamás sacar al usuario de Pivote hacia la app de YouTube)
                val host = request?.url?.host?.lowercase() ?: return true
                return !(host == appHost ||
                    host.endsWith("youtube.com") ||
                    host.endsWith("youtube-nocookie.com"))
            }

            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                if (isDisposed || !directEmbedFallbackActive) return
                // En modo fallback directo (/embed/... con header Referer explícito),
                // ocultamos cualquier chrome residual de YouTube y conectamos los controles de Pivote.
                view?.evaluateJavascript(buildDirectEmbedBridgeJs(currentMuted), null)
            }
        }

        addJavascriptInterface(JsBridge(), "PivoteYT")
    }

    init {
        container.addView(webView)
        methodChannel.setMethodCallHandler(this)

        eventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                eventSink = events
                if (events != null && pendingEvents.isNotEmpty()) {
                    val copy = ArrayList(pendingEvents)
                    pendingEvents.clear()
                    copy.forEach { events.success(it) }
                }
            }

            override fun onCancel(arguments: Any?) {
                eventSink = null
            }
        })

        val initialVideoId = creationParams?.get("videoId")?.toString()?.trim()
        val initialMuted = (creationParams?.get("muted") as? Boolean) ?: false
        currentSessionId = (creationParams?.get("sessionId") as? Number)?.toInt() ?: 1
        if (!initialVideoId.isNullOrEmpty()) {
            loadVideo(initialVideoId, initialMuted)
        }
    }

    override fun getView(): View = container

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (isDisposed) {
            result.error("DISPOSED", "YouTubeCleanPlatformView ya fue liberada", null)
            return
        }

        when (call.method) {
            "loadVideo" -> {
                val videoId = call.argument<String>("videoId")?.trim() ?: ""
                val muted = call.argument<Boolean>("muted") ?: false
                currentSessionId = (call.argument<Any>("sessionId") as? Number)?.toInt()
                    ?: (currentSessionId + 1)
                if (videoId.isEmpty()) {
                    result.error("INVALID_VIDEO_ID", "videoId vacío", null)
                    return
                }
                loadVideo(videoId, muted)
                result.success(null)
            }

            "play" -> {
                evalJs("window.__pivotePlay && window.__pivotePlay();")
                result.success(null)
            }

            "pause" -> {
                evalJs("window.__pivotePause && window.__pivotePause();")
                result.success(null)
            }

            "setMuted" -> {
                val muted = call.argument<Boolean>("muted") ?: false
                currentMuted = muted
                evalJs("window.__pivoteSetMuted && window.__pivoteSetMuted(${if (muted) "true" else "false"});")
                result.success(null)
            }

            "setVolume" -> {
                val vol = ((call.argument<Any>("volume") as? Number)?.toDouble() ?: 1.0)
                    .coerceIn(0.0, 1.0)
                val pct = (vol * 100.0).toInt()
                evalJs("window.__pivoteSetVolume && window.__pivoteSetVolume($pct);")
                result.success(null)
            }

            "seekToLiveEdge" -> {
                evalJs("window.__pivoteSeekLive && window.__pivoteSeekLive();")
                result.success(null)
            }

            "stop" -> {
                evalJs("window.__pivoteStop && window.__pivoteStop();")
                result.success(null)
            }

            "release" -> {
                cleanupWebView()
                result.success(null)
            }

            else -> result.notImplemented()
        }
    }

    private fun loadVideo(videoId: String, muted: Boolean) {
        val safeId = videoId.replace(Regex("[^A-Za-z0-9_-]"), "")
        if (safeId.isEmpty()) return

        mainHandler.removeCallbacks(handshakeTimeoutRunnable)
        currentMuted = muted

        if (playerReady && !directEmbedFallbackActive && currentVideoId != null) {
            currentVideoId = safeId
            evalJs(
                "window.__pivoteLoadVideo && window.__pivoteLoadVideo('$safeId', ${if (muted) "true" else "false"});"
            )
            return
        }

        currentVideoId = safeId
        playerReady = false
        directEmbedFallbackActive = false
        triedDirectEmbedFallback = false
        pendingScript = null

        webView.onResume()
        // Navegación HTTPS real (interceptada en memoria con shouldInterceptRequest)
        // para que Chromium envíe siempre Referer: https://com.example.pivote-studio.app/
        val targetUrl = "$playerPageUrl?v=$safeId&m=${if (muted) 1 else 0}&s=$currentSessionId"
        webView.loadUrl(targetUrl)

        // Si en 6.5 s no completó handshake IFrame API, pasar automáticamente a modo directo con Referer
        mainHandler.postDelayed(handshakeTimeoutRunnable, 6_500L)
    }

    private fun triggerDirectEmbedFallback(videoId: String, muted: Boolean) {
        if (isDisposed || triedDirectEmbedFallback) return
        triedDirectEmbedFallback = true
        directEmbedFallbackActive = true
        playerReady = false
        mainHandler.removeCallbacks(handshakeTimeoutRunnable)

        val encodedOrigin = runCatching { URLEncoder.encode(appOrigin, "UTF-8") }.getOrDefault(appOrigin)
        val muteVal = if (muted) 1 else 0
        val embedUrl =
            "https://www.youtube.com/embed/$videoId" +
                "?autoplay=1&mute=$muteVal&controls=0&disablekb=1&fs=0" +
                "&iv_load_policy=3&modestbranding=1&playsinline=1&rel=0" +
                "&cc_load_policy=0&enablejsapi=1&origin=$encodedOrigin&widget_referrer=$encodedOrigin"

        val headers = mapOf(
            "Referer" to "$appOrigin/",
            "Origin" to appOrigin
        )
        webView.loadUrl(embedUrl, headers)
    }

    private fun evalJs(script: String) {
        mainHandler.post {
            if (isDisposed) return@post
            if (!playerReady) {
                pendingScript = script
                return@post
            }
            webView.evaluateJavascript(script, null)
        }
    }

    private fun buildCleanPlayerHtml(videoId: String, startMuted: Boolean): String {
        val mutedFlag = if (startMuted) "true" else "false"
        val muteParam = if (startMuted) "1" else "0"
        val encodedOrigin = runCatching { URLEncoder.encode(appOrigin, "UTF-8") }.getOrDefault(appOrigin)
        val iframeSrc =
            "https://www.youtube.com/embed/$videoId" +
                "?autoplay=1&mute=$muteParam&controls=0&disablekb=1&fs=0" +
                "&iv_load_policy=3&modestbranding=1&playsinline=1&rel=0" +
                "&cc_load_policy=0&enablejsapi=1&origin=$encodedOrigin&widget_referrer=$encodedOrigin"

        return """
            <!DOCTYPE html>
            <html>
            <head>
              <meta charset="utf-8" />
              <meta name="referrer" content="strict-origin-when-cross-origin" />
              <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no" />
              <style>
                * { margin: 0; padding: 0; box-sizing: border-box; }
                html, body {
                  width: 100%;
                  height: 100%;
                  background: #000000;
                  overflow: hidden;
                  user-select: none;
                  -webkit-user-select: none;
                }
                #wrap {
                  position: fixed;
                  inset: 0;
                  width: 100vw;
                  height: 100vh;
                  background: #000000;
                  overflow: hidden;
                  pointer-events: none;
                }
                #player, iframe {
                  position: absolute;
                  top: 0;
                  left: 0;
                  width: 100% !important;
                  height: 100% !important;
                  border: 0 !important;
                  pointer-events: none !important;
                }
              </style>
            </head>
            <body>
              <div id="wrap">
                <iframe
                  id="player"
                  src="$iframeSrc"
                  referrerpolicy="strict-origin-when-cross-origin"
                  allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
                  frameborder="0"
                  allowfullscreen>
                </iframe>
              </div>
              <script src="https://www.youtube.com/iframe_api"></script>
              <script>
                var player = null;
                var startMuted = $mutedFlag;
                var hasStarted = false;
                var unmuteRetryDone = false;

                function notify(ev, payload) {
                  try {
                    if (window.PivoteYT && window.PivoteYT.postEvent) {
                      window.PivoteYT.postEvent(ev, JSON.stringify(payload || {}));
                    }
                  } catch (e) {}
                }

                function onYouTubeIframeAPIReady() {
                  player = new YT.Player('player', {
                    events: {
                      onReady: function(event) {
                        try {
                          if (startMuted) {
                            event.target.mute();
                          } else {
                            event.target.unMute();
                            event.target.setVolume(100);
                          }
                          event.target.playVideo();
                        } catch (e) {}
                        notify('ready', { muted: startMuted });
                        try {
                          if (event.target.getPlayerState && event.target.getPlayerState() === 1) {
                            hasStarted = true;
                            notify('playing', { muted: !!event.target.isMuted() });
                          }
                        } catch (e) {}
                        setTimeout(function() {
                          try {
                            if (player && !hasStarted) {
                              var st = player.getPlayerState();
                              if (st === 1) {
                                hasStarted = true;
                                notify('playing', { muted: !!player.isMuted() });
                              } else if (st !== 3) {
                                unmuteRetryDone = true;
                                player.mute();
                                player.playVideo();
                              }
                            }
                          } catch (e) {}
                        }, 1600);
                      },
                      onStateChange: function(event) {
                        var st = event.data;
                        if (st === 1) {
                          hasStarted = true;
                          if (unmuteRetryDone && !startMuted) {
                            unmuteRetryDone = false;
                            try { player.unMute(); player.setVolume(100); } catch (e) {}
                          }
                          var isMutedNow = false;
                          try { isMutedNow = !!player.isMuted(); } catch (e) {}
                          notify('playing', { muted: isMutedNow });
                        } else if (st === 2) {
                          notify('paused', {});
                        } else if (st === 3) {
                          notify('buffering', {});
                        } else if (st === 0) {
                          notify('ended', {});
                        }
                      },
                      onError: function(event) {
                        notify('error', { code: event.data });
                      }
                    }
                  });
                }

                window.__pivoteLoadVideo = function(vid, muted) {
                  if (!player) return;
                  hasStarted = false;
                  startMuted = !!muted;
                  try {
                    if (startMuted) player.mute(); else { player.unMute(); player.setVolume(100); }
                    player.loadVideoById(vid);
                  } catch (e) {}
                };

                window.__pivotePlay = function() {
                  try { if (player) player.playVideo(); } catch (e) {}
                };

                window.__pivotePause = function() {
                  try { if (player) player.pauseVideo(); } catch (e) {}
                };

                window.__pivoteStop = function() {
                  try { if (player) player.stopVideo(); } catch (e) {}
                };

                window.__pivoteSetMuted = function(muted) {
                  startMuted = !!muted;
                  try {
                    if (!player) return;
                    if (startMuted) player.mute(); else { player.unMute(); player.setVolume(100); }
                  } catch (e) {}
                };

                window.__pivoteSetVolume = function(pct) {
                  try {
                    if (!player) return;
                    if (pct <= 0) {
                      player.mute();
                    } else {
                      player.unMute();
                      player.setVolume(pct);
                    }
                  } catch (e) {}
                };

                window.__pivoteSeekLive = function() {
                  try {
                    if (!player) return;
                    var dur = player.getDuration();
                    if (dur && dur > 0) player.seekTo(dur, true);
                    player.playVideo();
                  } catch (e) {}
                };
              </script>
            </body>
            </html>
        """.trimIndent()
    }

    private fun buildDirectEmbedBridgeJs(startMuted: Boolean): String {
        val mutedFlag = if (startMuted) "true" else "false"
        return """
            (function() {
              try {
                var style = document.createElement('style');
                style.textContent =
                  '.ytp-chrome-top,.ytp-chrome-bottom,.ytp-watermark,.ytp-pause-overlay,' +
                  '.ytp-gradient-top,.ytp-gradient-bottom,.ytp-show-cards-title,' +
                  '.ytp-ce-element,.ytp-endscreen-content,.ytp-title,' +
                  '.ytp-large-play-button,.ytp-cued-thumbnail-overlay{display:none!important;opacity:0!important;pointer-events:none!important;}' +
                  'html,body,.html5-video-player{background:#000!important;overflow:hidden!important;}';
                (document.head || document.documentElement).appendChild(style);

                function notify(ev, payload) {
                  try {
                    if (window.PivoteYT && window.PivoteYT.postEvent) {
                      window.PivoteYT.postEvent(ev, JSON.stringify(payload || {}));
                    }
                  } catch (e) {}
                }

                var hooked = false;
                var startMuted = $mutedFlag;

                function getVideo() { return document.querySelector('video'); }

                window.__pivotePlay = function() { var v = getVideo(); if (v) v.play().catch(function(){}); };
                window.__pivotePause = function() { var v = getVideo(); if (v) v.pause(); };
                window.__pivoteStop = function() { var v = getVideo(); if (v) v.pause(); };
                window.__pivoteSetMuted = function(m) {
                  startMuted = !!m;
                  var v = getVideo();
                  if (v) { v.muted = startMuted; if (!startMuted) v.volume = 1; }
                };
                window.__pivoteSetVolume = function(pct) {
                  var v = getVideo();
                  if (v) { v.muted = pct <= 0; v.volume = Math.max(0, Math.min(1, pct / 100)); }
                };
                window.__pivoteSeekLive = function() {
                  var v = getVideo();
                  if (v && v.seekable && v.seekable.length > 0) {
                    v.currentTime = v.seekable.end(v.seekable.length - 1);
                    v.play().catch(function(){});
                  }
                };

                function attachVideo() {
                  var errEl = document.querySelector('.ytp-error-content-wrap-reason');
                  if (errEl && errEl.textContent && errEl.textContent.trim().length > 0) {
                    var txt = errEl.textContent;
                    var code = txt.indexOf('153') >= 0 ? 153 : (txt.indexOf('150') >= 0 ? 150 : 100);
                    notify('error', { code: code });
                    return true;
                  }
                  var v = getVideo();
                  if (!v || hooked) return hooked;
                  hooked = true;
                  v.muted = startMuted;
                  if (!startMuted) v.volume = 1;
                  v.addEventListener('playing', function() { notify('playing', { muted: !!v.muted }); });
                  v.addEventListener('waiting', function() { notify('buffering', {}); });
                  v.addEventListener('pause', function() { notify('paused', {}); });
                  v.addEventListener('ended', function() { notify('ended', {}); });
                  notify('ready', { muted: !!v.muted });
                  v.play().catch(function() {
                    v.muted = true;
                    v.play().then(function() {
                      if (!startMuted) { v.muted = false; v.volume = 1; }
                    }).catch(function(){});
                  });
                  if (!v.paused && v.readyState >= 2) {
                    notify('playing', { muted: !!v.muted });
                  }
                  return true;
                }

                if (!attachVideo()) {
                  var tries = 0;
                  var iv = setInterval(function() {
                    tries++;
                    if (attachVideo() || tries > 40) clearInterval(iv);
                  }, 250);
                }
              } catch (e) {}
            })();
        """.trimIndent()
    }

    private inner class JsBridge {
        @JavascriptInterface
        fun postEvent(eventName: String, jsonPayload: String) {
            mainHandler.post {
                if (isDisposed) return@post

                // Si llega Error 153 en modo iframe wrapper, conmutar automáticamente al modo directo con header Referer
                if (eventName == "error" &&
                    !triedDirectEmbedFallback &&
                    jsonPayload.contains("153")
                ) {
                    val vid = currentVideoId
                    if (!vid.isNullOrEmpty()) {
                        triggerDirectEmbedFallback(vid, currentMuted)
                        return@post
                    }
                }

                if (eventName == "ready" || eventName == "playing") {
                    mainHandler.removeCallbacks(handshakeTimeoutRunnable)
                    playerReady = true
                    pendingScript?.let { script ->
                        pendingScript = null
                        webView.evaluateJavascript(script, null)
                    }
                }

                val map = HashMap<String, Any?>()
                map["event"] = eventName
                map["sessionId"] = currentSessionId
                map["payload"] = jsonPayload
                emit(map)
            }
        }
    }

    private fun emit(data: Map<String, Any?>) {
        mainHandler.post {
            if (isDisposed) return@post
            val sink = eventSink
            if (sink != null) {
                sink.success(data)
            } else if (pendingEvents.size < 20) {
                pendingEvents.add(data)
            }
        }
    }

    private fun cleanupWebView() {
        mainHandler.post {
            mainHandler.removeCallbacks(handshakeTimeoutRunnable)
            runCatching {
                playerReady = false
                directEmbedFallbackActive = false
                triedDirectEmbedFallback = false
                webView.evaluateJavascript("window.__pivoteStop && window.__pivoteStop();", null)
                webView.onPause()
                webView.loadUrl("about:blank")
            }
        }
    }

    override fun dispose() {
        if (isDisposed) return
        isDisposed = true
        mainHandler.removeCallbacks(handshakeTimeoutRunnable)
        pendingEvents.clear()
        methodChannel.setMethodCallHandler(null)
        eventSink = null
        mainHandler.post {
            runCatching {
                webView.stopLoading()
                webView.loadUrl("about:blank")
                webView.removeJavascriptInterface("PivoteYT")
                container.removeAllViews()
                webView.onPause()
                webView.destroy()
            }
        }
    }
}
