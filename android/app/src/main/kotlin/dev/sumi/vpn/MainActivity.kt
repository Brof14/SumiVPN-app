package dev.sumi.vpn

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ResolveInfo
import android.net.Uri
import android.os.Build
import android.provider.Settings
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

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.sumi.vpn/system",
        ).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "openVpnSettings" -> {
                        val intent = Intent(Settings.ACTION_VPN_SETTINGS)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(null)
                    }
                    "openAppSettings" -> {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:$packageName"),
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(null)
                    }
                    "getInstalledApps" -> result.success(loadInstalledApps())
                    else -> result.notImplemented()
                }
            } catch (_: ActivityNotFoundException) {
                result.error("not_found", "Settings screen is not available.", null)
            } catch (error: Exception) {
                result.error("system_failed", error.message, null)
            }
        }
    }

    private fun loadInstalledApps(): List<Map<String, String>> {
        val intent = Intent(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
        val activities: List<ResolveInfo> = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            packageManager.queryIntentActivities(intent, 0)
        }
        val apps = HashMap<String, String>()
        for (info in activities) {
            val packageName = info.activityInfo?.packageName ?: continue
            if (apps.containsKey(packageName)) continue
            val label = info.loadLabel(packageManager)?.toString()?.trim().orEmpty()
                .ifEmpty { packageName }
            apps[packageName] = label
        }
        return apps.entries
            .map { mapOf("package" to it.key, "label" to it.value) }
            .sortedBy { it["label"]?.lowercase() }
    }
}
