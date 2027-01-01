package io.github.devwithanandhukannan.nearwire

import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.MediaScannerConnection
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import android.provider.OpenableColumns
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private var multicast: WifiManager.MulticastLock? = null

    private var awake: PowerManager.WakeLock? = null
    private var fastWifi: WifiManager.WifiLock? = null

    /** While bytes move, the screen may sleep but the CPU and Wi-Fi may not. */
    @Suppress("DEPRECATION")
    private fun busy(on: Boolean) {
        if (on && awake == null) {
            val power = getSystemService(Context.POWER_SERVICE) as PowerManager
            awake = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "nearwire:transfer")
                .apply { acquire(60 * 60 * 1000L) }
            val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            fastWifi = wifi.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "nearwire")
                .apply { acquire() }
        } else if (!on) {
            awake?.takeIf { it.isHeld }?.release()
            fastWifi?.takeIf { it.isHeld }?.release()
            awake = null
            fastWifi = null
        }
    }

    @Suppress("DEPRECATION")
    private fun buzz() {
        val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        val pattern = longArrayOf(0, 90, 80, 140)
        vibrator.vibrate(VibrationEffect.createWaveform(pattern, -1))
    }

    /** Hands a received file to whichever app can show it. */
    private fun open(path: String) {
        val file = File(path)
        if (!file.isFile) return
        val uri = FileProvider.getUriForFile(this, "$packageName.files", file)
        val type = MimeTypeMap.getSingleton()
            .getMimeTypeFromExtension(file.extension.lowercase()) ?: "*/*"
        val view = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, type)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        runCatching { startActivity(Intent.createChooser(view, file.name)) }
    }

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
                if (call.method == "open") {
                    open(call.arguments as String)
                    return@setMethodCallHandler result.success(null)
                }
                if (call.method == "buzz") {
                    buzz()
                    return@setMethodCallHandler result.success(null)
                }
                if (call.method == "sound") {
                    runCatching {
                        MediaPlayer().apply {
                            setAudioAttributes(
                                AudioAttributes.Builder()
                                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                                    .build()
                            )
                            setDataSource(call.arguments as String)
                            setOnCompletionListener { it.release() }
                            prepare()
                            start()
                        }
                    }
                    return@setMethodCallHandler result.success(null)
                }
                if (call.method == "busy") {
                    busy(call.arguments as Boolean)
                    return@setMethodCallHandler result.success(null)
                }
                if (call.method == "background") {
                    val service = Intent(this, NearWireService::class.java)
                    // Refused if the app is not on screen; it is tried again at
                    // the next start.
                    runCatching {
                        if (call.arguments as Boolean) startForegroundService(service)
                        else stopService(service)
                    }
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
        busy(false)
        // The receiver lives in this activity's engine.
        stopService(Intent(this, NearWireService::class.java))
        multicast?.release()
        super.onDestroy()
    }
}
