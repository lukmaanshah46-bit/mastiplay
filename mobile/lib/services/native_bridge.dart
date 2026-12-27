import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Bridges Flutter to Android's multi-threaded MastiAudioEngine,
/// ApkPluginInstaller, and LauncherBrandingManager.
class NativeBridge {
  static const MethodChannel _channel = MethodChannel('com.mastiplay/native_engine');
  static const EventChannel _apkEvents = EventChannel('com.mastiplay/apk_events');
  static const EventChannel _voiceTxEvents = EventChannel('com.mastiplay/voice_tx_events');
  static const EventChannel _callEvents = EventChannel('com.mastiplay/call_events');

  Stream<String> get voiceTxFrames => isAndroidNative
      ? _voiceTxEvents.receiveBroadcastStream().where((e) => e is String).cast<String>()
      : const Stream<String>.empty();

  Stream<Map<String, dynamic>> get callStateEvents => isAndroidNative
      ? _callEvents
          .receiveBroadcastStream()
          .where((e) => e is Map)
          .map((e) => Map<String, dynamic>.from(e as Map))
      : const Stream<Map<String, dynamic>>.empty();

  Stream<Map<String, dynamic>> get apkProgressEvents => isAndroidNative
      ? _apkEvents
          .receiveBroadcastStream()
          .where((e) => e is Map)
          .map((e) => Map<String, dynamic>.from(e as Map))
      : const Stream<Map<String, dynamic>>.empty();

  bool get isAndroidNative => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<Map<String, dynamic>> getDeviceBuildInfo() async {
    if (!isAndroidNative) {
      return {'abi': 'arm64-v8a', 'versionCode': 7018, 'versionName': '1.0.16'};
    }
    try {
      final res = await _channel.invokeMethod('device.buildInfo');
      return Map<String, dynamic>.from(res as Map);
    } catch (_) {
      return {'abi': 'arm64-v8a', 'versionCode': 7018, 'versionName': '1.0.16'};
    }
  }

  Future<Map<String, dynamic>> autoConfigureDevice() async {
    if (!isAndroidNative) {
      return {'ok': true, 'abi': 'arm64-v8a', 'profile': 'web_desktop', 'autoConfigured': true};
    }
    try {
      final res = await _channel.invokeMethod('device.autoConfigure');
      return Map<String, dynamic>.from(res as Map);
    } catch (_) {
      return await getDeviceBuildInfo();
    }
  }

  Future<Map<String, dynamic>> configureAudioSession({bool speakerOn = true}) async {
    if (!isAndroidNative) return {'mediaAudioIsolated': true, 'speakerEnabled': speakerOn};
    final res = await _channel.invokeMethod('audio.configureSession', {'speakerOn': speakerOn});
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> startVoiceDsp({bool localMonitor = false}) async {
    if (!isAndroidNative) return {'running': true, 'mediaAudioIsolated': true};
    final res = await _channel.invokeMethod('audio.start', {'localMonitor': localMonitor});
    return Map<String, dynamic>.from(res as Map);
  }

  Future<void> stopVoiceDsp() async {
    if (!isAndroidNative) return;
    await _channel.invokeMethod('audio.stop');
  }

  Future<Map<String, dynamic>> startRelayPlayback({bool speakerOn = true}) async {
    if (!isAndroidNative) return {'relayPlaying': true};
    final res = await _channel.invokeMethod('audio.startRelayPlayback', {'speakerOn': speakerOn});
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> startRelayCapture({required String roomTitle, bool speakerOn = true}) async {
    if (!isAndroidNative) return {'ok': true, 'running': true};
    final res = await _channel.invokeMethod('audio.startRelayCapture', {
      'roomTitle': roomTitle,
      'speakerOn': speakerOn,
    });
    return Map<String, dynamic>.from(res as Map);
  }

  Future<void> stopRelayCapture() async {
    if (!isAndroidNative) return;
    await _channel.invokeMethod('audio.stopRelayCapture');
  }

  Future<void> pushRelayFrame(String fromUserId, String base64Data) async {
    if (!isAndroidNative || fromUserId.isEmpty || base64Data.isEmpty) return;
    await _channel.invokeMethod('audio.pushRelayFrame', {
      'fromUserId': fromUserId,
      'data': base64Data,
    });
  }

  Future<void> stopRelayAll() async {
    if (!isAndroidNative) return;
    await _channel.invokeMethod('audio.stopRelayAll');
  }

  Future<void> setMicMuted(bool muted) async {
    if (!isAndroidNative) return;
    await _channel.invokeMethod('audio.setMicMuted', {'muted': muted});
  }

  Future<void> setSpeakerEnabled(bool enabled) async {
    if (!isAndroidNative) return;
    await _channel.invokeMethod('audio.setSpeakerEnabled', {'enabled': enabled});
  }

  Future<void> setVoiceChanger(String preset) async {
    if (!isAndroidNative) return;
    await _channel.invokeMethod('audio.setVoiceChanger', {'preset': preset});
  }

  Future<void> setNoiseCancellation(bool enabled) async {
    if (!isAndroidNative) return;
    await _channel.invokeMethod('audio.setNoiseCancellation', {'enabled': enabled});
  }

  Future<void> configureVoiceTuning(Map<String, dynamic> tuning) async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod('audio.configureTuning', tuning);
    } catch (_) {}
  }

  Future<Map<String, dynamic>> audioStatus() async {
    if (!isAndroidNative) return {'micLevel': 0.0, 'running': false};
    final res = await _channel.invokeMethod('audio.status');
    return Map<String, dynamic>.from(res as Map);
  }

  Future<bool> canInstallApks() async {
    if (!isAndroidNative) return false;
    return (await _channel.invokeMethod<bool>('apk.canInstall')) ?? false;
  }

  Future<void> openApkInstallSettings() async {
    if (!isAndroidNative) return;
    await _channel.invokeMethod('apk.openPermissionSettings');
  }

  Future<bool> isApkInstalled(String packageName) async {
    if (!isAndroidNative) return false;
    return (await _channel.invokeMethod<bool>('apk.isInstalled', {'packageName': packageName})) ?? false;
  }

  Future<bool> launchApk(String packageName, {bool adjacentMode = true}) async {
    if (!isAndroidNative) return false;
    return (await _channel.invokeMethod<bool>('apk.launch', {
          'packageName': packageName,
          'adjacentMode': adjacentMode,
        })) ??
        false;
  }

  Future<Map<String, dynamic>> installApkFile(String filePath, {String? sha256}) async {
    if (!isAndroidNative) {
      return {'ok': false, 'error': 'APK installation requires Android device'};
    }
    final res = await _channel.invokeMethod('apk.install', {
      'filePath': filePath,
      'sha256': sha256,
    });
    return Map<String, dynamic>.from(res as Map);
  }

  Future<List<Map<String, dynamic>>> listLocalApks() async {
    if (!isAndroidNative) return [];
    final res = await _channel.invokeMethod('apk.listLocal');
    if (res is List) {
      return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> listInstalledUserApps() async {
    if (!isAndroidNative) return [];
    final res = await _channel.invokeMethod('apk.listInstalled');
    if (res is List) {
      return res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return [];
  }

  Future<Map<String, dynamic>?> pickAndInstallApk() async {
    if (!isAndroidNative) {
      return {'ok': false, 'error': 'Local APK installer works on Android devices'};
    }
    final res = await _channel.invokeMethod('apk.pickAndInstall');
    if (res == null) return null;
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> selfUpdateFromUrl(String downloadUrl) async {
    if (!isAndroidNative) {
      return {'ok': false, 'error': 'In-app APK update runs on Android devices'};
    }
    final res = await _channel.invokeMethod('apk.selfUpdate', {'downloadUrl': downloadUrl});
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> downloadUpdateApk(String downloadUrl) async {
    if (!isAndroidNative) {
      return {'ok': false, 'error': 'In-app APK download runs on Android devices'};
    }
    final res = await _channel.invokeMethod('apk.downloadUpdate', {'downloadUrl': downloadUrl});
    return Map<String, dynamic>.from(res as Map);
  }

  Future<String?> pickLocalVideoUri() async {
    if (!isAndroidNative) return null;
    return _channel.invokeMethod<String>('media.pickLocalVideo');
  }

  Future<List<Map<String, dynamic>>> scanPhoneVideos() async {
    if (!isAndroidNative) return [];
    final res = await _channel.invokeMethod('media.scanPhoneVideos');
    return (res as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<String?> pickLocalImagePath() async {
    if (!isAndroidNative) return null;
    return _channel.invokeMethod<String>('media.pickLocalImage');
  }

  Future<Map<String, dynamic>> checkImageSafety(String path) async {
    if (!isAndroidNative) return {'safe': true, 'skinRatio': 0.0};
    try {
      final res = await _channel.invokeMethod('media.checkImageSafety', {'path': path});
      return Map<String, dynamic>.from(res as Map);
    } catch (_) {
      return {'safe': true, 'skinRatio': 0.0};
    }
  }

  Future<Map<String, dynamic>> encodeSafeImageBase64(String path) async {
    if (!isAndroidNative) return {'safe': false, 'error': 'Android only'};
    final res = await _channel.invokeMethod('media.imageToBase64', {'path': path});
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> startVoiceNoteRecord() async {
    if (!isAndroidNative) return {'ok': false, 'error': 'Android only'};
    final res = await _channel.invokeMethod('media.recordAudioStart');
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> stopVoiceNoteRecord() async {
    if (!isAndroidNative) return {'ok': false, 'error': 'Android only'};
    final res = await _channel.invokeMethod('media.recordAudioStop');
    return Map<String, dynamic>.from(res as Map);
  }

  Future<bool> playAudioBase64(String base64Audio) async {
    if (!isAndroidNative || base64Audio.isEmpty) return false;
    final res = await _channel.invokeMethod('media.playAudioBase64', {'base64': base64Audio});
    return res == true;
  }

  Future<Map<String, dynamic>> downloadMusicTrack(String id, String streamUrl) async {
    if (!isAndroidNative) return {'ok': false, 'error': 'Android only'};
    final res = await _channel.invokeMethod('music.downloadTrack', {'id': id, 'streamUrl': streamUrl});
    return Map<String, dynamic>.from(res as Map);
  }

  Future<bool> deleteMusicTrack(String localPath) async {
    if (!isAndroidNative || localPath.isEmpty) return false;
    final res = await _channel.invokeMethod('music.deleteTrack', {'localPath': localPath});
    return res == true;
  }

  Future<List<Map<String, dynamic>>> scanSafePhoneMusicLibrary() async {
    if (!isAndroidNative) return [];
    final res = await _channel.invokeMethod('music.scanPhoneLibrary');
    return (res as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> switchLauncherBranding(String alias) async {
    if (!isAndroidNative) return {'ok': true, 'activeAlias': alias, 'simulated': true};
    final res = await _channel.invokeMethod('branding.switchLauncher', {'alias': alias});
    return Map<String, dynamic>.from(res as Map);
  }

  Future<void> savePref(String key, String? value) async {
    if (!isAndroidNative) return;
    await _channel.invokeMethod('prefs.save', {'key': key, 'value': value});
  }

  Future<String?> loadPref(String key) async {
    if (!isAndroidNative) return null;
    return _channel.invokeMethod<String>('prefs.load', {'key': key});
  }

  Future<void> ytGoHome() async {
    if (!isAndroidNative) return;
    await _channel.invokeMethod('yt.goHome');
  }

  Future<void> ytLoadUrl(String url) async {
    if (!isAndroidNative) return;
    await _channel.invokeMethod('yt.loadUrl', {'url': url});
  }

  Future<String?> ytGetUrl() async {
    if (!isAndroidNative) return null;
    return _channel.invokeMethod<String>('yt.getUrl');
  }

  Future<void> ytToggleFullscreen(bool fullscreen) async {
    if (!isAndroidNative) return;
    await _channel.invokeMethod('yt.toggleFullscreen', {'fullscreen': fullscreen});
  }

  Future<void> ytSetLanguage(String langCode, String langName) async {
    if (!isAndroidNative) return;
    await _channel.invokeMethod('yt.setLanguage', {'langCode': langCode, 'langName': langName});
  }
}
