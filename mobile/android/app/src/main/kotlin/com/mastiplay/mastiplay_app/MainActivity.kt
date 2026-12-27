package com.mastiplay.mastiplay_app

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private lateinit var audioEngine: MastiAudioEngine
    private lateinit var apkInstaller: ApkPluginInstaller
    private lateinit var launcherBranding: LauncherBrandingManager
    private val backgroundExecutor = Executors.newCachedThreadPool()
    private var apkEventSink: EventChannel.EventSink? = null
    private var voiceTxSink: EventChannel.EventSink? = null
    private var callEventSink: EventChannel.EventSink? = null
    private var pendingPickerResult: MethodChannel.Result? = null
    private var pendingPickerMode: String? = null
    private var voiceRecorder: MediaRecorder? = null
    private var voiceNoteFile: File? = null
    private var voiceRecordStartMs: Long = 0L
    private var audioPlayer: MediaPlayer? = null

    companion object {
        private const val REQ_PICK_VIDEO = 9101
        private const val REQ_PICK_APK = 9102
        private const val REQ_PICK_IMAGE = 9103
        private const val REQ_STARTUP_PERMS = 9201
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestEssentialRuntimePermissions()
    }

    private fun requestEssentialRuntimePermissions() {
        val needed = mutableListOf<String>()
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            needed.add(Manifest.permission.RECORD_AUDIO)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED
        ) {
            needed.add(Manifest.permission.BLUETOOTH_CONNECT)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            needed.add(Manifest.permission.POST_NOTIFICATIONS)
        }
        if (needed.isNotEmpty()) {
            ActivityCompat.requestPermissions(this, needed.toTypedArray(), REQ_STARTUP_PERMS)
        }
    }

    private fun collectDeviceBuildInfo(): Map<String, Any> {
        val supportedAbis = Build.SUPPORTED_ABIS.toList()
        val abi = supportedAbis.firstOrNull() ?: "arm64-v8a"
        val is64Bit = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            android.os.Process.is64Bit()
        } else {
            abi.contains("64")
        }
        var vCode = 7018L
        var vName = "1.0.16"
        try {
            val pInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(packageName, 0)
            }
            vCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) pInfo.longVersionCode else @Suppress("DEPRECATION") pInfo.versionCode.toLong()
            vName = pInfo.versionName ?: vName
        } catch (_: Throwable) {}

        val mfg = (Build.MANUFACTURER ?: "").trim()
        val brand = (Build.BRAND ?: "").trim()
        val model = (Build.MODEL ?: "").trim()
        val rawAndroidId = try {
            Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID) ?: ""
        } catch (_: Throwable) {
            ""
        }
        val cleanAndroidId = rawAndroidId.trim().lowercase().replace(Regex("[^a-z0-9]"), "")
        val brandSlug = (if (brand.isNotEmpty()) brand else mfg).lowercase().replace(Regex("[^a-z0-9]"), "").take(8)
        val androidDeviceId = if (cleanAndroidId.isNotEmpty() && cleanAndroidId != "9774d56d682e549c") {
            "and_${brandSlug.ifEmpty { "dev" }}_${cleanAndroidId.take(12)}"
        } else {
            ""
        }
        val combinedOem = "$mfg $brand".lowercase()
        val isOemStrict = Regex("(realme|oppo|vivo|xiaomi|redmi|poco|oneplus|itel|tecno|infinix)").containsMatchIn(combinedOem)
        val profile = when {
            abi.contains("x86", ignoreCase = true) -> "emulator_x86_64"
            Build.VERSION.SDK_INT <= Build.VERSION_CODES.P -> "legacy_android_${Build.VERSION.RELEASE}_compat"
            isOemStrict -> "oem_${brand.lowercase()}_tuned"
            else -> "standard_android_${Build.VERSION.RELEASE}"
        }
        return mapOf(
            "abi" to abi,
            "supportedAbis" to supportedAbis,
            "is64Bit" to is64Bit,
            "versionCode" to vCode,
            "versionName" to vName,
            "sdkInt" to Build.VERSION.SDK_INT,
            "release" to (Build.VERSION.RELEASE ?: ""),
            "manufacturer" to mfg,
            "brand" to brand,
            "model" to model,
            "androidDeviceId" to androidDeviceId,
            "isLegacyAndroid" to (Build.VERSION.SDK_INT <= Build.VERSION_CODES.P),
            "isOemCompat" to isOemStrict,
            "profile" to profile
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        audioEngine = MastiAudioEngine(applicationContext)
        apkInstaller = ApkPluginInstaller(applicationContext)
        launcherBranding = LauncherBrandingManager(applicationContext)

        flutterEngine.platformViewsController.registry.registerViewFactory(
            "com.mastiplay/youtube_webview",
            YouTubePlatformViewFactory()
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.mastiplay/native_engine")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "audio.configureSession" -> {
                        val speaker = call.argument<Boolean>("speakerOn") ?: true
                        audioEngine.configureVoiceSession(speaker)
                        result.success(audioEngine.statusSnapshot())
                    }
                    "audio.start" -> {
                        val monitor = call.argument<Boolean>("localMonitor") ?: false
                        result.success(audioEngine.startDspLoopback(monitor))
                    }
                    "audio.stop" -> {
                        audioEngine.stopDspLoopback()
                        result.success(audioEngine.statusSnapshot())
                    }
                    "audio.startRelayPlayback" -> {
                        val speaker = call.argument<Boolean>("speakerOn") ?: true
                        result.success(audioEngine.startRelayPlayback(speaker))
                    }
                    "audio.startRelayCapture" -> {
                        val roomTitle = call.argument<String>("roomTitle") ?: "MastiPlay Live Room"
                        val speaker = call.argument<Boolean>("speakerOn") ?: true
                        val started = audioEngine.startRelayCapture(roomTitle, speaker) { b64 ->
                            runOnUiThread { voiceTxSink?.success(b64) }
                        }
                        result.success(audioEngine.statusSnapshot() + mapOf("ok" to started))
                    }
                    "audio.stopRelayCapture" -> {
                        audioEngine.stopRelayCapture()
                        result.success(audioEngine.statusSnapshot())
                    }
                    "audio.pushRelayFrame" -> {
                        val fromUserId = call.argument<String>("fromUserId") ?: ""
                        val data = call.argument<String>("data") ?: ""
                        audioEngine.pushRelayFrame(fromUserId, data)
                        result.success(true)
                    }
                    "audio.stopRelayAll" -> {
                        audioEngine.stopRelayAll()
                        result.success(audioEngine.statusSnapshot())
                    }
                    "audio.setMicMuted" -> {
                        val muted = call.argument<Boolean>("muted") ?: false
                        audioEngine.setMicMuted(muted)
                        result.success(audioEngine.statusSnapshot())
                    }
                    "audio.setSpeakerEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        audioEngine.setSpeakerEnabled(enabled)
                        result.success(audioEngine.statusSnapshot())
                    }
                    "audio.setVoiceChanger" -> {
                        val preset = call.argument<String>("preset") ?: "normal"
                        audioEngine.setVoiceChanger(preset)
                        result.success(audioEngine.statusSnapshot())
                    }
                    "audio.setNoiseCancellation" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        audioEngine.setNoiseCancellation(enabled)
                        result.success(audioEngine.statusSnapshot())
                    }
                    "audio.configureTuning" -> {
                        val args = call.arguments as? Map<String, Any?> ?: emptyMap()
                        audioEngine.configureVoiceTuning(args)
                        result.success(true)
                    }
                    "audio.status" -> result.success(audioEngine.statusSnapshot())
                    "device.buildInfo" -> {
                        result.success(collectDeviceBuildInfo())
                    }
                    "device.autoConfigure" -> {
                        val info = collectDeviceBuildInfo()
                        try {
                            audioEngine.configureVoiceSession(true)
                        } catch (_: Throwable) {}
                        result.success(info + mapOf("ok" to true, "autoConfigured" to true))
                    }
                    "apk.canInstall" -> result.success(apkInstaller.canRequestPackageInstalls())
                    "apk.openPermissionSettings" -> {
                        apkInstaller.openInstallPermissionSettings()
                        result.success(true)
                    }
                    "apk.isInstalled" -> {
                        val pkg = call.argument<String>("packageName") ?: ""
                        result.success(apkInstaller.isPackageInstalled(pkg))
                    }
                    "apk.listLocal" -> {
                        backgroundExecutor.execute {
                            val list = apkInstaller.listLocalApkFiles()
                            runOnUiThread { result.success(list) }
                        }
                    }
                    "apk.listInstalled" -> {
                        backgroundExecutor.execute {
                            val list = apkInstaller.listInstalledUserApps()
                            runOnUiThread { result.success(list) }
                        }
                    }
                    "apk.launch" -> {
                        val pkg = call.argument<String>("packageName") ?: ""
                        val adj = call.argument<Boolean>("adjacentMode") ?: false
                        result.success(apkInstaller.launchInstalledApk(pkg, adj))
                    }
                    "prefs.save" -> {
                        val key = call.argument<String>("key") ?: ""
                        val value = call.argument<String>("value")
                        val prefs = getSharedPreferences("mastiplay_session", Context.MODE_PRIVATE)
                        if (value == null) {
                            prefs.edit().remove(key).apply()
                        } else {
                            prefs.edit().putString(key, value).apply()
                        }
                        result.success(true)
                    }
                    "prefs.load" -> {
                        val key = call.argument<String>("key") ?: ""
                        val prefs = getSharedPreferences("mastiplay_session", Context.MODE_PRIVATE)
                        result.success(prefs.getString(key, null))
                    }
                    "apk.install" -> {
                        val path = call.argument<String>("filePath") ?: ""
                        val sha = call.argument<String>("sha256")
                        result.success(apkInstaller.installApkFromPath(path, sha))
                    }
                    "apk.selfUpdate" -> {
                        val url = call.argument<String>("downloadUrl") ?: ""
                        if (url.isBlank()) {
                            result.success(mapOf("ok" to false, "error" to "Missing update URL"))
                        } else {
                            apkInstaller.downloadAndSelfUpdate(url) { res ->
                                runOnUiThread { result.success(res) }
                            }
                        }
                    }
                    "apk.downloadUpdate" -> {
                        val url = call.argument<String>("downloadUrl") ?: ""
                        if (url.isBlank()) {
                            result.success(mapOf("ok" to false, "error" to "Missing update URL"))
                        } else {
                            apkInstaller.downloadUpdateToCache(
                                url,
                                onProgress = { pct, read, total ->
                                    runOnUiThread {
                                        apkEventSink?.success(
                                            mapOf(
                                                "type" to "download_progress",
                                                "percent" to pct,
                                                "downloadedBytes" to read,
                                                "totalBytes" to total
                                            )
                                        )
                                    }
                                },
                                onDone = { res ->
                                    runOnUiThread { result.success(res) }
                                }
                            )
                        }
                    }
                    "apk.pickAndInstall" -> {
                        if (pendingPickerResult != null) {
                            result.error("BUSY", "Picker already open", null)
                        } else {
                            pendingPickerResult = result
                            pendingPickerMode = "apk"
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                                putExtra(
                                    Intent.EXTRA_MIME_TYPES,
                                    arrayOf("application/vnd.android.package-archive", "application/octet-stream")
                                )
                            }
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, REQ_PICK_APK)
                        }
                    }
                    "media.pickLocalVideo" -> {
                        if (pendingPickerResult != null) {
                            result.error("BUSY", "Picker already open", null)
                        } else {
                            pendingPickerResult = result
                            pendingPickerMode = "video"
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                                type = "video/*"
                            }
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, REQ_PICK_VIDEO)
                        }
                    }
                    "media.scanPhoneVideos" -> {
                        backgroundExecutor.execute {
                            val list = scanSafePhoneVideoFolders()
                            runOnUiThread { result.success(list) }
                        }
                    }
                    "media.pickLocalImage" -> {
                        if (pendingPickerResult != null) {
                            result.error("BUSY", "Picker already open", null)
                        } else {
                            pendingPickerResult = result
                            pendingPickerMode = "image"
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "image/*"
                            }
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, REQ_PICK_IMAGE)
                        }
                    }
                    "branding.switchLauncher" -> {
                        val alias = call.argument<String>("alias") ?: "LauncherDefault"
                        result.success(launcherBranding.switchLauncherAlias(alias))
                    }
                    "yt.goHome" -> {
                        YouTubePlatformViewFactory.activeWebView?.post {
                            YouTubePlatformViewFactory.activeWebView?.loadUrl("https://m.youtube.com")
                        }
                        result.success(true)
                    }
                    "yt.loadUrl" -> {
                        val url = call.argument<String>("url") ?: "https://m.youtube.com"
                        YouTubePlatformViewFactory.activeWebView?.post {
                            YouTubePlatformViewFactory.activeWebView?.loadUrl(url)
                        }
                        result.success(true)
                    }
                    "yt.getUrl" -> {
                        val web = YouTubePlatformViewFactory.activeWebView
                        if (web == null) {
                            result.success(null)
                        } else {
                            web.post {
                                result.success(web.url)
                            }
                        }
                    }
                    "yt.toggleFullscreen" -> {
                        val fs = call.argument<Boolean>("fullscreen") ?: false
                        YouTubePlatformViewFactory.setVideoFullscreen(fs)
                        result.success(true)
                    }
                    "yt.setLanguage" -> {
                        val code = call.argument<String>("langCode") ?: "hi"
                        val name = call.argument<String>("langName") ?: "Hindi"
                        YouTubePlatformViewFactory.setAudioLanguage(code, name)
                        result.success(true)
                    }
                    "media.checkImageSafety" -> {
                        val path = call.argument<String>("path") ?: ""
                        backgroundExecutor.execute {
                            val res = evaluateImageSafety(path, includeBase64 = false)
                            runOnUiThread { result.success(res) }
                        }
                    }
                    "media.imageToBase64" -> {
                        val path = call.argument<String>("path") ?: ""
                        backgroundExecutor.execute {
                            val res = evaluateImageSafety(path, includeBase64 = true)
                            runOnUiThread { result.success(res) }
                        }
                    }
                    "media.recordAudioStart" -> {
                        try {
                            voiceRecorder?.release()
                            val outFile = File(cacheDir, "dm_voice_${System.currentTimeMillis()}.m4a")
                            voiceNoteFile = outFile
                            val rec = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                MediaRecorder(this)
                            } else {
                                @Suppress("DEPRECATION")
                                MediaRecorder()
                            }
                            rec.setAudioSource(MediaRecorder.AudioSource.MIC)
                            rec.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                            rec.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                            rec.setAudioSamplingRate(16000)
                            rec.setAudioEncodingBitRate(32000)
                            rec.setMaxDuration(30000)
                            rec.setOutputFile(outFile.absolutePath)
                            rec.prepare()
                            rec.start()
                            voiceRecorder = rec
                            voiceRecordStartMs = System.currentTimeMillis()
                            result.success(mapOf("ok" to true))
                        } catch (e: Throwable) {
                            result.success(mapOf("ok" to false, "error" to (e.message ?: "Mic unavailable")))
                        }
                    }
                    "media.recordAudioStop" -> {
                        backgroundExecutor.execute {
                            try {
                                voiceRecorder?.apply {
                                    stop()
                                    release()
                                }
                                voiceRecorder = null
                                val file = voiceNoteFile
                                val durSec = ((System.currentTimeMillis() - voiceRecordStartMs) / 1000L).coerceAtLeast(1L)
                                if (file == null || !file.exists() || file.length() == 0L) {
                                    runOnUiThread { result.success(mapOf("ok" to false, "error" to "Empty audio recording")) }
                                    return@execute
                                }
                                val bytes = file.readBytes()
                                val b64 = Base64.encodeToString(bytes, Base64.NO_WRAP)
                                file.delete()
                                runOnUiThread {
                                    result.success(mapOf("ok" to true, "base64" to b64, "durationSec" to durSec))
                                }
                            } catch (e: Throwable) {
                                voiceRecorder = null
                                runOnUiThread { result.success(mapOf("ok" to false, "error" to (e.message ?: "Stop failed"))) }
                            }
                        }
                    }
                    "media.playAudioBase64" -> {
                        val b64 = call.argument<String>("base64") ?: ""
                        backgroundExecutor.execute {
                            try {
                                audioPlayer?.release()
                                val bytes = Base64.decode(b64, Base64.DEFAULT)
                                val tmp = File(cacheDir, "dm_play_${System.currentTimeMillis()}.m4a")
                                FileOutputStream(tmp).use { it.write(bytes) }
                                val mp = MediaPlayer()
                                mp.setDataSource(tmp.absolutePath)
                                mp.setOnCompletionListener {
                                    it.release()
                                    tmp.delete()
                                }
                                mp.prepare()
                                mp.start()
                                audioPlayer = mp
                                runOnUiThread { result.success(true) }
                            } catch (_: Throwable) {
                                runOnUiThread { result.success(false) }
                            }
                        }
                    }
                    "music.downloadTrack" -> {
                        val id = (call.argument<String>("id") ?: "track").replace(Regex("[^a-zA-Z0-9_-]"), "_")
                        val streamUrl = call.argument<String>("streamUrl") ?: ""
                        if (streamUrl.isBlank()) {
                            result.success(mapOf("ok" to false, "error" to "Missing stream URL"))
                        } else {
                            backgroundExecutor.execute {
                                try {
                                    val dir = File(filesDir, "downloaded_music").apply { mkdirs() }
                                    val dest = File(dir, "$id.m4a")
                                    val tmp = File(dir, "$id.tmp")
                                    if (tmp.exists()) tmp.delete()
                                    val conn = (URL(streamUrl).openConnection() as HttpURLConnection).apply {
                                        connectTimeout = 15000
                                        readTimeout = 60000
                                        instanceFollowRedirects = true
                                        connect()
                                    }
                                    if (conn.responseCode >= 400) {
                                        runOnUiThread {
                                            result.success(mapOf("ok" to false, "error" to "HTTP ${conn.responseCode}"))
                                        }
                                        return@execute
                                    }
                                    conn.inputStream.use { inp ->
                                        FileOutputStream(tmp).use { out -> inp.copyTo(out) }
                                    }
                                    if (dest.exists()) dest.delete()
                                    if (!tmp.renameTo(dest)) {
                                        tmp.copyTo(dest, overwrite = true)
                                        tmp.delete()
                                    }
                                    runOnUiThread {
                                        result.success(
                                            mapOf(
                                                "ok" to true,
                                                "localPath" to dest.absolutePath,
                                                "sizeBytes" to dest.length()
                                            )
                                        )
                                    }
                                } catch (e: Throwable) {
                                    runOnUiThread {
                                        result.success(mapOf("ok" to false, "error" to (e.message ?: "Download failed")))
                                    }
                                }
                            }
                        }
                    }
                    "music.deleteTrack" -> {
                        val localPath = call.argument<String>("localPath") ?: ""
                        backgroundExecutor.execute {
                            val deleted = try {
                                if (localPath.isNotBlank()) File(localPath).delete() else false
                            } catch (_: Throwable) {
                                false
                            }
                            runOnUiThread { result.success(deleted) }
                        }
                    }
                    "music.scanPhoneLibrary" -> {
                        backgroundExecutor.execute {
                            val list = scanSafePhoneMusicFolders()
                            runOnUiThread { result.success(list) }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.mastiplay/apk_events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    apkEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    apkEventSink = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.mastiplay/voice_tx_events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    voiceTxSink = events
                }

                override fun onCancel(arguments: Any?) {
                    voiceTxSink = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.mastiplay/call_events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    callEventSink = events
                    audioEngine.onExternalCallStateChanged = { inCall, muted ->
                        runOnUiThread {
                            callEventSink?.success(mapOf("inCall" to inCall, "muted" to muted))
                        }
                    }
                }

                override fun onCancel(arguments: Any?) {
                    callEventSink = null
                    audioEngine.onExternalCallStateChanged = null
                }
            })
    }

    private fun scanSafePhoneVideoFolders(): List<Map<String, Any>> {
        val out = mutableListOf<Map<String, Any>>()
        try {
            val projection = arrayOf(
                MediaStore.Video.Media._ID,
                MediaStore.Video.Media.TITLE,
                MediaStore.Video.Media.DURATION,
                MediaStore.Video.Media.DATA
            )
            contentResolver.query(
                MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
                projection,
                null,
                null,
                "${MediaStore.Video.Media.DATE_ADDED} DESC"
            )?.use { cursor ->
                val idCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media._ID)
                val titleCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.TITLE)
                val durCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DURATION)
                val dataCol = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DATA)
                while (cursor.moveToNext() && out.size < 80) {
                    val path = cursor.getString(dataCol) ?: continue
                    val file = File(path)
                    if (!file.exists()) continue
                    val title = (cursor.getString(titleCol) ?: file.nameWithoutExtension).trim()
                    val durSec = (cursor.getLong(durCol) / 1000L).toInt().coerceAtLeast(1)
                    out.add(
                        mapOf(
                            "id" to "vid_${cursor.getLong(idCol)}",
                            "title" to title,
                            "localPath" to path,
                            "durationSec" to durSec
                        )
                    )
                }
            }
        } catch (_: Throwable) {}
        return out
    }

    private fun scanSafePhoneMusicFolders(): List<Map<String, Any>> {
        val out = mutableListOf<Map<String, Any>>()
        val seenPaths = HashSet<String>()
        val blockedSegments = listOf(
            "call", "recording", "recordings", "voicerecorder", "sound_recorder",
            "whatsapp", "telegram", "notifications", "alarms", "ringtones", "/record/", "/rec/"
        )
        val safeFolderTokens = listOf(
            "/music", "/download", "/downloads", "/audio", "/songs", "/mp3",
            "/bluetooth", "/shareit", "/snaptube", "/vidmate", "/media"
        )
        val allowedExts = listOf(".mp3", ".m4a", ".aac", ".wav", ".ogg", ".flac", ".opus")
        try {
            val projection = arrayOf(
                MediaStore.Audio.Media._ID,
                MediaStore.Audio.Media.TITLE,
                MediaStore.Audio.Media.ARTIST,
                MediaStore.Audio.Media.DURATION,
                MediaStore.Audio.Media.DATA,
                MediaStore.Audio.Media.IS_MUSIC
            )
            contentResolver.query(
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                projection,
                null,
                null,
                "${MediaStore.Audio.Media.DATE_ADDED} DESC"
            )?.use { cursor ->
                val idCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
                val titleCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
                val artistCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
                val durCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
                val dataCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATA)
                val isMusicCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.IS_MUSIC)
                while (cursor.moveToNext() && out.size < 160) {
                    val path = cursor.getString(dataCol) ?: continue
                    val lower = path.lowercase()
                    if (blockedSegments.any { lower.contains(it) }) continue
                    if (!allowedExts.any { lower.endsWith(it) }) continue
                    val isMusic = cursor.getInt(isMusicCol) != 0
                    val inSafeFolder = safeFolderTokens.any { lower.contains(it) }
                    if (!isMusic && !inSafeFolder) continue
                    val file = File(path)
                    if (!file.exists() || !file.canRead()) continue
                    val durSec = (cursor.getLong(durCol) / 1000L).toInt()
                    if (durSec in 1..4) continue
                    if (!seenPaths.add(path)) continue
                    val title = (cursor.getString(titleCol) ?: file.nameWithoutExtension).trim()
                    val artist = (cursor.getString(artistCol) ?: "Local Library").trim()
                    out.add(
                        mapOf(
                            "id" to "local_${cursor.getLong(idCol)}",
                            "title" to title.ifEmpty { file.nameWithoutExtension },
                            "artist" to artist.ifEmpty { "Phone Music" },
                            "artworkUrl" to "",
                            "streamUrl" to path,
                            "localPath" to path,
                            "durationSec" to durSec.coerceAtLeast(1),
                            "badge" to "Phone Music"
                        )
                    )
                }
            }
        } catch (_: Throwable) {}

        // Direct folder scan fallback for unindexed downloads/Music on Android 6-17
        try {
            val roots = listOf(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC),
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
            )
            fun scanDir(dir: File, depth: Int) {
                if (out.size >= 160 || depth > 2 || !dir.exists() || !dir.isDirectory) return
                val entries = dir.listFiles() ?: return
                for (f in entries) {
                    if (out.size >= 160) break
                    val lower = f.absolutePath.lowercase()
                    if (blockedSegments.any { lower.contains(it) }) continue
                    if (f.isDirectory) {
                        scanDir(f, depth + 1)
                    } else if (f.isFile && f.canRead() && allowedExts.any { lower.endsWith(it) } && seenPaths.add(f.absolutePath)) {
                        out.add(
                            mapOf(
                                "id" to "file_${f.absolutePath.hashCode()}",
                                "title" to f.nameWithoutExtension,
                                "artist" to "Phone Music",
                                "artworkUrl" to "",
                                "streamUrl" to f.absolutePath,
                                "localPath" to f.absolutePath,
                                "durationSec" to 180,
                                "badge" to "Phone Music"
                            )
                        )
                    }
                }
            }
            for (r in roots) {
                if (r != null) scanDir(r, 0)
            }
        } catch (_: Throwable) {}
        return out
    }

    private fun evaluateImageSafety(filePath: String, includeBase64: Boolean): Map<String, Any> {
        return try {
            val file = File(filePath)
            if (!file.exists()) return mapOf("safe" to false, "error" to "Image not found", "skinRatio" to 0.0)
            val lowerName = file.name.lowercase()
            val badTokens = listOf("porn", "xxx", "nude", "naked", "nsfw", "hentai", "sex", "ashlil", "nangi")
            if (badTokens.any { lowerName.contains(it) }) {
                return mapOf("safe" to false, "skinRatio" to 1.0, "reason" to "Blocked explicit image filename")
            }

            val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(filePath, opts)
            val maxDim = maxOf(opts.outWidth, opts.outHeight).coerceAtLeast(1)
            val sample = (maxDim / 512).coerceAtLeast(1)
            val decOpts = BitmapFactory.Options().apply { inSampleSize = sample }
            val bmp = BitmapFactory.decodeFile(filePath, decOpts)
                ?: return mapOf("safe" to false, "error" to "Unreadable image", "skinRatio" to 0.0)

            val probe = Bitmap.createScaledBitmap(bmp, 72, 72, true)
            var skinPixels = 0
            val totalPixels = 72 * 72
            for (y in 0 until 72) {
                for (x in 0 until 72) {
                    val px = probe.getPixel(x, y)
                    val r = (px shr 16) and 0xff
                    val g = (px shr 8) and 0xff
                    val b = px and 0xff
                    val cb = 128 - 0.168736 * r - 0.331264 * g + 0.5 * b
                    val cr = 128 + 0.5 * r - 0.418688 * g - 0.081312 * b
                    if (r > 95 && g > 40 && b > 20 && cb in 77.0..127.0 && cr in 133.0..173.0) {
                        skinPixels++
                    }
                }
            }
            val skinRatio = skinPixels.toDouble() / totalPixels.toDouble()
            val isSafe = skinRatio <= 0.62
            val outMap = mutableMapOf<String, Any>(
                "safe" to isSafe,
                "skinRatio" to skinRatio,
                "name" to file.name
            )
            if (!isSafe) {
                outMap["reason"] = "Blocked by MastiPlay DP/Photo Filter: Explicit or inappropriate image detected."
            } else if (includeBase64) {
                val isGif = lowerName.endsWith(".gif")
                if (isGif && file.length() <= 5L * 1024L * 1024L) {
                    val rawBytes = file.readBytes()
                    outMap["mime"] = "image/gif"
                    outMap["base64"] = Base64.encodeToString(rawBytes, Base64.NO_WRAP)
                } else {
                    val scaleDown = if (bmp.width > 320 || bmp.height > 320) {
                        val ratio = minOf(320f / bmp.width, 320f / bmp.height)
                        Bitmap.createScaledBitmap(
                            bmp,
                            (bmp.width * ratio).toInt().coerceAtLeast(1),
                            (bmp.height * ratio).toInt().coerceAtLeast(1),
                            true
                        )
                    } else null
                    val targetBmp = scaleDown ?: bmp
                    val out = ByteArrayOutputStream()
                    targetBmp.compress(Bitmap.CompressFormat.JPEG, 68, out)
                    scaleDown?.recycle()
                    outMap["mime"] = "image/jpeg"
                    outMap["base64"] = Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
                }
            }
            probe.recycle()
            bmp.recycle()
            outMap
        } catch (e: Throwable) {
            mapOf("safe" to false, "error" to (e.message ?: "Image check failed"), "skinRatio" to 0.0)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val callback = pendingPickerResult ?: return
        val mode = pendingPickerMode
        pendingPickerResult = null
        pendingPickerMode = null

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            callback.success(null)
            return
        }

        val uri: Uri = data.data!!
        if (requestCode == REQ_PICK_VIDEO && mode == "video") {
            try {
                contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            } catch (_: Throwable) {}
            callback.success(uri.toString())
        } else if (requestCode == REQ_PICK_APK && mode == "apk") {
            try {
                val apkDir = File(cacheDir, "apks").apply { mkdirs() }
                val tempDest = File(apkDir, "picked_${System.currentTimeMillis()}.apk")
                contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(tempDest).use { output -> input.copyTo(output) }
                }
                val installResult = apkInstaller.installApkFromPath(tempDest.absolutePath, null)
                callback.success(installResult)
            } catch (e: Throwable) {
                callback.success(mapOf("ok" to false, "error" to (e.message ?: "APK import failed")))
            }
        } else if (requestCode == REQ_PICK_IMAGE && mode == "image") {
            try {
                val bgDir = File(cacheDir, "bg").apply { mkdirs() }
                val mime = (contentResolver.getType(uri) ?: "").lowercase()
                val ext = if (mime.contains("gif") || uri.toString().lowercase().contains(".gif")) "gif" else "jpg"
                val dest = File(bgDir, "room_bg_${System.currentTimeMillis()}.$ext")
                contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(dest).use { output -> input.copyTo(output) }
                }
                callback.success(dest.absolutePath)
            } catch (_: Throwable) {
                callback.success(null)
            }
        } else {
            callback.success(null)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == "com.mastiplay.ACTION_APK_INSTALL_RESULT") {
            apkEventSink?.success(mapOf("event" to "apk_install_committed"))
        }
    }

    override fun onResume() {
        super.onResume()
        window.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun onPause() {
        window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        super.onPause()
    }

    override fun onDestroy() {
        window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (::audioEngine.isInitialized) {
            audioEngine.stopDspLoopback()
        }
        super.onDestroy()
    }
}
