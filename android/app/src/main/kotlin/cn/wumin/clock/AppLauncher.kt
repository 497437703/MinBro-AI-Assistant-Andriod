package cn.wumin.clock

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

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
            else -> result.notImplemented()
        }
    }

    private fun stringList(call: MethodCall, key: String): List<String> {
        val raw = call.argument<List<*>>(key) ?: return emptyList()
        return raw.mapNotNull { (it as? String)?.trim() }.filter { it.isNotEmpty() }
    }

    private fun launch(context: Context, labels: List<String>, packages: List<String>): Boolean {
        val pm = context.packageManager
        val wanted = labels.toSet()
        if (wanted.isNotEmpty()) {
            val probe = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
            val found = try {
                pm.queryIntentActivities(probe, 0)
            } catch (_: Throwable) {
                emptyList()
            }
            for (info in found) {
                val label = info.loadLabel(pm)?.toString()?.trim().orEmpty()
                if (label !in wanted) continue
                val pkg = info.activityInfo?.packageName ?: continue
                if (startPackage(context, pm, pkg)) return true
            }
        }
        for (pkg in packages) {
            if (startPackage(context, pm, pkg)) return true
        }
        return false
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
}
