package com.yigitislamoglu.emydpi

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import androidx.core.app.NotificationCompat
import hev.htproxy.TProxyService
import java.io.File

class EmyVpnService : VpnService() {

    companion object {
        const val ACTION_START = "com.yigitislamoglu.emydpi.START"
        const val ACTION_STOP = "com.yigitislamoglu.emydpi.STOP"
        private const val CHANNEL_ID = "emydpi_vpn"
        private const val NOTIF_ID = 1001

        private val DISCORD_PKGS = listOf("com.discord", "com.discord.canary", "com.discord.ptb")
        private val ROBLOX_PKGS = listOf("com.roblox.client")
        private val BROWSER_PKGS = listOf(
            "com.android.chrome", "com.brave.browser", "org.mozilla.firefox",
            "com.microsoft.emmx", "com.opera.browser", "com.sec.android.app.sbrowser"
        )
    }

    private var tunPfd: ParcelFileDescriptor? = null
    private var socks5: Socks5Server? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopVpn()
            stopSelf()
            return START_NOT_STICKY
        }
        startVpn()
        return START_STICKY
    }

    private fun startVpn() {
        stopVpn()
        ensureChannel()
        val notif = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIF_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIF_ID, notif)
        }

        DohResolver.protectTcp = { s -> protect(s) }
        DohResolver.protectUdp = { d -> protect(d) }

        val server = Socks5Server(
            ctx = applicationContext,
            protectTcp = { s -> protect(s) },
            protectUdp = { d -> protect(d) }
        )
        val socksPort = server.start()
        socks5 = server

        val builder = Builder()
            .setSession("EMYDPI")
            .setMtu(8500)
            .addAddress("198.18.0.1", 32)
            .addRoute("0.0.0.0", 0)
            .addDnsServer("198.18.0.2")

        val targets = ArrayList<String>()
        if (EmyPrefs.isDiscordEnabled(this)) targets.addAll(DISCORD_PKGS)
        if (EmyPrefs.isRobloxEnabled(this)) targets.addAll(ROBLOX_PKGS)
        if (EmyPrefs.isBrowsersEnabled(this)) targets.addAll(BROWSER_PKGS)

        var addedCount = 0
        for (pkg in targets) {
            try {
                builder.addAllowedApplication(pkg)
                addedCount++
            } catch (_: PackageManager.NameNotFoundException) {
            }
        }
        if (addedCount == 0) {
            // Seçili uygulamalar yüklü değilse: kendi uygulamamızı hariç tutup tüm trafiği yönlendir
            EmyLog.add("[i] Seçili uygulama cihazda bulunamadı; genel modda çalışıyor.")
            runCatching { builder.addDisallowedApplication(packageName) }
        } else {
            EmyLog.add("[i] Yalnızca seçili $addedCount uygulama EMYDPI'den geçiriliyor.")
        }

        val pfd = builder.establish()
        if (pfd == null) {
            EmyLog.add("[!] VPN arayüzü oluşturulamadı (izin verilmemiş olabilir).")
            stopVpn()
            stopSelf()
            return
        }
        tunPfd = pfd

        val cfg = File(cacheDir, "tproxy.yml")
        cfg.writeText(
            """
            tunnel:
              mtu: 8500
            socks5:
              port: $socksPort
              address: 127.0.0.1
              udp: 'udp'
            mapdns:
              address: 198.18.0.2
              port: 53
              network: 100.64.0.0
              netmask: 255.192.0.0
              cache-size: 10000
            misc:
              task-stack-size: 81920
              connect-timeout: 5000
              tcp-read-write-timeout: 300000
              udp-read-write-timeout: 60000
              log-level: warn
            """.trimIndent() + "\n"
        )

        val ok = TProxyService.TProxyStartService(cfg.absolutePath, pfd.fd)
        if (!ok) {
            EmyLog.add("[!] Yerel tünel başlatılamadı.")
            stopVpn()
            stopSelf()
            return
        }

        EmyState.running = true
        EmyState.notifyState()
    }

    private fun stopVpn() {
        runCatching {
            if (TProxyService.TProxyIsRunning()) TProxyService.TProxyStopService()
        }
        runCatching { tunPfd?.close() }
        tunPfd = null
        socks5?.stop()
        socks5 = null
        DohResolver.protectTcp = null
        DohResolver.protectUdp = null
        if (EmyState.running) {
            EmyState.running = false
            EmyState.notifyState()
        }
    }

    override fun onRevoke() {
        stopVpn()
        stopSelf()
        super.onRevoke()
    }

    override fun onDestroy() {
        stopVpn()
        super.onDestroy()
    }

    private fun ensureChannel() {
        val nm = getSystemService(NotificationManager::class.java) ?: return
        val ch = NotificationChannel(CHANNEL_ID, "EMYDPI Durumu", NotificationManager.IMPORTANCE_LOW).apply {
            description = "EMYDPI arka plan bağlantı bildirimi"
        }
        nm.createNotificationChannel(ch)
    }

    private fun buildNotification(): Notification {
        val openPi = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val stopPi = PendingIntent.getService(
            this, 1, Intent(this, EmyVpnService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val svcs = buildList {
            if (EmyPrefs.isDiscordEnabled(this@EmyVpnService)) add("Discord")
            if (EmyPrefs.isRobloxEnabled(this@EmyVpnService)) add("Roblox")
            if (EmyPrefs.isBrowsersEnabled(this@EmyVpnService)) add("Tarayıcı")
        }.joinToString(" + ").ifEmpty { "Genel" }

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notif_shield)
            .setContentTitle("EMYDPI çalışıyor")
            .setContentText("$svcs aktif · yerel DPI/DNS atlatma")
            .setOngoing(true)
            .setContentIntent(openPi)
            .addAction(0, "Durdur", stopPi)
            .build()
    }
}
