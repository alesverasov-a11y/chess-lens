package com.example.chess_lens

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.system.Os
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.InputStream

class MainActivity : FlutterActivity() {
    private var memNet: ParcelFileDescriptor? = null
    private var sharedText: String? = null
    private var shareChannel: MethodChannel? = null
    private var askedNotifications = false
    private var moveSounds: MoveSounds? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val fromHistory = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !fromHistory) takeShare(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (takeShare(intent)) shareChannel?.invokeMethod("shared", null)
    }

    private fun takeShare(intent: Intent?): Boolean {
        if (intent?.action != Intent.ACTION_SEND) return false
        val text = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()
        if (text.isNullOrEmpty()) return false
        sharedText = text
        return true
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chess_lens/background").setMethodCallHandler { call, result ->
            when (call.method) {
                "progress" -> {
                    if (Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED &&
                        !askedNotifications
                    ) {
                        askedNotifications = true
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
                    }
                    try {
                        AnalysisService.update(this, call.argument<Int>("done") ?: 0, call.argument<Int>("total") ?: 0)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "stop" -> {
                    AnalysisService.stop(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        val sounds = MoveSounds(applicationContext).also { moveSounds = it }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chess_lens/sound").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "load" -> {
                        sounds.load(call.argument<List<String>>("assets") ?: emptyList())
                        result.success(null)
                    }
                    "play" -> {
                        sounds.play(call.argument<List<Map<String, Any?>>>("steps") ?: emptyList())
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("sound", e.toString(), null)
            }
        }
        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chess_lens/share").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "take") {
                    result.success(sharedText)
                    sharedText = null
                } else {
                    result.notImplemented()
                }
            }
        }
        Thread {
            File(filesDir, "nnue").deleteRecursively()
            cacheDir.listFiles()?.filter { it.name.endsWith(".nnue.part") }?.forEach { it.delete() }
        }.start()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chess_lens/nnue").setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> {
                    val asset = call.argument<String>("asset")!!
                    val name = call.argument<String>("name")!!
                    Thread {
                        try {
                            val path = openNet(asset, name)
                            runOnUiThread { result.success(path) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("nnue", e.toString(), null) }
                        }
                    }.start()
                }
                "release" -> {
                    closeMemNet()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun openAsset(asset: String): InputStream {
        val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(asset)
        return assets.open(key)
    }

    private fun tempNet(name: String) = File(cacheDir, name)

    @Synchronized
    private fun openNet(asset: String, name: String): String {
        File(filesDir, "nnue").deleteRecursively()
        closeMemNet()
        if (Build.VERSION.SDK_INT >= 30) {
            val memPath = try { openMemNet(asset, name) } catch (e: Exception) { null }
            if (memPath != null) return memPath
        }
        val target = tempNet(name)
        val temp = File(cacheDir, "$name.part")
        openAsset(asset).use { input -> temp.outputStream().use { input.copyTo(it, 1 shl 20) } }
        if (!temp.renameTo(target)) throw IllegalStateException("rename failed")
        return target.path
    }

    private fun openMemNet(asset: String, name: String): String? {
        val fd = Os.memfd_create(name, 0)
        val pfd = ParcelFileDescriptor.dup(fd)
        Os.close(fd)
        try {
            val size = openAsset(asset).use { input ->
                FileOutputStream(pfd.fileDescriptor).use { output -> input.copyTo(output, 1 shl 20) }
            }
            val path = "/proc/self/fd/${pfd.fd}"
            val check = File(path)
            val readable = check.inputStream().use { it.read() } >= 0 && check.length() == size
            if (!readable) {
                pfd.close()
                return null
            }
            memNet = pfd
            return path
        } catch (e: Exception) {
            pfd.close()
            return null
        }
    }

    @Synchronized
    private fun closeMemNet() {
        memNet?.close()
        memNet = null
        cacheDir.listFiles()?.filter { it.name.endsWith(".nnue") || it.name.endsWith(".nnue.part") }?.forEach { it.delete() }
    }

    override fun onDestroy() {
        if (isFinishing) AnalysisService.stop(this)
        moveSounds?.release()
        moveSounds = null
        closeMemNet()
        super.onDestroy()
    }
}
