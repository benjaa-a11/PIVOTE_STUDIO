package com.example.pivote_studio

import android.app.PictureInPictureParams
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * MainActivity — registra el PlatformView de Media3 ExoPlayer (Pivote Player),
 * gestiona el modo Picture-in-Picture (PiP) nativo de Android (API 26+)
 * y expone el selector nativo de compartir (`pivote/share`).
 */
class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        flutterEngine.platformViewsController.registry
            .registerViewFactory(
                "pivote-exoplayer",
                ExoPlayerViewFactory(
                    messenger = flutterEngine.dartExecutor.binaryMessenger,
                    pipController = { enterPlayerPipMode() }
                )
            )

        flutterEngine.platformViewsController.registry
            .registerViewFactory(
                "pivote-youtube-webview",
                YouTubeCleanViewFactory(
                    messenger = flutterEngine.dartExecutor.binaryMessenger
                )
            )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pivote/share")
            .setMethodCallHandler { call, result ->
                if (call.method == "shareText") {
                    val text = call.argument<String>("text") ?: ""
                    val subject = call.argument<String>("subject") ?: "Pivote"
                    val shared = shareTextNatively(text, subject)
                    result.success(shared)
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun shareTextNatively(text: String, subject: String): Boolean {
        if (text.isBlank()) return false
        return runCatching {
            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_SUBJECT, subject)
                putExtra(Intent.EXTRA_TEXT, text)
            }
            val chooser = Intent.createChooser(sendIntent, subject)
            startActivity(chooser)
            true
        }.getOrDefault(false)
    }

    private fun enterPlayerPipMode(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        if (!packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)) return false
        return runCatching {
            val params = PictureInPictureParams.Builder()
                .setAspectRatio(Rational(16, 9))
                .build()
            enterPictureInPictureMode(params)
        }.getOrDefault(false)
    }
}
