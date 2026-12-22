package com.mastiplay.mastiplay_app

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * App-in-App APK Installer & Launcher engine supporting Android 5.0 (API 21) through Android 16+.
 */
class ApkPluginInstaller(private val context: Context) {
    private val downloadExecutor = Executors.newSingleThreadExecutor()
    @Volatile
    private var cachedUserApps: List<Map<String, Any>>? = null

    fun downloadUpdateToCache(
        downloadUrl: String,
        onProgress: ((percent: Int, downloadedBytes: Long, totalBytes: Long) -> Unit)? = null,
        onDone: (Map<String, Any>) -> Unit
    ) {
        downloadExecutor.execute {
            try {
                val apkDir = File(context.filesDir, "apks").apply { mkdirs() }
                // Remove older cached update APKs so only the latest update is downloaded and kept
                apkDir.listFiles()?.forEach { existing ->
                    if (existing.isFile) existing.delete()
                }
                val tmp = File(apkDir, "mastiplay_update.apk.tmp")
                val dest = File(apkDir, "mastiplay_update.apk")

                val conn = (URL(downloadUrl).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 45000
                    readTimeout = 120000
                    useCaches = false
                    instanceFollowRedirects = true
                    setRequestProperty("Accept-Encoding", "identity")
                    setRequestProperty("Cache-Control", "no-cache, no-store, must-revalidate")
                    setRequestProperty("Pragma", "no-cache")
                    connect()
                }
                if (conn.responseCode >= 400) {
                    onDone(mapOf("ok" to false, "error" to "Server returned HTTP ${conn.responseCode}"))
                    return@execute
                }
                val expectedLen = conn.contentLengthLong
                var totalRead = 0L
                var lastPct = -1
                var lastBytesEmit = 0L
                val buf = ByteArray(65536)
                conn.inputStream.use { input ->
                    FileOutputStream(tmp).use { output ->
                        while (true) {
                            val n = input.read(buf)
                            if (n <= 0) break
                            output.write(buf, 0, n)
                            totalRead += n
                            val pct = if (expectedLen > 0) ((totalRead * 100L) / expectedLen).toInt().coerceIn(0, 100) else 0
                            if (pct != lastPct || totalRead - lastBytesEmit >= 262144L) {
                                lastPct = pct
                                lastBytesEmit = totalRead
                                onProgress?.invoke(pct, totalRead, expectedLen)
                            }
                        }
                    }
                }
                onProgress?.invoke(100, totalRead, if (expectedLen > 0) expectedLen else totalRead)
                if (expectedLen > 0 && tmp.length() != expectedLen) {
                    val got = tmp.length()
                    tmp.delete()
                    onDone(mapOf("ok" to false, "error" to "Incomplete APK download ($got / $expectedLen bytes). Please retry."))
                    return@execute
                }
                val pkgInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    context.packageManager.getPackageArchiveInfo(tmp.absolutePath, PackageManager.PackageInfoFlags.of(0))
                } else {
                    @Suppress("DEPRECATION")
                    context.packageManager.getPackageArchiveInfo(tmp.absolutePath, 0)
                }
                if (pkgInfo == null || pkgInfo.packageName.isNullOrBlank()) {
                    tmp.delete()
                    onDone(mapOf("ok" to false, "error" to "Downloaded file is corrupted or blocked by network. Please retry."))
                    return@execute
                }
                val downloadedCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    pkgInfo.longVersionCode
                } else {
                    @Suppress("DEPRECATION")
                    pkgInfo.versionCode.toLong()
                }
                if (dest.exists()) dest.delete()
                if (!tmp.renameTo(dest)) {
                    tmp.copyTo(dest, overwrite = true)
                    tmp.delete()
                }
                onDone(
                    mapOf(
                        "ok" to true,
                        "downloadedPath" to dest.absolutePath,
                        "sizeBytes" to dest.length(),
                        "versionName" to (pkgInfo.versionName ?: ""),
                        "versionCode" to downloadedCode
                    )
                )
            } catch (e: Throwable) {
                onDone(mapOf("ok" to false, "error" to (e.message ?: "Update download failed")))
            }
        }
    }

    fun downloadAndSelfUpdate(
        downloadUrl: String,
        onProgress: ((percent: Int, downloadedBytes: Long, totalBytes: Long) -> Unit)? = null,
        onDone: (Map<String, Any>) -> Unit
    ) {
        if (!canRequestPackageInstalls()) {
            openInstallPermissionSettings()
            onDone(
                mapOf(
                    "ok" to false,
                    "requiresPermission" to true,
                    "message" to "Allow MastiPlay to install in-app updates in Settings"
                )
            )
            return
        }

        downloadUpdateToCache(downloadUrl, onProgress) { dl ->
            if (dl["ok"] != true) {
                onDone(dl)
                return@downloadUpdateToCache
            }
            val downloadedPath = dl["downloadedPath"]?.toString()
            if (downloadedPath.isNullOrBlank()) {
                onDone(mapOf("ok" to false, "error" to "Downloaded APK path missing"))
                return@downloadUpdateToCache
            }
            val res = installApkFromPath(downloadedPath, null)
            onDone(res)
        }
    }

    fun canRequestPackageInstalls(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    fun openInstallPermissionSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}")
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
        }
    }

    fun isPackageInstalled(packageName: String): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.packageManager.getPackageInfo(
                    packageName,
                    PackageManager.PackageInfoFlags.of(0)
                )
            } else {
                @Suppress("DEPRECATION")
                context.packageManager.getPackageInfo(packageName, 0)
            }
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }
    }

    fun launchInstalledApk(packageName: String, adjacentMode: Boolean = false): Boolean {
        val launchIntent = context.packageManager.getLaunchIntentForPackage(packageName) ?: return false
        launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (adjacentMode && Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            launchIntent.addFlags(Intent.FLAG_ACTIVITY_LAUNCH_ADJACENT)
        }
        context.startActivity(launchIntent)
        return true
    }

    private fun drawableToPngBytes(drawable: Drawable?): ByteArray? {
        if (drawable == null) return null
        return try {
            val w = 48
            val h = 48
            val bmp = if (drawable is BitmapDrawable && drawable.bitmap != null) {
                Bitmap.createScaledBitmap(drawable.bitmap, w, h, true)
            } else {
                val created = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                val canvas = Canvas(created)
                drawable.setBounds(0, 0, canvas.width, canvas.height)
                drawable.draw(canvas)
                created
            }
            val out = ByteArrayOutputStream()
            bmp.compress(Bitmap.CompressFormat.PNG, 90, out)
            out.toByteArray()
        } catch (_: Throwable) {
            null
        }
    }

    fun readApkMetadata(apkFilePath: String): Map<String, Any> {
        val file = File(apkFilePath)
        val pm = context.packageManager
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageArchiveInfo(apkFilePath, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageArchiveInfo(apkFilePath, 0)
        }
        val appInfo = info?.applicationInfo?.apply {
            sourceDir = apkFilePath
            publicSourceDir = apkFilePath
        }
        val label = appInfo?.let { pm.getApplicationLabel(it).toString() } ?: file.nameWithoutExtension
        return mapOf(
            "name" to label,
            "packageName" to (info?.packageName ?: ""),
            "versionName" to (info?.versionName ?: "1.0"),
            "path" to apkFilePath,
            "sizeBytes" to file.length(),
            "installed" to (info?.packageName?.let { isPackageInstalled(it) } ?: false)
        )
    }

    fun installApkFromPath(apkFilePath: String, expectedSha256: String? = null): Map<String, Any> {
        val apkFile = File(apkFilePath)
        if (!apkFile.exists()) {
            return mapOf("ok" to false, "error" to "APK file not found at $apkFilePath")
        }

        if (!expectedSha256.isNullOrBlank()) {
            val actualHash = sha256Of(apkFile)
            if (!actualHash.equals(expectedSha256, ignoreCase = true)) {
                return mapOf("ok" to false, "error" to "SHA-256 verification failed")
            }
        }

        if (!canRequestPackageInstalls()) {
            openInstallPermissionSettings()
            return mapOf(
                "ok" to false,
                "requiresPermission" to true,
                "message" to "Please allow MastiPlay to install app plugins in Settings"
            )
        }

        val meta = readApkMetadata(apkFilePath)
        // Ensure a mirror in externalFilesDir/apks exists for strict ColorOS 6 / Realme / MIUI Android 7-9 installers
        val installTarget = prepareAccessibleApkCopy(apkFile)
        return try {
            val intentRes = installViaIntent(installTarget)
            intentRes + meta
        } catch (_: Throwable) {
            try {
                installViaIntent(apkFile) + meta
            } catch (_: Throwable) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                    installViaSession(installTarget) + meta
                } else {
                    mapOf("ok" to false, "error" to "Unable to launch package installer")
                }
            }
        }
    }

    private fun prepareAccessibleApkCopy(apkFile: File): File {
        return try {
            val extDir = context.getExternalFilesDir("apks")
            if (extDir != null) {
                extDir.mkdirs()
                val extCopy = File(extDir, apkFile.name)
                if (extCopy.absolutePath != apkFile.absolutePath) {
                    apkFile.copyTo(extCopy, overwrite = true)
                }
                if (extCopy.exists() && extCopy.length() == apkFile.length()) {
                    return extCopy
                }
            }
            apkFile
        } catch (_: Throwable) {
            apkFile
        }
    }

    private fun installViaSession(apkFile: File): Map<String, Any> {
        val packageInstaller = context.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        val sessionId = packageInstaller.createSession(params)
        val session = packageInstaller.openSession(sessionId)

        FileInputStream(apkFile).use { input ->
            session.openWrite("mastiplay_plugin.apk", 0, apkFile.length()).use { output ->
                input.copyTo(output)
                session.fsync(output)
            }
        }

        val callbackIntent = Intent(context, MainActivity::class.java).apply {
            action = "com.mastiplay.ACTION_APK_INSTALL_RESULT"
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val statusReceiver = PendingIntent.getActivity(context, sessionId, callbackIntent, flags)
        session.commit(statusReceiver.intentSender)
        session.close()
        return mapOf("ok" to true, "mode" to "PackageInstaller.Session", "sessionId" to sessionId)
    }

    private fun installViaIntent(apkFile: File): Map<String, Any> {
        val uri = FileProvider.getUriForFile(
            context,
            "${context.packageName}.fileprovider",
            apkFile
        )
        // On Android 7-9 (ColorOS 6 / Realme 1, MIUI, etc.) ACTION_INSTALL_PACKAGE is the primary OEM installer action
        if (Build.VERSION.SDK_INT <= Build.VERSION_CODES.P) {
            try {
                @Suppress("DEPRECATION")
                val legacyIntent = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
                    data = uri
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    putExtra(Intent.EXTRA_NOT_UNKNOWN_SOURCE, true)
                    putExtra(Intent.EXTRA_INSTALLER_PACKAGE_NAME, context.packageName)
                }
                context.startActivity(legacyIntent)
                return mapOf("ok" to true, "mode" to "ActionInstallPackageLegacy")
            } catch (_: Throwable) {
                // Fall through to ACTION_VIEW below
            }
        }
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(intent)
        return mapOf("ok" to true, "mode" to "FileProviderIntent")
    }

    private fun sha256Of(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        FileInputStream(file).use { stream ->
            val buffer = ByteArray(8192)
            var bytes = stream.read(buffer)
            while (bytes != -1) {
                digest.update(buffer, 0, bytes)
                bytes = stream.read(buffer)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    fun listLocalApkFiles(): List<Map<String, Any>> {
        val found = mutableListOf<Map<String, Any>>()
        val candidateDirs = listOfNotNull(
            File(context.cacheDir, "apks"),
            File(context.filesDir, "apks"),
            context.getExternalFilesDir("apks"),
            File("/sdcard/Download"),
            File("/storage/emulated/0/Download")
        ).distinctBy { it.absolutePath }

        for (dir in candidateDirs) {
            if (!dir.exists() || !dir.isDirectory) continue
            val files = dir.listFiles { f -> f.isFile && f.name.endsWith(".apk", ignoreCase = true) } ?: continue
            for (f in files) {
                found.add(readApkMetadata(f.absolutePath))
            }
        }
        return found
    }

    fun listInstalledUserApps(forceRefresh: Boolean = false): List<Map<String, Any>> {
        val existing = cachedUserApps
        if (!forceRefresh && existing != null) return existing
        val pm = context.packageManager
        val packages = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getInstalledPackages(PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.getInstalledPackages(0)
        }

        val apps = mutableListOf<Map<String, Any>>()
        for (pkg in packages) {
            val appInfo = pkg.applicationInfo ?: continue
            if (pkg.packageName == context.packageName) continue
            val isSystem = (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
            val isUpdatedSystem = (appInfo.flags and ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) != 0
            if (isSystem && !isUpdatedSystem) continue
            if (pm.getLaunchIntentForPackage(pkg.packageName) == null) continue

            val entry = mutableMapOf<String, Any>(
                "name" to pm.getApplicationLabel(appInfo).toString(),
                "packageName" to pkg.packageName,
                "versionName" to (pkg.versionName ?: "1.0"),
                "installed" to true
            )
            drawableToPngBytes(pm.getApplicationIcon(appInfo))?.let { bytes ->
                entry["iconBytes"] = bytes
            }
            apps.add(entry)
        }
        val sorted = apps.sortedBy { (it["name"] as String).lowercase() }
        cachedUserApps = sorted
        return sorted
    }
}
