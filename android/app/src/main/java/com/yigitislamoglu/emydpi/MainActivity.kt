package com.yigitislamoglu.emydpi

import android.Manifest
import android.animation.ObjectAnimator
import android.animation.PropertyValuesHolder
import android.animation.ValueAnimator
import android.app.StatusBarManager
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.ColorStateList
import android.graphics.drawable.Icon
import android.net.Uri
import android.net.VpnService
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.text.InputType
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.RelativeSizeSpan
import android.view.View
import android.view.inputmethod.EditorInfo
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.LinearLayout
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
import com.google.android.material.materialswitch.MaterialSwitch
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class MainActivity : AppCompatActivity() {

    private lateinit var pageHome: View
    private lateinit var pageSites: View
    private lateinit var pageTest: View
    private lateinit var pageLog: View
    private lateinit var pageSettings: View
    private lateinit var nav: BottomNavigationView

    private lateinit var txtStatusTitle: TextView
    private lateinit var txtStatusSub: TextView
    private lateinit var btnToggleVpn: View
    private lateinit var orbRing: View
    private lateinit var orbPulse: View
    private lateinit var txtToggleLabel: TextView
    private lateinit var swAll: MaterialSwitch
    private lateinit var swDiscord: MaterialSwitch
    private lateinit var swRoblox: MaterialSwitch
    private lateinit var swBrowsers: MaterialSwitch
    private lateinit var txtDiscordSub: TextView
    private lateinit var txtRobloxSub: TextView
    private lateinit var txtBrowsersSub: TextView
    private lateinit var txtSitesSub: TextView
    private lateinit var txtModeFact: TextView
    private lateinit var txtDnsFact: TextView
    private lateinit var txtLastFact: TextView

    private lateinit var edtSite: EditText
    private lateinit var txtSiteError: TextView
    private lateinit var txtNoSites: TextView
    private lateinit var listSites: LinearLayout
    private lateinit var btnShareSites: MaterialButton

    private lateinit var btnRunTest: MaterialButton
    private lateinit var btnPing: MaterialButton
    private lateinit var btnCopyReport: MaterialButton
    private lateinit var btnIssue: MaterialButton
    private lateinit var txtTestOutput: TextView
    private lateinit var scrollTest: ScrollView

    private lateinit var btnLogFilter: MaterialButton
    private lateinit var btnLogCopy: MaterialButton
    private lateinit var txtLogOutput: TextView
    private lateinit var scrollLog: ScrollView

    private lateinit var rgModes: RadioGroup
    private lateinit var swAutoStart: MaterialSwitch
    private lateinit var btnBattery: MaterialButton
    private lateinit var btnUpdate: MaterialButton

    private var logOnlyBad = false
    private var lastReport = ""
    private var testing = false
    // Anahtarlar kodla değiştirilirken dinleyiciler iş yapmasın.
    private var syncing = false
    private var pulse: ObjectAnimator? = null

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
    ) { /* isteğe bağlı */ }

    private val stateListener: () -> Unit = { runOnUiThread { refreshUi() } }
    private val logListener: () -> Unit = { runOnUiThread { refreshLog() } }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        findViewById<TextView>(R.id.txtVersion).text = "Sürüm ${EmyState.VERSION}"

        pageHome = findViewById(R.id.pageHome)
        pageSites = findViewById(R.id.pageSites)
        pageTest = findViewById(R.id.pageTest)
        pageLog = findViewById(R.id.pageLog)
        pageSettings = findViewById(R.id.pageSettings)

        txtStatusTitle = findViewById(R.id.txtStatusTitle)
        txtStatusSub = findViewById(R.id.txtStatusSub)
        btnToggleVpn = findViewById(R.id.btnToggleVpn)
        orbRing = findViewById(R.id.orbRing)
        orbPulse = findViewById(R.id.orbPulse)
        txtToggleLabel = findViewById(R.id.txtToggleLabel)
        swAll = findViewById(R.id.swAll)
        swDiscord = findViewById(R.id.swDiscord)
        swRoblox = findViewById(R.id.swRoblox)
        swBrowsers = findViewById(R.id.swBrowsers)
        txtDiscordSub = findViewById(R.id.txtDiscordSub)
        txtRobloxSub = findViewById(R.id.txtRobloxSub)
        txtBrowsersSub = findViewById(R.id.txtBrowsersSub)
        txtSitesSub = findViewById(R.id.txtSitesSub)
        txtModeFact = findViewById(R.id.txtModeFact)
        txtDnsFact = findViewById(R.id.txtDnsFact)
        txtLastFact = findViewById(R.id.txtLastFact)

        btnRunTest = findViewById(R.id.btnRunTest)
        btnPing = findViewById(R.id.btnPing)
        btnCopyReport = findViewById(R.id.btnCopyReport)
        btnIssue = findViewById(R.id.btnIssue)
        txtTestOutput = findViewById(R.id.txtTestOutput)
        scrollTest = findViewById(R.id.scrollTest)

        btnLogFilter = findViewById(R.id.btnLogFilter)
        btnLogCopy = findViewById(R.id.btnLogCopy)
        txtLogOutput = findViewById(R.id.txtLogOutput)
        scrollLog = findViewById(R.id.scrollLog)

        rgModes = findViewById(R.id.rgModes)

        btnToggleVpn.setOnClickListener {
            if (EmyState.running) {
                startService(Intent(this, EmyVpnService::class.java).setAction(EmyVpnService.ACTION_STOP))
            } else {
                if (!swDiscord.isChecked && !swRoblox.isChecked && !swBrowsers.isChecked &&
                    EmyPrefs.getSites(this).none { it.on }
                ) {
                    Toast.makeText(this, "Önce neyin açılacağını seç ya da bir site ekle.", Toast.LENGTH_SHORT).show()
                    return@setOnClickListener
                }
                askNotifications()
                val prep = VpnService.prepare(this)
                if (prep != null) vpnPermLauncher.launch(prep) else launchVpnService()
            }
        }

        setupSelection()
        setupSites()
        setupPacks()
        setupModes()
        setupDns()
        setupAutoStart()
        setupUpdates()

        btnRunTest.setOnClickListener { runLineTest() }
        btnPing.setOnClickListener { runPingTest() }
        btnCopyReport.setOnClickListener {
            if (lastReport.isNotEmpty()) {
                copyClipboard("EMYDPI Rapor", lastReport)
                Toast.makeText(this, "Rapor kopyalandı.", Toast.LENGTH_SHORT).show()
            }
        }
        btnIssue.setOnClickListener {
            if (lastReport.isNotEmpty()) copyClipboard("EMYDPI Rapor", lastReport)
            Toast.makeText(this, "Rapor kopyalandı, GitHub açılıyor.", Toast.LENGTH_SHORT).show()
            openUrl("https://github.com/yigitislamoglu/EMYDPI/issues/new?template=baglanti-sorunu.yml")
        }

        btnLogFilter.setOnClickListener {
            logOnlyBad = !logOnlyBad
            btnLogFilter.text = if (logOnlyBad) "Tümünü göster" else "Yalnızca sorunlar"
            refreshLog()
        }
        btnLogCopy.setOnClickListener {
            val txt = EmyLog.snapshot().joinToString("\n") { "${it.time} ${it.line}" }
            copyClipboard("EMYDPI Günlük", txt)
            Toast.makeText(this, "Günlük kopyalandı.", Toast.LENGTH_SHORT).show()
        }

        findViewById<MaterialButton>(R.id.btnGithub).setOnClickListener {
            openUrl("https://github.com/yigitislamoglu/EMYDPI")
        }

        nav = findViewById(R.id.bottomNav)
        nav.setOnItemSelectedListener { item ->
            pageHome.visibility = if (item.itemId == R.id.nav_home) View.VISIBLE else View.GONE
            pageSites.visibility = if (item.itemId == R.id.nav_sites) View.VISIBLE else View.GONE
            pageTest.visibility = if (item.itemId == R.id.nav_test) View.VISIBLE else View.GONE
            pageLog.visibility = if (item.itemId == R.id.nav_log) View.VISIBLE else View.GONE
            pageSettings.visibility = if (item.itemId == R.id.nav_settings) View.VISIBLE else View.GONE
            if (item.itemId == R.id.nav_log) refreshLog()
            true
        }
        findViewById<View>(R.id.rowSites).setOnClickListener { nav.selectedItemId = R.id.nav_sites }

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
        stopPulse()
        super.onStop()
    }

    private fun launchVpnService() {
        val intent = Intent(this, EmyVpnService::class.java).setAction(EmyVpnService.ACTION_START)
        ContextCompat.startForegroundService(this, intent)
    }

    private fun openUrl(url: String) {
        runCatching { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
            .onFailure { Toast.makeText(this, "Sayfayı açacak bir tarayıcı bulunamadı.", Toast.LENGTH_LONG).show() }
    }

    private fun askNotifications() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            notifPermLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    // ---------------- neler açılsın ----------------

    private fun setupSelection() {
        setSwitches(EmyPrefs.isDiscordEnabled(this), EmyPrefs.isRobloxEnabled(this), EmyPrefs.isBrowsersEnabled(this))
        syncing = true
        swAll.isChecked = EmyPrefs.isAllSites(this)
        syncing = false

        swAll.setOnCheckedChangeListener { _, on -> if (!syncing) onAllChanged(on) }
        for (sw in listOf(swDiscord, swRoblox, swBrowsers)) {
            sw.setOnCheckedChangeListener { _, _ -> if (!syncing) onOneChanged() }
        }
        // Satırın her yerine dokunmak anahtarı çevirsin.
        findViewById<View>(R.id.rowAll).setOnClickListener { swAll.toggle() }
        findViewById<View>(R.id.rowDiscord).setOnClickListener { swDiscord.toggle() }
        findViewById<View>(R.id.rowRoblox).setOnClickListener { swRoblox.toggle() }
        findViewById<View>(R.id.rowBrowsers).setOnClickListener { swBrowsers.toggle() }
    }

    private fun setSwitches(discord: Boolean, roblox: Boolean, browsers: Boolean) {
        syncing = true
        swDiscord.isChecked = discord
        swRoblox.isChecked = roblox
        swBrowsers.isChecked = browsers
        syncing = false
    }

    // Tüm siteler açılınca her şey onun üzerinden gider, diğerleri de açılır. Kapanınca önceki seçim geri gelir.
    private fun onAllChanged(on: Boolean) {
        if (on) {
            val before = listOf(swDiscord.isChecked, swRoblox.isChecked, swBrowsers.isChecked)
            EmyPrefs.setAllSitesPrev(this, before.joinToString("") { if (it) "1" else "0" })
            setSwitches(discord = true, roblox = true, browsers = true)
        } else {
            val p = EmyPrefs.getAllSitesPrev(this)
            if (p.length == 3) setSwitches(p[0] == '1', p[1] == '1', p[2] == '1')
        }
        EmyPrefs.setAllSites(this, on)
        saveSelection()
        if (on && EmyVpnService.browserPkgs(this).isEmpty()) {
            Toast.makeText(this, "Telefonunda tarayıcı bulunamadı.", Toast.LENGTH_LONG).show()
        }
    }

    // Biri kapatılırsa artık "tüm siteler" değildir.
    private fun onOneChanged() {
        if (swAll.isChecked && !(swDiscord.isChecked && swRoblox.isChecked && swBrowsers.isChecked)) {
            syncing = true
            swAll.isChecked = false
            syncing = false
            EmyPrefs.setAllSites(this, false)
        }
        saveSelection()
    }

    private fun saveSelection() {
        EmyPrefs.setDiscordEnabled(this, swDiscord.isChecked)
        EmyPrefs.setRobloxEnabled(this, swRoblox.isChecked)
        EmyPrefs.setBrowsersEnabled(this, swBrowsers.isChecked)
        if (EmyState.running) launchVpnService()
        refreshUi()
    }

    private fun showMissingApps() {
        val missing = "Telefonunda yüklü değil"
        txtDiscordSub.text = if (EmyVpnService.anyInstalled(this, EmyVpnService.DISCORD_PKGS)) "Mesaj, resim, sesli sohbet" else missing
        txtRobloxSub.text = if (EmyVpnService.anyInstalled(this, EmyVpnService.ROBLOX_PKGS)) "Giriş, menüler, oyuna katılma" else missing
        txtBrowsersSub.text = if (EmyVpnService.browserPkgs(this).isNotEmpty()) "Discord ve Roblox siteleri" else "Telefonunda tarayıcı bulunamadı"
    }

    // ---------------- açılış ve bildirim paneli ----------------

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
        findViewById<View>(R.id.rowAutoStart).setOnClickListener { swAutoStart.toggle() }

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

    // ---------------- güncelleme ----------------

    private fun setupUpdates() {
        btnUpdate = findViewById(R.id.btnUpdate)
        btnUpdate.setOnClickListener { UpdateCheck.available(this)?.let { openDownload(it) } }

        val sw = findViewById<MaterialSwitch>(R.id.swUpdateNotice)
        sw.isChecked = EmyPrefs.isUpdateNotice(this)
        sw.setOnCheckedChangeListener { _, checked ->
            EmyPrefs.setUpdateNotice(this, checked)
            if (checked) askNotifications()
        }
        findViewById<View>(R.id.rowUpdateNotice).setOnClickListener { sw.toggle() }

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

    // ---------------- siteler ----------------

    private fun setupSites() {
        edtSite = findViewById(R.id.edtSite)
        txtSiteError = findViewById(R.id.txtSiteError)
        txtNoSites = findViewById(R.id.txtNoSites)
        listSites = findViewById(R.id.listSites)
        btnShareSites = findViewById(R.id.btnShareSites)

        findViewById<MaterialButton>(R.id.btnAddSite).setOnClickListener { addSite() }
        edtSite.setOnEditorActionListener { _, actionId, _ ->
            if (actionId == EditorInfo.IME_ACTION_DONE) { addSite(); true } else false
        }
        findViewById<MaterialButton>(R.id.btnImportSites).setOnClickListener { askSiteCode() }
        btnShareSites.setOnClickListener { shareSites() }
        renderSites()
    }

    private fun addSite() {
        val name = SiteList.clean(edtSite.text.toString())
        val sites = EmyPrefs.getSites(this)
        val known = sites.firstOrNull { it.name == name }
        val service = SiteList.builtInOf(name)
        val error = when {
            name.isEmpty() -> "Bir site adı yaz. Örnek: ornek.com"
            !SiteList.isWellFormed(name) -> "Geçerli bir site adı değil. Örnek: ornek.com"
            service != null -> "$name eklenemez, $service ile birlikte hazır geliyor. Tarayıcıda açmak için Durum sayfasında Tarayıcılar'ı aç."
            known != null && known.on -> "$name zaten listende."
            known == null && sites.size >= SiteList.MAX_SITES -> "En fazla ${SiteList.MAX_SITES} site ekleyebilirsin. Önce birini sil."
            else -> null
        }
        txtSiteError.text = error ?: ""
        txtSiteError.visibility = if (error != null) View.VISIBLE else View.GONE
        if (error != null) return

        edtSite.setText("")
        saveSites(if (known != null) switchSite(sites, name, true) else sites + SiteEntry(name, true))
        renderSites()
        toastAdded("$name eklendi.")
    }

    private fun toastAdded(done: String) {
        val msg = when {
            EmyVpnService.browserPkgs(this).isEmpty() -> "$done Ama telefonunda tarayıcı bulunamadı."
            EmyState.running -> done
            else -> "$done Açmak için Durum sayfasında Başlat'a dokun."
        }
        Toast.makeText(this, msg, Toast.LENGTH_SHORT).show()
    }

    private fun switchSite(sites: List<SiteEntry>, name: String, on: Boolean): List<SiteEntry> =
        sites.map { if (it.name == name) it.copy(on = on) else it }

    private fun saveSites(sites: List<SiteEntry>) {
        val before = EmyPrefs.getSites(this).filter { it.on }
        EmyPrefs.setSites(this, sites)
        btnShareSites.isEnabled = sites.any { it.on }
        // Kapalı bir siteyi silmek bağlantıyı değiştirmez, boşuna yeniden başlatma.
        if (EmyState.running && before != sites.filter { it.on }) launchVpnService()
        refreshUi()
    }

    private fun renderSites() {
        val sites = EmyPrefs.getSites(this)
        btnShareSites.isEnabled = sites.any { it.on }
        txtNoSites.visibility = if (sites.isEmpty()) View.VISIBLE else View.GONE
        listSites.removeAllViews()
        for (site in sites) {
            val row = layoutInflater.inflate(R.layout.item_site, listSites, false)
            val sw = row.findViewById<MaterialSwitch>(R.id.swSite)
            sw.text = site.name
            sw.isChecked = site.on
            sw.setOnCheckedChangeListener { _, checked ->
                saveSites(switchSite(EmyPrefs.getSites(this), site.name, checked))
            }
            val remove = row.findViewById<MaterialButton>(R.id.btnRemoveSite)
            remove.contentDescription = "${site.name} sitesini sil"
            remove.setOnClickListener {
                saveSites(EmyPrefs.getSites(this).filter { it.name != site.name })
                renderSites()
            }
            listSites.addView(row)
        }
    }

    private fun shareSites() {
        val names = EmyPrefs.getSites(this).filter { it.on }.map { it.name }
        if (names.isEmpty()) return
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, SiteList.encode(names))
        runCatching { startActivity(Intent.createChooser(send, "Listemi paylaş")) }
            .onFailure { Toast.makeText(this, "Paylaşım ekranı açılamadı.", Toast.LENGTH_LONG).show() }
    }

    private fun askSiteCode() {
        val input = EditText(this).apply {
            hint = "EMY1-..."
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            maxLines = 5
        }
        val pad = (20 * resources.displayMetrics.density).toInt()
        val box = FrameLayout(this).apply {
            setPadding(pad, 0, pad, 0)
            addView(input)
        }
        MaterialAlertDialogBuilder(this)
            .setTitle("Kodla ekle")
            .setMessage("Sana gönderilen kodu yapıştır. Eklemeden önce siteleri göreceksin.")
            .setView(box)
            .setPositiveButton("Devam") { _, _ -> previewSiteCode(input.text.toString()) }
            .setNegativeButton("Vazgeç", null)
            .show()
    }

    private fun previewSiteCode(text: String) {
        val names = SiteList.decode(text)
        if (names == null) {
            showProblem("Kod okunamadı. Eksik kopyalanmış olabilir, tamamını yeniden kopyala.")
            return
        }
        askAddSites("Koddaki siteler", names, "Bu kodda eklenebilecek bir site yok.")
    }

    private fun showProblem(text: String) {
        MaterialAlertDialogBuilder(this).setTitle("Eklenemedi").setMessage(text).setPositiveButton("Tamam", null).show()
    }

    /** Listede açık olmayanları gösterir, onaylanınca hepsini birden ekler. Kapalı duranlar yeniden açılır. */
    private fun askAddSites(title: String, names: List<String>, emptyText: String) {
        val sites = EmyPrefs.getSites(this)
        val wanted = names.filter { SiteList.isAddable(it) }.distinct()
        val fresh = wanted.filter { n -> sites.none { it.name == n } }
        val reopen = wanted.filter { n -> sites.any { it.name == n && !it.on } }
        val room = SiteList.MAX_SITES - sites.size
        val problem = when {
            wanted.isEmpty() -> emptyText
            fresh.isEmpty() && reopen.isEmpty() -> "Bu sitelerin hepsi zaten listende ve açık."
            fresh.size > room -> "${fresh.size} yeni site var, listende $room yer kaldı. En fazla ${SiteList.MAX_SITES} site ekleyebilirsin."
            else -> null
        }
        if (problem != null) {
            showProblem(problem)
            return
        }
        val count = fresh.size + reopen.size
        MaterialAlertDialogBuilder(this)
            .setTitle("$title: $count adres eklensin mi?")
            .setMessage((fresh + reopen).joinToString("\n"))
            .setPositiveButton("Ekle") { _, _ ->
                val now = EmyPrefs.getSites(this)
                val merged = now.map { if (it.name in reopen) it.copy(on = true) else it } +
                    fresh.filter { n -> now.none { it.name == n } }.map { SiteEntry(it, true) }
                saveSites(merged.take(SiteList.MAX_SITES))
                renderSites()
                toastAdded("$count adres eklendi.")
            }
            .setNegativeButton("Vazgeç", null)
            .show()
    }

    private fun setupPacks() {
        val list = findViewById<LinearLayout>(R.id.listPacks)
        list.removeAllViews()
        for (pack in SiteList.PACKS) {
            val row = layoutInflater.inflate(R.layout.item_pack, list, false)
            row.findViewById<TextView>(R.id.txtPackName).text = pack.name
            row.findViewById<TextView>(R.id.txtPackSub).text = "${pack.sites.size} adres"
            val add = row.findViewById<MaterialButton>(R.id.btnPackAdd)
            add.contentDescription = "${pack.name} paketini ekle"
            add.setOnClickListener { askAddSites(pack.name, pack.sites, "Bu pakette eklenebilecek bir adres yok.") }
            list.addView(row)
        }
    }

    // ---------------- yöntem ve DNS ----------------

    private fun setupModes() {
        val cur = EmyPrefs.getMode(this)
        val primary = ContextCompat.getColor(this, R.color.text_primary)
        val muted = ContextCompat.getColor(this, R.color.text_muted)
        val pad = (6 * resources.displayMetrics.density).toInt()
        rgModes.removeAllViews()
        for ((key, title, desc) in DpiEngine.STRATEGY_INFO) {
            val label = SpannableString("$title\n$desc")
            label.setSpan(ForegroundColorSpan(muted), title.length, label.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            label.setSpan(RelativeSizeSpan(0.86f), title.length, label.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            val rb = RadioButton(this).apply {
                text = label
                setTextColor(primary)
                buttonTintList = ColorStateList.valueOf(primary)
                textSize = 15f
                setPadding(pad * 2, pad * 2, pad, pad * 2)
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

    // ---------------- durum ----------------

    // Çalışırken düğmenin çevresinde yavaş bir halka. Telefonda hareketler kapalıysa oynamaz.
    private fun startPulse() {
        if (pulse != null || !ValueAnimator.areAnimatorsEnabled()) return
        pulse = ObjectAnimator.ofPropertyValuesHolder(
            orbPulse,
            PropertyValuesHolder.ofFloat(View.SCALE_X, 1f, 1.22f),
            PropertyValuesHolder.ofFloat(View.SCALE_Y, 1f, 1.22f),
            PropertyValuesHolder.ofFloat(View.ALPHA, 0.45f, 0f)
        ).apply {
            duration = 2600
            repeatCount = ValueAnimator.INFINITE
            start()
        }
    }

    private fun stopPulse() {
        pulse?.cancel()
        pulse = null
        orbPulse.alpha = 0f
    }

    private fun selectionText(): String {
        val sites = EmyPrefs.getSites(this).count { it.on }
        val parts = ArrayList<String>()
        if (swDiscord.isChecked) parts.add("Discord")
        if (swRoblox.isChecked) parts.add("Roblox")
        if (swAll.isChecked) parts.add("tarayıcıdaki tüm siteler")
        else if (sites > 0) parts.add("$sites site")
        return when (parts.size) {
            0 -> if (swBrowsers.isChecked) "Tarayıcılar" else ""
            1 -> parts[0]
            else -> parts.dropLast(1).joinToString(", ") + " ve " + parts.last()
        }
    }

    private fun refreshUi() {
        val on = EmyState.running
        val error = EmyState.lastError
        txtStatusTitle.text = if (on) "Çalışıyor" else if (error != null) "Başlatılamadı" else "Kapalı"
        val what = selectionText()
        txtStatusSub.text = when {
            on && what.isNotEmpty() -> "$what için çalışıyor. Bu ekrandan çıkabilirsin."
            on -> "Çalışıyor. Bu ekrandan çıkabilirsin."
            error != null -> error
            else -> "Başlat'a dokun. Yalnızca seçtiklerin EMYDPI'den geçer."
        }
        btnToggleVpn.isActivated = on
        orbRing.isActivated = on
        btnToggleVpn.contentDescription = if (on) "Durdur" else "Başlat"
        txtToggleLabel.text = if (on) "Durdur" else "Başlat"
        if (on) startPulse() else stopPulse()

        val update = UpdateCheck.available(this)
        btnUpdate.visibility = if (update != null) View.VISIBLE else View.GONE
        if (update != null) btnUpdate.text = "${update.name} sürümünü indir"

        val mode = EmyPrefs.getMode(this)
        txtModeFact.text = if (mode == "auto") "Otomatik (${EmyPrefs.getLearned(this)})" else "$mode (elle)"
        txtDnsFact.text = EmyState.activeDnsName

        val sites = EmyPrefs.getSites(this).count { it.on }
        txtSitesSub.text = if (sites > 0) "$sites site açık" else "Kendi siteni ekle"
        refreshEvents()
    }

    // Ana sayfada son dört kayıt, kısaltılmış. Tamamı Günlük sayfasında.
    private fun refreshEvents() {
        val last = EmyLog.snapshot().takeLast(4)
        txtLastFact.text = if (last.isEmpty()) "Henüz kayıt yok." else last.joinToString("\n") { e ->
            val text = e.line.removePrefix("[+] ").removePrefix("[!] ").removePrefix("[i] ").substringBefore(" · ")
            "${e.time.take(5)}  ${if (text.length > 44) text.take(43) + "…" else text}"
        }
    }

    private fun refreshLog() {
        val all = EmyLog.snapshot()
        val shown = if (logOnlyBad) all.filter { it.isBad } else all
        txtLogOutput.text = if (shown.isEmpty()) {
            if (logOnlyBad) "Kayıtlarda sorun yok." else "EMYDPI çalıştıkça bağlantılar burada görünür."
        } else {
            shown.joinToString("\n") { "${it.time} ${it.line}" }
        }
        scrollLog.post { scrollLog.fullScroll(View.FOCUS_DOWN) }
        refreshEvents()
    }

    // ---------------- testler ----------------

    private fun reportHeader(title: String): StringBuilder {
        val sb = StringBuilder()
        val dateStr = SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.US).format(Date())
        sb.append("EMYDPI ${EmyState.VERSION} (Android) $title\n")
        sb.append("Tarih: $dateStr\n")
        sb.append("Android: ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})\n")
        sb.append("Telefon: ${Build.MANUFACTURER} ${Build.MODEL}\n")
        sb.append("Yöntem ayarı: ${EmyPrefs.getMode(this)}\n\n")
        return sb
    }

    private fun setTesting(on: Boolean) {
        testing = on
        btnRunTest.isEnabled = !on
        btnPing.isEnabled = !on
        btnCopyReport.isEnabled = !on && lastReport.isNotEmpty()
        btnIssue.isEnabled = !on && lastReport.isNotEmpty()
    }

    private fun showLine(sb: StringBuilder, line: String) {
        sb.append(line).append('\n')
        runOnUiThread {
            txtTestOutput.text = sb.toString()
            scrollTest.post { scrollTest.fullScroll(View.FOCUS_DOWN) }
        }
    }

    private fun finishTest(sb: StringBuilder) {
        lastReport = sb.toString()
        runOnUiThread {
            txtTestOutput.text = lastReport
            setTesting(false)
            refreshUi()
        }
    }

    private fun runLineTest() {
        if (testing) return
        setTesting(true)
        txtTestOutput.text = "Test başlıyor. Bir dakika kadar sürebilir.\n"
        val sb = reportHeader("bağlantı raporu")

        Thread {
            DpiEngine.diagnose(applicationContext) { line -> showLine(sb, line) }
            val badLogs = EmyLog.snapshot().filter { it.isBad }.takeLast(10)
            if (badLogs.isNotEmpty()) {
                sb.append("\n# Son sorunlar\n")
                badLogs.forEach { sb.append("${it.time} ${it.line}\n") }
            }
            finishTest(sb)
        }.start()
    }

    private fun runPingTest() {
        if (testing) return
        setTesting(true)
        txtTestOutput.text = "Ölçülüyor. Birkaç saniye sürer.\n"
        val sb = reportHeader("ping raporu")

        Thread {
            PingTest.run { line -> showLine(sb, line) }
            finishTest(sb)
        }.start()
    }

    private fun copyClipboard(label: String, text: String) {
        val cm = getSystemService(ClipboardManager::class.java) ?: return
        cm.setPrimaryClip(ClipData.newPlainText(label, text))
    }
}
