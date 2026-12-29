package top.simonshiki.yukari

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Handles the running-network notification's Stop button inside an unexported
 * receiver so external apps cannot trigger it through the exported
 * [MainActivity].
 */
class SystemUiActionReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_STOP = "top.simonshiki.yukari.action.STOP"
    }

    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != ACTION_STOP) return
        if (SystemUiChannel.dispatch("stop", SystemUiChannel.SOURCE_INTENT)) return
        YukariVpnService.instance?.stopVpn()
        YukariNotifications.clear(context)
        if (TileStateStore.write(context, false, context.getString(R.string.tile_label))) {
            TileStateStore.requestUpdate(context)
        }
    }
}
