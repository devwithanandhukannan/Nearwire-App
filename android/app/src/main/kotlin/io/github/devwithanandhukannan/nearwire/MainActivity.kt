package io.github.devwithanandhukannan.nearwire

import android.content.Context
import android.media.MediaScannerConnection
import android.net.wifi.WifiManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var multicast: WifiManager.MulticastLock? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nearwire/device")
            .setMethodCallHandler { call, result ->
                if (call.method == "scan") {
                    // Without this, other apps do not list a newly saved file.
                    val path = call.arguments as String
                    MediaScannerConnection.scanFile(applicationContext, arrayOf(path), null, null)
                    return@setMethodCallHandler result.success(null)
                }
                if (call.method != "start") return@setMethodCallHandler result.notImplemented()
                // Android drops the packets used to find devices without this.
                if (multicast == null) {
                    val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                    multicast = wifi.createMulticastLock("nearwire").apply { acquire() }
                }
                result.success(Build.MODEL)
            }
    }

    override fun onDestroy() {
        multicast?.release()
        super.onDestroy()
    }
}
