package com.yigitislamoglu.emydpi

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.net.URL
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import javax.net.ssl.HttpsURLConnection

/**
 * GitHub'daki küçük sürüm dosyasını okur ve yeni sürümü haber verir. İndirme ve kurma kullanıcıya kalır.
 * Dosyadan yalnızca sürüm numarası alınır; indirme adresi burada, sabit depodan oluşturulur.
 */
object UpdateCheck {
    private const val REPO = "yigitislamoglu/EMYDPI"
    private const val CHANNEL_ID = "emydpi_update"
    private const val NOTIF_ID = 1003
    private val INTERVAL_MS = TimeUnit.HOURS.toMillis(12)
    private val NAME = Regex("""\d{1,3}\.\d{1,3}\.\d{1,3}(-(beta|rc)\.\d{1,3})?""")
    private val exec = Executors.newSingleThreadExecutor { r -> Thread(r, "emydpi-update").apply { isDaemon = true } }
    private val busy = AtomicBoolean(false)

    data class Release(val code: Long, val name: String) {
        val apkUrl: String get() = "https://github.com/$REPO/releases/download/android-$name/EMYDPI-Android.apk"
    }

    fun parse(text: String): Release? = runCatching {
        val o = JSONObject(text)
        val name = o.getString("versionName")
        val code = o.getLong("versionCode")
        if (code > 0 && NAME.matches(name)) Release(code, name) else null
    }.getOrNull()

    private fun installedCode(ctx: Context): Long =
        ctx.packageManager.getPackageInfo(ctx.packageName, 0).longVersionCode

    /** Bilinen son sürüm kurulu olandan yeniyse döner. İnternete çıkmaz. */
    fun available(ctx: Context): Release? =
        EmyPrefs.getKnownRelease(ctx)?.takeIf { it.code > installedCode(ctx) }

    /**
     * Sonucu [done] ile arka plan iş parçacığında bildirir; false ise GitHub'a ulaşılamadı.
     * [force] yoksa ayara ve 12 saatlik aralığa uyar.
     */
    fun check(context: Context, force: Boolean = false, done: ((Boolean) -> Unit)? = null) {
        val ctx = context.applicationContext
        if (!force) {
            if (!EmyPrefs.isUpdateNotice(ctx)) return
            val age = System.currentTimeMillis() - EmyPrefs.getLastUpdateCheck(ctx)
            if (age in 0 until INTERVAL_MS) return
        }
        if (!busy.compareAndSet(false, true)) return
        exec.execute {
            var ok = false
            try {
                val rel = fetch()
                if (rel != null) {
                    ok = true
                    EmyPrefs.setKnownRelease(ctx, rel)
                    EmyPrefs.setLastUpdateCheck(ctx, System.currentTimeMillis())
                    if (!force) notifyOnce(ctx)
                    EmyState.notifyState()
                }
            } catch (_: Exception) {
            } finally {
                busy.set(false)
                done?.invoke(ok)
            }
        }
    }

    private fun fetch(): Release? {
        // İkinci adres, ilkinin açılmadığı hatlar için aynı dosyayı verir.
        val urls = listOf(
            "https://raw.githubusercontent.com/$REPO/main/android/surum.json",
            "https://api.github.com/repos/$REPO/contents/android/surum.json?ref=main"
        )
        for (u in urls) runCatching { get(u) }.getOrNull()?.let { parse(it) }?.let { return it }
        return null
    }

    private fun get(url: String): String? {
        val c = URL(url).openConnection() as HttpsURLConnection
        try {
            c.connectTimeout = 6000
            c.readTimeout = 6000
            c.useCaches = false
            c.setRequestProperty("Accept", "application/vnd.github.raw+json")
            c.setRequestProperty("User-Agent", "EMYDPI-Android")
            if (c.responseCode != 200) return null
            val buf = ByteArray(4096)
            var n = 0
            c.inputStream.use { ins ->
                while (n < buf.size) {
                    val r = ins.read(buf, n, buf.size - n)
                    if (r < 0) break
                    n += r
                }
            }
            return String(buf, 0, n, Charsets.UTF_8)
        } finally {
            c.disconnect()
        }
    }

    fun downloadIntent(rel: Release): Intent =
        Intent(Intent.ACTION_VIEW, Uri.parse(rel.apkUrl)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    // Aynı sürüm için bir kez bildirim gönder.
    private fun notifyOnce(ctx: Context) {
        val rel = available(ctx) ?: return
        if (EmyPrefs.getNotifiedCode(ctx) >= rel.code) return
        val nm = ctx.getSystemService(NotificationManager::class.java) ?: return
        // Bildirim izni yoksa "haber verildi" sayma; izin verilince gösterilsin.
        if (!nm.areNotificationsEnabled()) return
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "Yeni sürümler", NotificationManager.IMPORTANCE_DEFAULT)
        )
        val download = PendingIntent.getActivity(
            ctx, 3, downloadIntent(rel), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        nm.notify(
            NOTIF_ID,
            NotificationCompat.Builder(ctx, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_notif_shield)
                .setContentTitle("EMYDPI ${rel.name} çıktı")
                .setContentText("Güncellemek için dokun.")
                .setContentIntent(AutoStart.openAppIntent(ctx))
                .addAction(0, "İndir", download)
                .setAutoCancel(true)
                .build()
        )
        EmyPrefs.setNotifiedCode(ctx, rel.code)
    }

    /** Güncelleme kurulduysa eski bildirimi kaldır. */
    fun clearIfUpdated(ctx: Context) {
        if (available(ctx) == null) ctx.getSystemService(NotificationManager::class.java)?.cancel(NOTIF_ID)
    }
}
