package com.yigitislamoglu.emydpi

import android.content.Context
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.CopyOnWriteArrayList

object EmyState {
    const val VERSION = "3.1.0"
    const val STATE_VERSION = "v9:"

    @Volatile var running: Boolean = false
    @Volatile var activeDnsName: String = "Cloudflare (şifreli)"

    // Başlatma başarısızsa kullanıcıya gösterilecek neden
    @Volatile var lastError: String? = null

    private val stateListeners = CopyOnWriteArrayList<() -> Unit>()
    fun addStateListener(l: () -> Unit) { stateListeners.add(l) }
    fun removeStateListener(l: () -> Unit) { stateListeners.remove(l) }
    fun notifyState() { stateListeners.forEach { runCatching { it() } } }
}

data class LogEntry(val time: String, val line: String) {
    val isBad: Boolean get() = line.startsWith("[!]")
    val isOk: Boolean get() = line.startsWith("[+]")
}

object EmyLog {
    private const val MAX_LINES = 250
    private val entries = ArrayDeque<LogEntry>(MAX_LINES + 10)
    private val lastOnce = HashMap<String, Long>()
    private val listeners = CopyOnWriteArrayList<() -> Unit>()
    private val fmt = SimpleDateFormat("HH:mm:ss", Locale.US)

    @Synchronized
    fun add(msg: String) {
        val ts = fmt.format(Date())
        if (entries.size >= MAX_LINES) entries.removeFirst()
        entries.addLast(LogEntry(ts, msg))
        listeners.forEach { runCatching { it() } }
    }

    @Synchronized
    fun addOnce(key: String, cooldownSec: Int, msg: String) {
        val now = System.currentTimeMillis()
        val prev = lastOnce[key] ?: 0L
        if (now - prev < cooldownSec * 1000L) return
        lastOnce[key] = now
        add(msg)
    }

    @Synchronized
    fun snapshot(): List<LogEntry> = entries.toList()

    @Synchronized
    fun clear() {
        entries.clear()
        listeners.forEach { runCatching { it() } }
    }

    fun addListener(l: () -> Unit) { listeners.add(l) }
    fun removeListener(l: () -> Unit) { listeners.remove(l) }
}

object EmyPrefs {
    private const val PREFS = "emydpi_prefs"
    private const val K_DISCORD = "svc_discord"
    private const val K_ROBLOX = "svc_roblox"
    private const val K_BROWSERS = "svc_browsers"
    private const val K_SITES = "sites"
    private const val K_ALL = "all_sites"
    private const val K_ALL_PREV = "all_sites_prev"
    private const val K_MODE = "mode"
    private const val K_LEARNED = "learned"
    private const val K_DNS = "dns"
    private const val K_AUTOSTART = "autostart"
    private const val K_WAS_RUNNING = "was_running"
    private const val K_UPD_NOTICE = "update_notice"
    private const val K_UPD_LAST = "update_last_check"
    private const val K_UPD_CODE = "update_code"
    private const val K_UPD_NAME = "update_name"
    private const val K_UPD_NOTIFIED = "update_notified"

    val DNS_CHOICES = listOf("auto" to "Otomatik (önerilen)", "cloudflare" to "Cloudflare", "google" to "Google", "adguard" to "AdGuard", "quad9" to "Quad9 (şifresiz yedek)")

    private fun sp(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun isDiscordEnabled(ctx: Context) = sp(ctx).getBoolean(K_DISCORD, true)
    fun setDiscordEnabled(ctx: Context, v: Boolean) = sp(ctx).edit().putBoolean(K_DISCORD, v).apply()

    fun isRobloxEnabled(ctx: Context) = sp(ctx).getBoolean(K_ROBLOX, true)
    fun setRobloxEnabled(ctx: Context, v: Boolean) = sp(ctx).edit().putBoolean(K_ROBLOX, v).apply()

    fun isBrowsersEnabled(ctx: Context) = sp(ctx).getBoolean(K_BROWSERS, false)
    fun setBrowsersEnabled(ctx: Context, v: Boolean) = sp(ctx).edit().putBoolean(K_BROWSERS, v).apply()

    // Tüm siteler: tarayıcıda girilen her site yöntemlerden geçer. Açılırken önceki seçim saklanır, kapanınca geri gelir.
    fun isAllSites(ctx: Context) = sp(ctx).getBoolean(K_ALL, false)
    fun setAllSites(ctx: Context, v: Boolean) = sp(ctx).edit().putBoolean(K_ALL, v).apply()
    fun getAllSitesPrev(ctx: Context): String = sp(ctx).getString(K_ALL_PREV, "") ?: ""
    fun setAllSitesPrev(ctx: Context, v: String) = sp(ctx).edit().putString(K_ALL_PREV, v).apply()

    fun getSites(ctx: Context): List<SiteEntry> = SiteList.parse(sp(ctx).getString(K_SITES, "") ?: "")
    fun setSites(ctx: Context, v: List<SiteEntry>) = sp(ctx).edit().putString(K_SITES, SiteList.format(v)).apply()

    fun isAutoStart(ctx: Context) = sp(ctx).getBoolean(K_AUTOSTART, false)
    fun setAutoStart(ctx: Context, v: Boolean) = sp(ctx).edit().putBoolean(K_AUTOSTART, v).apply()

    // Kullanıcı durdurmadıysa true kalır. Güncellemeden sonra geri açmak için kullanılır.
    fun wasRunning(ctx: Context) = sp(ctx).getBoolean(K_WAS_RUNNING, false)
    fun setWasRunning(ctx: Context, v: Boolean) = sp(ctx).edit().putBoolean(K_WAS_RUNNING, v).apply()

    fun isUpdateNotice(ctx: Context) = sp(ctx).getBoolean(K_UPD_NOTICE, true)
    fun setUpdateNotice(ctx: Context, v: Boolean) = sp(ctx).edit().putBoolean(K_UPD_NOTICE, v).apply()

    fun getLastUpdateCheck(ctx: Context) = sp(ctx).getLong(K_UPD_LAST, 0L)
    fun setLastUpdateCheck(ctx: Context, v: Long) = sp(ctx).edit().putLong(K_UPD_LAST, v).apply()

    fun getNotifiedCode(ctx: Context) = sp(ctx).getLong(K_UPD_NOTIFIED, 0L)
    fun setNotifiedCode(ctx: Context, v: Long) = sp(ctx).edit().putLong(K_UPD_NOTIFIED, v).apply()

    fun getKnownRelease(ctx: Context): UpdateCheck.Release? {
        val name = sp(ctx).getString(K_UPD_NAME, null) ?: return null
        return UpdateCheck.Release(sp(ctx).getLong(K_UPD_CODE, 0L), name)
    }
    fun setKnownRelease(ctx: Context, r: UpdateCheck.Release) =
        sp(ctx).edit().putLong(K_UPD_CODE, r.code).putString(K_UPD_NAME, r.name).apply()

    fun getMode(ctx: Context): String = sp(ctx).getString(K_MODE, "auto") ?: "auto"
    fun setMode(ctx: Context, mode: String) = sp(ctx).edit().putString(K_MODE, mode).apply()

    fun getDns(ctx: Context): String = sp(ctx).getString(K_DNS, "auto") ?: "auto"
    fun setDns(ctx: Context, v: String) = sp(ctx).edit().putString(K_DNS, v).apply()

    fun getLearned(ctx: Context): String {
        val raw = sp(ctx).getString(K_LEARNED, "") ?: ""
        if (!raw.startsWith(EmyState.STATE_VERSION)) return DpiEngine.STRATEGIES[0]
        val name = raw.removePrefix(EmyState.STATE_VERSION)
        return if (DpiEngine.STRATEGIES.contains(name)) name else DpiEngine.STRATEGIES[0]
    }

    fun setLearned(ctx: Context, strat: String) {
        sp(ctx).edit().putString(K_LEARNED, EmyState.STATE_VERSION + strat).apply()
    }
}
