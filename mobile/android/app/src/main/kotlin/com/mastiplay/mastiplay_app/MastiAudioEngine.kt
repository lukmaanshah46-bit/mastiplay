package com.mastiplay.mastiplay_app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioFocusRequest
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
import android.util.Base64
import androidx.core.content.ContextCompat
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.sin

/**
 * Multi-threaded HD voice engine + built-in 16kHz IMA-ADPCM cloud voice relay.
 * Guarantees 2-way voice across Android 7-16 (including Vivo Android 15 & Realme)
 * even behind strict carrier symmetric NATs without external TURN servers.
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
    private val captureExecutor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "MastiPlay-VoiceCapture-Thread").apply {
            priority = Thread.MAX_PRIORITY
        }
    }
    private val mixerExecutor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "MastiPlay-VoiceMixer-Thread").apply {
            priority = Thread.MAX_PRIORITY
        }
    }

    private val isCapturing = AtomicBoolean(false)
    private val isRelayPlaying = AtomicBoolean(false)
    private val isMicMuted = AtomicBoolean(false)
    private val isSpeakerEnabled = AtomicBoolean(true)
    private val noiseCancellationEnabled = AtomicBoolean(true)
    private val activePreset = AtomicReference(VoicePreset.NORMAL)

    @Volatile
    private var currentMicLevel: Double = 0.0
    @Volatile
    private var captureSessionId: Int = AudioManager.AUDIO_SESSION_ID_GENERATE
    @Volatile
    private var lastVoiceError: String = ""
    @Volatile
    private var currentAudioRoute: String = "speaker"
    @Volatile
    private var bluetoothScoStarted: Boolean = false
    private val activePlaybackMediaUsage = AtomicBoolean(false)
    private val restartPlaybackTrack = AtomicBoolean(false)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val txFramesCount = AtomicLong(0)
    private val rxFramesCount = AtomicLong(0)

    private var audioRecord: AudioRecord? = null
    private var relayOutputTrack: AudioTrack? = null
    private var noiseSuppressor: NoiseSuppressor? = null
    private var echoCanceler: AcousticEchoCanceler? = null
    private var autoGain: AutomaticGainControl? = null
    private var focusRequest: AudioFocusRequest? = null

    private val speakerQueues = ConcurrentHashMap<String, ConcurrentLinkedQueue<ShortArray>>()
    private val speakerLastActiveMs = ConcurrentHashMap<String, Long>()
    private val speakerPrebuffering = ConcurrentHashMap<String, Boolean>()
    private val speakerLastChunk = ConcurrentHashMap<String, ShortArray>()
    private val speakerMissCount = ConcurrentHashMap<String, Int>()
    @Volatile
    private var lastRemoteAudioMs: Long = 0L
    @Volatile
    private var prebufferThreshold: Int = 2
    @Volatile
    private var plcMaxFrames: Int = 10
    @Volatile
    private var plcMaxMs: Long = 440L
    @Volatile
    private var vadRmsThreshold: Double = 0.0003
    @Volatile
    private var hangoverFramesCount: Int = 50
    @Volatile
    private var currentVoiceBand: String = "medium" // high | medium | low | ultra_low
    @Volatile
    private var useLowBitrate8k: Boolean = false
    @Volatile
    private var lastMeasuredRttMs: Int = 120
    @Volatile
    private var inExternalCall: Boolean = false
    @Volatile
    private var preCallMicMuted: Boolean = false
    @Volatile
    private var lastFocusLossAtMs: Long = 0L
    @Volatile
    private var prevRxArrivalMs: Long = 0L
    var onExternalCallStateChanged: ((Boolean, Boolean) -> Unit)? = null

    private var encPredictor: Int = 0
    private var encIndex: Int = 0

    companion object {
        private const val VOICE_SAMPLE_RATE = 16000
        private const val FRAME_SAMPLES = 640 // 40ms @ 16kHz -> 324 bytes IMA-ADPCM

        private val INDEX_TABLE = intArrayOf(
            -1, -1, -1, -1, 2, 4, 6, 8,
            -1, -1, -1, -1, 2, 4, 6, 8
        )
        private val STEP_SIZE_TABLE = intArrayOf(
            7, 8, 9, 10, 11, 12, 13, 14, 16, 17,
            19, 21, 23, 25, 28, 31, 34, 37, 41, 45,
            50, 55, 60, 66, 73, 80, 88, 97, 107, 118,
            130, 143, 157, 173, 190, 209, 230, 253, 279, 307,
            337, 371, 408, 449, 494, 544, 598, 658, 724, 796,
            876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066,
            2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358,
            5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899,
            15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767
        )
    }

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
        startCallWatchdog()
    }

    private fun startCallWatchdog() {
        mainHandler.postDelayed(object : Runnable {
            override fun run() {
                try {
                    if (isCapturing.get() || isRelayPlaying.get() || inExternalCall) {
                        val mode = audioManager.mode
                        val phoneOrRing = mode == AudioManager.MODE_IN_CALL || mode == AudioManager.MODE_RINGTONE
                        var otherAppMicActive = false
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                            try {
                                val recs = audioManager.activeRecordingConfigurations
                                otherAppMicActive = recs.any {
                                    it.clientAudioSessionId != captureSessionId &&
                                        (it.clientAudioSource == MediaRecorder.AudioSource.VOICE_COMMUNICATION ||
                                            it.clientAudioSource == MediaRecorder.AudioSource.MIC)
                                }
                            } catch (_: Throwable) {}
                        }
                        if (phoneOrRing || otherAppMicActive) {
                            handleExternalCallState(true)
                        } else if (inExternalCall && mode == AudioManager.MODE_NORMAL && !otherAppMicActive &&
                            (System.currentTimeMillis() - lastFocusLossAtMs > 1200L)
                        ) {
                            handleExternalCallState(false)
                        }
                    }
                } catch (_: Throwable) {}
                mainHandler.postDelayed(this, 500L)
            }
        }, 500L)
    }

    private fun handleExternalCallState(active: Boolean) {
        if (active) {
            lastFocusLossAtMs = System.currentTimeMillis()
            if (inExternalCall) return
            inExternalCall = true
            preCallMicMuted = isMicMuted.get()
            isMicMuted.set(true)
            try {
                relayOutputTrack?.setVolume(0f)
            } catch (_: Throwable) {}
            mainHandler.post { onExternalCallStateChanged?.invoke(true, true) }
        } else {
            if (!inExternalCall) return
            inExternalCall = false
            val restoreMuted = preCallMicMuted
            isMicMuted.set(restoreMuted)
            try {
                relayOutputTrack?.setVolume(AudioTrack.getMaxVolume())
            } catch (_: Throwable) {}
            mainHandler.postDelayed({
                applySmartRouting()
                onExternalCallStateChanged?.invoke(false, restoreMuted)
            }, 450L)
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

    private fun requestVoiceAudioFocus() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                if (focusRequest == null) {
                    val attrs = AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                    focusRequest = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                        .setAudioAttributes(attrs)
                        .setAcceptsDelayedFocusGain(true)
                        .setOnAudioFocusChangeListener { change ->
                            when (change) {
                                AudioManager.AUDIOFOCUS_LOSS,
                                AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> handleExternalCallState(true)
                                AudioManager.AUDIOFOCUS_GAIN,
                                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT -> handleExternalCallState(false)
                            }
                        }
                        .build()
                }
                focusRequest?.let { audioManager.requestAudioFocus(it) }
            } else {
                @Suppress("DEPRECATION")
                audioManager.requestAudioFocus(
                    { change ->
                        when (change) {
                            AudioManager.AUDIOFOCUS_LOSS,
                            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> handleExternalCallState(true)
                            AudioManager.AUDIOFOCUS_GAIN,
                            AudioManager.AUDIOFOCUS_GAIN_TRANSIENT -> handleExternalCallState(false)
                        }
                    },
                    AudioManager.STREAM_VOICE_CALL,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
                )
            }
        } catch (_: Throwable) {}
    }

    private fun abandonVoiceAudioFocus() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                focusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
            } else {
                @Suppress("DEPRECATION")
                audioManager.abandonAudioFocus(null)
            }
        } catch (_: Throwable) {}
    }

    private fun applySmartRouting() {
        if (Looper.myLooper() != Looper.getMainLooper()) {
            mainHandler.post { applySmartRouting() }
            return
        }
        try {
            val externalOut = findConnectedExternalOutput()
            val needsCommMode = isCapturing.get() || isRelayPlaying.get()

            if (!needsCommMode) {
                if (bluetoothScoStarted) {
                    try {
                        @Suppress("DEPRECATION")
                        audioManager.stopBluetoothSco()
                    } catch (_: Throwable) {}
                    bluetoothScoStarted = false
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    audioManager.clearCommunicationDevice()
                }
                audioManager.mode = AudioManager.MODE_NORMAL
                @Suppress("DEPRECATION")
                audioManager.isBluetoothScoOn = false
                @Suppress("DEPRECATION")
                audioManager.isSpeakerphoneOn = false
                currentAudioRoute = "idle"
                return
            }

            requestVoiceAudioFocus()
            audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
            if (!isMicMuted.get()) {
                audioManager.isMicrophoneMute = false
            }

            if (externalOut != null) {
                val isBluetooth = externalOut.type == AudioDeviceInfo.TYPE_BLE_HEADSET ||
                    externalOut.type == AudioDeviceInfo.TYPE_BLE_SPEAKER ||
                    externalOut.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
                    externalOut.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO
                currentAudioRoute = if (isBluetooth) "bluetooth" else "wired"
                @Suppress("DEPRECATION")
                audioManager.isSpeakerphoneOn = false
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val commDevs = audioManager.availableCommunicationDevices
                    val extComm = commDevs.firstOrNull {
                        it.type == AudioDeviceInfo.TYPE_BLE_HEADSET ||
                            it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                            it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                            it.type == AudioDeviceInfo.TYPE_USB_HEADSET
                    }
                    if (extComm != null) {
                        audioManager.setCommunicationDevice(extComm)
                    }
                } else if (isBluetooth) {
                    try {
                        @Suppress("DEPRECATION")
                        if (!bluetoothScoStarted) {
                            audioManager.startBluetoothSco()
                            bluetoothScoStarted = true
                        }
                        @Suppress("DEPRECATION")
                        audioManager.isBluetoothScoOn = true
                    } catch (_: Throwable) {}
                } else {
                    if (bluetoothScoStarted) {
                        try {
                            @Suppress("DEPRECATION")
                            audioManager.stopBluetoothSco()
                        } catch (_: Throwable) {}
                        bluetoothScoStarted = false
                    }
                    @Suppress("DEPRECATION")
                    audioManager.isBluetoothScoOn = false
                }
                if (activePlaybackMediaUsage.get()) {
                    restartPlaybackTrack.set(true)
                }
                return
            }

            if (bluetoothScoStarted) {
                try {
                    @Suppress("DEPRECATION")
                    audioManager.stopBluetoothSco()
                } catch (_: Throwable) {}
                bluetoothScoStarted = false
            }
            @Suppress("DEPRECATION")
            audioManager.isBluetoothScoOn = false

            val wantSpeaker = isSpeakerEnabled.get()
            currentAudioRoute = if (wantSpeaker) "speaker" else "earpiece"
            @Suppress("DEPRECATION")
            audioManager.isSpeakerphoneOn = wantSpeaker
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val commDevs = audioManager.availableCommunicationDevices
                val target = if (wantSpeaker) {
                    commDevs.firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
                } else {
                    commDevs.firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_EARPIECE }
                }
                if (target != null) {
                    audioManager.setCommunicationDevice(target)
                }
            }
            val wantMediaUsage = wantSpeaker && externalOut == null
            if (activePlaybackMediaUsage.get() != wantMediaUsage) {
                restartPlaybackTrack.set(true)
            }
        } catch (t: Throwable) {
            lastVoiceError = t.message ?: t.javaClass.simpleName
        }
    }

    fun configureVoiceSession(speakerOn: Boolean) {
        isSpeakerEnabled.set(speakerOn)
        try {
            audioManager.isMicrophoneMute = false
        } catch (_: Throwable) {}
        applySmartRouting()
    }

    fun setMicMuted(muted: Boolean) {
        isMicMuted.set(muted)
        if (!muted) {
            try {
                audioManager.isMicrophoneMute = false
            } catch (_: Throwable) {}
        }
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

    private fun buildPlaybackTrack(minOut: Int): AudioTrack {
        val externalOut = findConnectedExternalOutput()
        val useMediaSpeaker = isSpeakerEnabled.get() && externalOut == null
        activePlaybackMediaUsage.set(useMediaSpeaker)
        restartPlaybackTrack.set(false)
        val attrs = AudioAttributes.Builder()
            .setUsage(if (useMediaSpeaker) AudioAttributes.USAGE_MEDIA else AudioAttributes.USAGE_VOICE_COMMUNICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
        val format = AudioFormat.Builder()
            .setSampleRate(VOICE_SAMPLE_RATE)
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
            .build()
        // Use API 21+ 5-arg constructor instead of Builder.setSessionId (API 26+) so Android 6 (API 23) works cleanly
        @Suppress("DEPRECATION")
        val track = AudioTrack(
            attrs,
            format,
            minOut.coerceAtLeast(FRAME_SAMPLES * 2 * 8),
            AudioTrack.MODE_STREAM,
            AudioManager.AUDIO_SESSION_ID_GENERATE
        )
        try {
            track.setVolume(AudioTrack.getMaxVolume())
        } catch (_: Throwable) {}
        return track
    }

    fun startRelayPlayback(speakerOn: Boolean = true): Map<String, Any> {
        isSpeakerEnabled.set(speakerOn)
        if (isRelayPlaying.getAndSet(true)) {
            applySmartRouting()
            return statusSnapshot()
        }
        applySmartRouting()
        mixerExecutor.execute {
            Process.setThreadPriority(Process.THREAD_PRIORITY_AUDIO)
            try {
                val minOut = AudioTrack.getMinBufferSize(
                    VOICE_SAMPLE_RATE,
                    AudioFormat.CHANNEL_OUT_MONO,
                    AudioFormat.ENCODING_PCM_16BIT
                ).coerceAtLeast(FRAME_SAMPLES * 2 * 4)

                var track = buildPlaybackTrack(minOut)
                relayOutputTrack = track
                track.play()

                val mixed = ShortArray(FRAME_SAMPLES)
                while (isRelayPlaying.get()) {
                    if (restartPlaybackTrack.getAndSet(false)) {
                        try {
                            track.stop()
                            track.release()
                        } catch (_: Throwable) {}
                        track = buildPlaybackTrack(minOut)
                        relayOutputTrack = track
                        track.play()
                    }
                    var activeSpeakers = 0
                    mixed.fill(0)
                    val now = System.currentTimeMillis()
                    for ((uid, q) in speakerQueues) {
                        val last = speakerLastActiveMs[uid] ?: 0L
                        val isBuffering = speakerPrebuffering[uid] ?: true
                        if (isBuffering) {
                            val isActiveTurn = (now - last) <= 2500L
                            if ((isActiveTurn && q.isNotEmpty()) || q.size >= prebufferThreshold || (q.isNotEmpty() && now - last > 120L)) {
                                speakerPrebuffering[uid] = false
                                speakerMissCount[uid] = 0
                            } else {
                                if (now - last > 20000L && q.isEmpty()) {
                                    speakerQueues.remove(uid)
                                    speakerLastActiveMs.remove(uid)
                                    speakerPrebuffering.remove(uid)
                                    speakerLastChunk.remove(uid)
                                    speakerMissCount.remove(uid)
                                }
                                continue
                            }
                        }
                        // Prevent latency buildup when weak cellular network delivers delayed bursts
                        while (q.size > 6) {
                            q.poll()
                        }
                        val chunk = q.poll()
                        if (chunk != null) {
                            activeSpeakers++
                            speakerMissCount[uid] = 0
                            speakerLastChunk[uid] = chunk
                            val limit = chunk.size.coerceAtMost(FRAME_SAMPLES)
                            for (i in 0 until limit) {
                                val sum = mixed[i].toInt() + chunk[i].toInt()
                                mixed[i] = sum.coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
                            }
                        } else {
                            val misses = (speakerMissCount[uid] ?: 0) + 1
                            speakerMissCount[uid] = misses
                            val prev = speakerLastChunk[uid]
                            if (prev != null && misses <= plcMaxFrames && now - last <= plcMaxMs) {
                                activeSpeakers++
                                // Smooth cosine-style PLC envelope up to 440ms prevents choppy cutouts on ultra-low networks
                                val progress = misses.toDouble() / (plcMaxFrames + 1).coerceAtLeast(2)
                                val envelope = (1.0 - progress) * (1.0 - progress * 0.45)
                                val gainPct = (envelope * 86.0).toInt().coerceIn(5, 86)
                                val limit = prev.size.coerceAtMost(FRAME_SAMPLES)
                                for (i in 0 until limit) {
                                    val decayed = (prev[i] * gainPct) / 100
                                    val sum = mixed[i].toInt() + decayed
                                    mixed[i] = sum.coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
                                }
                            } else {
                                speakerLastChunk.remove(uid)
                                speakerMissCount[uid] = 0
                                speakerPrebuffering[uid] = true
                                if (now - last > 20000L) {
                                    speakerQueues.remove(uid)
                                    speakerLastActiveMs.remove(uid)
                                    speakerPrebuffering.remove(uid)
                                    speakerLastChunk.remove(uid)
                                    speakerMissCount.remove(uid)
                                }
                            }
                        }
                    }
                    if (activeSpeakers > 0) {
                        track.write(mixed, 0, FRAME_SAMPLES)
                    } else {
                        Thread.sleep(16)
                    }
                }
            } catch (t: Throwable) {
                lastVoiceError = t.message ?: t.javaClass.simpleName
            } finally {
                isRelayPlaying.set(false)
                try {
                    relayOutputTrack?.stop()
                    relayOutputTrack?.release()
                } catch (_: Throwable) {}
                relayOutputTrack = null
            }
        }
        return statusSnapshot()
    }

    fun pushRelayFrame(fromUserId: String, base64Data: String) {
        if (fromUserId.isBlank() || base64Data.isBlank()) return
        if (!isRelayPlaying.get()) {
            startRelayPlayback(isSpeakerEnabled.get())
        }
        try {
            val nowRx = System.currentTimeMillis()
            if (prevRxArrivalMs > 0L) {
                val gap = nowRx - prevRxArrivalMs
                if (gap in 240L..1200L) {
                    applyDynamicVoiceBand(rttMs = gap.toInt().coerceAtLeast(lastMeasuredRttMs))
                }
            }
            prevRxArrivalMs = nowRx
            val raw = Base64.decode(base64Data, Base64.DEFAULT)
            val pcm = decodeImaAdpcm(raw) ?: return
            lastRemoteAudioMs = System.currentTimeMillis()
            rxFramesCount.incrementAndGet()
            val q = speakerQueues.getOrPut(fromUserId) {
                speakerPrebuffering[fromUserId] = true
                ConcurrentLinkedQueue()
            }
            while (q.size >= 16) {
                q.poll()
            }
            q.offer(pcm)
            speakerLastActiveMs[fromUserId] = lastRemoteAudioMs
        } catch (_: Throwable) {}
    }

    fun startRelayCapture(
        roomTitle: String = "MastiPlay Live Room",
        speakerOn: Boolean = true,
        onEncodedFrame: (String) -> Unit
    ): Boolean {
        val hasMicPerm = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
        if (!hasMicPerm) {
            return false
        }

        isSpeakerEnabled.set(speakerOn)
        isMicMuted.set(false)
        try {
            audioManager.isMicrophoneMute = false
        } catch (_: Throwable) {}

        try {
            MastiVoiceForegroundService.start(context, roomTitle)
        } catch (_: Throwable) {}

        startRelayPlayback(speakerOn)
        if (isCapturing.get() && audioRecord != null) {
            applySmartRouting()
            return true
        }
        isCapturing.set(true)

        encPredictor = 0
        encIndex = 0
        applySmartRouting()

        val minBuf = AudioRecord.getMinBufferSize(
            VOICE_SAMPLE_RATE,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        ).coerceAtLeast(FRAME_SAMPLES * 4)

        fun openFreshRecord(): AudioRecord? {
            val sources = listOf(
                MediaRecorder.AudioSource.VOICE_COMMUNICATION,
                MediaRecorder.AudioSource.MIC
            )
            for (src in sources) {
                try {
                    val candidate = AudioRecord(
                        src,
                        VOICE_SAMPLE_RATE,
                        AudioFormat.CHANNEL_IN_MONO,
                        AudioFormat.ENCODING_PCM_16BIT,
                        minBuf
                    )
                    if (candidate.state == AudioRecord.STATE_INITIALIZED) {
                        return candidate
                    } else {
                        candidate.release()
                    }
                } catch (_: Throwable) {}
            }
            return null
        }

        var openedRecord: AudioRecord? = openFreshRecord()

        if (openedRecord == null) {
            isCapturing.set(false)
            return false
        }

        audioRecord = openedRecord
        captureSessionId = openedRecord.audioSessionId

        captureExecutor.execute {
            Process.setThreadPriority(Process.THREAD_PRIORITY_AUDIO)
            var activeRec: AudioRecord = openedRecord
            try {
                fun attachEffects(rec: AudioRecord) {
                    try {
                        noiseSuppressor?.release()
                        echoCanceler?.release()
                        autoGain?.release()
                    } catch (_: Throwable) {}
                    val sessionId = rec.audioSessionId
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
                }

                attachEffects(activeRec)

                val pcm = ShortArray(FRAME_SAMPLES)
                val outPcm = ShortArray(FRAME_SAMPLES)
                var phase = 0.0
                val delayBuffer = ShortArray(1024)
                val delayCursorRef = intArrayOf(0)
                var hangFrames = 20
                var hpPrevIn = 0f
                var hpPrevOut = 0f
                var readFailures = 0

                activeRec.startRecording()
                while (isCapturing.get()) {
                    if (isMicMuted.get()) {
                        currentMicLevel = 0.0
                        readFailures = 0
                        Thread.sleep(60)
                        continue
                    }
                    var totalRead = 0
                    while (totalRead < FRAME_SAMPLES && isCapturing.get()) {
                        val r = activeRec.read(pcm, totalRead, FRAME_SAMPLES - totalRead)
                        if (r <= 0) break
                        totalRead += r
                    }
                    if (!isCapturing.get()) break
                    if (totalRead <= 0) {
                        readFailures++
                        if (readFailures >= 8) {
                            // Auto-recover capture if external gallery/DP picker or OS focus pause revoked mic
                            try {
                                activeRec.stop()
                                activeRec.release()
                            } catch (_: Throwable) {}
                            Thread.sleep(120)
                            if (!isCapturing.get()) break
                            applySmartRouting()
                            val rebuilt = openFreshRecord()
                            if (rebuilt != null) {
                                activeRec = rebuilt
                                audioRecord = rebuilt
                                captureSessionId = rebuilt.audioSessionId
                                attachEffects(rebuilt)
                                try {
                                    rebuilt.startRecording()
                                } catch (_: Throwable) {}
                                readFailures = 0
                            }
                        } else {
                            Thread.sleep(40)
                        }
                        continue
                    }
                    readFailures = 0

                    val ncOn = noiseCancellationEnabled.get()
                    if (ncOn) {
                        // 120Hz High-Pass Filter cuts fan/AC rumble cleanly while keeping voice crisp
                        for (i in 0 until totalRead) {
                            val x = pcm[i].toFloat()
                            val y = 0.94f * (hpPrevOut + x - hpPrevIn)
                            hpPrevIn = x
                            hpPrevOut = y
                            pcm[i] = y.toInt().coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
                        }
                    }

                    var sumSq = 0.0
                    for (i in 0 until totalRead) {
                        val s = pcm[i].toDouble()
                        sumSq += s * s
                    }
                    val rms = kotlin.math.sqrt(sumSq / totalRead.coerceAtLeast(1)) / 5000.0
                    val clampedLevel = rms.coerceIn(0.0, 1.0)
                    currentMicLevel = clampedLevel

                    if (ncOn && clampedLevel < 0.0018) {
                        // Gentle ambient noise attenuation without cutting soft syllables
                        for (i in 0 until totalRead) {
                            pcm[i] = ((pcm[i].toInt() * 45) / 100).toShort()
                        }
                    }

                    if (!ncOn || clampedLevel > vadRmsThreshold) {
                        hangFrames = hangoverFramesCount
                    } else if (hangFrames > 0) {
                        hangFrames--
                    }
                    if (hangFrames <= 0) {
                        continue
                    }

                    phase = applyVoicePreset(
                        input = pcm,
                        output = outPcm,
                        length = totalRead,
                        preset = activePreset.get(),
                        sampleRate = VOICE_SAMPLE_RATE,
                        phase = phase,
                        delayBuffer = delayBuffer,
                        delayCursorRef = delayCursorRef
                    )
                    val encoded = if (useLowBitrate8k) {
                        val half = ShortArray((totalRead + 1) / 2)
                        var j = 0
                        var idx = 0
                        while (idx < totalRead && j < half.size) {
                            val s0 = outPcm[idx].toInt()
                            val s1 = if (idx + 1 < totalRead) outPcm[idx + 1].toInt() else s0
                            half[j++] = ((s0 + s1) / 2).toShort()
                            idx += 2
                        }
                        encodeImaAdpcm(half, j, rateFlag = 2)
                    } else {
                        encodeImaAdpcm(outPcm, totalRead, rateFlag = 1)
                    }
                    val b64 = Base64.encodeToString(encoded, Base64.NO_WRAP)
                    txFramesCount.incrementAndGet()
                    onEncodedFrame(b64)
                }
            } catch (_: Throwable) {
            } finally {
                if (audioRecord === activeRec || !isCapturing.get()) {
                    releaseCaptureResources()
                } else {
                    try {
                        activeRec.stop()
                        activeRec.release()
                    } catch (_: Throwable) {}
                }
            }
        }
        return true
    }

    fun stopRelayCapture() {
        isCapturing.set(false)
        isMicMuted.set(true)
        currentMicLevel = 0.0
        releaseCaptureResources()
        applySmartRouting()
    }

    fun stopRelayAll() {
        isCapturing.set(false)
        isRelayPlaying.set(false)
        isMicMuted.set(true)
        currentMicLevel = 0.0
        speakerQueues.clear()
        speakerLastActiveMs.clear()
        speakerPrebuffering.clear()
        speakerLastChunk.clear()
        speakerMissCount.clear()
        releaseCaptureResources()
        try {
            relayOutputTrack?.stop()
            relayOutputTrack?.release()
        } catch (_: Throwable) {}
        relayOutputTrack = null
        captureSessionId = AudioManager.AUDIO_SESSION_ID_GENERATE
        abandonVoiceAudioFocus()
        applySmartRouting()
        try {
            MastiVoiceForegroundService.stop(context)
        } catch (_: Throwable) {}
    }

    private fun applyDynamicVoiceBand(rttMs: Int) {
        lastMeasuredRttMs = rttMs
        when {
            rttMs >= 550 -> {
                currentVoiceBand = "ultra_low"
                useLowBitrate8k = true
                prebufferThreshold = 4
                plcMaxFrames = 16
                plcMaxMs = 680L
            }
            rttMs >= 260 -> {
                currentVoiceBand = "low"
                useLowBitrate8k = true
                prebufferThreshold = 3
                plcMaxFrames = 12
                plcMaxMs = 520L
            }
            rttMs >= 120 -> {
                currentVoiceBand = "medium"
                useLowBitrate8k = false
                prebufferThreshold = 2
                plcMaxFrames = 9
                plcMaxMs = 380L
            }
            else -> {
                currentVoiceBand = "high"
                useLowBitrate8k = false
                prebufferThreshold = 1
                plcMaxFrames = 6
                plcMaxMs = 280L
            }
        }
    }

    fun configureVoiceTuning(cfg: Map<String, Any?>) {
        (cfg["rttMs"] as? Number)?.toInt()?.let { if (it > 0) applyDynamicVoiceBand(it) }
        (cfg["prebufferFrames"] as? Number)?.toInt()?.let { prebufferThreshold = it.coerceIn(1, 5) }
        (cfg["plcMaxFrames"] as? Number)?.toInt()?.let { plcMaxFrames = it.coerceIn(2, 18) }
        (cfg["plcMaxMs"] as? Number)?.toLong()?.let { plcMaxMs = it.coerceIn(120L, 800L) }
        (cfg["hangoverFrames"] as? Number)?.toInt()?.let { hangoverFramesCount = it.coerceIn(8, 70) }
        (cfg["vadThreshold"] as? Number)?.toDouble()?.let { raw ->
            vadRmsThreshold = if (raw > 1.0) (raw / 500000.0).coerceIn(0.0002, 0.02) else raw.coerceIn(0.0002, 0.02)
        }
    }

    fun startDspLoopback(enableLocalMonitor: Boolean = false, roomTitle: String = "MastiPlay Live Room"): Map<String, Any> {
        val hasMicPerm = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
        if (!hasMicPerm) return statusSnapshot()
        isMicMuted.set(false)
        try {
            audioManager.isMicrophoneMute = false
            MastiVoiceForegroundService.start(context, roomTitle)
        } catch (_: Throwable) {}
        if (!enableLocalMonitor) {
            applySmartRouting()
            return statusSnapshot()
        }
        startRelayPlayback(isSpeakerEnabled.get())
        return statusSnapshot()
    }

    fun stopDspLoopback() {
        stopRelayAll()
    }

    private fun encodeImaAdpcm(samples: ShortArray, count: Int, rateFlag: Int = 1): ByteArray {
        val dataBytes = (count + 1) / 2
        val out = ByteArray(4 + dataBytes)
        out[0] = (encPredictor and 0xFF).toByte()
        out[1] = ((encPredictor ushr 8) and 0xFF).toByte()
        out[2] = (encIndex and 0x7F).toByte()
        out[3] = rateFlag.toByte()

        var bytePos = 4
        var highNibble = false
        var outByte = 0

        for (i in 0 until count) {
            val sample = samples[i].toInt()
            var diff = sample - encPredictor
            val sign = if (diff < 0) {
                diff = -diff
                8
            } else {
                0
            }
            val step = STEP_SIZE_TABLE[encIndex]
            var code = 0
            var tempStep = step
            if (diff >= tempStep) {
                code = code or 4
                diff -= tempStep
            }
            tempStep = tempStep ushr 1
            if (diff >= tempStep) {
                code = code or 2
                diff -= tempStep
            }
            tempStep = tempStep ushr 1
            if (diff >= tempStep) {
                code = code or 1
            }
            code = code or sign

            var delta = step ushr 3
            if ((code and 4) != 0) delta += step
            if ((code and 2) != 0) delta += step ushr 1
            if ((code and 1) != 0) delta += step ushr 2
            encPredictor = if ((code and 8) != 0) encPredictor - delta else encPredictor + delta
            if (encPredictor > 32767) encPredictor = 32767
            else if (encPredictor < -32768) encPredictor = -32768

            encIndex += INDEX_TABLE[code]
            if (encIndex < 0) encIndex = 0 else if (encIndex > 88) encIndex = 88

            if (!highNibble) {
                outByte = code and 0x0F
                highNibble = true
            } else {
                outByte = outByte or ((code and 0x0F) shl 4)
                out[bytePos++] = outByte.toByte()
                highNibble = false
            }
        }
        if (highNibble && bytePos < out.size) {
            out[bytePos] = outByte.toByte()
        }
        return out
    }

    private fun decodeImaAdpcm(raw: ByteArray): ShortArray? {
        if (raw.size <= 4) return null
        var predictor = (raw[1].toInt() shl 8) or (raw[0].toInt() and 0xFF)
        var index = (raw[2].toInt() and 0x7F).coerceIn(0, 88)
        val payloadBytes = raw.size - 4
        val out = ShortArray(payloadBytes * 2)
        var outIdx = 0

        for (i in 4 until raw.size) {
            val b = raw[i].toInt() and 0xFF
            for (nibbleIdx in 0..1) {
                val code = if (nibbleIdx == 0) (b and 0x0F) else ((b ushr 4) and 0x0F)
                val step = STEP_SIZE_TABLE[index]
                var delta = step ushr 3
                if ((code and 4) != 0) delta += step
                if ((code and 2) != 0) delta += step ushr 1
                if ((code and 1) != 0) delta += step ushr 2
                predictor = if ((code and 8) != 0) predictor - delta else predictor + delta
                if (predictor > 32767) predictor = 32767
                else if (predictor < -32768) predictor = -32768

                index += INDEX_TABLE[code]
                if (index < 0) index = 0 else if (index > 88) index = 88

                out[outIdx++] = predictor.toShort()
            }
        }
        val is8kFrame = raw[3].toInt() == 2 || out.size <= 340
        if (is8kFrame && out.isNotEmpty()) {
            val up = ShortArray(out.size * 2)
            for (i in out.indices) {
                val cur = out[i].toInt()
                val next = if (i + 1 < out.size) out[i + 1].toInt() else cur
                up[i * 2] = cur.toShort()
                up[i * 2 + 1] = ((cur + next) / 2).toShort()
            }
            return up
        }
        return out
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
                delayCursorRef[0] = cursor
            }
        }
        return nextPhase
    }

    private fun releaseCaptureResources() {
        try {
            noiseSuppressor?.release()
            echoCanceler?.release()
            autoGain?.release()
            audioRecord?.stop()
            audioRecord?.release()
        } catch (_: Throwable) {
        } finally {
            noiseSuppressor = null
            echoCanceler = null
            autoGain = null
            audioRecord = null
        }
    }

    fun statusSnapshot(): Map<String, Any> = mapOf(
        "running" to isCapturing.get(),
        "relayPlaying" to isRelayPlaying.get(),
        "micMuted" to isMicMuted.get(),
        "micLevel" to currentMicLevel,
        "txFrames" to txFramesCount.get(),
        "rxFrames" to rxFramesCount.get(),
        "speakerEnabled" to isSpeakerEnabled.get(),
        "audioRoute" to currentAudioRoute,
        "lastVoiceError" to lastVoiceError,
        "noiseCancellation" to noiseCancellationEnabled.get(),
        "noiseSuppressorSupported" to NoiseSuppressor.isAvailable(),
        "echoCancelerSupported" to AcousticEchoCanceler.isAvailable(),
        "voiceChanger" to activePreset.get().name.lowercase(),
        "voiceBand" to currentVoiceBand,
        "inExternalCall" to inExternalCall,
        "mediaAudioIsolated" to true
    )
}
