package com.xhx.tubesavely

import android.content.Context
import android.net.ConnectivityManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(MethodPlugin())
        flutterEngine.plugins.add(FlutterAppUpgradePlugin())

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.xhx.tubesavely/system_proxy"
        ).setMethodCallHandler { call, result ->
            if (call.method == "getSystemProxy") {
                result.success(resolveSystemProxy())
            } else {
                result.notImplemented()
            }
        }
    }

    private fun resolveSystemProxy(): String? {
        try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            val proxyInfo = cm?.defaultProxy
            val host = proxyInfo?.host
            val port = proxyInfo?.port ?: -1
            if (!host.isNullOrBlank() && port > 0) {
                return "$host:$port"
            }
        } catch (_: Exception) {
        }
        val sysHost = System.getProperty("http.proxyHost")
        val sysPort = System.getProperty("http.proxyPort")?.toIntOrNull() ?: -1
        if (!sysHost.isNullOrBlank() && sysPort > 0) {
            return "$sysHost:$sysPort"
        }
        return null
    }
}
