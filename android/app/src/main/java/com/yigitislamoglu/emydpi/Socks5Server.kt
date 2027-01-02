package com.yigitislamoglu.emydpi

import android.content.Context
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

class Socks5Server(
    private val ctx: Context,
    private val rules: TrafficRules,
    private val protectTcp: (Socket) -> Unit,
    private val protectUdp: (DatagramSocket) -> Unit
) {
    private var serverSocket: ServerSocket? = null
    private val running = AtomicBoolean(false)
    private val pool = Executors.newCachedThreadPool()

    @Volatile private var learnedIdx: Int = 0
    private val hostLearned = ConcurrentHashMap<String, Int>()
    private val hostDead = ConcurrentHashMap<String, MutableSet<Int>>()
    private val failStreak = IntArray(DpiEngine.STRATEGIES.size)
    private val tuneLock = Any()
    @Volatile private var lastTuneMs: Long = 0L
    // Son ölçümde geçen yöntemler önde. Bir adres genel yöntemle açılmazsa sıradakiler bu sırayla denenir.
    @Volatile private var probeOrder: List<Int> = DpiEngine.STRATEGIES.indices.toList()

    val port: Int get() = serverSocket?.localPort ?: 0

    fun start(): Int {
        learnedIdx = DpiEngine.STRATEGIES.indexOf(EmyPrefs.getLearned(ctx)).coerceAtLeast(0)
        val ss = ServerSocket(0, 128, InetAddress.getByName("127.0.0.1"))
        serverSocket = ss
        running.set(true)
        val mode = EmyPrefs.getMode(ctx)
        EmyLog.add("[+] EMYDPI ${EmyState.VERSION} (Android) başladı · yöntem: " +
                if (mode == "auto") "otomatik (son: ${DpiEngine.STRATEGIES[learnedIdx]})" else "$mode (elle)")
        if (mode == "auto") pool.execute { tune(false) }

        Thread({
            while (running.get()) {
                try {
                    val cli = ss.accept()
                    pool.execute { handleClient(cli) }
                } catch (_: Exception) {
                    if (!running.get()) break
                }
            }
        }, "emydpi-socks5").apply { isDaemon = true; start() }
        return ss.localPort
    }

    fun stop() {
        running.set(false)
        runCatching { serverSocket?.close() }
        serverSocket = null
        pool.shutdown()
        EmyLog.add("[i] EMYDPI durduruldu.")
    }

    // Wi-Fi / mobil veri değişti: öğrenilenler eski hatta aitti.
    fun onNetworkChanged() {
        if (!running.get()) return
        hostLearned.clear()
        hostDead.clear()
        DohResolver.clearCache()
        if (EmyPrefs.getMode(ctx) == "auto") runCatching { pool.execute { tune(false) } }
    }

    private fun tune(force: Boolean) {
        val asked = System.currentTimeMillis()
        synchronized(tuneLock) {
            if (lastTuneMs > asked) return
            if (force && System.currentTimeMillis() - lastTuneMs < 20_000L) return
            val host = if (EmyPrefs.isDiscordEnabled(ctx) || !EmyPrefs.isRobloxEnabled(ctx)) "discord.com" else "www.roblox.com"
            val ips = DohResolver.resolve(host) ?: return
            if (!force) {
                for (t in 0 until 2) {
                    val r = DpiEngine.probe(host, ips[t % ips.size], DpiEngine.STRATEGIES[learnedIdx])
                    if (r >= 0) {
                        EmyLog.add("[+] Bağlantı hazır · yöntem: ${DpiEngine.STRATEGIES[learnedIdx]} · $r ms")
                        lastTuneMs = System.currentTimeMillis()
                        return
                    }
                    if (r == -1) break
                }
            }
            EmyLog.add("[i] ${DpiEngine.STRATEGIES[learnedIdx]} geçemedi. Tüm yöntemler deneniyor...")
            var ms = DpiEngine.probeAll(host, ips[0])
            var best = DpiEngine.pickBest(ms, host, ips[0])
            if (best < 0 && ips.size > 1) {
                ms = DpiEngine.probeAll(host, ips[1])
                best = DpiEngine.pickBest(ms, host, ips[1])
            }
            lastTuneMs = System.currentTimeMillis()
            val measured = ms
            probeOrder = DpiEngine.STRATEGIES.indices.sortedBy {
                if (measured[it] >= 0) DpiEngine.strategyScore(it, measured[it]) else 1_000_000 + it
            }
            if (best >= 0) {
                learnedIdx = best
                EmyPrefs.setLearned(ctx, DpiEngine.STRATEGIES[best])
                EmyLog.add("[+] Bağlantı hazır · yöntem: ${DpiEngine.STRATEGIES[best]} · ${ms[best]} ms")
            } else {
                EmyLog.addOnce("tunefail", 60, "[!] Hiçbir yöntem geçemedi. Bağlantı testi çalıştır.")
            }
        }
    }

    private fun isDeadForHost(host: String, idx: Int): Boolean =
        hostDead[host]?.contains(idx) == true

    private fun buildOrder(host: String): MutableList<Int> {
        val mode = EmyPrefs.getMode(ctx)
        if (mode != "auto") {
            val i = DpiEngine.STRATEGIES.indexOf(mode).coerceAtLeast(0)
            return mutableListOf(i)
        }
        val order = ArrayList<Int>()
        val dead = hostDead[host]
        if (host.endsWith(".dl2.discordapp.net") && DpiEngine.STRATEGIES[learnedIdx].contains("oob")) {
            for (fb in listOf("splitsni", "split2", "tlsrec", "tlsrecmid", "tlsrec2", "splitdis", "disordertls", "recfrag", "multi")) {
                val fi = DpiEngine.STRATEGIES.indexOf(fb)
                if (fi >= 0 && (dead == null || !dead.contains(fi)) && !order.contains(fi)) order.add(fi)
            }
        }
        hostLearned[host]?.let { h ->
            if ((dead == null || !dead.contains(h)) && !order.contains(h)) order.add(h)
        }
        if ((dead == null || !dead.contains(learnedIdx)) && !order.contains(learnedIdx)) order.add(learnedIdx)
        if (order.isEmpty()) {
            if (dead != null) {
                for (i in DpiEngine.STRATEGIES.indices) {
                    if (!dead.contains(i)) { order.add(i); break }
                }
                if (order.isEmpty()) { dead.clear(); order.add(learnedIdx) }
            } else {
                order.add(learnedIdx)
            }
        }
        return order
    }

    private fun handleClient(cli: Socket) {
        try {
            cli.tcpNoDelay = true
            cli.soTimeout = 10_000
            val ins = cli.getInputStream()
            val out = cli.getOutputStream()

            // SOCKS5 Greeting
            val ver = ins.read()
            if (ver != 5) { cli.close(); return }
            val nMethods = ins.read()
            if (nMethods <= 0) { cli.close(); return }
            val methods = ByteArray(nMethods)
            if (!DpiEngine.readExact(ins, methods, 0, nMethods)) { cli.close(); return }
            out.write(byteArrayOf(0x05, 0x00))
            out.flush()

            // SOCKS5 Request
            val req = ByteArray(4)
            if (!DpiEngine.readExact(ins, req, 0, 4) || req[0].toInt() != 5) { cli.close(); return }
            val cmd = req[1].toInt() and 0xFF
            val atyp = req[3].toInt() and 0xFF
            val dstHost = when (atyp) {
                1 -> {
                    val b = ByteArray(4)
                    if (!DpiEngine.readExact(ins, b, 0, 4)) { cli.close(); return }
                    "${b[0].toInt() and 0xFF}.${b[1].toInt() and 0xFF}.${b[2].toInt() and 0xFF}.${b[3].toInt() and 0xFF}"
                }
                3 -> {
                    val ln = ins.read()
                    if (ln <= 0) { cli.close(); return }
                    val b = ByteArray(ln)
                    if (!DpiEngine.readExact(ins, b, 0, ln)) { cli.close(); return }
                    String(b, Charsets.US_ASCII)
                }
                4 -> {
                    val b = ByteArray(16)
                    if (!DpiEngine.readExact(ins, b, 0, 16)) { cli.close(); return }
                    InetAddress.getByAddress(b).hostAddress ?: ""
                }
                else -> { cli.close(); return }
            }
            val pBuf = ByteArray(2)
            if (!DpiEngine.readExact(ins, pBuf, 0, 2)) { cli.close(); return }
            val dstPort = ((pBuf[0].toInt() and 0xFF) shl 8) or (pBuf[1].toInt() and 0xFF)

            when (cmd) {
                1 -> handleConnect(cli, ins, out, dstHost, dstPort)
                3 -> handleUdpAssociate(cli, ins, out)
                else -> {
                    out.write(byteArrayOf(5, 7, 0, 1, 0, 0, 0, 0, 0, 0))
                    out.flush()
                    cli.close()
                }
            }
        } catch (_: Exception) {
            runCatching { cli.close() }
        }
    }

    private fun isIpLiteral(host: String): Boolean = host.contains(':') || IPV4.matches(host)

    // Seçili olmayan adlar, EMYDPI hiç yokmuş gibi telefonun kendi DNS'iyle bulunur ve değiştirilmeden iletilir.
    private fun directAddresses(host: String): List<InetAddress> =
        runCatching { InetAddress.getAllByName(host).toList() }.getOrDefault(emptyList())
            .sortedBy { it !is Inet4Address }

    private fun connectDirect(host: String, port: Int): Socket? {
        for (addr in directAddresses(host).take(4)) {
            if (!running.get()) return null
            val s = Socket()
            try {
                protectTcp(s)
                s.tcpNoDelay = true
                s.connect(InetSocketAddress(addr, port), DIRECT_TIMEOUT_MS)
                return s
            } catch (_: Exception) {
                runCatching { s.close() }
            }
        }
        return null
    }

    private fun handleConnect(cli: Socket, ins: InputStream, out: OutputStream, dstHost: String, dstPort: Int) {
        var remote: Socket? = null
        try {
            // Immediately acknowledge SOCKS5 CONNECT so we can inspect the first TLS packet
            out.write(byteArrayOf(5, 0, 0, 1, 0, 0, 0, 0, 0, 0))
            out.flush()

            val dstSvc = rules.serviceOf(dstHost)
            if (dstSvc == null && !isIpLiteral(dstHost)) {
                val direct = connectDirect(dstHost, dstPort) ?: return
                remote = direct
                cli.soTimeout = 0
                pumpBoth(cli, direct)
                return
            }

            // 443 dışındaki protokollerde ilk sözü sunucu söyleyebilir. İstemciden veri beklemeden bağlan.
            val firstByte = if (dstPort == 443) ins.read() else -1
            if (dstPort == 443 && firstByte < 0) { cli.close(); return }

            if (firstByte != 0x16) {
                val ips = DohResolver.resolve(dstHost)
                val targetIp = ips?.firstOrNull() ?: dstHost
                remote = Socket().apply {
                    protectTcp(this)
                    tcpNoDelay = true
                    connect(InetSocketAddress(targetIp, dstPort), DpiEngine.CONNECT_TIMEOUT_MS)
                }
                cli.soTimeout = 0
                if (firstByte >= 0) remote.getOutputStream().apply { write(firstByte); flush() }
                pumpBoth(cli, remote)
                return
            }

            // Read full TLS ClientHello record
            val hdr = ByteArray(5)
            hdr[0] = firstByte.toByte()
            if (!DpiEngine.readExact(ins, hdr, 1, 4)) { cli.close(); return }
            val recLen = ((hdr[3].toInt() and 0xFF) shl 8) or (hdr[4].toInt() and 0xFF)
            if (recLen < 40 || recLen > 18432) { cli.close(); return }
            val body = ByteArray(recLen)
            if (!DpiEngine.readExact(ins, body, 0, recLen)) { cli.close(); return }
            cli.soTimeout = 0

            val sni = DpiEngine.parseSni(body)
            val host = sni?.host ?: dstHost
            val svc = rules.serviceOf(host) ?: dstSvc
            if (svc == null) {
                // Tarayıcı kendi DNS'ini kullanıyorsa yalnızca IP gelir; ad ancak burada anlaşılır. Seçili değilse dokunma.
                val direct = connectDirect(dstHost, dstPort) ?: return
                remote = direct
                direct.getOutputStream().apply { write(hdr + body); flush() }
                pumpBoth(cli, direct)
                return
            }
            val ips = DohResolver.resolve(host) ?: DohResolver.resolve(dstHost)
            if (ips.isNullOrEmpty()) {
                EmyLog.addOnce("res$host", 60, "[!] $host adresi bulunamadı (DNS).")
                cli.close()
                return
            }

            val t0 = System.nanoTime()
            val mode = EmyPrefs.getMode(ctx)
            val order = buildOrder(host)
            var firstReply: ByteArray? = null
            var firstLen = 0
            var used = -1
            var ipIdx = 0
            var noConnect = 0
            var tuned = false
            val blocked = ArrayList<Int>()
            var k = 0

            while (remote == null && running.get()) {
                if (k >= order.size) {
                    if (mode != "auto") break
                    // Eklenen tek bir site yüzünden bütün hattın ölçümünü ve genel yöntemi değiştirme.
                    if (!tuned && svc != TrafficRules.SITE) {
                        tuned = true
                        tune(true)
                        if (!order.contains(learnedIdx) && !isDeadForHost(host, learnedIdx)) {
                            order.add(learnedIdx); continue
                        }
                    }
                    val nextIdx = probeOrder.firstOrNull { !order.contains(it) && !isDeadForHost(host, it) }
                    val elapsedMs = (System.nanoTime() - t0) / 1_000_000L
                    if (nextIdx == null || elapsedMs > 20_000L) break
                    order.add(nextIdx)
                }
                if (noConnect >= minOf(ips.size, 3)) break

                val stratIdx = order[k]
                val strat = DpiEngine.STRATEGIES[stratIdx]
                val ip = ips[ipIdx % ips.size]
                val cand = Socket()
                try {
                    protectTcp(cand)
                    cand.tcpNoDelay = true
                    cand.connect(InetSocketAddress(ip, 443), DpiEngine.CONNECT_TIMEOUT_MS)
                } catch (_: Exception) {
                    runCatching { cand.close() }
                    ipIdx++; noConnect++; continue
                }

                try {
                    if (sni != null) DpiEngine.sendHello(cand, strat, hdr, body, sni.nameOff, sni.nameLen)
                    else {
                        val os = cand.getOutputStream()
                        os.write(hdr); os.write(body); os.flush()
                    }
                    cand.soTimeout = DpiEngine.REPLY_TIMEOUT_MS
                    val buf = ByteArray(65536)
                    val n = cand.getInputStream().read(buf)
                    if (n <= 0 || (buf[0].toInt() and 0xFF) != 0x16) throw IOException("no ServerHello")
                    cand.soTimeout = 0
                    remote = cand
                    firstReply = buf
                    firstLen = n
                    used = stratIdx
                    break
                } catch (_: Exception) {
                    runCatching { cand.close() }
                    ipIdx++
                    blocked.add(stratIdx)
                    k++
                }
            }

            // Bu adreste geçemeyen yöntemleri hatırla. Yoksa her yeni bağlantı aynı yöntemleri baştan dener
            // ve işe yarayan yöntem listede gerideyse adres hiç açılmaz. Hepsi elenirse buildOrder listeyi sıfırlar.
            if (mode == "auto" && blocked.isNotEmpty()) {
                hostDead.computeIfAbsent(host) { ConcurrentHashMap.newKeySet() }.addAll(blocked)
            }

            if (remote == null || firstReply == null) {
                if (blocked.isEmpty()) EmyLog.addOnce("down$host", 30, "[!] $svc: $host sunucusuna ulaşılamıyor.")
                else if (mode != "auto") EmyLog.addOnce("blk$host", 30, "[!] $svc: $host engeli aşılamadı. Yöntem elle $mode seçili, Ayarlar'dan Otomatik'e dön.")
                else EmyLog.addOnce("blk$host", 30, "[!] $svc: $host engeli aşılamadı (${blocked.size} yöntem denendi).")
                cli.close()
                return
            }

            if (mode == "auto") {
                hostLearned[host] = used
                if (svc != TrafficRules.SITE) {
                    failStreak[used] = 0
                    for (b in blocked) failStreak[b]++
                    if (blocked.contains(learnedIdx) && failStreak[learnedIdx] >= 2) {
                        learnedIdx = used
                        EmyPrefs.setLearned(ctx, DpiEngine.STRATEGIES[used])
                        EmyLog.add("[i] Bu hatta işe yarayan yöntem kaydedildi: ${DpiEngine.STRATEGIES[used]}")
                    }
                }
            }

            val connectMs = (System.nanoTime() - t0) / 1_000_000L
            EmyLog.add("[+] $svc: $host bağlandı · ${DpiEngine.STRATEGIES[used]} · $connectMs ms")
            out.write(firstReply, 0, firstLen)
            out.flush()

            val downBytes = pumpBoth(cli, remote)
            val totalMs = (System.nanoTime() - t0) / 1_000_000L
            if (mode == "auto" && downBytes <= 0L && totalMs < 2000L) {
                if (hostLearned[host] == used) hostLearned.remove(host)
                hostDead.computeIfAbsent(host) { ConcurrentHashMap.newKeySet() }.add(used)
                if (svc != TrafficRules.SITE) failStreak[used]++
                EmyLog.addOnce("rst$host$used", 30, "[!] $svc: $host bağlantı sonrası kesildi (${DpiEngine.STRATEGIES[used]}), sıradaki yöntem denenecek.")
            }
        } catch (_: Exception) {
        } finally {
            runCatching { cli.close() }
            runCatching { remote?.close() }
        }
    }

    private fun pumpBoth(cli: Socket, srv: Socket): Long {
        val up = Thread {
            try {
                val buf = ByteArray(32768)
                val i = cli.getInputStream()
                val o = srv.getOutputStream()
                while (true) {
                    val n = i.read(buf)
                    if (n <= 0) break
                    o.write(buf, 0, n)
                    o.flush()
                }
                runCatching { srv.shutdownOutput() }
            } catch (_: Exception) {
                runCatching { srv.close() }
                runCatching { cli.close() }
            }
        }
        up.isDaemon = true
        up.start()

        var downTotal = 0L
        try {
            val buf = ByteArray(32768)
            val i = srv.getInputStream()
            val o = cli.getOutputStream()
            while (true) {
                val n = i.read(buf)
                if (n <= 0) break
                o.write(buf, 0, n)
                o.flush()
                downTotal += n
            }
            runCatching { cli.shutdownOutput() }
        } catch (_: Exception) {
            runCatching { cli.close() }
            runCatching { srv.close() }
        }
        runCatching { up.join(2000) }
        return downTotal
    }

    // RFC 1928 UDP ASSOCIATE: Discord sesli sohbet ve Roblox oyun sunucuları (UDP) için
    private fun handleUdpAssociate(cli: Socket, ins: InputStream, out: OutputStream) {
        val relay = DatagramSocket(0, InetAddress.getByName("127.0.0.1"))
        val upstream = DatagramSocket()
        protectUdp(upstream)
        val alive = AtomicBoolean(true)
        val client = AtomicReference<InetSocketAddress?>(null)

        try {
            val p = relay.localPort
            out.write(byteArrayOf(5, 0, 0, 1, 127, 0, 0, 1, ((p shr 8) and 0xFF).toByte(), (p and 0xFF).toByte()))
            out.flush()

            // Relay -> Upstream (from hev-socks5-tunnel to Discord/Roblox UDP server)
            val tUp = Thread {
                val buf = ByteArray(65535)
                var directHost = ""
                var directAddr: InetAddress? = null
                while (alive.get()) {
                    try {
                        val pkt = DatagramPacket(buf, buf.size)
                        relay.receive(pkt)
                        client.set(InetSocketAddress(pkt.address, pkt.port))
                        val len = pkt.length
                        if (len < 10 || buf[2].toInt() != 0) continue // FRAG must be 0
                        val atyp = buf[3].toInt() and 0xFF
                        var pos = 4
                        var direct = false
                        val dstAddr: InetAddress = when (atyp) {
                            1 -> {
                                val a = InetAddress.getByAddress(buf.copyOfRange(pos, pos + 4))
                                pos += 4; a
                            }
                            3 -> {
                                val dlen = buf[pos].toInt() and 0xFF; pos++
                                val host = String(buf, pos, dlen, Charsets.US_ASCII); pos += dlen
                                if (rules.serviceOf(host) == null) {
                                    direct = true
                                    // Aynı akışın bütün paketleri aynı sunucuya gitsin.
                                    if (host != directHost || directAddr == null) {
                                        directAddr = directAddresses(host).firstOrNull()
                                        directHost = host
                                    }
                                    directAddr ?: continue
                                } else {
                                    val ip = DohResolver.resolve(host)?.firstOrNull() ?: continue
                                    InetAddress.getByName(ip)
                                }
                            }
                            4 -> {
                                val a = InetAddress.getByAddress(buf.copyOfRange(pos, pos + 16))
                                pos += 16; a
                            }
                            else -> continue
                        }
                        if (pos + 2 > len) continue
                        val dstPort = ((buf[pos].toInt() and 0xFF) shl 8) or (buf[pos + 1].toInt() and 0xFF)
                        pos += 2
                        // QUIC'te site adı bölünemez. Seçili adlarda (ve adı bilinmeyen IP'lerde) uygulama TCP'ye
                        // dönsün diye UDP 443 iletilmez. Seçili olmayan adlar olduğu gibi geçer.
                        if (dstPort == 443 && !direct) continue
                        upstream.send(DatagramPacket(buf, pos, len - pos, dstAddr, dstPort))
                    } catch (_: Exception) {
                        if (!alive.get()) break
                    }
                }
            }
            tUp.isDaemon = true
            tUp.start()

            // Upstream -> Relay (from Discord/Roblox UDP server back to hev-socks5-tunnel)
            val tDown = Thread {
                val buf = ByteArray(65535)
                while (alive.get()) {
                    try {
                        val pkt = DatagramPacket(buf, buf.size)
                        upstream.receive(pkt)
                        val target = client.get() ?: continue
                        val srcBytes = pkt.address.address
                        val atyp: Byte = if (srcBytes.size == 4) 1 else 4
                        val baos = ByteArrayOutputStream(6 + srcBytes.size + pkt.length)
                        baos.write(0); baos.write(0); baos.write(0); baos.write(atyp.toInt())
                        baos.write(srcBytes)
                        baos.write((pkt.port shr 8) and 0xFF); baos.write(pkt.port and 0xFF)
                        baos.write(buf, 0, pkt.length)
                        val resp = baos.toByteArray()
                        relay.send(DatagramPacket(resp, resp.size, target))
                    } catch (_: Exception) {
                        if (!alive.get()) break
                    }
                }
            }
            tDown.isDaemon = true
            tDown.start()

            // Keep UDP relay alive until the TCP control socket closes
            cli.soTimeout = 0
            val tmp = ByteArray(64)
            while (ins.read(tmp) >= 0) { /* wait for close */ }
        } catch (_: Exception) {
        } finally {
            alive.set(false)
            runCatching { relay.close() }
            runCatching { upstream.close() }
            runCatching { cli.close() }
        }
    }

    private companion object {
        const val DIRECT_TIMEOUT_MS = 8000
        val IPV4 = Regex("""\d{1,3}(\.\d{1,3}){3}""")
    }
}
