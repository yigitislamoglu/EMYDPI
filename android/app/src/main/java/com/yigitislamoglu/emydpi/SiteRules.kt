package com.yigitislamoglu.emydpi

import android.content.Context
import java.security.MessageDigest
import java.util.Base64

/** Kullanıcının eklediği bir site. Alt adları da kapsar. */
data class SiteEntry(val name: String, val on: Boolean)

/** Hazır paket: sitenin çalışması için gereken adresler birlikte eklenir. Windows panelindeki $Packs ile aynı. */
data class SitePack(val name: String, val sites: List<String>)

/** Site adı kuralları ve paylaşım kodu. Windows sürümüyle aynı kurallar (emydpi-proxy.cs, emydpi.ps1). */
object SiteList {
    const val MAX_SITES = 50

    val DISCORD_ZONES = listOf(
        "discord.com", "discord.gg", "discord.media", "discord.co", "discord.new", "discord.gift",
        "discord.dev", "discordapp.com", "discordapp.net", "discordcdn.com",
        "discord-attachments-uploads-prd.storage.googleapis.com"
    )
    val ROBLOX_ZONES = listOf("roblox.com", "blox.com")

    val PACKS = listOf(
        SitePack("Wattpad", listOf("wattpad.com")),
        SitePack("Steam", listOf("steampowered.com", "steamcommunity.com", "steamstatic.com", "steamcontent.com", "steamusercontent.com", "steamgames.com", "steam-chat.com")),
        SitePack("Epic Games", listOf("epicgames.com", "epicgames.dev", "epicgamescdn.com", "unrealengine.com")),
        SitePack("Imgur", listOf("imgur.com")),
        SitePack("Pastebin", listOf("pastebin.com")),
        SitePack("4shared", listOf("4shared.com", "4shared-china.com"))
    )

    // Kayıt altına alınamayan genel ekler. emydpi-proxy.cs içindeki PublicSuffixes ile aynı olmalı.
    private val PUBLIC_SUFFIXES = setOf(
        "com.tr", "net.tr", "org.tr", "gov.tr", "edu.tr", "k12.tr", "av.tr", "bel.tr", "gen.tr", "web.tr", "name.tr",
        "info.tr", "tv.tr", "biz.tr", "pol.tr", "tsk.tr", "dr.tr", "bbs.tr", "tel.tr", "co.uk", "org.uk", "ac.uk",
        "gov.uk", "com.au", "co.jp", "com.br", "co.in", "com.cn", "co.kr", "com.mx", "co.za", "com.ru"
    )

    private val SCHEME = Regex("^[a-z]+://")
    private val AFTER_HOST = Regex("[/?#:].*$")
    private val CODE = Regex("EMY1-([A-Za-z0-9_-]+)-([0-9a-f]{6})(?![A-Za-z0-9_-])")

    /** "https://www.Ornek.com/sayfa" -> "ornek.com" */
    fun clean(text: String): String =
        text.trim().lowercase()
            .replace(SCHEME, "")
            .replace(AFTER_HOST, "")
            .removePrefix("www.")
            .removeSuffix(".")

    fun inZone(host: String, zone: String): Boolean = host == zone || host.endsWith(".$zone")

    /** Ad hazır bir servise aitse (ya da onu kapsıyorsa) servisin adı, değilse null. */
    fun builtInOf(name: String): String? = when {
        DISCORD_ZONES.any { inZone(name, it) || inZone(it, name) } -> "Discord"
        ROBLOX_ZONES.any { inZone(name, it) || inZone(it, name) } -> "Roblox"
        else -> null
    }

    /** Yalnızca biçimi denetler; hazır servisler için ayrıca builtInOf çağrılır. */
    fun isWellFormed(name: String): Boolean {
        if (name.isEmpty() || name.length > 253 || name in PUBLIC_SUFFIXES) return false
        val labels = name.split('.')
        if (labels.size < 2) return false
        for (l in labels) {
            if (l.isEmpty() || l.length > 63 || l.startsWith('-') || l.endsWith('-')) return false
            if (!l.all { it in 'a'..'z' || it in '0'..'9' || it == '-' }) return false
        }
        val tld = labels.last()
        if (tld.length < 2) return false
        return tld.all { it in 'a'..'z' } || tld.startsWith("xn--") // IP adresi veya sayısal ek olmasın
    }

    fun isAddable(name: String): Boolean = isWellFormed(name) && builtInOf(name) == null

    // Kayıt biçimi Windows'taki emydpi-sites.txt ile aynı: satır başına bir ad, "#" kapalı demek.
    fun parse(text: String): List<SiteEntry> {
        val out = ArrayList<SiteEntry>()
        for (line in text.lines()) {
            val t = line.trim()
            val name = t.removePrefix("#").trim()
            if (!isAddable(name) || out.any { it.name == name }) continue
            out.add(SiteEntry(name, !t.startsWith("#")))
            if (out.size >= MAX_SITES) break
        }
        return out
    }

    fun format(sites: List<SiteEntry>): String =
        sites.joinToString("\n") { if (it.on) it.name else "#${it.name}" }

    private fun checksum(bytes: ByteArray): String =
        MessageDigest.getInstance("SHA-256").digest(bytes).take(3)
            .joinToString("") { (it.toInt() and 0xFF).toString(16).padStart(2, '0') }

    fun encode(names: List<String>): String {
        val bytes = names.joinToString(",").toByteArray(Charsets.UTF_8)
        return "EMY1-" + Base64.getUrlEncoder().withoutPadding().encodeToString(bytes) + "-" + checksum(bytes)
    }

    /** Koddaki eklenebilir adlar. Kod yoksa veya bozuksa null. Kod bir mesajın içinde de olabilir. */
    fun decode(text: String): List<String>? {
        if (text.length > 40_000) return null
        val m = CODE.find(text) ?: return null
        val bytes = try {
            Base64.getUrlDecoder().decode(m.groupValues[1])
        } catch (_: IllegalArgumentException) {
            return null
        }
        if (checksum(bytes) != m.groupValues[2]) return null
        return String(bytes, Charsets.UTF_8).split(',').filter { isAddable(it) }.distinct()
    }
}

/**
 * Hangi adların engel aşma yöntemlerinden geçeceği. Çalışırken değişmez; seçim değişince tünel yeniden kurulur.
 * Burada olmayan her ad olduğu gibi iletilir.
 */
class TrafficRules(
    private val discord: Boolean,
    private val roblox: Boolean,
    private val sites: List<String>,
    private val all: Boolean = false
) {

    /** "Discord", "Roblox", "Site" veya seçili değilse null. */
    fun serviceOf(host: String): String? {
        val h = host.lowercase().trimEnd('.')
        return when {
            sites.any { SiteList.inZone(h, it) } -> SITE
            discord && SiteList.DISCORD_ZONES.any { SiteList.inZone(h, it) } -> "Discord"
            roblox && SiteList.ROBLOX_ZONES.any { SiteList.inZone(h, it) } -> "Roblox"
            // Tüm siteler: adı olan her site. Devlet ve okul siteleri yurt dışı yolunu sevmez, onlara dokunulmaz.
            all && SiteList.isWellFormed(h) && DIRECT_ZONES.none { SiteList.inZone(h, it) } -> SITE
            else -> null
        }
    }

    companion object {
        const val SITE = "Site"
        private val DIRECT_ZONES = listOf("gov.tr", "edu.tr", "k12.tr")

        fun from(ctx: Context): TrafficRules {
            // Tarayıcılar anahtarı, Discord ve Roblox'un sitelerini tarayıcıda açmak içindir.
            val browsers = EmyPrefs.isBrowsersEnabled(ctx)
            return TrafficRules(
                discord = EmyPrefs.isDiscordEnabled(ctx) || browsers,
                roblox = EmyPrefs.isRobloxEnabled(ctx) || browsers,
                sites = EmyPrefs.getSites(ctx).filter { it.on }.map { it.name },
                all = EmyPrefs.isAllSites(ctx)
            )
        }
    }
}
