package io.habitcoach.ai

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.os.Build
import android.os.Process
import android.provider.Settings
import java.io.ByteArrayOutputStream

/**
 * Reads real per-app foreground time from Android's UsageStatsManager.
 *
 * Foreground time is derived from the raw event stream (RESUMED/PAUSED pairs)
 * rather than [UsageStatsManager.queryUsageStats], because the aggregated
 * daily buckets are well known to over-report — they keep counting while an
 * activity sits paused behind a dialog or with the screen off.
 */
class UsageStatsBridge(private val context: Context) {

    /** Screen-off / shutdown close every open session; they aren't per-package. */
    private val sessionEnders = setOf(
        UsageEvents.Event.SCREEN_NON_INTERACTIVE,
        UsageEvents.Event.DEVICE_SHUTDOWN,
    )

    fun hasPermission(): Boolean {
        val appOps = context.getSystemService(Context.APP_OPS_SERVICE) as? AppOpsManager
            ?: return false

        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                context.packageName,
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                context.packageName,
            )
        }

        // MODE_DEFAULT means "defer to the manifest permission", which we can
        // only settle by actually trying to read something back.
        if (mode == AppOpsManager.MODE_DEFAULT) {
            return context.checkPermission(
                android.Manifest.permission.PACKAGE_USAGE_STATS,
                Process.myPid(),
                Process.myUid(),
            ) == PackageManager.PERMISSION_GRANTED
        }

        return mode == AppOpsManager.MODE_ALLOWED
    }

    fun permissionSettingsIntent(): Intent {
        return Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
    }

    /**
     * Per-app foreground milliseconds in [startMillis, endMillis).
     *
     * Returns a list of maps so the platform channel can hand it straight to
     * Dart. Packages with zero measured time are dropped.
     */
    fun usageForRange(startMillis: Long, endMillis: Long): List<Map<String, Any>> {
        if (!hasPermission()) return emptyList()

        val manager = context.getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager
            ?: return emptyList()

        val now = System.currentTimeMillis()
        val windowEnd = minOf(endMillis, now)
        if (windowEnd <= startMillis) return emptyList()

        val totals = HashMap<String, Long>()
        val openSessions = HashMap<String, Long>()

        val events = manager.queryEvents(startMillis, windowEnd)
        val event = UsageEvents.Event()

        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val pkg = event.packageName ?: continue
            val time = event.timeStamp

            when (event.eventType) {
                UsageEvents.Event.ACTIVITY_RESUMED -> {
                    openSessions[pkg] = time
                }

                UsageEvents.Event.ACTIVITY_PAUSED,
                UsageEvents.Event.ACTIVITY_STOPPED -> {
                    val start = openSessions.remove(pkg) ?: continue
                    if (time > start) {
                        totals[pkg] = (totals[pkg] ?: 0L) + (time - start)
                    }
                }

                in sessionEnders -> {
                    // Screen went off — everything still "open" ended here.
                    for ((openPkg, start) in openSessions) {
                        if (time > start) {
                            totals[openPkg] = (totals[openPkg] ?: 0L) + (time - start)
                        }
                    }
                    openSessions.clear()
                }
            }
        }

        // An app can still be in the foreground when the window closes (this
        // is the common case for "today"), so bill it up to the window edge.
        for ((pkg, start) in openSessions) {
            if (windowEnd > start) {
                totals[pkg] = (totals[pkg] ?: 0L) + (windowEnd - start)
            }
        }

        val packageManager = context.packageManager

        return totals.entries
            .filter { it.value > 0 }
            .map { (pkg, millis) ->
                mapOf(
                    "packageName" to pkg,
                    "appName" to appLabel(packageManager, pkg),
                    "milliseconds" to millis,
                    "isSystemApp" to isSystemApp(packageManager, pkg),
                    "isLaunchable" to (packageManager.getLaunchIntentForPackage(pkg) != null),
                )
            }
            .sortedByDescending { it["milliseconds"] as Long }
    }

    /** PNG bytes for an app icon, or null when the package is gone. */
    fun appIcon(packageName: String, sizePx: Int): ByteArray? {
        return try {
            val drawable = context.packageManager.getApplicationIcon(packageName)
            drawableToPng(drawable, sizePx)
        } catch (e: PackageManager.NameNotFoundException) {
            null
        }
    }

    private fun appLabel(packageManager: PackageManager, packageName: String): String {
        return try {
            val info = packageManager.getApplicationInfo(packageName, 0)
            packageManager.getApplicationLabel(info).toString()
        } catch (e: PackageManager.NameNotFoundException) {
            packageName
        }
    }

    private fun isSystemApp(packageManager: PackageManager, packageName: String): Boolean {
        return try {
            val info = packageManager.getApplicationInfo(packageName, 0)
            (info.flags and (ApplicationInfo.FLAG_SYSTEM or ApplicationInfo.FLAG_UPDATED_SYSTEM_APP)) != 0
        } catch (e: PackageManager.NameNotFoundException) {
            true
        }
    }

    private fun drawableToPng(drawable: Drawable, sizePx: Int): ByteArray {
        val bitmap = if (drawable is BitmapDrawable && drawable.bitmap != null) {
            Bitmap.createScaledBitmap(drawable.bitmap, sizePx, sizePx, true)
        } else {
            val created = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(created)
            drawable.setBounds(0, 0, canvas.width, canvas.height)
            drawable.draw(canvas)
            created
        }

        val stream = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
        return stream.toByteArray()
    }
}
