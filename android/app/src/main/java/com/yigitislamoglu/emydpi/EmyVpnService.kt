package com.yigitislamoglu.emydpi

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.Network
import android.net.Uri
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import androidx.core.app.NotificationCompat
import hev.htproxy.TProxyService
import java.io.File
import java.net.Socket
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.TimeUnit

class EmyVpnService : VpnService() {

    companion object {
        const val ACTION_START = "com.yigitislamoglu.emydpi.START"
        const val ACTION_AUTO = "com.yigitislamoglu.emydpi.AUTO"
        const val ACTION_STOP = "com.yigitislamoglu.emydpi.STOP"
        private const val CHANNEL_ID = "emydpi_vpn"
        private const val NOTIF_ID = 1001

        val DISCORD_PKGS = listOf("com.discord", "com.discord.canary", "com.discord.ptb")
        val ROBLOX_PKGS = listOf("com.roblox.client")
        val BROWSER_PKGS = listOf(
            "com.android.chrome", "com.brave.browser", "org.mozilla.firefox",
            "com.microsoft.emmx", "com.opera.browser", "com.sec.android.app.sbrowser"
        )

        fun isInstalled(ctx: Context, pkg: String): Boolean =
            runCatching { ctx.packageManager.getPackageInfo(pkg, 0) }.isSuccess

        /** Bilinen tarayıcılar ve https bağlantılarını açabilen diğer tarayıcılar; yalnızca yüklü olanlar. */
        fun browserPkgs(ctx: Context): List<String> {
            // Adres boş olduğu için yalnızca belli bir siteye bağlı olmayan uygulamalar eşleşir.
            val view = Intent(Intent.ACTION_VIEW, Uri.fromParts("https", "", null)).addCategory(Intent.CATEGORY_BROWSABLE)
            val found: List<String> = runCatching {
                ctx.packageManager.queryIntentActivities(view, PackageManager.MATCH_ALL).map { it.activityInfo.packageName }
            }.getOrDefault(emptyList())
            return (BROWSER_PKGS + found).distinct().filter { it != ctx.packageName && isInstalled(ctx, it) }
        }

        fun anyInstalled(ctx: Context, pkgs: List<String>) = pkgs.any { isInstalled(ctx, it) }
    }

    // Tünel açma/kapama ana iş parçacığını kilitlemesin, sıra da bozulmasın diye tek işçide yapılır.
    private val worker = Executors.newSingleThreadExecutor()
    private var netCallback: ConnectivityManager.NetworkCallback? = null
    private var tunPfd: ParcelFileDescriptor? = null
    private var updateTimer: ScheduledExecutorService? = null
    @Volatile private var socks5: Socks5Server? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            EmyPrefs.setWasRunning(this, false)
            worker.execute { shutDown(null, startId) }
            return START_NOT_STICKY
        }
        try {
            showNotification()
        } catch (e: Exception) {
            // Android arka planda başlatmayı reddedebilir. Uygulama çökmesin.
            EmyLog.add("[!] Android arka planda başlatmaya izin vermedi (${e.javaClass.simpleName}).")
            stopSelf(startId)
            return START_NOT_STICKY
        }
        val auto = intent?.action == ACTION_AUTO
        worker.execute {
            // Android'in "Her zaman açık VPN" özelliği bizden önce başlattıysa bağlantıyı koparma.
            if (auto && EmyState.running) return@execute
            try { startVpn(startId) } catch (e: Exception) { shutDown("Başlatılamadı: ${e.message ?: e.javaClass.simpleName}", startId) }
        }
        return START_STICKY
    }

    private fun shutDown(error: String?, startId: Int) {
        if (error != null) EmyLog.add("[!] $error")
        EmyState.lastError = error
        stopVpn()
        // Bu sırada yeni bir başlatma isteği geldiyse servisi kapatma.
        if (stopSelfResult(startId)) stopForeground(STOP_FOREGROUND_REMOVE)
        EmyState.notifyState()
    }

    // Henüz bağlanmamış bir Socket'in dosya tanıtıcısı yoktur ve protect() hata verir. Önce yerel porta bağla.
    // EMYDPI kendi VPN'inin dışında tutulduğu için protect() başarısız olsa da bağlantı döngüye girmez.
    private fun guard(s: Socket) {
        runCatching {
            if (!s.isBound) s.bind(null)
            protect(s)
        }
    }

    private fun showNotification() {
        ensureChannel()
        val notif = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIF_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIF_ID, notif)
        }
    }

    private fun startVpn(startId: Int) {
        stopVpn()
        EmyState.lastError = null

        val targets = ArrayList<String>()
        if (EmyPrefs.isDiscordEnabled(this)) targets.addAll(DISCORD_PKGS)
        if (EmyPrefs.isRobloxEnabled(this)) targets.addAll(ROBLOX_PKGS)
        // Eklenen siteler tarayıcıda açılır; bu yüzden açık bir site varsa tarayıcılar da tünele alınır.
        val siteCount = EmyPrefs.getSites(this).count { it.on }
        val allSites = EmyPrefs.isAllSites(this)
        val browsers = EmyPrefs.isBrowsersEnabled(this) || allSites
        if (browsers || siteCount > 0) targets.addAll(browserPkgs(this))
        if (targets.isEmpty() && !browsers && siteCount == 0) {
            shutDown("En az bir uygulama seç veya bir site ekle.", startId)
            return
        }
        val installed = targets.filter { isInstalled(this, it) }
        if (installed.isEmpty()) {
            // Hiç uygulama eklenmezse Android bütün telefonu VPN'e alır. Bunu isteme.
            shutDown("Seçtiğin uygulamalar bu telefonda yüklü değil.", startId)
            return
        }

        DohResolver.protectTcp = { s -> guard(s) }
        DohResolver.protectUdp = { d -> protect(d) }
        DohResolver.prefer(EmyPrefs.getDns(this))

        val server = Socks5Server(
            ctx = applicationContext,
            rules = TrafficRules.from(this),
            protectTcp = { s -> guard(s) },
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
            // Yoksa Android, Wi-Fi'deyken bile VPN'i sınırlı veri sayar ve uygulamalar indirmeyi kısar.
            .setMetered(false)

        for (pkg in installed) {
            try { builder.addAllowedApplication(pkg) } catch (_: PackageManager.NameNotFoundException) { }
        }
        EmyLog.add("[i] Yalnızca seçili ${installed.size} uygulama EMYDPI'den geçiriliyor.")
        if (allSites) EmyLog.add("[i] Tüm siteler açık: tarayıcıda girdiğin her site EMYDPI'den geçecek.")
        else if (siteCount > 0) EmyLog.add("[i] Eklediğin $siteCount site tarayıcılarda açılacak.")

        val pfd = builder.establish()
        if (pfd == null) {
            shutDown("VPN açılamadı. İzin verilmemiş veya başka bir VPN sürekli açık olabilir.", startId)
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
            shutDown("Yerel tünel başlatılamadı.", startId)
            return
        }

        watchNetwork()
        // Otomatik başlatmada uygulama ekranı hiç açılmayabilir; yeni sürümü buradan da kontrol et.
        // Aralığı UpdateCheck belirler, saatlik deneme yalnızca internetsiz anları telafi eder.
        updateTimer = Executors.newSingleThreadScheduledExecutor().also {
            it.scheduleWithFixedDelay({ runCatching { UpdateCheck.check(this) } }, 1, 60, TimeUnit.MINUTES)
        }
        EmyPrefs.setWasRunning(this, true)
        AutoStart.clearNotice(this)
        EmyState.running = true
        EmyState.notifyState()
    }

    private fun watchNetwork() {
        val cm = getSystemService(ConnectivityManager::class.java) ?: return
        // Telefon yeni açıldığında internet henüz gelmemiş olabilir.
        val startedOffline = cm.activeNetwork == null
        val cb = object : ConnectivityManager.NetworkCallback() {
            private var last: Network? = null
            override fun onAvailable(network: Network) {
                val changed = if (last == null) startedOffline else last != network
                last = network
                if (changed) {
                    EmyLog.add("[i] Ağ değişti, yöntem yeniden kontrol ediliyor.")
                    socks5?.onNetworkChanged()
                }
            }
        }
        runCatching { cm.registerDefaultNetworkCallback(cb); netCallback = cb }
    }

    private fun stopVpn() {
        // Kapanmakta olan eski servis, yeni başlayanın tünelini durdurmasın.
        if (tunPfd == null && socks5 == null) return
        netCallback?.let { cb -> runCatching { getSystemService(ConnectivityManager::class.java)?.unregisterNetworkCallback(cb) } }
        netCallback = null
        updateTimer?.shutdownNow()
        updateTimer = null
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
        // super.onRevoke() servisi hemen kapatır; temizlik onDestroy içinde yapılır.
        EmyLog.add("[i] VPN izni başka bir uygulamaya geçti.")
        EmyPrefs.setWasRunning(this, false)
        super.onRevoke()
    }

    override fun onDestroy() {
        worker.execute { stopVpn() }
        worker.shutdown()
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
            val siteCount = EmyPrefs.getSites(this@EmyVpnService).count { it.on }
            if (EmyPrefs.isAllSites(this@EmyVpnService)) add("tüm siteler")
            else {
                if (EmyPrefs.isBrowsersEnabled(this@EmyVpnService)) add("tarayıcılar")
                if (siteCount > 0) add("$siteCount site")
            }
        }.joinToString(", ")

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notif_shield)
            .setContentTitle("EMYDPI çalışıyor")
            .setContentText("Açık: $svcs")
            .setOngoing(true)
            .setContentIntent(openPi)
            .addAction(0, "Durdur", stopPi)
            .build()
    }
}
