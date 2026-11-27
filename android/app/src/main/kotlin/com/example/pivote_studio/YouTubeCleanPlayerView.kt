package com.example.pivote_studio

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import android.view.View
import android.view.ViewGroup
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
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

// ════════════════════════════════════════════════════════════════════════════
// YouTubeCleanPlayerView — Reproductor nativo WebView sin controles de YouTube
//
// Características:
//   • Usa YouTube IFrame Player API oficial alojada en origen https://www.youtube.com
//     (evita bloqueos Error 150 / 153 y respeta reproducción fluida 60fps).
//   • `controls=0`, `fs=0`, `disablekb=1`, `modestbranding=1`, `rel=0`, `iv_load_policy=3`.
//   • Bloqueo total de toques en el WebView (`pointer-events: none` + touch absorber)
//     para que jamás aparezcan los controles ni overlays nativos de YouTube.
//   • Puente bidireccional JS ⇄ Kotlin ⇄ Flutter para controles propios de Pivote
//     (play, pause, mute, volumen, salto al borde en vivo, cambio de video).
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

    private var eventSink: EventChannel.EventSink? = null
    private val pendingEvents = mutableListOf<Map<String, Any?>>()

    private var isDisposed = false
    private var currentSessionId = 0
    private var currentVideoId: String? = null
    private var playerReady = false
    private var pendingLoadScript: String? = null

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
            // User-Agent Chrome estándar sin token "; wv" para máxima compatibilidad con YouTube IFrame API
            userAgentString =
                "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 " +
                    "(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36"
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
            override fun shouldOverrideUrlLoading(
                view: WebView?,
                request: WebResourceRequest?
            ): Boolean {
                // Bloquear navegación externa (tocar logo o enlace nunca saca al usuario de Pivote)
                val host = request?.url?.host?.lowercase() ?: return true
                return !(host.contains("youtube.com") || host.contains("youtube-nocookie.com"))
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

        if (playerReady && currentVideoId != null) {
            currentVideoId = safeId
            evalJs(
                "window.__pivoteLoadVideo && window.__pivoteLoadVideo('$safeId', ${if (muted) "true" else "false"});"
            )
            return
        }

        currentVideoId = safeId
        playerReady = false
        pendingLoadScript = null
        webView.onResume()
        webView.loadDataWithBaseURL(
            "https://www.youtube.com",
            buildCleanPlayerHtml(safeId, muted),
            "text/html",
            "UTF-8",
            null
        )
    }

    private fun evalJs(script: String) {
        mainHandler.post {
            if (isDisposed) return@post
            if (!playerReady) {
                pendingLoadScript = script
                return@post
            }
            webView.evaluateJavascript(script, null)
        }
    }

    private fun buildCleanPlayerHtml(videoId: String, startMuted: Boolean): String {
        val mutedFlag = if (startMuted) "true" else "false"
        return """
            <!DOCTYPE html>
            <html>
            <head>
              <meta charset="utf-8" />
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
              <div id="wrap"><div id="player"></div></div>
              <script src="https://www.youtube.com/iframe_api"></script>
              <script>
                var player = null;
                var initialVideoId = '$videoId';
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
                    width: '100%',
                    height: '100%',
                    videoId: initialVideoId,
                    host: 'https://www.youtube.com',
                    playerVars: {
                      autoplay: 1,
                      controls: 0,
                      disablekb: 1,
                      fs: 0,
                      iv_load_policy: 3,
                      modestbranding: 1,
                      playsinline: 1,
                      rel: 0,
                      cc_load_policy: 0,
                      enablejsapi: 1,
                      origin: 'https://www.youtube.com'
                    },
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
                        setTimeout(function() {
                          try {
                            if (player && !hasStarted) {
                              var st = player.getPlayerState();
                              if (st !== 1 && st !== 3) {
                                // Si el navegador bloqueó autoplay con sonido, reintentar muteado brevemente
                                unmuteRetryDone = true;
                                player.mute();
                                player.playVideo();
                              }
                            }
                          } catch (e) {}
                        }, 1800);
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

    private inner class JsBridge {
        @JavascriptInterface
        fun postEvent(eventName: String, jsonPayload: String) {
            mainHandler.post {
                if (isDisposed) return@post
                if (eventName == "ready") {
                    playerReady = true
                    pendingLoadScript?.let { script ->
                        pendingLoadScript = null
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
            runCatching {
                playerReady = false
                webView.evaluateJavascript("window.__pivoteStop && window.__pivoteStop();", null)
                webView.onPause()
                webView.loadUrl("about:blank")
            }
        }
    }

    override fun dispose() {
        if (isDisposed) return
        isDisposed = true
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
