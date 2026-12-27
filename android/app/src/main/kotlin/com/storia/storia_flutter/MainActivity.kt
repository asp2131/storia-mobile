package com.storia.storia_flutter

import android.media.AudioAttributes
import android.media.SoundPool
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pool: SoundPool? = null
    private var sample = 0
    private var ready = false
    private var requested = false
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Decode the short cue while Flutter is still preparing its first frame.
        try {
            val sounds = SoundPool.Builder()
                .setMaxStreams(1)
                .setAudioAttributes(AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build())
                .build()
            pool = sounds
            sounds.setOnLoadCompleteListener { source, _, status ->
                if (source !== pool) return@setOnLoadCompleteListener
                ready = status == 0
                if (!ready) Log.w("LaunchChime", "Decode failed: $status")
                playWhenReady()
            }
            val key = FlutterInjector.instance().flutterLoader()
                .getLookupKeyForAsset("assets/audio/sfx/loratone_chime_v2.mp3")
            sample = assets.openFd(key).use { sounds.load(it, 1) }
            if (sample == 0) releaseChime()
        } catch (e: Exception) {
            Log.w("LaunchChime", "Could not preload chime", e)
            releaseChime()
        }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "loratone/launch_chime")
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "available" -> result.success(pool != null)
                "play" -> {
                    requested = true
                    playWhenReady()
                    result.success(null)
                }
                "dispose" -> {
                    releaseChime()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun playWhenReady() {
        val sounds = pool ?: return
        if (!requested || !ready) return
        requested = false
        val stream = sounds.play(sample, 1f, 1f, 1, 0, 1f)
        Log.d("LaunchChime", "Playback stream: $stream")
    }

    private fun releaseChime() {
        pool?.release()
        pool = null
        ready = false
        requested = false
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        channel = null
        releaseChime()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
