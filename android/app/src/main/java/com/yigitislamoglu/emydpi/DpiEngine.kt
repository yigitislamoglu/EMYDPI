package com.yigitislamoglu.emydpi

import android.content.Context
import android.os.ParcelFileDescriptor
import android.system.Os
import android.system.OsConstants
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLSocket
import javax.net.ssl.SSLSocketFactory

object DpiEngine {
    val STRATEGIES = listOf(
        "splitsni", "split2", "tlsrec", "tlsrecmid", "tlsrec2",
        "oob2", "oob", "oobmid", "oobdis", "disoob", "disoobsni", "splitdis", "oobtls",
        "disordersni", "disordertls", "disorder",
        "recfrag", "multi", "frag"
    )

    val STRATEGY_INFO = listOf(
        Triple("auto", "Otomatik (önerilen)", "Hattına uyan yöntemi kendisi bulur"),
        Triple("splitsni", "splitsni", "Cloudflare ve Google Cloud ile uyumlu (3 TCP parçası)"),
        Triple("split2", "split2", "İlk 2 baytı ayrı TCP parçasıyla gönderir (Zapret)"),
        Triple("tlsrec", "tlsrec", "Site adını iki TLS kaydına böler (Vodafone uyumlu)"),
        Triple("tlsrecmid", "tlsrecmid", "Site adının ortasından iki TLS kaydına böler"),
        Triple("tlsrec2", "tlsrec2", "ClientHello başından iki TLS kaydına böler"),
        Triple("oob2", "oob2", "Hızlı (ByeDPI -o1)"),
        Triple("oob", "oob", "Alan adının başında tek parça OOB (-o1+s)"),
        Triple("oobmid", "oobmid", "Alan adının ortasında tek parça OOB"),
        Triple("oobdis", "oobdis", "Vodafone profili: OOB + 2 bayt ters sıra (-o1+s -d3+s)"),
        Triple("disoob", "disoob", "Ters sırayla OOB (ByeDPI -q1)"),
        Triple("disoobsni", "disoobsni", "Alan adında ters sırayla OOB (-q1+s)"),
        Triple("splitdis", "splitdis", "1 bayt bölme + alan adında ters sıralama"),
        Triple("oobtls", "oobtls", "İki TLS kaydı + OOB (--tlsrec 1+s --oob 1+s)"),
        Triple("disordersni", "disordersni", "Alan adının başını ters sırayla gönderir"),
        Triple("disordertls", "disordertls", "İki TLS kaydına bölüp ters sırayla gönderir"),
        Triple("disorder", "disorder", "Paketin ilk 2 baytını ters sırayla gönderir"),
        Triple("recfrag", "recfrag", "Site adını çok küçük parçalara böler"),
        Triple("multi", "multi", "Site adını çok sayıda TLS kaydına böler"),
        Triple("frag", "frag", "En yavaşı, son çare")
    )

    const val CONNECT_TIMEOUT_MS = 3000
    const val REPLY_TIMEOUT_MS = 3000

    data class SniInfo(val host: String, val nameOff: Int, val nameLen: Int)

    fun parseSni(body: ByteArray): SniInfo? {
        try {
            if (body.size < 43 || (body[0].toInt() and 0xFF) != 0x01) return null
            var p = 4 + 2 + 32
            p += 1 + (body[p].toInt() and 0xFF)
            p += 2 + (((body[p].toInt() and 0xFF) shl 8) or (body[p + 1].toInt() and 0xFF))
            p += 1 + (body[p].toInt() and 0xFF)
            val extLen = ((body[p].toInt() and 0xFF) shl 8) or (body[p + 1].toInt() and 0xFF)
            val extEnd = minOf(body.size, p + 2 + extLen)
            p += 2
            while (p + 4 <= extEnd) {
                val type = ((body[p].toInt() and 0xFF) shl 8) or (body[p + 1].toInt() and 0xFF)
                val len = ((body[p + 2].toInt() and 0xFF) shl 8) or (body[p + 3].toInt() and 0xFF)
                p += 4
                if (type == 0) {
                    val q = p + 2
                    if (q + 3 <= extEnd && (body[q].toInt() and 0xFF) == 0) {
                        val nlen = ((body[q + 1].toInt() and 0xFF) shl 8) or (body[q + 2].toInt() and 0xFF)
                        val noff = q + 3
                        if (nlen in 1..253 && noff + nlen <= body.size) {
                            val name = String(body, noff, nlen, Charsets.US_ASCII).lowercase()
                            if (name.all { it in 'a'..'z' || it in '0'..'9' || it == '-' || it == '.' }) {
                                return SniInfo(name, noff, nlen)
                            }
                        }
                    }
                    return null
                }
                p += len
            }
        } catch (_: Exception) {
        }
        return null
    }

    private fun record(hdr: ByteArray, body: ByteArray, off: Int, len: Int): ByteArray {
        val r = ByteArray(5 + len)
        r[0] = hdr[0]; r[1] = hdr[1]; r[2] = hdr[2]
        r[3] = ((len shr 8) and 0xFF).toByte()
        r[4] = (len and 0xFF).toByte()
        System.arraycopy(body, off, r, 5, len)
        return r
    }

    private fun send(s: Socket, b: ByteArray, off: Int, len: Int) {
        if (len <= 0) return
        val os = s.getOutputStream()
        os.write(b, off, len)
        os.flush()
    }

    private fun sendChunked(s: Socket, b: ByteArray, until: Int, chunk: Int, delayMs: Long) {
        val lim = minOf(until, b.size)
        var i = 0
        while (i < lim) {
            send(s, b, i, minOf(chunk, lim - i))
            if (delayMs > 0) Thread.sleep(delayMs)
            i += chunk
        }
        if (i < b.size) send(s, b, i, b.size - i)
    }

    private fun setIpTtl(s: Socket, ttl: Int): Boolean {
        return try {
            ParcelFileDescriptor.fromSocket(s).use { pfd ->
                Os.setsockoptInt(pfd.fileDescriptor, OsConstants.IPPROTO_IP, OsConstants.IP_TTL, ttl)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun sendLost(s: Socket, b: ByteArray, off: Int, len: Int) {
        val changed = setIpTtl(s, 1)
        try {
            send(s, b, off, len)
            Thread.sleep(5)
        } finally {
            if (changed) setIpTtl(s, 64)
        }
    }

    // Gerçek ByeDPI send_oob: verinin sonuna 'a' ekleyip tek MSG_OOB paketiyle gönderir
    private fun sendByeOob(s: Socket, b: ByteArray, off: Int, len: Int) {
        val tmp = ByteArray(len + 1)
        System.arraycopy(b, off, tmp, 0, len)
        tmp[len] = 'a'.code.toByte()
        try {
            ParcelFileDescriptor.fromSocket(s).use { pfd ->
                Os.sendto(pfd.fileDescriptor, tmp, 0, tmp.size, OsConstants.MSG_OOB, null, 0)
            }
        } catch (_: Exception) {
            send(s, b, off, len)
            s.sendUrgentData('a'.code)
        }
    }

    private fun sendDisOob(s: Socket, b: ByteArray, off: Int, len: Int) {
        val changed = setIpTtl(s, 1)
        try {
            sendByeOob(s, b, off, len)
            Thread.sleep(5)
        } finally {
            if (changed) setIpTtl(s, 64)
        }
    }

    fun sendHello(ss: Socket, strategy: String, hdr: ByteArray, body: ByteArray, nameOff: Int, nameLen: Int) {
        ss.tcpNoDelay = true
        val recLen = body.size
        val a = (nameOff + 1).coerceIn(1, recLen - 1)
        val mid = (nameOff + maxOf(1, nameLen / 2)).coerceIn(1, recLen - 1)
        val all = ByteArray(5 + recLen)
        System.arraycopy(hdr, 0, all, 0, 5)
        System.arraycopy(body, 0, all, 5, recLen)

        when (strategy) {
            "plain" -> send(ss, all, 0, all.size)
            "splitsni" -> {
                send(ss, all, 0, 2)
                Thread.sleep(4)
                send(ss, all, 2, 5 + mid - 2)
                Thread.sleep(4)
                send(ss, all, 5 + mid, all.size - (5 + mid))
            }
            "split2" -> {
                send(ss, all, 0, 2)
                Thread.sleep(5)
                send(ss, all, 2, all.size - 2)
            }
            "tlsrec" -> {
                send(ss, record(hdr, body, 0, a), 0, 5 + a)
                Thread.sleep(5)
                send(ss, record(hdr, body, a, recLen - a), 0, 5 + recLen - a)
            }
            "tlsrecmid" -> {
                send(ss, record(hdr, body, 0, mid), 0, 5 + mid)
                Thread.sleep(5)
                send(ss, record(hdr, body, mid, recLen - mid), 0, 5 + recLen - mid)
            }
            "tlsrec2" -> {
                val c2 = minOf(5, recLen - 1)
                send(ss, record(hdr, body, 0, c2), 0, 5 + c2)
                Thread.sleep(5)
                send(ss, record(hdr, body, c2, recLen - c2), 0, 5 + recLen - c2)
            }
            "oob2" -> {
                sendByeOob(ss, all, 0, 1)
                Thread.sleep(5)
                send(ss, all, 1, all.size - 1)
            }
            "oob" -> {
                sendByeOob(ss, all, 0, 5 + a)
                Thread.sleep(5)
                send(ss, all, 5 + a, all.size - (5 + a))
            }
            "oobmid" -> {
                sendByeOob(ss, all, 0, 5 + mid)
                Thread.sleep(5)
                send(ss, all, 5 + mid, all.size - (5 + mid))
            }
            "oobdis" -> {
                val cut1 = 5 + a
                val dlen = minOf(2, all.size - cut1 - 1)
                sendByeOob(ss, all, 0, cut1)
                Thread.sleep(4)
                if (dlen > 0) sendLost(ss, all, cut1, dlen)
                send(ss, all, cut1 + dlen, all.size - (cut1 + dlen))
            }
            "disoob" -> {
                sendDisOob(ss, all, 0, 1)
                send(ss, all, 1, all.size - 1)
            }
            "disoobsni" -> {
                sendDisOob(ss, all, 0, 5 + a)
                send(ss, all, 5 + a, all.size - (5 + a))
            }
            "splitdis" -> {
                val cut2 = minOf(all.size - 1, 5 + nameOff + 2)
                send(ss, all, 0, 1)
                Thread.sleep(4)
                sendLost(ss, all, 1, cut2 - 1)
                send(ss, all, cut2, all.size - cut2)
            }
            "oobtls" -> {
                val r1 = record(hdr, body, 0, a)
                val r2 = record(hdr, body, a, recLen - a)
                sendByeOob(ss, r1, 0, r1.size)
                Thread.sleep(5)
                send(ss, r2, 0, r2.size)
            }
            "disorder" -> {
                sendLost(ss, all, 0, 2)
                send(ss, all, 2, all.size - 2)
            }
            "disordersni" -> {
                sendLost(ss, all, 0, 5 + a)
                send(ss, all, 5 + a, all.size - (5 + a))
            }
            "disordertls" -> {
                val r1 = record(hdr, body, 0, a)
                val r2 = record(hdr, body, a, recLen - a)
                sendLost(ss, r1, 0, r1.size)
                send(ss, r2, 0, r2.size)
            }
            "recfrag" -> {
                val r1 = record(hdr, body, 0, a)
                val r2 = record(hdr, body, a, recLen - a)
                val two = ByteArray(r1.size + r2.size)
                System.arraycopy(r1, 0, two, 0, r1.size)
                System.arraycopy(r2, 0, two, r1.size, r2.size)
                val from = maxOf(0, 5 + a - 8)
                send(ss, two, 0, from)
                Thread.sleep(2)
                val rest = two.copyOfRange(from, two.size)
                sendChunked(ss, rest, (5 + nameOff + nameLen + 5) - from + 4, 1, 1)
            }
            "multi" -> {
                val cuts = ArrayList<Int>()
                var c = a
                while (c < nameOff + nameLen) { cuts.add(c); c += 3 }
                cuts.add(nameOff + nameLen)
                cuts.add(recLen)
                var prev = 0
                for (cut in cuts) {
                    if (cut <= prev) continue
                    send(ss, record(hdr, body, prev, cut - prev), 0, 5 + cut - prev)
                    Thread.sleep(2)
                    prev = cut
                }
            }
            else -> { // frag
                sendChunked(ss, all, 5 + nameOff + nameLen + 4, 1, 2)
            }
        }
    }

    fun readExact(ins: InputStream, buf: ByteArray, off: Int, len: Int): Boolean {
        var o = off
        var rem = len
        while (rem > 0) {
            val n = ins.read(buf, o, rem)
            if (n <= 0) return false
            o += n
            rem -= n
        }
        return true
    }

    fun strategyScore(idx: Int, ms: Int): Int {
        var pen = idx * 15
        if (STRATEGIES[idx].contains("oob")) pen += 200
        if (STRATEGIES[idx] == "frag") pen += 400
        return ms + pen
    }

    // Tek seferlik loopback üzerinden gerçek Conscrypt TLS 1.3 el sıkışması + sertifika doğrulaması + HEAD /
    fun probe(host: String, ip: String, strategy: String): Int {
        val t0 = System.nanoTime()
        var srv: ServerSocket? = null
        var remote: Socket? = null
        var localCli: Socket? = null
        var ssl: SSLSocket? = null
        try {
            remote = Socket()
            DohResolver.protectTcp?.invoke(remote)
            remote.tcpNoDelay = true
            try {
                remote.connect(InetSocketAddress(ip, 443), CONNECT_TIMEOUT_MS)
            } catch (_: Exception) {
                return -2
            }
            remote.soTimeout = REPLY_TIMEOUT_MS + 500

            srv = ServerSocket(0, 1, InetAddress.getByName("127.0.0.1"))
            srv.soTimeout = REPLY_TIMEOUT_MS
            val port = srv.localPort
            val rSock = remote
            val relayThread = Thread {
                var peer: Socket? = null
                try {
                    peer = srv.accept()
                    peer.tcpNoDelay = true
                    peer.soTimeout = REPLY_TIMEOUT_MS + 500
                    val pIn = peer.getInputStream()
                    val hdr = ByteArray(5)
                    if (!readExact(pIn, hdr, 0, 5) || (hdr[0].toInt() and 0xFF) != 0x16) return@Thread
                    val recLen = ((hdr[3].toInt() and 0xFF) shl 8) or (hdr[4].toInt() and 0xFF)
                    if (recLen !in 40..18432) return@Thread
                    val body = ByteArray(recLen)
                    if (!readExact(pIn, body, 0, recLen)) return@Thread
                    val sni = parseSni(body) ?: return@Thread
                    sendHello(rSock, strategy, hdr, body, sni.nameOff, sni.nameLen)
                    val up = Thread {
                        try {
                            val b = ByteArray(16384)
                            val rOut = rSock.getOutputStream()
                            while (true) {
                                val n = pIn.read(b)
                                if (n <= 0) break
                                rOut.write(b, 0, n)
                                rOut.flush()
                            }
                        } catch (_: Exception) {}
                    }
                    up.isDaemon = true
                    up.start()
                    val b = ByteArray(16384)
                    val rIn = rSock.getInputStream()
                    val pOut = peer.getOutputStream()
                    while (true) {
                        val n = rIn.read(b)
                        if (n <= 0) break
                        pOut.write(b, 0, n)
                        pOut.flush()
                    }
                } catch (_: Exception) {
                } finally {
                    runCatching { peer?.close() }
                    runCatching { rSock.close() }
                }
            }
            relayThread.isDaemon = true
            relayThread.start()

            localCli = Socket()
            localCli.tcpNoDelay = true
            localCli.soTimeout = REPLY_TIMEOUT_MS + 500
            localCli.connect(InetSocketAddress("127.0.0.1", port), 1500)
            val sf = SSLSocketFactory.getDefault() as SSLSocketFactory
            ssl = sf.createSocket(localCli, host, 443, true) as SSLSocket
            ssl.soTimeout = REPLY_TIMEOUT_MS + 500
            ssl.startHandshake()
            // startHandshake yalnızca sertifika zincirini denetler; sunucu adını ayrıca doğrula.
            if (!HttpsURLConnection.getDefaultHostnameVerifier().verify(host, ssl.session)) return -1
            val req = "HEAD / HTTP/1.1\r\nHost: $host\r\nUser-Agent: EMYDPI\r\nConnection: close\r\n\r\n".toByteArray(Charsets.US_ASCII)
            ssl.outputStream.write(req)
            ssl.outputStream.flush()
            val resp = ByteArray(32)
            val n = ssl.inputStream.read(resp)
            return if (n > 0 && resp[0] == 'H'.code.toByte()) {
                ((System.nanoTime() - t0) / 1_000_000L).toInt()
            } else -1
        } catch (_: Exception) {
            return -1
        } finally {
            runCatching { ssl?.close() }
            runCatching { localCli?.close() }
            runCatching { remote?.close() }
            runCatching { srv?.close() }
        }
    }

    fun probeAll(host: String, ip: String): IntArray {
        val res = IntArray(STRATEGIES.size) { -1 }
        val latch = CountDownLatch(STRATEGIES.size)
        val exec = Executors.newFixedThreadPool(STRATEGIES.size)
        for (i in STRATEGIES.indices) {
            exec.execute {
                try {
                    res[i] = probe(host, ip, STRATEGIES[i])
                } finally {
                    latch.countDown()
                }
            }
        }
        latch.await(15, TimeUnit.SECONDS)
        exec.shutdownNow()
        return res
    }

    fun pickBest(ms: IntArray, host: String, ip: String): Int {
        val ok = STRATEGIES.indices.filter { ms[it] >= 0 }
            .sortedBy { strategyScore(it, ms[it]) }
        for (i in ok) {
            if (probe(host, ip, STRATEGIES[i]) >= 0) return i
        }
        return ok.firstOrNull() ?: -1
    }

    private fun resultText(r: Int) = when {
        r >= 0 -> "çalışıyor · $r ms"
        r == -2 -> "sunucuya ulaşılamadı"
        else -> "geçemedi"
    }

    fun diagnose(ctx: Context, onLine: (String) -> Unit): Boolean {
        onLine("# İnternet ve DNS")
        val dns = IntArray(DohResolver.RESOLVERS.size) { -1 }
        val dl = CountDownLatch(dns.size)
        val exec = Executors.newFixedThreadPool(dns.size)
        for (i in dns.indices) {
            exec.execute {
                val t0 = System.nanoTime()
                try {
                    val ans = DohResolver.queryOne(i, "discord.com", 1, 2500)
                    if (ans.values.isNotEmpty()) dns[i] = ((System.nanoTime() - t0) / 1_000_000L).toInt()
                } catch (_: Exception) {
                } finally {
                    dl.countDown()
                }
            }
        }
        dl.await(5, TimeUnit.SECONDS)
        exec.shutdownNow()

        var dnsOk = 0
        for (i in dns.indices) {
            if (dns[i] >= 0) dnsOk++
            val pfx = if (dns[i] >= 0) "[+]" else "[i]"
            val txt = if (dns[i] >= 0) "${dns[i]} ms" else "cevap yok"
            onLine("$pfx ${DohResolver.RESOLVERS[i].name}: $txt")
        }
        dns.indexOfFirst { it >= 0 }.takeIf { it >= 0 }?.let { DohResolver.goodResolver = it }
        val isp = if (dnsOk > 0) DohResolver.findIsp() else null
        onLine("[i] Operatör: ${isp ?: "öğrenilemedi"}")

        val discord = EmyPrefs.isDiscordEnabled(ctx)
        val roblox = EmyPrefs.isRobloxEnabled(ctx)
        val testHost = if (discord || !roblox) "discord.com" else "www.roblox.com"
        val ips = DohResolver.resolve(testHost)
        if (ips.isNullOrEmpty()) {
            onLine("[!] $testHost adresi bulunamadı. İnternet bağlantını kontrol et.")
            return false
        }

        onLine("# Engel kontrolü")
        val plain = probe(testHost, ips[0], "plain")
        if (plain == -2) {
            onLine("[!] $testHost sunucusuna ulaşılamıyor. İnternet veya VPN bağlantını kontrol et.")
            return false
        }
        onLine(if (plain >= 0) "[i] $testHost şu an engelli görünmüyor ($plain ms)." else "[i] $testHost bu hatta engelli. Yöntemler deneniyor.")

        onLine("# Yöntemler")
        val ms = probeAll(testHost, ips[0])
        for (i in STRATEGIES.indices) {
            val pfx = if (ms[i] >= 0) "[+]" else "[i]"
            onLine("$pfx ${STRATEGIES[i]}: ${resultText(ms[i])}")
        }
        val best = pickBest(ms, testHost, ips[0])
        if (best < 0) {
            onLine("# Sonuç")
            onLine("[!] Hiçbir yöntem bu hatta geçemedi. Raporu kopyalayıp GitHub'da bize gönder.")
            return false
        }

        val bestName = STRATEGIES[best]
        EmyPrefs.setLearned(ctx, bestName)
        onLine("# Servisler ($bestName ile)")
        val hosts = ArrayList<String>()
        if (discord || !roblox) hosts.addAll(listOf("discord.com", "updates.discord.com", "stable.dl2.discordapp.net", "gateway.discord.gg", "cdn.discordapp.com", "media.discordapp.net"))
        if (roblox || !discord) hosts.addAll(listOf("www.roblox.com", "auth.roblox.com", "gamejoin.roblox.com"))

        var bad = 0
        for (h in hosts) {
            val hi = DohResolver.resolve(h)
            var r = if (hi.isNullOrEmpty()) -2 else probe(h, hi[0], bestName)
            if (r < 0 && !hi.isNullOrEmpty() && hi.size > 1) r = probe(h, hi.last(), bestName)
            var note = ""
            if (r < 0 && !hi.isNullOrEmpty()) {
                // Bu adres seçilen yöntemle açılmadı. Uygulama böyle adreslerde diğer yöntemlere geçer;
                // hangisinin çalıştığını rapora yaz.
                val alt = probeAll(h, hi[0])
                val pick = STRATEGIES.indices.filter { alt[it] >= 0 }.minByOrNull { strategyScore(it, alt[it]) }
                if (pick != null) {
                    r = alt[pick]
                    val n = alt.count { it >= 0 }
                    note = " (${STRATEGIES[pick]} ile, $n yöntem geçti)"
                } else {
                    val rp = probe(h, hi[0], "plain")
                    if (rp >= 0) { r = rp; note = " (engelsiz)" }
                }
            }
            if (r < 0) bad++
            val pfx = if (r >= 0) "[+]" else "[!]"
            onLine("$pfx ${DohResolver.serviceOf(h)} · $h: ${resultText(r)}$note")
        }
        onLine("# Sonuç")
        if (bad == 0) onLine("[+] Her şey yolunda. Hattına en uygun yöntem: $bestName")
        else onLine("[!] $bad adrese bağlanılamadı. Sorun sürerse raporu GitHub'dan gönder.")
        return bad == 0
    }
}
