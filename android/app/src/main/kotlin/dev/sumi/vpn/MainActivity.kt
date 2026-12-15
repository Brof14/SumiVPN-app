package dev.sumi.vpn

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.sumi.vpn/subscription-links",
        ).setMethodCallHandler { call, result ->
            if (call.method != "open") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val rawUrl = call.argument<String>("url")
            val uri = rawUrl?.let { Uri.parse(it) }
            val scheme = uri?.scheme?.lowercase()
            if (uri == null ||
                uri.host.isNullOrBlank() ||
                (scheme != "https" && scheme != "http" && scheme != "tg")
            ) {
                result.error("invalid_url", "Unsupported subscription link.", null)
                return@setMethodCallHandler
            }

            try {
                startActivity(Intent(Intent.ACTION_VIEW, uri))
                result.success(null)
            } catch (_: ActivityNotFoundException) {
                result.error("no_handler", "No app can open this link.", null)
            } catch (error: Exception) {
                result.error("open_failed", error.message, null)
            }
        }
    }
}
