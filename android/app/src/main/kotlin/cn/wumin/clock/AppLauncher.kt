package cn.wumin.clock

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/// Opens an installed app by its launcher label or package. Never a web page.
object AppLauncher {
    const val CHANNEL = "cn.wumin.clock/apps"

    fun handle(context: Context, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "launch" -> {
                val labels = stringList(call, "labels")
                val packages = stringList(call, "packages")
                result.success(launch(context, labels, packages))
            }
            "installed" -> result.success(installed(context))
            "icon" -> {
                val pkg = call.argument<String>("package")?.trim().orEmpty()
                result.success(if (pkg.isEmpty()) null else iconPng(context.packageManager, pkg))
            }
            else -> result.notImplemented()
        }
    }

    private fun stringList(call: MethodCall, key: String): List<String> {
        val raw = call.argument<List<*>>(key) ?: return emptyList()
        return raw.mapNotNull { (it as? String)?.trim() }.filter { it.isNotEmpty() }
    }

    private fun launch(context: Context, labels: List<String>, packages: List<String>): Boolean {
        val pm = context.packageManager
        val pkg = findPackage(pm, labels, packages) ?: return false
        return startPackage(context, pm, pkg)
    }

    private fun findPackage(
        pm: PackageManager,
        labels: List<String>,
        packages: List<String>,
    ): String? {
        val wanted = labels.toSet()
        if (wanted.isNotEmpty()) {
            for (info in launcherActivities(pm)) {
                val label = info.loadLabel(pm)?.toString()?.trim().orEmpty()
                if (label !in wanted) continue
                val pkg = info.activityInfo?.packageName ?: continue
                if (pm.getLaunchIntentForPackage(pkg) != null) return pkg
            }
        }
        for (pkg in packages) {
            if (pm.getLaunchIntentForPackage(pkg) != null) return pkg
        }
        return null
    }

    private fun installed(context: Context): List<Map<String, String>> {
        val pm = context.packageManager
        val own = context.packageName
        val seen = HashSet<String>()
        val apps = mutableListOf<Map<String, String>>()
        for (info in launcherActivities(pm)) {
            val pkg = info.activityInfo?.packageName ?: continue
            if (pkg == own || !seen.add(pkg)) continue
            val label = info.loadLabel(pm)?.toString()?.trim().orEmpty()
            if (label.isEmpty()) continue
            apps.add(mapOf("package" to pkg, "label" to label))
        }
        apps.sortBy { it["label"] }
        return apps
    }

    private fun launcherActivities(pm: PackageManager) = try {
        pm.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
    } catch (_: Throwable) {
        emptyList()
    }

    private fun startPackage(context: Context, pm: PackageManager, pkg: String): Boolean {
        val intent = pm.getLaunchIntentForPackage(pkg) ?: return false
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            context.startActivity(intent)
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun iconPng(pm: PackageManager, pkg: String): ByteArray? {
        val drawable = try {
            pm.getApplicationIcon(pkg)
        } catch (_: Throwable) {
            return null
        }
        val bitmap = drawableToBitmap(drawable)
        val stream = ByteArrayOutputStream()
        val wrote = bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
        if (!bitmap.isRecycled) bitmap.recycle()
        return if (wrote) stream.toByteArray() else null
    }

    private fun drawableToBitmap(drawable: Drawable): Bitmap {
        val size = 96
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        if (drawable is BitmapDrawable && drawable.bitmap != null) {
            val scaled = Bitmap.createScaledBitmap(drawable.bitmap, size, size, true)
            canvas.drawBitmap(scaled, 0f, 0f, null)
            if (scaled !== bitmap && !scaled.isRecycled) scaled.recycle()
            return bitmap
        }
        drawable.setBounds(0, 0, size, size)
        drawable.draw(canvas)
        return bitmap
    }
}
