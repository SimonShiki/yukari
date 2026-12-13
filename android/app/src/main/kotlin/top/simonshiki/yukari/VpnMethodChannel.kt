package top.simonshiki.yukari

import android.app.Activity
import android.content.Intent
import android.net.VpnService
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class VpnMethodChannel(
    private val activity: FlutterActivity,
    private val channel: MethodChannel? = null,
) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "top.simonshiki.yukari/vpn"
        const val VPN_PERMISSION_REQUEST = 1001
    }

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingStartResult: MethodChannel.Result? = null

    /**
     * The failure that arrived before its start result existed. The service can
     * fail while the start call is still on the stack, and a start that is
     * never answered hangs in Dart.
     */
    private var startFailure: String? = null

    init {
        YukariVpnService.onTunFdReady = { fd ->
            activity.runOnUiThread {
                pendingStartResult?.success(mapOf("fd" to fd))
                pendingStartResult = null
            }
        }
        YukariVpnService.onTunFailed = { message ->
            activity.runOnUiThread {
                val pending = pendingStartResult
                pendingStartResult = null
                if (pending != null) {
                    pending.error("vpn_start_failed", message, null)
                } else {
                    startFailure = message
                }
            }
        }
        YukariVpnService.onVpnRevoked = {
            activity.runOnUiThread {
                failPendingStart("vpn_revoked", "VPN permission was revoked")
                channel?.invokeMethod("onRevoked", null)
            }
        }
    }

    private fun failPendingStart(code: String, message: String) {
        val pending = pendingStartResult ?: return
        pendingStartResult = null
        pending.error(code, message, null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "requestVpnPermission" -> {
                val intent = VpnService.prepare(activity)
                if (intent != null) {
                    activity.startActivityForResult(intent, VPN_PERMISSION_REQUEST)
                    pendingPermissionResult = result
                } else {
                    result.success(true)
                }
            }
            "hasVpnPermission" -> result.success(VpnService.prepare(activity) == null)
            "startVpn" -> {
                failPendingStart("vpn_cancelled", "Superseded by a new VPN start request")
                val intent = Intent(activity, YukariVpnService::class.java).apply {
                    putExtra(YukariVpnService.EXTRA_NETWORK_NAME, call.argument<String>("networkName"))
                    @Suppress("UNCHECKED_CAST")
                    val addressesList = call.argument<List<String>>("addresses")
                    putExtra(YukariVpnService.EXTRA_ADDRESSES, addressesList?.toTypedArray())
                    putExtra(YukariVpnService.EXTRA_MTU, call.argument<Int>("mtu"))
                    @Suppress("UNCHECKED_CAST")
                    val routesList = call.argument<List<String>>("routes")
                    putExtra(YukariVpnService.EXTRA_ROUTES, routesList?.toTypedArray())
                    putExtra(YukariVpnService.EXTRA_DNS, call.argument<String>("dns"))
                    putExtra(
                        YukariVpnService.EXTRA_APP_PROXY_MODE,
                        call.argument<String>("appProxyMode") ?: "all",
                    )
                    @Suppress("UNCHECKED_CAST")
                    val appProxyPackages = call.argument<List<String>>("appProxyPackages")
                    putExtra(
                        YukariVpnService.EXTRA_APP_PROXY_PACKAGES,
                        appProxyPackages?.toTypedArray(),
                    )
                }

                startFailure = null
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        activity.startForegroundService(intent)
                    } else {
                        activity.startService(intent)
                    }
                } catch (error: Exception) {
                    // Android 12+ refuses a foreground service start from the
                    // background; the caller reports it instead of waiting.
                    result.error(
                        "vpn_start_failed",
                        error.message ?: "Could not start the VPN service",
                        null,
                    )
                    return
                }

                pendingStartResult = result
                // The service may have failed while the start call was on the
                // stack, before its result existed: answer that caller now.
                val failure = startFailure
                if (failure != null) {
                    startFailure = null
                    pendingStartResult = null
                    result.error("vpn_start_failed", failure, null)
                }
            }
            "stopVpn" -> {
                failPendingStart("vpn_stopped", "VPN stopped before start completed")
                startFailure = null
                YukariVpnService.instance?.stopVpn()
                activity.stopService(Intent(activity, YukariVpnService::class.java))
                result.success(null)
            }
            "isVpnActive" -> {
                result.success(YukariVpnService.instance != null)
            }
            else -> result.notImplemented()
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int) {
        if (requestCode == VPN_PERMISSION_REQUEST) {
            pendingPermissionResult?.success(resultCode == Activity.RESULT_OK)
            pendingPermissionResult = null
        }
    }

    fun detach() {
        YukariVpnService.onTunFdReady = null
        YukariVpnService.onTunFailed = null
        YukariVpnService.onVpnRevoked = null
        pendingPermissionResult?.success(false)
        pendingPermissionResult = null
        failPendingStart("vpn_detached", "Activity detached before VPN start completed")
        startFailure = null
    }
}
