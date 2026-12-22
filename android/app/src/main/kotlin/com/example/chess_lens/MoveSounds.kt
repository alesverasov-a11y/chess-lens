package com.example.chess_lens

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import java.io.File

class MoveSounds(private val context: Context) {
    private val pool: SoundPool = SoundPool.Builder()
        .setMaxStreams(6)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
        )
        .build()
    private val ids = HashMap<String, Int>()
    private val handler = Handler(Looper.getMainLooper())

    @Synchronized
    fun load(assets: List<String>) {
        for (asset in assets) {
            if (ids.containsKey(asset)) continue
            ids[asset] = loadOne(asset)
        }
    }

    private fun loadOne(asset: String): Int {
        val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(asset)
        return try {
            context.assets.openFd(key).use { pool.load(it, 1) }
        } catch (e: Exception) {
            val file = File(context.cacheDir, "sound_" + asset.substringAfterLast('/'))
            context.assets.open(key).use { input -> file.outputStream().use { input.copyTo(it) } }
            pool.load(file.path, 1)
        }
    }

    @Synchronized
    private fun idOf(asset: String): Int = ids[asset] ?: loadOne(asset).also { ids[asset] = it }

    fun play(steps: List<Map<String, Any?>>) {
        handler.removeCallbacksAndMessages(null)
        for (step in steps) {
            val asset = step["asset"] as? String ?: continue
            val delay = (step["delay"] as? Number)?.toLong() ?: 0L
            val volume = (step["volume"] as? Number)?.toFloat() ?: 0.6f
            val rate = ((step["rate"] as? Number)?.toFloat() ?: 1f).coerceIn(0.5f, 2f)
            val id = idOf(asset)
            val action = Runnable { pool.play(id, volume, volume, 1, 0, rate) }
            if (delay <= 0) action.run() else handler.postDelayed(action, delay)
        }
    }

    fun release() {
        handler.removeCallbacksAndMessages(null)
        pool.release()
    }
}
