import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';

final Map<String, MemoryImage> _safeAvatarMemoryCache = {};

ImageProvider? safeAvatarProvider(String? url, {String? localPath}) {
  final lp = (localPath ?? '').trim();
  if (lp.isNotEmpty) {
    try {
      final f = File(lp);
      if (f.existsSync()) return FileImage(f);
    } catch (_) {}
  }
  final raw = (url ?? '').trim();
  if (raw.isEmpty) return null;
  if (raw.startsWith('data:image/') && raw.contains(';base64,')) {
    final cached = _safeAvatarMemoryCache[raw];
    if (cached != null) return cached;
    try {
      final b64 = raw.split(';base64,').last;
      final img = MemoryImage(base64Decode(b64));
      if (_safeAvatarMemoryCache.length >= 60) {
        _safeAvatarMemoryCache.remove(_safeAvatarMemoryCache.keys.first);
      }
      _safeAvatarMemoryCache[raw] = img;
      return img;
    } catch (_) {
      return null;
    }
  }
  if (raw.startsWith('http://') || raw.startsWith('https://')) {
    return NetworkImage(raw);
  }
  if (raw.startsWith('/api/')) {
    return NetworkImage('https://mastiplay-backend-production-dbc12986.up.railway.app$raw');
  }
  if (raw.startsWith('/')) {
    try {
      final f = File(raw);
      if (f.existsSync()) return FileImage(f);
    } catch (_) {}
  }
  return null;
}

Color parseColorHex(String? hex, Color fallback) {
  if (hex == null || hex.isEmpty) return fallback;
  final clean = hex.replaceFirst('#', '').trim();
  if (clean.length != 6 && clean.length != 8) return fallback;
  return Color(int.parse(clean.length == 6 ? 'FF$clean' : clean, radix: 16));
}

class MastiTheme {
  final String id;
  final String name;
  final bool isPaid;
  final int priceCoins;
  final Color primary;
  final Color secondary;
  final Color background;
  final Color surface;
  final Color accent;
  final String wallpaperUrl;
  final bool isDark;

  const MastiTheme({
    required this.id,
    required this.name,
    required this.isPaid,
    required this.priceCoins,
    required this.primary,
    required this.secondary,
    required this.background,
    required this.surface,
    required this.accent,
    this.wallpaperUrl = '',
    required this.isDark,
  });

  factory MastiTheme.fromJson(Map<String, dynamic> json) {
    return MastiTheme(
      id: json['id'] ?? 'neon_pulse',
      name: json['name'] ?? 'Neon Pulse',
      isPaid: json['isPaid'] == true,
      priceCoins: (json['priceCoins'] ?? 0) as int,
      primary: parseColorHex(json['primaryHex'], const Color(0xFFFF2E93)),
      secondary: parseColorHex(json['secondaryHex'], const Color(0xFF6C5CE7)),
      background: parseColorHex(json['backgroundHex'], const Color(0xFF0D0B1A)),
      surface: parseColorHex(json['surfaceHex'], const Color(0xFF18142E)),
      accent: parseColorHex(json['accentHex'], const Color(0xFF00E5FF)),
      wallpaperUrl: json['wallpaperUrl']?.toString() ?? '',
      isDark: json['isDark'] != false,
    );
  }
}

class DpFrame {
  final String id;
  final String name;
  final String format; // gif | webp
  final String assetUrl;
  final Color previewColor;
  final int maxLevel;
  final int upgradeCostCoins;
  final int priceCoins;

  const DpFrame({
    required this.id,
    required this.name,
    required this.format,
    required this.assetUrl,
    required this.previewColor,
    required this.maxLevel,
    required this.upgradeCostCoins,
    required this.priceCoins,
  });

  factory DpFrame.fromJson(Map<String, dynamic> json) {
    final hex = (json['previewColor'] as String? ?? '#00E5FF').replaceFirst('#', '');
    return DpFrame(
      id: json['id'] ?? 'frame_starter_glow',
      name: json['name'] ?? 'Starter Pulse',
      format: json['format'] ?? 'webp',
      assetUrl: json['assetUrl'] ?? '',
      previewColor: Color(int.parse('FF$hex', radix: 16)),
      maxLevel: (json['maxLevel'] ?? 5) as int,
      upgradeCostCoins: (json['upgradeCostCoins'] ?? 100) as int,
      priceCoins: (json['priceCoins'] ?? 0) as int,
    );
  }
}

class MastiUser {
  final String id;
  final String mastiId;
  final String role; // owner | seller | user
  final String? sellerBadgeId;
  int sellerCoins;
  final String displayName;
  final String provider;
  final String? email;
  final String? phone;
  final String avatarUrl;
  final String? localAvatarPath;
  final String dob;
  final String gender;
  int coins;
  int earnedCoins;
  int rechargePoints;
  int rechargeLevel;
  int sendingPoints;
  int sendingLevel;
  final String? cpPartnerId;
  final String? cpPartnerName;
  int cpPoints;
  int cpLevel;
  String activeThemeId;
  List<String> unlockedThemes;
  String activeFrameId;
  Map<String, int> frameLevels;
  bool grantedLiveDp;
  int createdAt;

  bool get isNewUserTrialActive {
    final ageMs = DateTime.now().millisecondsSinceEpoch - createdAt;
    return ageMs < const Duration(days: 7).inMilliseconds;
  }

  int get trialDaysLeft {
    if (!isNewUserTrialActive) return 0;
    final leftMs = const Duration(days: 7).inMilliseconds - (DateTime.now().millisecondsSinceEpoch - createdAt);
    return (leftMs / const Duration(days: 1).inMilliseconds).ceil().clamp(1, 7);
  }

  bool get canUseGifTheme => role == 'owner' || isNewUserTrialActive || rechargeLevel >= 5;
  bool get canUseLiveDp => role == 'owner' || isNewUserTrialActive || grantedLiveDp || rechargeLevel >= 10;

  MastiUser({
    required this.id,
    this.mastiId = 'MP-100001',
    this.role = 'user',
    this.sellerBadgeId,
    this.sellerCoins = 0,
    required this.displayName,
    required this.provider,
    this.email,
    this.phone,
    required this.avatarUrl,
    this.localAvatarPath,
    this.dob = '',
    this.gender = 'Prefer not to say',
    required this.coins,
    required this.earnedCoins,
    this.rechargePoints = 0,
    this.rechargeLevel = 1,
    this.sendingPoints = 0,
    this.sendingLevel = 1,
    this.cpPartnerId,
    this.cpPartnerName,
    this.cpPoints = 0,
    this.cpLevel = 0,
    required this.activeThemeId,
    required this.unlockedThemes,
    required this.activeFrameId,
    required this.frameLevels,
    this.grantedLiveDp = false,
    int? createdAt,
  }) : createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch;

  factory MastiUser.fromJson(Map<String, dynamic> json) {
    final rawLevels = (json['frameLevels'] as Map<String, dynamic>?) ?? {};
    return MastiUser(
      id: json['id']?.toString() ?? 'usr_local',
      mastiId: json['mastiId']?.toString() ?? 'MP-100001',
      role: json['role']?.toString() ?? 'user',
      sellerBadgeId: json['sellerBadgeId']?.toString(),
      sellerCoins: (json['sellerCoins'] as num?)?.toInt() ?? 0,
      displayName: json['displayName']?.toString() ?? 'MastiPlayer',
      provider: json['provider']?.toString() ?? 'mobile_otp',
      email: json['email']?.toString(),
      phone: json['phone']?.toString(),
      avatarUrl: json['avatarUrl']?.toString() ?? '',
      localAvatarPath: json['localAvatarPath']?.toString(),
      dob: json['dob']?.toString() ?? '',
      gender: json['gender']?.toString() ?? 'Prefer not to say',
      coins: (json['coins'] as num?)?.toInt() ?? 500,
      earnedCoins: (json['earnedCoins'] as num?)?.toInt() ?? 0,
      rechargePoints: (json['rechargePoints'] as num?)?.toInt() ?? 0,
      rechargeLevel: (json['rechargeLevel'] as num?)?.toInt() ?? 1,
      sendingPoints: (json['sendingPoints'] as num?)?.toInt() ?? 0,
      sendingLevel: (json['sendingLevel'] as num?)?.toInt() ?? 1,
      cpPartnerId: json['cpPartnerId']?.toString(),
      cpPartnerName: json['cpPartnerName']?.toString(),
      cpPoints: (json['cpPoints'] as num?)?.toInt() ?? 0,
      cpLevel: (json['cpLevel'] as num?)?.toInt() ?? 0,
      activeThemeId: json['activeThemeId']?.toString() ?? 'neon_pulse',
      unlockedThemes: List<String>.from(json['unlockedThemes'] ?? ['neon_pulse', 'sunset_cinema']),
      activeFrameId: json['activeFrameId']?.toString() ?? 'frame_starter_glow',
      frameLevels: rawLevels.map((k, v) => MapEntry(k, (v as num).toInt())),
      grantedLiveDp: json['grantedLiveDp'] == true,
      createdAt: (json['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'mastiId': mastiId,
        'role': role,
        'sellerBadgeId': sellerBadgeId,
        'sellerCoins': sellerCoins,
        'displayName': displayName,
        'provider': provider,
        'email': email,
        'phone': phone,
        'avatarUrl': avatarUrl,
        'localAvatarPath': localAvatarPath,
        'dob': dob,
        'gender': gender,
        'coins': coins,
        'earnedCoins': earnedCoins,
        'rechargePoints': rechargePoints,
        'rechargeLevel': rechargeLevel,
        'sendingPoints': sendingPoints,
        'sendingLevel': sendingLevel,
        'cpPartnerId': cpPartnerId,
        'cpPartnerName': cpPartnerName,
        'cpPoints': cpPoints,
        'cpLevel': cpLevel,
        'activeThemeId': activeThemeId,
        'unlockedThemes': unlockedThemes,
        'activeFrameId': activeFrameId,
        'frameLevels': frameLevels,
        'grantedLiveDp': grantedLiveDp,
        'createdAt': createdAt,
      };
}

class SeatInfo {
  final int seatIndex;
  final String? userId;
  final String? mastiId;
  final String? deviceId;
  final String? displayName;
  final String? avatarUrl;
  final String? activeFrameId;
  final int frameLevel;
  final bool isMuted;
  final bool preMuted;
  final bool isLocked;
  final bool isSpeakerOn;
  final String voiceChanger;
  final bool noiseCancellation;
  final bool isSpeaking;

  const SeatInfo({
    required this.seatIndex,
    this.userId,
    this.mastiId,
    this.deviceId,
    this.displayName,
    this.avatarUrl,
    this.activeFrameId,
    this.frameLevel = 1,
    this.isMuted = false,
    this.preMuted = false,
    this.isLocked = false,
    this.isSpeakerOn = true,
    this.voiceChanger = 'normal',
    this.noiseCancellation = true,
    this.isSpeaking = false,
  });

  factory SeatInfo.fromJson(Map<String, dynamic> json) => SeatInfo(
        seatIndex: (json['seatIndex'] ?? 0) as int,
        userId: json['userId'],
        mastiId: json['mastiId'],
        deviceId: json['deviceId']?.toString(),
        displayName: json['displayName'],
        avatarUrl: json['avatarUrl'],
        activeFrameId: json['activeFrameId'],
        frameLevel: (json['frameLevel'] ?? 1) as int,
        isMuted: json['isMuted'] == true,
        preMuted: json['preMuted'] == true,
        isLocked: json['isLocked'] == true,
        isSpeakerOn: json['isSpeakerOn'] != false,
        voiceChanger: json['voiceChanger'] ?? 'normal',
        noiseCancellation: json['noiseCancellation'] != false,
        isSpeaking: json['isSpeaking'] == true,
      );
}

class RoomSummary {
  final String id;
  final String title;
  final String category;
  final String ownerId;
  final String ownerMastiId;
  final String ownerName;
  final String coverUrl;
  final String roomThemeId;
  final String customBgUrl;
  final bool superAdminSeatEnabled;
  final int occupiedSeats;
  final int maxSeats;
  final int viewerCount;
  final bool isLocked;
  final String notice;
  final String noticeFont;
  final String noticeUpdatedBy;
  final bool isPlaying;
  final String maxQuality;
  final String minQuality;

  const RoomSummary({
    required this.id,
    required this.title,
    required this.category,
    required this.ownerId,
    this.ownerMastiId = 'MP-100000',
    required this.ownerName,
    required this.coverUrl,
    this.roomThemeId = '',
    this.customBgUrl = '',
    this.superAdminSeatEnabled = true,
    required this.occupiedSeats,
    required this.maxSeats,
    required this.viewerCount,
    this.isLocked = false,
    this.notice = '',
    this.noticeFont = 'classic',
    this.noticeUpdatedBy = '',
    required this.isPlaying,
    required this.maxQuality,
    required this.minQuality,
  });

  factory RoomSummary.fromJson(Map<String, dynamic> json) => RoomSummary(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? 'MastiPlay Room',
        category: json['category']?.toString() ?? 'Entertainment',
        ownerId: json['ownerId']?.toString() ?? '',
        ownerMastiId: json['ownerMastiId']?.toString() ?? 'MP-100000',
        ownerName: json['ownerName']?.toString() ?? 'Host',
        coverUrl: json['coverUrl']?.toString() ?? '',
        roomThemeId: json['roomThemeId']?.toString() ?? '',
        customBgUrl: json['customBgUrl']?.toString() ?? '',
        superAdminSeatEnabled: json['superAdminSeatEnabled'] != false,
        occupiedSeats: (json['occupiedSeats'] as num?)?.toInt() ?? 1,
        maxSeats: (json['maxSeats'] as num?)?.toInt() ?? 22,
        viewerCount: (json['viewerCount'] as num?)?.toInt() ?? 1,
        isLocked: json['isLocked'] == true,
        notice: json['notice']?.toString() ?? '',
        noticeFont: json['noticeFont']?.toString() ?? 'classic',
        noticeUpdatedBy: json['noticeUpdatedBy']?.toString() ?? '',
        isPlaying: json['isPlaying'] == true,
        maxQuality: json['maxQuality']?.toString() ?? '720p',
        minQuality: json['minQuality']?.toString() ?? '144p',
      );
}

class GiftItem {
  final String id;
  final String name;
  final int coinCost;
  final bool isLucky;
  final String icon;
  final String emoji;
  final String category;
  final String effectType;

  const GiftItem({
    required this.id,
    required this.name,
    required this.coinCost,
    required this.isLucky,
    required this.icon,
    this.emoji = '🎁',
    this.category = 'popular',
    this.effectType = 'burst',
  });

  factory GiftItem.fromJson(Map<String, dynamic> json) => GiftItem(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? 'Gift',
        coinCost: (json['coinCost'] as num?)?.toInt() ?? 10,
        isLucky: json['isLucky'] == true,
        icon: json['icon']?.toString() ?? 'rose',
        emoji: json['emoji']?.toString() ?? '🎁',
        category: json['category']?.toString() ?? 'popular',
        effectType: json['effectType']?.toString() ?? 'burst',
      );
}

class EntryEffectItem {
  final String id;
  final String name;
  final String badge;
  final String emoji;
  final Color primaryColor;
  final Color secondaryColor;
  final int priceCoins;

  const EntryEffectItem({
    required this.id,
    required this.name,
    required this.badge,
    required this.emoji,
    required this.primaryColor,
    required this.secondaryColor,
    this.priceCoins = 0,
  });

  factory EntryEffectItem.fromJson(Map<String, dynamic> json) => EntryEffectItem(
        id: json['id']?.toString() ?? 'entry_royal_car',
        name: json['name']?.toString() ?? 'Royal Supercar',
        badge: json['badge']?.toString() ?? 'VIP',
        emoji: json['emoji']?.toString() ?? '🏎️',
        primaryColor: parseColorHex(json['primaryHex']?.toString(), const Color(0xFFFF9800)),
        secondaryColor: parseColorHex(json['secondaryHex']?.toString(), const Color(0xFFFF2E93)),
        priceCoins: (json['priceCoins'] as num?)?.toInt() ?? 0,
      );
}

class MicRingItem {
  final String id;
  final String name;
  final Color color;
  final String style;

  const MicRingItem({
    required this.id,
    required this.name,
    required this.color,
    required this.style,
  });

  factory MicRingItem.fromJson(Map<String, dynamic> json) => MicRingItem(
        id: json['id']?.toString() ?? 'ring_neon_pulse',
        name: json['name']?.toString() ?? 'Neon Pulse',
        color: parseColorHex(json['colorHex']?.toString(), const Color(0xFF00E5FF)),
        style: json['style']?.toString() ?? 'double_wave',
      );
}

class ApkPluginItem {
  final String id;
  final String name;
  final String packageName;
  final String versionName;
  final int versionCode;
  final int minSdk;
  final String sizeLabel;
  final String sha256;
  final String description;
  final String category;
  final String downloadUrl;

  const ApkPluginItem({
    required this.id,
    required this.name,
    required this.packageName,
    required this.versionName,
    required this.versionCode,
    required this.minSdk,
    required this.sizeLabel,
    required this.sha256,
    required this.description,
    required this.category,
    required this.downloadUrl,
  });

  factory ApkPluginItem.fromJson(Map<String, dynamic> json) => ApkPluginItem(
        id: json['id'] ?? '',
        name: json['name'] ?? 'Plugin APK',
        packageName: json['packageName'] ?? '',
        versionName: json['versionName'] ?? '1.0.0',
        versionCode: (json['versionCode'] ?? 1) as int,
        minSdk: (json['minSdk'] ?? 21) as int,
        sizeLabel: json['sizeLabel'] ?? '3.0 MB',
        sha256: json['sha256'] ?? '',
        description: json['description'] ?? '',
        category: json['category'] ?? 'Plugin',
        downloadUrl: json['downloadUrl'] ?? '',
      );
}
