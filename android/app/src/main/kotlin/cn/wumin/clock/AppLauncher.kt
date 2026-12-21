package cn.wumin.clock

import android.app.ActivityManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.media.AudioManager
import android.os.Build
import android.view.KeyEvent
import androidx.core.app.NotificationCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/// Opens an installed app by its launcher label or package. Never a web page.
object AppLauncher {
    const val CHANNEL = "cn.wumin.clock/apps"
    private const val RETURN_CHANNEL = "clock-return"
    private const val RETURN_ID = 42

    private class PendingApp(
        val pkg: String,
        val label: String,
        var announced: Boolean = false,
    )

    private var pending: PendingApp? = null

    fun handle(context: Context, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "launch" -> {
                val labels = stringList(call, "labels")
                val packages = stringList(call, "packages")
                val name = call.argument<String>("name")?.trim().orEmpty()
                result.success(launch(context, labels, packages, name))
            }
            "installed" -> result.success(installed(context))
            "icon" -> {
                val pkg = call.argument<String>("package")?.trim().orEmpty()
                result.success(if (pkg.isEmpty()) null else iconPng(context.packageManager, pkg))
            }
            "choose" -> {
                val action = call.argument<String>("action")?.trim().orEmpty()
                val pkg = pending?.pkg
                if (action == "end" && !pkg.isNullOrEmpty()) endPackage(context, pkg)
                clearPending(context)
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    fun onForeground(channel: MethodChannel) {
        val open = pending ?: return
        if (open.announced) return
        open.announced = true
        try {
            channel.invokeMethod(
                "returned",
                mapOf("package" to open.pkg, "label" to open.label),
            )
        } catch (_: Throwable) {
            open.announced = false
        }
    }

    private fun stringList(call: MethodCall, key: String): List<String> {
        val raw = call.argument<List<*>>(key) ?: return emptyList()
        return raw.mapNotNull { (it as? String)?.trim() }.filter { it.isNotEmpty() }
    }

    private fun launch(
        context: Context,
        labels: List<String>,
        packages: List<String>,
        name: String,
    ): Boolean {
        val pm = context.packageManager
        val pkg = findPackage(pm, labels, packages) ?: return false
        if (!startPackage(context, pm, pkg)) return false
        val label = when {
            name.isNotEmpty() -> name
            labels.isNotEmpty() -> labels[0]
            else -> pkg
        }
        pending = PendingApp(pkg, label)
        showReturn(context, label)
        return true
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

    private fun showReturn(context: Context, label: String) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel(
                RETURN_CHANNEL,
                "返回时钟",
                NotificationManager.IMPORTANCE_HIGH,
            )
            manager.createNotificationChannel(channel)
        }
        val open = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            RETURN_ID,
            open,
            PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val note = NotificationCompat.Builder(context, RETURN_CHANNEL)
            .setSmallIcon(android.R.drawable.ic_menu_revert)
            .setContentTitle("返回时钟")
            .setContentText("$label 正在运行。点按回到时钟后再选择。")
            .setOngoing(true)
            .setContentIntent(pendingIntent)
            .build()
        manager.notify(RETURN_ID, note)
    }

    private fun clearPending(context: Context) {
        pending = null
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.cancel(RETURN_ID)
    }

    private fun endPackage(context: Context, pkg: String) {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val down = KeyEvent(KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_MEDIA_STOP)
        val up = KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_MEDIA_STOP)
        audio.dispatchMediaKeyEvent(down)
        audio.dispatchMediaKeyEvent(up)
        val manager = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        manager.killBackgroundProcesses(pkg)
    }

    private class Raster(val bitmap: Bitmap, val recycle: Boolean)

    private fun iconPng(pm: PackageManager, pkg: String): ByteArray? {
        val drawable = try {
            pm.getApplicationIcon(pkg)
        } catch (_: Throwable) {
            return null
        }
        val raster = rasterize(drawable)
        val stream = ByteArrayOutputStream()
        val wrote = raster.bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
        if (raster.recycle && !raster.bitmap.isRecycled) raster.bitmap.recycle()
        return if (wrote) stream.toByteArray() else null
    }

    private fun rasterize(drawable: Drawable): Raster {
        val size = 96
        if (drawable is BitmapDrawable) {
            val source = drawable.bitmap
            if (source != null && source.width == size && source.height == size) {
                return Raster(source, recycle = false)
            }
            if (source != null) {
                val scaled = Bitmap.createScaledBitmap(source, size, size, true)
                return Raster(scaled, recycle = scaled !== source)
            }
        }
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        drawable.setBounds(0, 0, size, size)
        drawable.draw(canvas)
        return Raster(bitmap, recycle = true)
    }
}
