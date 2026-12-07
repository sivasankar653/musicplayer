package com.apex.musicplayer

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.media.audiofx.LoudnessEnhancer
import android.media.audiofx.Virtualizer
import android.media.audiofx.Visualizer
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.widget.Toast
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import kotlin.math.hypot

class MainActivity : AudioServiceActivity() {
    private val EFFECTS_CHANNEL = "com.apex.musicplayer/audio_effects"
    private val VISUALIZER_CHANNEL = "com.apex.musicplayer/visualizer_fft"
    private val MEDIA_PICKER_CHANNEL = "com.apex.musicplayer/media_picker"
    private val TAG_WRITER_CHANNEL = "com.apex.musicplayer/tag_writer"
    private val AUDIO_FOCUS_CHANNEL = "com.apex.musicplayer/audio_focus"
    private val PICK_IMAGE_REQUEST_CODE = 4201
    private val WRITE_TAGS_REQUEST_CODE = 4202
    private var pendingImageResult: MethodChannel.Result? = null
    private var pendingTagWriteItems: List<TagWriteItem>? = null
    private var pendingTagWriteResult: MethodChannel.Result? = null
    private val tagExecutor = Executors.newSingleThreadExecutor()

    private var equalizer: Equalizer? = null
    private var bassBoost: BassBoost? = null
    private var virtualizer: Virtualizer? = null
    private var loudnessEnhancer: LoudnessEnhancer? = null
    private var visualizer: Visualizer? = null

    private var loudnessGainMb: Int = 0
    private var currentSessionId: Int = 0
    private var eventSink: EventChannel.EventSink? = null
    private val mainHandler = Handler(Looper.getMainLooper())



    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 1. Audio Effects MethodChannel (Equalizer, Bass Boost, Virtualizer)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, EFFECTS_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "initEffects" -> {
                    val sessionId = call.argument<Int>("sessionId") ?: 0
                    if (sessionId > 0 && (currentSessionId != sessionId || equalizer == null)) {
                        currentSessionId = sessionId
                        initAudioEffects(sessionId)
                    }
                    result.success(true)
                }
                "initVisualizer" -> {
                    initVisualizer(currentSessionId)
                    result.success(true)
                }
                "setEqualizerEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    try {
                        equalizer?.enabled = enabled
                        bassBoost?.enabled = enabled
                        virtualizer?.enabled = enabled
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("EQ_ERROR", e.message, null)
                    }
                }
                "setBandLevel" -> {
                    val band = call.argument<Int>("band") ?: 0
                    val level = call.argument<Int>("level") ?: 0
                    try {
                        equalizer?.let {
                            if (band in 0 until it.numberOfBands) {
                                it.setBandLevel(band.toShort(), level.toShort())
                            }
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("EQ_ERROR", e.message, null)
                    }
                }
                "setPreset" -> {
                    val presetIndex = call.argument<Int>("preset") ?: 0
                    try {
                        equalizer?.let {
                            if (presetIndex in 0 until it.numberOfPresets) {
                                it.usePreset(presetIndex.toShort())
                            }
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("EQ_ERROR", e.message, null)
                    }
                }
                "setBassBoost" -> {
                    val strength = call.argument<Int>("strength") ?: 0 // 0 - 1000
                    try {
                        bassBoost?.let {
                            if (it.strengthSupported) {
                                it.setStrength(strength.coerceIn(0, 1000).toShort())
                            }
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("BASS_ERROR", e.message, null)
                    }
                }
                "setVirtualizer" -> {
                    val strength = call.argument<Int>("strength") ?: 0 // 0 - 1000
                    try {
                        virtualizer?.let {
                            if (it.strengthSupported) {
                                it.setStrength(strength.coerceIn(0, 1000).toShort())
                            }
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("VIRT_ERROR", e.message, null)
                    }
                }
                "setLoudnessEnhancer" -> {
                    val gainMb = (call.argument<Int>("gainMb") ?: 0).coerceIn(0, 1500)
                    loudnessGainMb = gainMb
                    try {
                        if (loudnessEnhancer == null && currentSessionId > 0) {
                            loudnessEnhancer = LoudnessEnhancer(currentSessionId)
                        }
                        loudnessEnhancer?.let {
                            it.setTargetGain(gainMb)
                            it.enabled = gainMb > 0
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("LOUDNESS_ERROR", e.message, null)
                    }
                }
                "getEqualizerParams" -> {
                    try {
                        equalizer?.let { eq ->
                            val numBands = eq.numberOfBands.toInt()
                            val bandRange = eq.bandLevelRange.map { it.toInt() }
                            val centerFreqs = (0 until numBands).map { eq.getCenterFreq(it.toShort()) }
                            val numPresets = eq.numberOfPresets.toInt()
                            val presets = (0 until numPresets).map { eq.getPresetName(it.toShort()) }

                            result.success(mapOf(
                                "numBands" to numBands,
                                "bandRange" to bandRange,
                                "centerFreqs" to centerFreqs,
                                "presets" to presets
                            ))
                        } ?: result.success(null)
                    } catch (e: Exception) {
                        result.error("EQ_ERROR", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // 2. Real Visualizer EventChannel (FFT Frequency spectrum stream)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, VISUALIZER_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    initVisualizer(currentSessionId)
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                    try {
                        visualizer?.enabled = false
                        visualizer?.release()
                        visualizer = null
                    } catch (e: Exception) {
                        e.printStackTrace()
                    }
                }
            }
        )

        // 3. Native Gallery Image Picker Channel (for Album Art editing)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MEDIA_PICKER_CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "pickImage") {
                if (pendingImageResult != null) {
                    result.error("ALREADY_ACTIVE", "Image picker already open", null)
                    return@setMethodCallHandler
                }
                pendingImageResult = result
                val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                    type = "image/*"
                    addCategory(Intent.CATEGORY_OPENABLE)
                }
                startActivityForResult(Intent.createChooser(intent, "Select Album Art"), PICK_IMAGE_REQUEST_CODE)
            } else {
                result.notImplemented()
            }
        }

        // 4. Native Audio Tag Writer Channel (Direct ID3 / Artwork / Lyrics embedding)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, TAG_WRITER_CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "writeAudioTags") {
                val rawItems = call.argument<List<Map<String, Any?>>>("items") ?: emptyList()
                val items = rawItems.map { m ->
                    TagWriteItem(
                        songId = (m["songId"] as? Number)?.toLong() ?: 0L,
                        filePath = (m["filePath"] as? String) ?: "",
                        title = m["title"] as? String,
                        artist = m["artist"] as? String,
                        album = m["album"] as? String,
                        genre = m["genre"] as? String,
                        year = (m["year"] as? Number)?.toInt(),
                        trackNumber = (m["trackNumber"] as? Number)?.toInt(),
                        artworkPath = m["artworkPath"] as? String,
                        clearArtwork = (m["clearArtwork"] as? Boolean) ?: false,
                        lyrics = m["lyrics"] as? String,
                    )
                }

                if (items.isEmpty()) {
                    result.success(mapOf("success" to true, "updatedCount" to 0, "failedCount" to 0))
                    return@setMethodCallHandler
                }

                val urisToRequest = AudioTagWriter.needsMediaStorePermission(items)
                if (urisToRequest.isNotEmpty() && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    if (pendingTagWriteResult != null) {
                        result.error("BUSY", "Another write request is in progress", null)
                        return@setMethodCallHandler
                    }
                    pendingTagWriteItems = items
                    pendingTagWriteResult = result
                    try {
                        val pi = MediaStore.createWriteRequest(contentResolver, urisToRequest)
                        startIntentSenderForResult(pi.intentSender, WRITE_TAGS_REQUEST_CODE, null, 0, 0, 0)
                    } catch (e: Exception) {
                        pendingTagWriteItems = null
                        pendingTagWriteResult = null
                        result.error("PERMISSION_ERROR", e.message, null)
                    }
                } else {
                    executeTagWrite(items, result)
                }
            } else {
                result.notImplemented()
            }
        }
        // 5. Audio Focus & Call State Channel
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_FOCUS_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "canPlayAudio" -> {
                    val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                    val mode = am?.mode ?: AudioManager.MODE_NORMAL
                    val inCall = mode == AudioManager.MODE_IN_CALL ||
                        mode == AudioManager.MODE_IN_COMMUNICATION ||
                        mode == AudioManager.MODE_RINGTONE
                    result.success(!inCall)
                }
                "showAudioFocusDeniedToast" -> {
                    mainHandler.post {
                        Toast.makeText(applicationContext, "Audio focus denied", Toast.LENGTH_SHORT).show()
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun executeTagWrite(items: List<TagWriteItem>, result: MethodChannel.Result) {
        tagExecutor.execute {
            val (updated, failed) = AudioTagWriter.writeAll(this, items)
            mainHandler.post {
                result.success(
                    mapOf(
                        "success" to (updated > 0 || failed == 0),
                        "updatedCount" to updated,
                        "failedCount" to failed,
                    )
                )
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == PICK_IMAGE_REQUEST_CODE) {
            val result = pendingImageResult
            pendingImageResult = null
            if (result == null) return

            if (resultCode == Activity.RESULT_OK && data?.data != null) {
                try {
                    val bytes = contentResolver.openInputStream(data.data!!)?.use { it.readBytes() }
                    result.success(bytes)
                } catch (e: Exception) {
                    result.error("READ_ERROR", e.message, null)
                }
            } else {
                result.success(null)
            }
        } else if (requestCode == WRITE_TAGS_REQUEST_CODE) {
            val items = pendingTagWriteItems
            val result = pendingTagWriteResult
            pendingTagWriteItems = null
            pendingTagWriteResult = null
            if (items == null || result == null) return

            if (resultCode == Activity.RESULT_OK) {
                executeTagWrite(items, result)
            } else {
                result.success(
                    mapOf(
                        "success" to false,
                        "denied" to true,
                        "updatedCount" to 0,
                        "failedCount" to items.size,
                    )
                )
            }
        }
    }

    private fun initAudioEffects(audioSessionId: Int) {
        releaseEffects()
        try {
            equalizer = Equalizer(0, audioSessionId).apply {
                enabled = true
            }
            bassBoost = BassBoost(0, audioSessionId).apply {
                enabled = true
            }
            virtualizer = Virtualizer(0, audioSessionId).apply {
                enabled = true
            }
            loudnessEnhancer = LoudnessEnhancer(audioSessionId).apply {
                setTargetGain(loudnessGainMb)
                enabled = loudnessGainMb > 0
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }

        initVisualizer(audioSessionId)
    }

    private fun initVisualizer(audioSessionId: Int) {
        try {
            visualizer?.enabled = false
            visualizer?.release()
            visualizer = null
        } catch (e: Exception) {
            e.printStackTrace()
        }

        if (audioSessionId <= 0) {
            return
        }

        try {
            val captureSize = Visualizer.getCaptureSizeRange()[0].coerceAtLeast(128)
            val vis = Visualizer(audioSessionId)
            visualizer = vis.apply {
                this.captureSize = captureSize
                setDataCaptureListener(object : Visualizer.OnDataCaptureListener {
                    override fun onWaveFormDataCapture(vis: Visualizer?, waveform: ByteArray?, samplingRate: Int) {}

                    override fun onFftDataCapture(vis: Visualizer?, fft: ByteArray?, samplingRate: Int) {
                        if (fft == null || eventSink == null) return
                        val n = fft.size / 2
                        val magnitudes = DoubleArray(n.coerceAtMost(32))
                        for (i in magnitudes.indices) {
                            val r = fft[2 * i].toDouble()
                            val im = fft[2 * i + 1].toDouble()
                            val mag = hypot(r, im) / 128.0
                            magnitudes[i] = mag.coerceIn(0.0, 1.0)
                        }

                        mainHandler.post {
                            eventSink?.success(magnitudes.toList())
                        }
                    }
                }, Visualizer.getMaxCaptureRate(), false, true)
                enabled = true
            }
        } catch (t: Throwable) {
            // Android 9+ requires RECORD_AUDIO for Visualizer if system enforces it.
            // When not granted, fail gracefully — Flutter provides smooth procedural visualizer.
            visualizer = null
        }
    }

    private fun releaseEffects() {
        try {
            visualizer?.enabled = false
            visualizer?.release()
            visualizer = null
        } catch (e: Exception) {
            e.printStackTrace()
        }
        try {
            equalizer?.release()
            equalizer = null
        } catch (e: Exception) {
            e.printStackTrace()
        }
        try {
            bassBoost?.release()
            bassBoost = null
        } catch (e: Exception) {
            e.printStackTrace()
        }
        try {
            virtualizer?.release()
            virtualizer = null
        } catch (e: Exception) {
            e.printStackTrace()
        }
        try {
            loudnessEnhancer?.release()
            loudnessEnhancer = null
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    override fun onDestroy() {
        // Only release visualizer which is bound to UI window.
        // DO NOT destroy equalizer/bassBoost/virtualizer so background music stays enhanced.
        try {
            visualizer?.enabled = false
            visualizer?.release()
            visualizer = null
        } catch (e: Exception) {
            e.printStackTrace()
        }
        super.onDestroy()
    }
}
