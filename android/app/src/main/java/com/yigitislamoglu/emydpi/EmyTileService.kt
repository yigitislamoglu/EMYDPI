package com.yigitislamoglu.emydpi

import android.annotation.SuppressLint
import android.content.Intent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/** Bildirim panelindeki EMYDPI düğmesi: tek dokunuşla aç / kapat. */
class EmyTileService : TileService() {

    private val stateListener: () -> Unit = { mainExecutor.execute { render() } }

    override fun onStartListening() {
        super.onStartListening()
        EmyState.addStateListener(stateListener)
        render()
    }

    override fun onStopListening() {
        EmyState.removeStateListener(stateListener)
        super.onStopListening()
    }

    override fun onClick() {
        super.onClick()
        if (EmyState.running) {
            runCatching { startService(Intent(this, EmyVpnService::class.java).setAction(EmyVpnService.ACTION_STOP)) }
        } else if (AutoStart.launch(this)) {
            render("Başlatılıyor")
        } else {
            // İlk kullanımda VPN iznini ancak uygulama ekranı isteyebilir.
            unlockAndRun { openApp() }
        }
    }

    @SuppressLint("StartActivityAndCollapseDeprecated")
    private fun openApp() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startActivityAndCollapse(AutoStart.openAppIntent(this))
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    private fun render(note: String? = null) {
        val tile = qsTile ?: return
        val on = EmyState.running
        tile.state = if (on) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.label = getString(R.string.app_name)
        tile.subtitle = note ?: if (on) "Çalışıyor" else if (EmyState.lastError != null) "Başlatılamadı" else "Kapalı"
        tile.updateTile()
    }
}
