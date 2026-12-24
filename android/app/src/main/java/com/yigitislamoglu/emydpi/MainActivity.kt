package com.yigitislamoglu.emydpi

import android.Manifest
import android.app.StatusBarManager
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.net.Uri
import android.net.VpnService
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.View
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.ContextCompat
import com.google.android.material.bottomnavigation.BottomNavigationView
import com.google.android.material.button.MaterialButton
import com.google.android.material.dialog.MaterialAlertDialogBuilder
import com.google.android.material.switchmaterial.SwitchMaterial
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class MainActivity : AppCompatActivity() {

    private lateinit var pageHome: View
    private lateinit var pageTest: View
    private lateinit var pageLog: View
    private lateinit var pageSettings: View

    private lateinit var statusDot: View
    private lateinit var txtStatusTitle: TextView
    private lateinit var txtStatusSub: TextView
    private lateinit var btnToggleVpn: MaterialButton
    private lateinit var swDiscord: SwitchMaterial
    private lateinit var swRoblox: SwitchMaterial
    private lateinit var swBrowsers: SwitchMaterial
    private lateinit var txtModeFact: TextView
    private lateinit var txtDnsFact: TextView
    private lateinit var txtLastFact: TextView

    private lateinit var btnRunTest: MaterialButton
    private lateinit var btnCopyReport: MaterialButton
    private lateinit var btnIssue: MaterialButton
    private lateinit var txtTestOutput: TextView
    private lateinit var scrollTest: ScrollView

    private lateinit var btnLogFilter: MaterialButton
    private lateinit var btnLogCopy: MaterialButton
    private lateinit var txtLogOutput: TextView
    private lateinit var scrollLog: ScrollView

    private lateinit var rgModes: RadioGroup
    private lateinit var swAutoStart: SwitchMaterial
    private lateinit var btnBattery: MaterialButton
    private lateinit var btnUpdate: MaterialButton

    private var logOnlyBad = false
    private var lastReport = ""
    private var testing = false

    private val vpnPermLauncher = registerForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) { res ->
        if (res.resultCode == RESULT_OK) {
            launchVpnService()
        } else {
            Toast.makeText(this, "VPN izni verilmedi.", Toast.LENGTH_SHORT).show()
        }
    }

    private val autoStartPermLauncher = registerForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) { res ->
        if (res.resultCode == RESULT_OK) {
            enableAutoStart()
        } else {
            swAutoStart.isChecked = false
            Toast.makeText(this, "Otomatik başlaması için VPN izni gerekiyor.", Toast.LENGTH_LONG).show()
        }
    }

    private val notifPermLauncher = registerForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { /* optional */ }

    private val stateListener: () -> Unit = { runOnUiThread { refreshUi() } }
    private val logListener: () -> Unit = { runOnUiThread { refreshLog() } }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        findViewById<TextView>(R.id.txtVersion).text = "v${EmyState.VERSION}"

        pageHome = findViewById(R.id.pageHome)
        pageTest = findViewById(R.id.pageTest)
        pageLog = findViewById(R.id.pageLog)
        pageSettings = findViewById(R.id.pageSettings)

        statusDot = findViewById(R.id.statusDot)
        txtStatusTitle = findViewById(R.id.txtStatusTitle)
        txtStatusSub = findViewById(R.id.txtStatusSub)
        btnToggleVpn = findViewById(R.id.btnToggleVpn)
        swDiscord = findViewById(R.id.swDiscord)
        swRoblox = findViewById(R.id.swRoblox)
        swBrowsers = findViewById(R.id.swBrowsers)
        txtModeFact = findViewById(R.id.txtModeFact)
        txtDnsFact = findViewById(R.id.txtDnsFact)
        txtLastFact = findViewById(R.id.txtLastFact)

        btnRunTest = findViewById(R.id.btnRunTest)
        btnCopyReport = findViewById(R.id.btnCopyReport)
        btnIssue = findViewById(R.id.btnIssue)
        txtTestOutput = findViewById(R.id.txtTestOutput)
        scrollTest = findViewById(R.id.scrollTest)

        btnLogFilter = findViewById(R.id.btnLogFilter)
        btnLogCopy = findViewById(R.id.btnLogCopy)
        txtLogOutput = findViewById(R.id.txtLogOutput)
        scrollLog = findViewById(R.id.scrollLog)

        rgModes = findViewById(R.id.rgModes)

        swDiscord.isChecked = EmyPrefs.isDiscordEnabled(this)
        swRoblox.isChecked = EmyPrefs.isRobloxEnabled(this)
        swBrowsers.isChecked = EmyPrefs.isBrowsersEnabled(this)

        swDiscord.setOnCheckedChangeListener { _, checked ->
            EmyPrefs.setDiscordEnabled(this, checked)
            if (EmyState.running) launchVpnService()
        }
        swRoblox.setOnCheckedChangeListener { _, checked ->
            EmyPrefs.setRobloxEnabled(this, checked)
            if (EmyState.running) launchVpnService()
        }
        swBrowsers.setOnCheckedChangeListener { _, checked ->
            EmyPrefs.setBrowsersEnabled(this, checked)
            if (EmyState.running) launchVpnService()
        }

        btnToggleVpn.setOnClickListener {
            if (EmyState.running) {
                startService(Intent(this, EmyVpnService::class.java).setAction(EmyVpnService.ACTION_STOP))
            } else {
                if (!swDiscord.isChecked && !swRoblox.isChecked && !swBrowsers.isChecked) {
                    Toast.makeText(this, "En az bir uygulama seç.", Toast.LENGTH_SHORT).show()
                    return@setOnClickListener
                }
                askNotifications()
                val prep = VpnService.prepare(this)
                if (prep != null) vpnPermLauncher.launch(prep) else launchVpnService()
            }
        }

        setupModes()
        setupDns()
        setupAutoStart()
        setupUpdates()

        btnRunTest.setOnClickListener { runLineTest() }
        btnCopyReport.setOnClickListener {
            if (lastReport.isNotEmpty()) {
                copyClipboard("EMYDPI Rapor", lastReport)
                Toast.makeText(this, "Rapor kopyalandı.", Toast.LENGTH_SHORT).show()
            }
        }
        btnIssue.setOnClickListener {
            if (lastReport.isNotEmpty()) copyClipboard("EMYDPI Rapor", lastReport)
            Toast.makeText(this, "Rapor kopyalandı, GitHub açılıyor...", Toast.LENGTH_SHORT).show()
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://github.com/yigitislamoglu/EMYDPI/issues/new?template=baglanti-sorunu.yml")))
        }

        btnLogFilter.setOnClickListener {
            logOnlyBad = !logOnlyBad
            btnLogFilter.text = if (logOnlyBad) "Tümünü göster" else "Sadece sorunlar"
            refreshLog()
        }
        btnLogCopy.setOnClickListener {
            val txt = EmyLog.snapshot().joinToString("\n") { "${it.time} ${it.line}" }
            copyClipboard("EMYDPI Günlük", txt)
            Toast.makeText(this, "Günlük kopyalandı.", Toast.LENGTH_SHORT).show()
        }

        findViewById<MaterialButton>(R.id.btnGithub).setOnClickListener {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://github.com/yigitislamoglu/EMYDPI")))
        }

        val nav = findViewById<BottomNavigationView>(R.id.bottomNav)
        nav.setOnItemSelectedListener { item ->
            pageHome.visibility = if (item.itemId == R.id.nav_home) View.VISIBLE else View.GONE
            pageTest.visibility = if (item.itemId == R.id.nav_test) View.VISIBLE else View.GONE
            pageLog.visibility = if (item.itemId == R.id.nav_log) View.VISIBLE else View.GONE
            pageSettings.visibility = if (item.itemId == R.id.nav_settings) View.VISIBLE else View.GONE
            if (item.itemId == R.id.nav_log) refreshLog()
            true
        }

        refreshUi()
        refreshLog()
    }

    override fun onStart() {
        super.onStart()
        EmyState.addStateListener(stateListener)
        EmyLog.addListener(logListener)
        showMissingApps()
        UpdateCheck.clearIfUpdated(this)
        UpdateCheck.check(this)
        refreshUi()
        refreshLog()
    }

    override fun onResume() {
        super.onResume()
        // Pil penceresi kapandığında yazı güncellensin.
        refreshBattery()
    }

    override fun onStop() {
        EmyState.removeStateListener(stateListener)
        EmyLog.removeListener(logListener)
        super.onStop()
    }

    private fun launchVpnService() {
        val intent = Intent(this, EmyVpnService::class.java).setAction(EmyVpnService.ACTION_START)
        ContextCompat.startForegroundService(this, intent)
    }

    private fun askNotifications() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            notifPermLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    private fun setupAutoStart() {
        swAutoStart = findViewById(R.id.swAutoStart)
        btnBattery = findViewById(R.id.btnBattery)

        swAutoStart.isChecked = EmyPrefs.isAutoStart(this)
        swAutoStart.setOnCheckedChangeListener { _, checked ->
            if (!checked) {
                EmyPrefs.setAutoStart(this, false)
            } else if (!EmyPrefs.isAutoStart(this)) {
                // Telefon açılırken izin penceresi gösterilemez, izni şimdi al.
                val prep = VpnService.prepare(this)
                if (prep != null) autoStartPermLauncher.launch(prep) else enableAutoStart()
            }
        }

        btnBattery.setOnClickListener {
            if (AutoStart.isBatteryUnrestricted(this)) {
                Toast.makeText(this, "Pil kısıtlaması zaten kapalı.", Toast.LENGTH_SHORT).show()
            } else if (!AutoStart.openBatterySettings(this)) {
                Toast.makeText(this, "Telefon ayarlarında EMYDPI'nin pil kullanımını Kısıtlanmamış yap.", Toast.LENGTH_LONG).show()
            }
        }
        findViewById<MaterialButton>(R.id.btnAddTile).setOnClickListener { addTile() }
    }

    private fun enableAutoStart() {
        EmyPrefs.setAutoStart(this, true)
        if (AutoStart.isBatteryUnrestricted(this)) {
            Toast.makeText(this, "EMYDPI telefon açılınca başlayacak.", Toast.LENGTH_SHORT).show()
            return
        }
        MaterialAlertDialogBuilder(this)
            .setTitle("Bir adım daha")
            .setMessage("Telefon pil tasarrufu için EMYDPI'yi kapatabilir. Açık kalması için pil kısıtlamasını kaldır.")
            .setPositiveButton("Kaldır") { _, _ -> AutoStart.openBatterySettings(this) }
            .setNegativeButton("Şimdi değil", null)
            .show()
    }

    private fun refreshBattery() {
        btnBattery.text = if (AutoStart.isBatteryUnrestricted(this)) "Pil kısıtlaması kapalı" else "Pil kısıtlamasını kaldır"
    }

    private fun addTile() {
        val help = "Bildirim panelini aşağı çek, düzenle (kalem) simgesine dokun ve EMYDPI'yi sürükle."
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            Toast.makeText(this, help, Toast.LENGTH_LONG).show()
            return
        }
        val sbm = getSystemService(StatusBarManager::class.java) ?: return
        sbm.requestAddTileService(
            ComponentName(this, EmyTileService::class.java), getString(R.string.app_name),
            Icon.createWithResource(this, R.drawable.ic_notif_shield), mainExecutor
        ) { result ->
            val msg = when (result) {
                StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED -> "Düğme eklendi."
                StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED -> "Düğme zaten ekli."
                StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_NOT_ADDED -> null
                else -> help
            }
            if (msg != null) Toast.makeText(this, msg, Toast.LENGTH_LONG).show()
        }
    }

    private fun setupUpdates() {
        btnUpdate = findViewById(R.id.btnUpdate)
        btnUpdate.setOnClickListener { UpdateCheck.available(this)?.let { openDownload(it) } }

        val sw = findViewById<SwitchMaterial>(R.id.swUpdateNotice)
        sw.isChecked = EmyPrefs.isUpdateNotice(this)
        sw.setOnCheckedChangeListener { _, checked ->
            EmyPrefs.setUpdateNotice(this, checked)
            if (checked) askNotifications()
        }

        val btn = findViewById<MaterialButton>(R.id.btnCheckUpdate)
        btn.setOnClickListener {
            btn.isEnabled = false
            // Arka planda zaten bir kontrol sürüyorsa sonuç gelmez; düğme kilitli kalmasın.
            btn.postDelayed({ btn.isEnabled = true }, 15_000)
            UpdateCheck.check(this, force = true) { ok ->
                runOnUiThread {
                    if (isFinishing || isDestroyed) return@runOnUiThread
                    btn.isEnabled = true
                    val rel = UpdateCheck.available(this)
                    when {
                        !ok -> Toast.makeText(this, "Şu an kontrol edilemedi. İnternetini kontrol edip tekrar dene.", Toast.LENGTH_LONG).show()
                        rel == null -> Toast.makeText(this, "En güncel sürümü kullanıyorsun.", Toast.LENGTH_SHORT).show()
                        else -> MaterialAlertDialogBuilder(this)
                            .setTitle("EMYDPI ${rel.name} çıktı")
                            .setMessage("Dosya inince aç ve Güncelle'ye dokun. Ayarların korunur.")
                            .setPositiveButton("İndir") { _, _ -> openDownload(rel) }
                            .setNegativeButton("Sonra", null)
                            .show()
                    }
                }
            }
        }
    }

    private fun openDownload(rel: UpdateCheck.Release) {
        runCatching { startActivity(UpdateCheck.downloadIntent(rel)) }
            .onFailure { Toast.makeText(this, "İndirme sayfasını açacak bir tarayıcı bulunamadı.", Toast.LENGTH_LONG).show() }
    }

    private fun setupModes() {
        val cur = EmyPrefs.getMode(this)
        rgModes.removeAllViews()
        for ((key, title, desc) in DpiEngine.STRATEGY_INFO) {
            val rb = RadioButton(this).apply {
                text = "$title — $desc"
                setTextColor(ContextCompat.getColor(this@MainActivity, R.color.text_primary))
                textSize = 13.5f
                setPadding(8, 18, 8, 18)
                tag = key
                id = View.generateViewId()
            }
            rgModes.addView(rb)
            if (key == cur) rgModes.check(rb.id)
        }
        rgModes.setOnCheckedChangeListener { group, checkedId ->
            val rb = group.findViewById<RadioButton>(checkedId) ?: return@setOnCheckedChangeListener
            val chosen = rb.tag as? String ?: return@setOnCheckedChangeListener
            if (chosen != EmyPrefs.getMode(this)) {
                EmyPrefs.setMode(this, chosen)
                Toast.makeText(this, "Yöntem: $chosen", Toast.LENGTH_SHORT).show()
                if (EmyState.running) launchVpnService()
                refreshUi()
            }
        }
    }

    private fun setupDns() {
        val btn = findViewById<MaterialButton>(R.id.btnDns)
        val names = EmyPrefs.DNS_CHOICES
        fun label() { btn.text = "DNS tercihi: ${names.first { it.first == EmyPrefs.getDns(this) }.second}" }
        label()
        btn.setOnClickListener {
            val cur = names.indexOfFirst { it.first == EmyPrefs.getDns(this) }
            MaterialAlertDialogBuilder(this)
                .setTitle("DNS tercihi")
                .setSingleChoiceItems(names.map { it.second }.toTypedArray(), cur) { dlg, i ->
                    dlg.dismiss()
                    EmyPrefs.setDns(this, names[i].first)
                    label()
                    if (EmyState.running) launchVpnService()
                }
                .setNegativeButton("Vazgeç", null)
                .show()
        }
        findViewById<MaterialButton>(R.id.btnVpnSettings).setOnClickListener {
            runCatching { startActivity(Intent(Settings.ACTION_VPN_SETTINGS)) }
                .onFailure { Toast.makeText(this, "Telefon ayarlarında VPN bölümünü aç.", Toast.LENGTH_LONG).show() }
        }
    }

    private fun showMissingApps() {
        fun mark(sw: SwitchMaterial, base: Int, pkgs: List<String>) {
            sw.text = getString(base) + if (EmyVpnService.anyInstalled(this, pkgs)) "" else " · yüklü değil"
        }
        mark(swDiscord, R.string.app_discord, EmyVpnService.DISCORD_PKGS)
        mark(swRoblox, R.string.app_roblox, EmyVpnService.ROBLOX_PKGS)
        mark(swBrowsers, R.string.app_browsers, EmyVpnService.BROWSER_PKGS)
    }

    private fun refreshUi() {
        val on = EmyState.running
        statusDot.setBackgroundColor(
            ContextCompat.getColor(this, if (on) R.color.ok_green else R.color.text_muted)
        )
        val error = EmyState.lastError
        txtStatusTitle.text = if (on) "Çalışıyor" else if (error != null) "Başlatılamadı" else "Kapalı"
        txtStatusSub.text = if (on) {
            "Seçili uygulamalar açık. Bu ekrandan çıkabilirsin, EMYDPI arka planda çalışır."
        } else if (error != null) {
            error
        } else {
            "Başlat'a dokun; yalnızca seçtiğin uygulamalar yerel DPI/DNS atlatmadan geçer."
        }
        btnToggleVpn.text = if (on) "Durdur" else "Başlat"
        btnToggleVpn.setBackgroundColor(
            ContextCompat.getColor(this, if (on) R.color.bad_red else R.color.accent)
        )

        val update = UpdateCheck.available(this)
        btnUpdate.visibility = if (update != null) View.VISIBLE else View.GONE
        if (update != null) btnUpdate.text = "Yeni sürüm ${update.name} · İndir"

        val mode = EmyPrefs.getMode(this)
        val learned = EmyPrefs.getLearned(this)
        txtModeFact.text = if (mode == "auto") "Yöntem: Otomatik ($learned)" else "Yöntem: $mode (elle)"
        txtDnsFact.text = "DNS: ${EmyState.activeDnsName}"
        val last = EmyLog.snapshot().lastOrNull()
        txtLastFact.text = if (last != null) "Son kayıt: ${last.time} ${last.line}" else "Son kayıt: Henüz kayıt yok"
    }

    private fun refreshLog() {
        val all = EmyLog.snapshot()
        val shown = if (logOnlyBad) all.filter { it.isBad } else all
        txtLogOutput.text = if (shown.isEmpty()) {
            if (logOnlyBad) "[+] Kayıtlarda sorun yok." else "EMYDPI çalıştıkça bağlantılar burada görünür."
        } else {
            shown.joinToString("\n") { "${it.time} ${it.line}" }
        }
        scrollLog.post { scrollLog.fullScroll(View.FOCUS_DOWN) }
        val last = all.lastOrNull()
        txtLastFact.text = if (last != null) "Son kayıt: ${last.time} ${last.line}" else "Son kayıt: Henüz kayıt yok"
    }

    private fun runLineTest() {
        if (testing) return
        testing = true
        btnRunTest.isEnabled = false
        btnCopyReport.isEnabled = false
        btnIssue.isEnabled = false
        btnRunTest.text = "Deneniyor..."
        txtTestOutput.text = "Test başlatılıyor...\n"

        val sb = StringBuilder()
        val dateStr = SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.US).format(Date())
        sb.append("EMYDPI ${EmyState.VERSION} (Android) bağlantı raporu\n")
        sb.append("Tarih: $dateStr\n")
        sb.append("Android: ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})\n")
        sb.append("Telefon: ${Build.MANUFACTURER} ${Build.MODEL}\n")
        sb.append("Yöntem ayarı: ${EmyPrefs.getMode(this)}\n\n")

        Thread {
            DpiEngine.diagnose(applicationContext) { line ->
                sb.append(line).append('\n')
                runOnUiThread {
                    txtTestOutput.text = sb.toString()
                    scrollTest.post { scrollTest.fullScroll(View.FOCUS_DOWN) }
                }
            }
            val badLogs = EmyLog.snapshot().filter { it.isBad }.takeLast(10)
            if (badLogs.isNotEmpty()) {
                sb.append("\n# Son sorunlar\n")
                badLogs.forEach { sb.append("${it.time} ${it.line}\n") }
            }
            lastReport = sb.toString()
            runOnUiThread {
                txtTestOutput.text = lastReport
                testing = false
                btnRunTest.isEnabled = true
                btnRunTest.text = "Yeniden dene"
                btnCopyReport.isEnabled = true
                btnIssue.isEnabled = true
                refreshUi()
            }
        }.start()
    }

    private fun copyClipboard(label: String, text: String) {
        val cm = getSystemService(ClipboardManager::class.java) ?: return
        cm.setPrimaryClip(ClipData.newPlainText(label, text))
    }
}
