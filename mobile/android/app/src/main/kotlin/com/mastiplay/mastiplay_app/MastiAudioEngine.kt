package com.mastiplay.mastiplay_app

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.AutomaticGainControl
import android.media.audiofx.NoiseSuppressor
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.sin

/**
 * Multi-threaded HD voice engine isolated from media playback audio focus.
 * Muting the mic only silences the voice capture thread and never pauses movie playback.
 */
class MastiAudioEngine(private val context: Context) {
    enum class VoicePreset {
        NORMAL,
        CHIPMUNK,
        DEEP_BASS,
        ROBOT,
        STUDIO
    }

    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val voiceExecutor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "MastiPlay-VoiceDSP-Thread").apply {
            priority = Thread.NORM_PRIORITY
        }
    }

    private val isRunning = AtomicBoolean(false)
    private val isMicMuted = AtomicBoolean(false)
    private val isSpeakerEnabled = AtomicBoolean(true)
    private val noiseCancellationEnabled = AtomicBoolean(true)
    private val activePreset = AtomicReference(VoicePreset.NORMAL)
    @Volatile
    private var currentMicLevel: Double = 0.0

    private var audioRecord: AudioRecord? = null
    private var monitorTrack: AudioTrack? = null
    private var noiseSuppressor: NoiseSuppressor? = null
    private var echoCanceler: AcousticEchoCanceler? = null
    private var autoGain: AutomaticGainControl? = null

    init {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            audioManager.registerAudioDeviceCallback(object : AudioDeviceCallback() {
                override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>?) {
                    applySmartRouting()
                }

                override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>?) {
                    applySmartRouting()
                }
            }, Handler(Looper.getMainLooper()))
        }
    }

    private fun findConnectedExternalOutput(): AudioDeviceInfo? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null
        val devices = audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        val priority = listOf(
            AudioDeviceInfo.TYPE_BLE_HEADSET,
            AudioDeviceInfo.TYPE_BLE_SPEAKER,
            AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
            AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
            AudioDeviceInfo.TYPE_WIRED_HEADSET,
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
            AudioDeviceInfo.TYPE_USB_HEADSET
        )
        for (t in priority) {
            val found = devices.firstOrNull { it.type == t }
            if (found != null) return found
        }
        return null
    }

    private fun applySmartRouting() {
        try {
            val externalOut = findConnectedExternalOutput()
            val needsCommMode = isRunning.get() && !isMicMuted.get()

            if (externalOut != null) {
                // Bluetooth or wired headset is connected: NEVER force speakerphone over Bluetooth!
                @Suppress("DEPRECATION")
                audioManager.isSpeakerphoneOn = false
                if (!needsCommMode) {
                    // Keep MODE_NORMAL so Bluetooth A2DP stereo plays video & music cleanly
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        audioManager.clearCommunicationDevice()
                    }
                    audioManager.mode = AudioManager.MODE_NORMAL
                } else {
                    audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        val commDevs = audioManager.availableCommunicationDevices
                        val btComm = commDevs.firstOrNull {
                            it.type == AudioDeviceInfo.TYPE_BLE_HEADSET ||
                                it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                                it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                                it.type == AudioDeviceInfo.TYPE_USB_HEADSET
                        }
                        if (btComm != null) {
                            audioManager.setCommunicationDevice(btComm)
                        }
                    } else {
                        @Suppress("DEPRECATION")
                        audioManager.isBluetoothScoOn = true
                    }
                }
                return
            }

            // Built-in phone audio (no Bluetooth/headset connected)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                audioManager.clearCommunicationDevice()
            }
            if (!needsCommMode) {
                audioManager.mode = AudioManager.MODE_NORMAL
                @Suppress("DEPRECATION")
                audioManager.isSpeakerphoneOn = isSpeakerEnabled.get()
            } else {
                audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
                audioManager.isMicrophoneMute = false
                val wantSpeaker = isSpeakerEnabled.get()
                @Suppress("DEPRECATION")
                audioManager.isSpeakerphoneOn = wantSpeaker
            }
        } catch (_: Throwable) {}
    }

    fun configureVoiceSession(speakerOn: Boolean) {
        isSpeakerEnabled.set(speakerOn)
        try {
            audioManager.isMicrophoneMute = false
        } catch (_: Throwable) {}
        applySmartRouting()
    }

    fun setMicMuted(muted: Boolean) {
        // Only updates voice capture flag; movie ExoPlayer AudioTrack stays untouched.
        isMicMuted.set(muted)
        applySmartRouting()
    }

    fun setSpeakerEnabled(enabled: Boolean) {
        isSpeakerEnabled.set(enabled)
        applySmartRouting()
    }

    fun setVoiceChanger(presetId: String) {
        val mapped = when (presetId.lowercase()) {
            "chipmunk" -> VoicePreset.CHIPMUNK
            "deep_bass" -> VoicePreset.DEEP_BASS
            "robot" -> VoicePreset.ROBOT
            "studio" -> VoicePreset.STUDIO
            else -> VoicePreset.NORMAL
        }
        activePreset.set(mapped)
    }

    fun setNoiseCancellation(enabled: Boolean) {
        noiseCancellationEnabled.set(enabled)
        noiseSuppressor?.enabled = enabled
        echoCanceler?.enabled = enabled
    }

    fun startDspLoopback(enableLocalMonitor: Boolean = false, roomTitle: String = "MastiPlay Live Room"): Map<String, Any> {
        val hasMicPerm = androidx.core.content.ContextCompat.checkSelfPermission(
            context,
            android.Manifest.permission.RECORD_AUDIO
        ) == android.content.pm.PackageManager.PERMISSION_GRANTED
        if (hasMicPerm) {
            try {
                MastiVoiceForegroundService.start(context, roomTitle)
            } catch (_: Throwable) {}
        }
        if (!hasMicPerm) {
            return statusSnapshot()
        }
        // Always unmute native capture state whenever starting a live seat voice session
        isMicMuted.set(false)
        try {
            audioManager.isMicrophoneMute = false
        } catch (_: Throwable) {}
        if (isRunning.getAndSet(true)) {
            applySmartRouting()
            return statusSnapshot()
        }
        applySmartRouting()
        if (!enableLocalMonitor) {
            // Release exclusivity for flutter_webrtc's 48kHz HD Opus engine so mic never collides.
            return statusSnapshot()
        }

        val sampleRate = 16000
        val minBuf = AudioRecord.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        ).coerceAtLeast(2048)

        voiceExecutor.execute {
            Process.setThreadPriority(Process.THREAD_PRIORITY_AUDIO)
            try {
                val source = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    MediaRecorder.AudioSource.VOICE_COMMUNICATION
                } else {
                    MediaRecorder.AudioSource.MIC
                }

                val record = AudioRecord(
                    source,
                    sampleRate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    minBuf
                )
                audioRecord = record

                val sessionId = record.audioSessionId
                if (NoiseSuppressor.isAvailable()) {
                    noiseSuppressor = NoiseSuppressor.create(sessionId)?.apply {
                        enabled = noiseCancellationEnabled.get()
                    }
                }
                if (AcousticEchoCanceler.isAvailable()) {
                    echoCanceler = AcousticEchoCanceler.create(sessionId)?.apply {
                        enabled = noiseCancellationEnabled.get()
                    }
                }
                if (AutomaticGainControl.isAvailable()) {
                    autoGain = AutomaticGainControl.create(sessionId)?.apply {
                        enabled = true
                    }
                }

                if (enableLocalMonitor) {
                    val attrs = AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                    val format = AudioFormat.Builder()
                        .setSampleRate(sampleRate)
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build()
                    monitorTrack = AudioTrack(
                        attrs,
                        format,
                        minBuf,
                        AudioTrack.MODE_STREAM,
                        AudioManager.AUDIO_SESSION_ID_GENERATE
                    ).apply { play() }
                }

                val pcm = ShortArray(minBuf / 2)
                val outPcm = ShortArray(pcm.size)
                var phase = 0.0
                val delayBuffer = ShortArray(1024)
                var delayCursor = 0

                record.startRecording()
                while (isRunning.get()) {
                    if (isMicMuted.get()) {
                        currentMicLevel = 0.0
                        Thread.sleep(80)
                        continue
                    }
                    val read = record.read(pcm, 0, pcm.size)
                    if (read < 0) {
                        break
                    }
                    if (read == 0) {
                        Thread.sleep(20)
                        continue
                    }

                    var sumSq = 0.0
                    for (i in 0 until read) {
                        val s = pcm[i].toDouble()
                        sumSq += s * s
                    }
                    val rms = kotlin.math.sqrt(sumSq / read.coerceAtLeast(1)) / 6500.0
                    currentMicLevel = rms.coerceIn(0.0, 1.0)
                    phase = applyVoicePreset(
                        input = pcm,
                        output = outPcm,
                        length = read,
                        preset = activePreset.get(),
                        sampleRate = sampleRate,
                        phase = phase,
                        delayBuffer = delayBuffer,
                        delayCursorRef = intArrayOf(delayCursor)
                    )
                    delayCursor = (delayCursor + read) % delayBuffer.size

                    if (enableLocalMonitor) {
                        monitorTrack?.write(outPcm, 0, read)
                    }
                }
            } catch (_: SecurityException) {
                isRunning.set(false)
            } catch (_: Throwable) {
                isRunning.set(false)
            } finally {
                releaseAudioResources()
            }
        }
        return statusSnapshot()
    }

    fun stopDspLoopback() {
        isRunning.set(false)
        currentMicLevel = 0.0
        releaseAudioResources()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                audioManager.clearCommunicationDevice()
            } catch (_: Throwable) {}
        }
        audioManager.mode = AudioManager.MODE_NORMAL
        try {
            MastiVoiceForegroundService.stop(context)
        } catch (_: Throwable) {}
    }

    private fun applyVoicePreset(
        input: ShortArray,
        output: ShortArray,
        length: Int,
        preset: VoicePreset,
        sampleRate: Int,
        phase: Double,
        delayBuffer: ShortArray,
        delayCursorRef: IntArray
    ): Double {
        var nextPhase = phase
        when (preset) {
            VoicePreset.NORMAL -> System.arraycopy(input, 0, output, 0, length)
            VoicePreset.CHIPMUNK -> {
                // Simple time-domain pitch-up resampling
                val step = 1.45
                for (i in 0 until length) {
                    val srcIdx = ((i * step).toInt()).coerceAtMost(length - 1)
                    output[i] = input[srcIdx]
                }
            }
            VoicePreset.DEEP_BASS -> {
                val step = 0.72
                for (i in 0 until length) {
                    val srcIdx = ((i * step).toInt()).coerceAtMost(length - 1)
                    val boosted = (input[srcIdx] * 1.15).toInt().coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt())
                    output[i] = boosted.toShort()
                }
            }
            VoicePreset.ROBOT -> {
                val modFreq = 55.0
                val phaseStep = 2.0 * Math.PI * modFreq / sampleRate
                for (i in 0 until length) {
                    val carrier = sin(nextPhase)
                    nextPhase += phaseStep
                    val modulated = (input[i] * carrier).toInt().coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt())
                    output[i] = modulated.toShort()
                }
            }
            VoicePreset.STUDIO -> {
                var cursor = delayCursorRef[0]
                for (i in 0 until length) {
                    val delayed = delayBuffer[cursor]
                    val mixed = (input[i] * 0.75 + delayed * 0.4).toInt().coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt())
                    output[i] = mixed.toShort()
                    delayBuffer[cursor] = output[i]
                    cursor = (cursor + 1) % delayBuffer.size
                }
            }
        }
        return nextPhase
    }

    private fun releaseAudioResources() {
        try {
            noiseSuppressor?.release()
            echoCanceler?.release()
            autoGain?.release()
            audioRecord?.stop()
            audioRecord?.release()
            monitorTrack?.stop()
            monitorTrack?.release()
        } catch (_: Throwable) {
        } finally {
            noiseSuppressor = null
            echoCanceler = null
            autoGain = null
            audioRecord = null
            monitorTrack = null
        }
    }

    fun statusSnapshot(): Map<String, Any> = mapOf(
        "running" to isRunning.get(),
        "micMuted" to isMicMuted.get(),
        "micLevel" to currentMicLevel,
        "speakerEnabled" to isSpeakerEnabled.get(),
        "noiseCancellation" to noiseCancellationEnabled.get(),
        "noiseSuppressorSupported" to NoiseSuppressor.isAvailable(),
        "echoCancelerSupported" to AcousticEchoCanceler.isAvailable(),
        "voiceChanger" to activePreset.get().name.lowercase(),
        "mediaAudioIsolated" to true
    )
}
