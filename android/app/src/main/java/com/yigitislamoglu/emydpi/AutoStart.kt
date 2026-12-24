package com.yigitislamoglu.emydpi

import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.net.VpnService
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

/** Telefon açılınca (kullanıcı istediyse) ve uygulama güncellenince (güncellemeden önce açıksa) EMYDPI'yi başlatır. */
class AutoStartReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val start = when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED -> EmyPrefs.isAutoStart(context)
            Intent.ACTION_MY_PACKAGE_REPLACED -> EmyPrefs.wasRunning(context)
            else -> false
        }
        if (start && !AutoStart.launch(context)) AutoStart.notifyNeedsUser(context)
    }
}

object AutoStart {
    private const val CHANNEL_ID = "emydpi_alert"
    private const val NOTIF_ID = 1002

    /**
     * Arka plandan başlatır. VPN izni yoksa veya Android izin vermezse false döner.
     * prepare() başka bir VPN'i kapatabilir; yalnızca gerçekten başlatılacakken çağır.
     */
    fun launch(ctx: Context): Boolean = runCatching {
        if (VpnService.prepare(ctx) != null) return false
        ContextCompat.startForegroundService(
            ctx, Intent(ctx, EmyVpnService::class.java).setAction(EmyVpnService.ACTION_AUTO)
        )
        true
    }.getOrDefault(false)

    fun openAppIntent(ctx: Context): PendingIntent = PendingIntent.getActivity(
        ctx, 2, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    )

    fun notifyNeedsUser(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java) ?: return
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "EMYDPI Uyarıları", NotificationManager.IMPORTANCE_DEFAULT)
        )
        nm.notify(
            NOTIF_ID,
            NotificationCompat.Builder(ctx, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_notif_shield)
                .setContentTitle("EMYDPI başlatılamadı")
                .setContentText("Dokunup uygulamayı aç, sonra Başlat'a bas.")
                .setContentIntent(openAppIntent(ctx))
                .setAutoCancel(true)
                .build()
        )
    }

    fun clearNotice(ctx: Context) {
        ctx.getSystemService(NotificationManager::class.java)?.cancel(NOTIF_ID)
    }

    fun isBatteryUnrestricted(ctx: Context): Boolean =
        ctx.getSystemService(PowerManager::class.java)?.isIgnoringBatteryOptimizations(ctx.packageName) ?: true

    // Sürekli açık kalması gereken bir VPN; uygulama Play Store dışında dağıtılıyor.
    @SuppressLint("BatteryLife")
    fun openBatterySettings(ctx: Context): Boolean {
        val uri = Uri.parse("package:${ctx.packageName}")
        return listOf(
            Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS
        ).any { runCatching { ctx.startActivity(Intent(it, uri)) }.isSuccess }
    }
}
