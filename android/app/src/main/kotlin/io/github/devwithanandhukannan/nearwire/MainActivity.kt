package io.github.devwithanandhukannan.nearwire

import android.content.Context
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private var multicast: WifiManager.MulticastLock? = null

    /** Files shared to the app that Dart has not collected yet. */
    private var shared = listOf<Uri>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) {
            File(cacheDir, "shared").deleteRecursively()
            collect(intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        collect(intent)
    }

    @Suppress("DEPRECATION")
    private fun collect(intent: Intent) {
        val uris = when (intent.action) {
            Intent.ACTION_SEND -> listOfNotNull(intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))
            Intent.ACTION_SEND_MULTIPLE ->
                intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM).orEmpty()
            else -> return
        }
        // Only another app's content. A file path, or our own provider, could
        // point at this app's private files, such as its identity key.
        shared = uris.filter {
            it.scheme == "content" && it.authority?.startsWith(packageName) != true
        }
    }

    /** Copies one shared item into the cache, where the engine can read it. */
    private fun copy(uri: Uri, folder: File): String? = runCatching {
        var name = contentResolver
            .query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
            ?: uri.lastPathSegment
            ?: "file"
        name = File(name).name.takeUnless { it.isEmpty() || it == "." || it == ".." } ?: "file"
        var target = File(folder, name)
        var n = 1
        while (target.exists()) target = File(folder, "${n++}-$name")
        contentResolver.openInputStream(uri)!!.use { input ->
            target.outputStream().use { input.copyTo(it) }
        }
        target.path
    }.getOrNull()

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
                if (call.method == "shared") {
                    val uris = shared
                    shared = emptyList()
                    val folder = File(cacheDir, "shared/${System.currentTimeMillis()}")
                    thread {
                        if (uris.isNotEmpty()) folder.mkdirs()
                        val paths = uris.mapNotNull { copy(it, folder) }
                        runOnUiThread { result.success(paths) }
                    }
                    return@setMethodCallHandler
                }
                if (call.method != "start") return@setMethodCallHandler result.notImplemented()
                // Android drops the packets used to find devices without this.
                if (multicast == null) {
                    val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                    multicast = wifi.createMulticastLock("nearwire").apply { acquire() }
                }
                // The name the owner gave the phone, which others will recognise.
                val own = Settings.Global.getString(contentResolver, "device_name")
                result.success(own?.takeIf { it.isNotBlank() } ?: Build.MODEL)
            }
    }

    override fun onDestroy() {
        multicast?.release()
        super.onDestroy()
    }
}
