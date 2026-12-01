package top.simonshiki.yukari

import android.app.Activity
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.os.Build
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/**
 * Lists installed Android apps and renders their launcher icons off the UI thread.
 */
class InstalledAppsChannel(
    private val activity: Activity,
) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "top.simonshiki.yukari/apps"
    }

    private val executor = Executors.newSingleThreadExecutor()

    @Volatile
    private var detached = false

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "listInstalledApps" -> executor.execute {
                try {
                    val apps = queryInstalledApps()
                    postResult(result, apps)
                } catch (e: Exception) {
                    postError(result, "list_apps_failed", e.message)
                }
            }
            "getAppIcon" -> {
                val packageName = call.argument<String>("packageName")
                val size = call.argument<Int>("size") ?: 96
                if (packageName.isNullOrBlank()) {
                    result.success(null)
                    return
                }
                executor.execute {
                    val bytes = renderAppIcon(packageName, size.coerceIn(24, 256))
                    postResult(result, bytes)
                }
            }
            else -> result.notImplemented()
        }
    }

    fun detach() {
        detached = true
        executor.shutdownNow()
    }

    private fun postResult(result: MethodChannel.Result, value: Any?) {
        if (detached) return
        activity.runOnUiThread {
            if (!detached) result.success(value)
        }
    }

    private fun postError(result: MethodChannel.Result, code: String, message: String?) {
        if (detached) return
        activity.runOnUiThread {
            if (!detached) result.error(code, message, null)
        }
    }

    private fun queryInstalledApps(): List<Map<String, Any>> {
        val pm = activity.packageManager
        val packages = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getInstalledPackages(PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.getInstalledPackages(0)
        }
        val self = activity.packageName
        return packages.mapNotNull { info ->
            val appInfo = info.applicationInfo ?: return@mapNotNull null
            if (info.packageName == self) return@mapNotNull null
            val label = pm.getApplicationLabel(appInfo).toString().trim()
            mapOf(
                "packageName" to info.packageName,
                "name" to label.ifEmpty { info.packageName },
                "isSystem" to ((appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0),
                "installedAt" to info.firstInstallTime,
                "updatedAt" to info.lastUpdateTime,
            )
        }
    }

    private fun renderAppIcon(packageName: String, size: Int): ByteArray? = try {
        val drawable = activity.packageManager.getApplicationIcon(packageName)
        val bitmap = drawableToBitmap(drawable, size)
        ByteArrayOutputStream().use { out ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            out.toByteArray()
        }
    } catch (_: Exception) {
        null
    }

    private fun drawableToBitmap(drawable: Drawable, size: Int): Bitmap {
        if (drawable is BitmapDrawable && drawable.bitmap != null) {
            val src = drawable.bitmap
            if (src.width == size && src.height == size) return src
            return Bitmap.createScaledBitmap(src, size, size, true)
        }
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        drawable.setBounds(0, 0, canvas.width, canvas.height)
        drawable.draw(canvas)
        return bitmap
    }
}
