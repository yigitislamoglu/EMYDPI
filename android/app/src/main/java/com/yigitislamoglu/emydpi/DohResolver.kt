package com.yigitislamoglu.emydpi

import java.io.ByteArrayOutputStream
import java.io.IOException
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.Socket
import java.net.URL
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference
import javax.net.SocketFactory
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLSocketFactory

object DohResolver {
    data class ResolverInfo(val name: String, val url: String, val isCloudflare: Boolean)

    val RESOLVERS = listOf(
        ResolverInfo("Cloudflare 1.1.1.1", "https://1.1.1.1/dns-query", true),
        ResolverInfo("Cloudflare 1.0.0.1", "https://1.0.0.1/dns-query", true),
        ResolverInfo("Cloudflare 162.159.36.1", "https://162.159.36.1/dns-query", true),
        ResolverInfo("Cloudflare 162.159.46.1", "https://162.159.46.1/dns-query", true),
        ResolverInfo("Google 8.8.8.8", "https://8.8.8.8/dns-query", false),
        ResolverInfo("Google 8.8.4.4", "https://8.8.4.4/dns-query", false),
        ResolverInfo("AdGuard 94.140.14.140", "https://94.140.14.140/dns-query", false),
        ResolverInfo("Quad9 9.9.9.10 (port 9953)", "udp://9.9.9.10:9953", false),
        ResolverInfo("Quad9 149.112.112.10 (port 9953)", "udp://149.112.112.10:9953", false),
    )

    val DISCORD_FALLBACK = listOf(
        "162.159.135.232", "162.159.136.232", "162.159.137.232", "162.159.138.232"
    )

    private val DISCORD_ZONES = listOf(
        "discord.com", "discord.gg", "discord.media", "discord.co", "discord.new",
        "discord.gift", "discord.dev", "discordapp.com", "discordapp.net", "discordcdn.com"
    )
    private val IPV4 = Regex("""\d{1,3}(\.\d{1,3}){3}""")
    private val ROBLOX_ZONES = listOf("roblox.com", "ro.blox.com")

    private data class CacheEntry(val ips: List<String>, val expiresAt: Long, @Volatile var refreshing: Boolean = false)

    private val cache = ConcurrentHashMap<String, CacheEntry>()
    private val pool = Executors.newCachedThreadPool()
    private val dnsId = AtomicInteger((System.currentTimeMillis() and 0x7FFF).toInt() + 1)
    @Volatile var goodResolver: Int = 0
    @Volatile private var preferred: Int = 0

    // Yalnızca sıralamayı değiştirir; tercih edilen sunucu cevap vermezse diğerleri yine sorulur.
    fun prefer(name: String) {
        preferred = when (name) { "google" -> 4; "adguard" -> 6; "quad9" -> 7; else -> 0 }
        goodResolver = preferred
        EmyState.activeDnsName = RESOLVERS[preferred].name
    }
    @Volatile var protectTcp: ((Socket) -> Unit)? = null
    @Volatile var protectUdp: ((DatagramSocket) -> Unit)? = null

    fun serviceOf(host: String): String {
        val h = host.lowercase()
        if (DISCORD_ZONES.any { h == it || h.endsWith(".$it") }) return "Discord"
        if (ROBLOX_ZONES.any { h == it || h.endsWith(".$it") }) return "Roblox"
        return "Web"
    }

    fun isPublicIpv4(ip: String): Boolean {
        val parts = ip.split('.')
        if (parts.size != 4) return false
        val a = parts[0].toIntOrNull() ?: return false
        val b = parts[1].toIntOrNull() ?: return false
        val c = parts[2].toIntOrNull() ?: return false
        val d = parts[3].toIntOrNull() ?: return false
        if (a !in 0..255 || b !in 0..255 || c !in 0..255 || d !in 0..255) return false
        if (a == 0 || a == 10 || a == 127 || a >= 224) return false
        if (a == 169 && b == 254) return false
        if (a == 172 && b in 16..31) return false
        if (a == 192 && b == 168) return false
        if (a == 100 && b in 64..127) return false
        if (a == 195 && b == 175 && c == 254) return false // Türk Telekom DNS poisoning IP
        return true
    }

    fun buildQuery(host: String, qtype: Int = 1, id: Int = dnsId.incrementAndGet() and 0xFFFF): ByteArray {
        val out = ByteArrayOutputStream(64)
        out.write((id shr 8) and 0xFF); out.write(id and 0xFF)
        out.write(0x01); out.write(0x00) // RD=1
        out.write(0x00); out.write(0x01) // QDCOUNT=1
        out.write(0); out.write(0); out.write(0); out.write(0); out.write(0); out.write(0)
        for (label in host.trim('.').split('.')) {
            if (label.isEmpty()) continue
            val bytes = label.toByteArray(Charsets.US_ASCII)
            out.write(bytes.size and 0xFF)
            out.write(bytes)
        }
        out.write(0)
        out.write((qtype shr 8) and 0xFF); out.write(qtype and 0xFF)
        out.write(0x00); out.write(0x01) // IN
        return out.toByteArray()
    }

    private fun skipName(msg: ByteArray, start: Int): Int {
        var p = start
        while (p < msg.size) {
            val l = msg[p].toInt() and 0xFF
            if (l == 0) return p + 1
            if ((l and 0xC0) == 0xC0) return p + 2
            p += 1 + l
        }
        return msg.size
    }

    data class Answer(val values: List<String>, val ttl: Int)

    fun parseAnswer(msg: ByteArray, wantType: Int): Answer {
        if (msg.size < 12 || (msg[2].toInt() and 0x80) == 0) throw IOException("Geçersiz DNS cevabı")
        val rcode = msg[3].toInt() and 0x0F
        if (rcode == 3) return Answer(emptyList(), 60)
        if (rcode != 0) throw IOException("DNS hatası $rcode")
        val qd = ((msg[4].toInt() and 0xFF) shl 8) or (msg[5].toInt() and 0xFF)
        val an = ((msg[6].toInt() and 0xFF) shl 8) or (msg[7].toInt() and 0xFF)
        var p = 12
        for (i in 0 until qd) p = skipName(msg, p) + 4
        val res = ArrayList<String>()
        var ttl = 300
        var first = true
        for (i in 0 until an) {
            p = skipName(msg, p)
            if (p + 10 > msg.size) break
            val type = ((msg[p].toInt() and 0xFF) shl 8) or (msg[p + 1].toInt() and 0xFF)
            val t = ((msg[p + 4].toInt() and 0xFF) shl 24) or
                    ((msg[p + 5].toInt() and 0xFF) shl 16) or
                    ((msg[p + 6].toInt() and 0xFF) shl 8) or
                    (msg[p + 7].toInt() and 0xFF)
            val rdlen = ((msg[p + 8].toInt() and 0xFF) shl 8) or (msg[p + 9].toInt() and 0xFF)
            p += 10
            if (p + rdlen > msg.size) break
            if (type == wantType) {
                if (wantType == 1 && rdlen == 4) {
                    val ip = "${msg[p].toInt() and 0xFF}.${msg[p + 1].toInt() and 0xFF}.${msg[p + 2].toInt() and 0xFF}.${msg[p + 3].toInt() and 0xFF}"
                    if (isPublicIpv4(ip)) res.add(ip)
                } else if (wantType == 16 && rdlen > 1) {
                    val slen = minOf(msg[p].toInt() and 0xFF, rdlen - 1)
                    res.add(String(msg, p + 1, slen, Charsets.US_ASCII))
                }
                if (first) { ttl = t; first = false }
            }
            p += rdlen
        }
        return Answer(res, ttl)
    }

    private fun protectedSslFactory(): SSLSocketFactory {
        val base = SSLContext.getDefault().socketFactory
        val prot = protectTcp ?: return base
        return object : SSLSocketFactory() {
            override fun getDefaultCipherSuites() = base.defaultCipherSuites
            override fun getSupportedCipherSuites() = base.supportedCipherSuites
            override fun createSocket(): Socket = base.createSocket().also { prot(it) }
            override fun createSocket(s: Socket, host: String, port: Int, autoClose: Boolean): Socket =
                base.createSocket(s, host, port, autoClose)
            override fun createSocket(host: String, port: Int): Socket {
                val raw = Socket()
                prot(raw)
                raw.connect(InetSocketAddress(host, port), 2500)
                return base.createSocket(raw, host, port, true)
            }
            override fun createSocket(host: String, port: Int, localHost: InetAddress, localPort: Int): Socket =
                createSocket(host, port)
            override fun createSocket(host: InetAddress, port: Int): Socket {
                val raw = Socket()
                prot(raw)
                raw.connect(InetSocketAddress(host, port), 2500)
                return base.createSocket(raw, host.hostAddress, port, true)
            }
            override fun createSocket(address: InetAddress, port: Int, localAddress: InetAddress, localPort: Int): Socket =
                createSocket(address, port)
        }
    }

    fun queryOne(idx: Int, host: String, qtype: Int = 1, timeoutMs: Int = 2500): Answer {
        val urlStr = RESOLVERS[idx].url
        val q = buildQuery(host, qtype)
        if (urlStr.startsWith("udp://")) {
            val hp = urlStr.removePrefix("udp://").split(':')
            val sock = DatagramSocket()
            try {
                protectUdp?.invoke(sock)
                sock.soTimeout = timeoutMs
                val addr = InetAddress.getByName(hp[0])
                sock.send(DatagramPacket(q, q.size, addr, hp[1].toInt()))
                val buf = ByteArray(2048)
                val dp = DatagramPacket(buf, buf.size)
                sock.receive(dp)
                return parseAnswer(buf.copyOf(dp.length), qtype)
            } finally {
                sock.close()
            }
        }
        val conn = (URL(urlStr).openConnection() as HttpsURLConnection).apply {
            sslSocketFactory = protectedSslFactory()
            connectTimeout = timeoutMs
            readTimeout = timeoutMs
            requestMethod = "POST"
            doOutput = true
            setRequestProperty("Content-Type", "application/dns-message")
            setRequestProperty("Accept", "application/dns-message")
        }
        try {
            conn.outputStream.use { it.write(q) }
            if (conn.responseCode != 200) throw IOException("HTTP ${conn.responseCode}")
            val raw = conn.inputStream.use { it.readBytes() }
            return parseAnswer(raw, qtype)
        } finally {
            conn.disconnect()
        }
    }

    fun lookup(host: String, qtype: Int = 1): List<String>? {
        val g = goodResolver.coerceIn(0, RESOLVERS.lastIndex)
        val order = ArrayList<Int>(RESOLVERS.size).apply {
            add(g)
            val family = RESOLVERS[preferred].name.substringBefore(' ')
            for (i in RESOLVERS.indices) if (i != g && RESOLVERS[i].name.startsWith(family)) add(i)
            for (i in RESOLVERS.indices) if (!contains(i)) add(i)
        }
        val winnerIdx = AtomicInteger(-1)
        val winnerAns = AtomicReference<Answer?>(null)
        val latch = CountDownLatch(1)
        val remaining = AtomicInteger(order.size)
        val waves = intArrayOf(2, 3, order.size)
        var next = 0
        for (w in waves.indices) {
            if (winnerIdx.get() >= 0) break
            var k = 0
            while (k < waves[w] && next < order.size) {
                val r = order[next++]
                k++
                pool.execute {
                    try {
                        val ans = queryOne(r, host, qtype, 2500)
                        if (ans.values.isNotEmpty() || RESOLVERS[r].url.startsWith("https")) {
                            if (winnerIdx.compareAndSet(-1, r)) {
                                winnerAns.set(ans)
                                latch.countDown()
                            }
                        }
                    } catch (_: Exception) {
                    } finally {
                        if (remaining.decrementAndGet() == 0) latch.countDown()
                    }
                }
            }
            latch.await(if (w == waves.lastIndex) 3000L else 400L, TimeUnit.MILLISECONDS)
        }
        val win = winnerIdx.get()
        val ans = winnerAns.get() ?: return null
        if (win >= 0 && goodResolver != win) {
            goodResolver = win
            EmyState.activeDnsName = RESOLVERS[win].name
            EmyLog.addOnce("dns$win", 600, "[i] DNS sunucusu: ${RESOLVERS[win].name}")
        }
        if (qtype == 1 && ans.values.isNotEmpty()) {
            val ttl = ans.ttl.coerceIn(60, 1800)
            cache[host] = CacheEntry(ans.values, System.currentTimeMillis() + ttl * 1000L)
        }
        return ans.values
    }

    fun resolve(host: String): List<String>? {
        // Already IPv4?
        if (IPV4.matches(host)) return listOf(host)
        val h = host.lowercase().trimEnd('.')
        val now = System.currentTimeMillis()
        val ce = cache[h]
        if (ce != null) {
            if (ce.expiresAt > now) return ce.ips
            if (!ce.refreshing) {
                ce.refreshing = true
                pool.execute { if (lookup(h, 1) == null) ce.refreshing = false }
            }
            return ce.ips
        }
        val ips = lookup(h, 1)
        if (ips == null && serviceOf(h) == "Discord" && !h.endsWith(".discord.media")) {
            EmyLog.addOnce("dnsfb", 120, "[!] DNS cevap vermedi; Discord yedek adresleri kullanılıyor.")
            return DISCORD_FALLBACK
        }
        return ips
    }

    fun findIsp(): String? {
        return try {
            val who = lookup("whoami.akamai.net", 1)?.firstOrNull() ?: return null
            val rev = who.split('.').reversed().joinToString(".")
            val orig = lookup("$rev.origin.asn.cymru.com", 16)?.firstOrNull() ?: return null
            val asn = orig.split('|').firstOrNull()?.trim() ?: return null
            val desc = lookup("AS$asn.asn.cymru.com", 16)?.firstOrNull() ?: return "AS$asn"
            val parts = desc.split('|')
            if (parts.size >= 5) "${parts[4].trim()} (AS$asn)" else "AS$asn"
        } catch (_: Exception) {
            null
        }
    }

    fun clearCache() {
        cache.clear()
        goodResolver = preferred
    }
}
