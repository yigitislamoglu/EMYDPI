package com.yigitislamoglu.emydpi

import java.net.InetSocketAddress
import java.net.Socket
import kotlin.math.abs

/**
 * Gecikme ölçümü. Sunucuya bağlantının kurulma süresine bakar, çünkü telefonlarda gerçek ping (ICMP) izinsiz ölçülemez.
 * EMYDPI bu uygulamanın kendi bağlantılarını tünele almaz, yani ölçülen hattın kendisidir.
 */
object PingTest {
    private const val SAMPLES = 6
    private const val TIMEOUT_MS = 2500
    private const val SLOW_MS = 150
    private const val SHAKY_MS = 40

    private class Result(val ms: Int, val jitter: Int, val lost: Int)

    private fun measure(ip: String): Result? {
        val times = ArrayList<Long>()
        var lost = 0
        repeat(SAMPLES) {
            val s = Socket()
            try {
                val t0 = System.nanoTime()
                s.connect(InetSocketAddress(ip, 443), TIMEOUT_MS)
                times.add((System.nanoTime() - t0) / 1_000_000L)
            } catch (_: Exception) {
                lost++
            } finally {
                runCatching { s.close() }
            }
            runCatching { Thread.sleep(120) }
        }
        if (times.isEmpty()) return null
        val median = times.sorted()[times.size / 2]
        val jitter = if (times.size < 2) 0.0 else times.zipWithNext { a, b -> abs(a - b) }.average()
        return Result(median.toInt(), jitter.toInt(), lost)
    }

    /** Her satırı onLine ile bildirir. Hat iyi görünüyorsa true döner. */
    fun run(onLine: (String) -> Unit): Boolean {
        onLine("# Ping testi")
        val targets = listOf(
            Triple("İnternet (Cloudflare)", "1.1.1.1", true),
            Triple("Discord sunucusu", "discord.com", false),
            Triple("Roblox sitesi", "www.roblox.com", false)
        )
        var good = true
        var measured = 0
        for ((label, host, isIp) in targets) {
            val ip = if (isIp) host else DohResolver.resolve(host)?.firstOrNull()
            if (ip == null) {
                onLine("[i] $label: adresi bulunamadı, ölçülemedi")
                continue
            }
            val r = measure(ip)
            if (r == null) {
                good = false
                onLine("[!] $label: cevap vermedi")
                continue
            }
            measured++
            val bad = r.ms > SLOW_MS || r.jitter > SHAKY_MS || r.lost > 1
            if (bad) good = false
            val loss = if (r.lost > 0) ", $SAMPLES denemeden ${r.lost} tanesi cevapsız" else ""
            onLine("${if (bad) "[!]" else "[+]"} $label: ${r.ms} ms, dalgalanma ${r.jitter} ms$loss")
        }
        onLine("# Ne yapmalısın?")
        when {
            measured == 0 -> onLine("[!] Hiçbir sunucuya ulaşılamadı. İnternet bağlantını kontrol edip yeniden ölç.")
            good -> onLine("[+] Hattın iyi görünüyor.")
            else -> onLine("[!] Hattında gecikme ya da kayıp var. Wi-Fi'daysan modeme yaklaş, mobil verideysen çekimin iyi olduğu bir yerde yeniden ölç.")
        }
        onLine("[i] Oyundaki ping, oyun sunucusunun sana uzaklığına da bağlıdır.")
        return good && measured > 0
    }
}
