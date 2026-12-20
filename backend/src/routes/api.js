const fs = require('fs');
const path = require('path');
const express = require('express');
const { VOICE_CHANGERS } = require('../config/branding');

function createApiRouter({
  brandingStore,
  authService,
  syncEngine,
  roomManager,
  monetizationService,
  miniGamesService,
  apkCatalogService,
  inboxService,
  assistantService,
  videoCatalogService,
  io
}) {
  const router = express.Router();

  router.get('/health', (req, res) => {
    res.json({
      ok: true,
      service: 'mastiplay-backend',
      appName: brandingStore.getConfig().branding.appName,
      timestamp: Date.now()
    });
  });

  // --- Dynamic Branding, Themes, DP Frames, ABR & Voice Changers ---
  router.get('/config', (req, res) => {
    res.json(brandingStore.getConfig());
  });

  router.put('/branding', (req, res) => {
    const updated = brandingStore.updateBranding(req.body);
    if (io) {
      io.emit('branding:updated', updated);
    }
    res.json({ branding: updated });
  });

  // --- Authentication: Facebook, Gmail, Mobile OTP ---
  router.post('/auth/otp/request', (req, res) => {
    try {
      const result = authService.requestMobileOtp(req.body.phone);
      res.json(result);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/auth/otp/verify', (req, res) => {
    try {
      const session = authService.verifyMobileOtp(req.body.phone, req.body.code, req.body.displayName, req.body.deviceId);
      res.json(session);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/auth/oauth/:provider', (req, res) => {
    try {
      const session = authService.loginOAuth(req.params.provider, req.body);
      res.json(session);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/auth/login-id', (req, res) => {
    try {
      const session = authService.loginWithMastiId(req.body.mastiId, req.body.password);
      res.json(session);
    } catch (err) {
      res.status(401).json({ error: err.message });
    }
  });

  router.put('/users/:userId/profile', (req, res) => {
    try {
      const user = authService.updateUserProfile(req.params.userId, req.body);
      res.json({ user });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.get('/users/live', (req, res) => {
    const viewerId = req.query.viewerId ? String(req.query.viewerId) : null;
    const allUsers = authService.listAllUsersWithPresence(viewerId);
    const liveRooms = roomManager.listRooms();
    const enriched = allUsers.map((u) => {
      const hosted = liveRooms.find((r) => r.ownerId === u.id) || null;
      return { ...u, room: hosted };
    });
    res.json({ users: enriched });
  });

  router.get('/users/search', (req, res) => {
    const q = String(req.query.q || '').trim();
    const viewerId = req.query.viewerId ? String(req.query.viewerId) : null;
    const matches = authService.searchUsers(q);
    const liveRooms = roomManager.listRooms();
    const enriched = matches.map((u) => {
      const fullUser = authService.getUserById(u.id);
      const summary = fullUser ? authService.summarizeUser(fullUser, viewerId) : u;
      const hosted = liveRooms.find((r) => r.ownerId === u.id) || null;
      return { ...summary, room: hosted };
    });
    res.json({ users: enriched });
  });

  // --- Social Graph: Following, Followers & Mutual Friends ---
  router.get('/social/:userId', (req, res) => {
    try {
      res.json(authService.getSocialSummary(req.params.userId));
    } catch (err) {
      res.status(404).json({ error: err.message });
    }
  });

  router.post('/social/follow', (req, res) => {
    try {
      const summary = authService.followUser(req.body.userId, req.body.targetUserId);
      res.json(summary);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/social/unfollow', (req, res) => {
    try {
      const summary = authService.unfollowUser(req.body.userId, req.body.targetUserId);
      res.json(summary);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  // --- Direct Message Inbox (3-message follower limit, Unlimited for Friends, Multimedia + Safety Filter) ---
  router.get('/inbox/:userId', (req, res) => {
    try {
      const threads = inboxService.listInbox(req.params.userId, authService);
      res.json({ threads });
    } catch (err) {
      res.status(404).json({ error: err.message });
    }
  });

  router.get('/inbox/:userId/:partnerId', (req, res) => {
    try {
      const thread = inboxService.getThread(req.params.userId, req.params.partnerId, authService);
      res.json(thread);
    } catch (err) {
      res.status(404).json({ error: err.message });
    }
  });

  router.post('/inbox/send', (req, res) => {
    try {
      const result = inboxService.sendMessage(req.body, authService);
      if (io && result.message) {
        io.to(`user:${result.message.toUserId}`).emit('dm:received', result.message);
      }
      res.json(result);
    } catch (err) {
      res.status(err.statusCode || 400).json({
        error: err.message,
        limitReached: Boolean(err.limitReached),
        blockedByFilter: Boolean(err.blockedByFilter)
      });
    }
  });

  router.get('/users/:userId', (req, res) => {
    const user = authService.getUserById(req.params.userId);
    if (!user) return res.status(404).json({ error: 'User not found' });
    res.json({ user });
  });

  // --- Owner -> Seller -> User Coin Economy, Device Limit Directory, Password Reset & CP Pair ---
  router.post('/coins/claim-owner', (req, res) => {
    try {
      const user = authService.claimOwnerRole(req.body.userId, req.body.ownerPin);
      res.json({ user });
    } catch (err) {
      res.status(403).json({ error: err.message });
    }
  });

  router.post('/coins/owner/assign-seller', (req, res) => {
    try {
      const result = authService.assignSellerAndCoins(req.body);
      res.json(result);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/coins/seller/transfer', (req, res) => {
    try {
      const result = authService.transferSellerToUser(req.body);
      res.json(result);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.get('/coins/ledger/:userId', (req, res) => {
    const user = authService.getUserById(req.params.userId);
    if (!user) return res.status(404).json({ error: 'User not found' });
    const entries = authService.coinLedger.filter(
      (t) => t.fromMastiId === user.mastiId || t.toMastiId === user.mastiId
    );
    res.json({ ledger: entries.slice(0, 50) });
  });

  router.get('/owner/directory', (req, res) => {
    try {
      res.json(authService.getOwnerDirectory(req.query.ownerId));
    } catch (err) {
      res.status(403).json({ error: err.message });
    }
  });

  router.post('/owner/reset-password', (req, res) => {
    try {
      res.json(authService.resetPasswordByOwner(req.body));
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/cp/pair', (req, res) => {
    try {
      res.json(authService.pairCp(req.body));
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  // --- Themes & Animated DP Frames ---
  router.post('/users/:userId/theme', (req, res) => {
    try {
      const result = monetizationService.unlockTheme({
        userId: req.params.userId,
        themeId: req.body.themeId
      });
      res.json(result);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/users/:userId/dp-frame/upgrade', (req, res) => {
    try {
      const result = monetizationService.upgradeDpFrame({
        userId: req.params.userId,
        frameId: req.body.frameId
      });
      res.json(result);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  // --- Rooms & Discover ---
  router.get('/rooms', (req, res) => {
    const rooms = roomManager.listRooms().map((r) => ({
      ...r,
      ownerOnline: authService.isUserOnline(r.ownerId)
    }));
    const categories = Array.from(new Set(rooms.map((r) => r.category)));
    res.json({ rooms, categories, voiceChangers: VOICE_CHANGERS });
  });

  router.post('/rooms', (req, res) => {
    try {
      const room = roomManager.createRoom(req.body);
      res.status(201).json({ room: roomManager.getRoomSnapshot(room.id, room.ownerId) });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.get('/rooms/:roomId', (req, res) => {
    const snapshot = roomManager.getRoomSnapshot(req.params.roomId, req.query.userId || null);
    if (!snapshot) return res.status(404).json({ error: 'Room not found' });
    res.json({ room: snapshot });
  });

  router.post('/abr/recommend', (req, res) => {
    const profile = syncEngine.recommendQuality({
      bandwidthKbps: Number(req.body.bandwidthKbps || 1500),
      rttMs: Number(req.body.rttMs || 80)
    });
    res.json({ recommended: profile });
  });

  // --- Monetization, Lucky Gifts & Global Payments (PhonePe, Google Pay, Cards) ---
  router.get('/monetization/catalog', (req, res) => {
    res.json(monetizationService.getCatalog());
  });

  router.post('/monetization/gifts/send', (req, res) => {
    try {
      const tx = monetizationService.sendGift(req.body);
      if (req.body.roomId) {
        roomManager.unlockViewerByGift(req.body.roomId, req.body.senderId);
        if (io) {
          io.to(req.body.roomId).emit('room:gift', tx);
          io.to(req.body.roomId).emit('room:preview_unlocked', {
            userId: req.body.senderId,
            reason: 'gift_sent'
          });
        }
      }
      res.json({ transaction: tx });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/payments/create-order', (req, res) => {
    try {
      const order = monetizationService.createPaymentOrder(req.body);
      res.status(201).json({ order });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/payments/:orderId/confirm', (req, res) => {
    try {
      const result = monetizationService.confirmPaymentOrder(req.params.orderId);
      res.json(result);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  // --- Mini-Games: Greedy Gaming & Cricket ---
  router.get('/games/catalog', (req, res) => {
    res.json(miniGamesService.getCatalog());
  });

  router.post('/games/greedy/play', (req, res) => {
    try {
      const result = miniGamesService.playGreedyRound(req.body);
      if (req.body.roomId && io) {
        io.to(req.body.roomId).emit('game:result', result);
      }
      res.json(result);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/games/cricket/play', (req, res) => {
    try {
      const result = miniGamesService.playCricketBall(req.body);
      if (req.body.roomId && io) {
        io.to(req.body.roomId).emit('game:result', result);
      }
      res.json(result);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  // --- Multi-Platform Global & Regional MP3 Search (Deezer + iTunes IN + Audius + Archive) ---
  const musicCache = new Map();
  async function searchMusicTracks(rawQuery) {
    const q = String(rawQuery || 'bollywood hits').trim() || 'bollywood hits';
    const cacheKey = q.toLowerCase();
    const cached = musicCache.get(cacheKey);
    if (cached && Date.now() - cached.ts < 5 * 60 * 1000) {
      return { query: q, tracks: cached.tracks, cached: true };
    }

    const tracks = [];
    const seen = new Set();
    const pushTrack = (t) => {
      if (!t || !t.streamUrl) return;
      const dedupeKey = `${String(t.title || '').toLowerCase()}::${String(t.artist || '').toLowerCase()}`;
      if (seen.has(dedupeKey)) return;
      seen.add(dedupeKey);
      tracks.push(t);
    };

    try {
      const [deezerRes, itunesInRes, audiusRes, archiveRes] = await Promise.allSettled([
        fetch(`https://api.deezer.com/search?limit=15&q=${encodeURIComponent(q)}`, {
          signal: AbortSignal.timeout(3800)
        }).then((r) => r.json()),
        fetch(`https://itunes.apple.com/search?country=IN&media=music&entity=song&limit=15&term=${encodeURIComponent(q)}`, {
          signal: AbortSignal.timeout(3800)
        }).then((r) => r.json()),
        fetch(`https://discoveryprovider.audius.co/v1/tracks/search?query=${encodeURIComponent(q)}&app_name=MastiPlay`, {
          signal: AbortSignal.timeout(3800)
        }).then((r) => r.json()),
        fetch(
          `https://archive.org/advancedsearch.php?q=(${encodeURIComponent(q)})+AND+mediatype:(audio)&fl[]=identifier,title,creator&rows=6&output=json`,
          { signal: AbortSignal.timeout(3800) }
        ).then((r) => r.json())
      ]);

      if (audiusRes.status === 'fulfilled' && Array.isArray(audiusRes.value?.data)) {
        for (const t of audiusRes.value.data.slice(0, 8)) {
          if (!t?.id || !t?.title) continue;
          pushTrack({
            id: `aud_${t.id}`,
            title: String(t.title),
            artist: String(t.user?.name || 'Artist'),
            artworkUrl: String(t.artwork?.['150x150'] || t.artwork?.['480x480'] || ''),
            streamUrl: `https://discoveryprovider.audius.co/v1/tracks/${encodeURIComponent(t.id)}/stream?app_name=MastiPlay`,
            durationSec: Number(t.duration || 180),
            badge: 'Full Track'
          });
        }
      }

      if (deezerRes.status === 'fulfilled' && Array.isArray(deezerRes.value?.data)) {
        for (const d of deezerRes.value.data) {
          if (!d?.preview) continue;
          pushTrack({
            id: `dz_${d.id}`,
            title: String(d.title || 'Track'),
            artist: String(d.artist?.name || 'Artist'),
            artworkUrl: String(d.album?.cover_medium || d.album?.cover || ''),
            streamUrl: String(d.preview),
            durationSec: Number(d.duration || 30),
            badge: 'Deezer Global'
          });
        }
      }

      if (itunesInRes.status === 'fulfilled' && Array.isArray(itunesInRes.value?.results)) {
        for (const item of itunesInRes.value.results) {
          if (!item?.previewUrl) continue;
          pushTrack({
            id: `it_${item.trackId}`,
            title: String(item.trackName || 'Track'),
            artist: String(item.artistName || 'Artist'),
            artworkUrl: String(item.artworkUrl100 || ''),
            streamUrl: String(item.previewUrl),
            durationSec: Math.round(Number(item.trackTimeMillis || 30000) / 1000),
            badge: 'India / Global'
          });
        }
      }

      if (archiveRes.status === 'fulfilled' && Array.isArray(archiveRes.value?.response?.docs)) {
        for (const doc of archiveRes.value.response.docs) {
          if (!doc?.identifier || !doc?.title) continue;
          pushTrack({
            id: `ar_${doc.identifier}`,
            title: String(doc.title),
            artist: String(Array.isArray(doc.creator) ? doc.creator[0] : (doc.creator || 'Archive Audio')),
            artworkUrl: `https://archive.org/services/img/${encodeURIComponent(doc.identifier)}`,
            streamUrl: `https://archive.org/download/${encodeURIComponent(doc.identifier)}/${encodeURIComponent(doc.identifier)}.mp3`,
            durationSec: 240,
            badge: 'Archive Full MP3'
          });
        }
      }
    } catch (_) {}

    if (tracks.length > 0) {
      musicCache.set(cacheKey, { ts: Date.now(), tracks });
      if (musicCache.size > 80) {
        const firstKey = musicCache.keys().next().value;
        musicCache.delete(firstKey);
      }
    }
    return { query: q, tracks, cached: false };
  }

  router.get('/music/search', async (req, res) => {
    const result = await searchMusicTracks(req.query.q);
    res.json(result);
  });

  // --- Online Movies Search & Live TV Mode Channels ---
  router.get('/videos/movies/search', async (req, res) => {
    const q = req.query.q || 'hindi classic movie';
    const result = await videoCatalogService.searchMovies(q);
    res.json(result);
  });

  router.get('/videos/livetv', async (req, res) => {
    const result = await videoCatalogService.listLiveTvChannels({
      category: req.query.category || 'all',
      q: req.query.q || ''
    });
    res.json(result);
  });

  // --- App-in-App APK Catalog & In-App Self-Update ---
  router.get('/app-update', (req, res) => {
    const currentCode = Number(req.query.currentVersionCode || 1);
    const abiRaw = String(req.query.abi || 'arm64-v8a').toLowerCase();
    const isX86 = abiRaw.includes('x86_64');
    const abiKey = isX86 ? 'x86_64' : 'arm64-v8a';
    const latestVersionCode = isX86 ? 9013 : 7013;
    const candidates = isX86
      ? [
          path.resolve(__dirname, '../../../mobile/build/app/outputs/flutter-apk/app-x86_64-release.apk'),
          path.resolve(__dirname, '../../updates/MastiPlay-x86_64.apk')
        ]
      : [
          path.resolve(__dirname, '../../../mobile/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk'),
          path.resolve(__dirname, '../../updates/MastiPlay.apk')
        ];
    const stagedApk = candidates.find((p) => fs.existsSync(p));
    const apkSizeBytes = stagedApk ? fs.statSync(stagedApk).size : 0;
    const apkSizeKb = apkSizeBytes > 0 ? Math.round(apkSizeBytes / 1024) : 0;
    const apkSizeMb = apkSizeBytes > 0 ? (apkSizeBytes / (1024 * 1024)).toFixed(2) : '0.00';
    const apkSizeLabel = apkSizeBytes > 0
      ? (apkSizeBytes >= 1024 * 1024 ? `${apkSizeMb} MB (${apkSizeKb} KB)` : `${apkSizeKb} KB`)
      : 'Size pending build';
    const fixes = [
      'Separate Live TV Mode with CH-/CH+ zapping, Free & VIP channels, and instant channel drawer inside RoomScreen',
      'Separate Online Movies Search & Cinema Hub (Old/Classic Direct MP4 + YouTube 480p Search)',
      'Custom Streaming & Website URL Player (plays direct .mp4/.m3u8 in ExoPlayer or web video URLs inside built-in PlayIt-free WebView)',
      'Render 24/7 Cloud Hosting & OTA Docker support ready (persistent Dockerfile + updates staging)',
      'Includes Masti AI Assistant Framework across all pages + all v1.0.9/v1.0.10 features'
    ];
    res.json({
      packageName: 'com.mastiplay.mastiplay_app',
      currentVersionCode: currentCode,
      abi: abiKey,
      latestVersionName: '1.0.11',
      latestVersionCode,
      latestOnly: true,
      updateAvailable: latestVersionCode > currentCode,
      apkSizeBytes,
      apkSizeKb,
      apkSizeMb,
      apkSizeLabel,
      fixes,
      releaseNotes: `Update Size: ${apkSizeLabel}\n• ${fixes.join('\n• ')}`,
      apkDownloadUrl: `/api/app-update/apk?abi=${abiKey}`
    });
  });

  router.get('/app-update/apk', (req, res) => {
    const abiRaw = String(req.query.abi || 'arm64-v8a').toLowerCase();
    const isX86 = abiRaw.includes('x86_64');
    const candidates = isX86
      ? [
          path.resolve(__dirname, '../../../mobile/build/app/outputs/flutter-apk/app-x86_64-release.apk'),
          path.resolve(__dirname, '../../updates/MastiPlay-x86_64.apk')
        ]
      : [
          path.resolve(__dirname, '../../../mobile/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk'),
          path.resolve(__dirname, '../../updates/MastiPlay.apk')
        ];
    const existing = candidates.find((p) => fs.existsSync(p));
    if (!existing) {
      return res.status(404).json({ error: 'No APK binary staged on server yet' });
    }
    res.download(existing, `MastiPlay-${isX86 ? 'x86_64' : 'arm64'}-update.apk`);
  });

  router.get('/apks', (req, res) => {
    res.json({ apks: apkCatalogService.listApks() });
  });

  router.post('/apks', (req, res) => {
    try {
      const entry = apkCatalogService.registerApk(req.body);
      res.status(201).json({ apk: entry });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  // --- User Feedback & Bug Report Aggregator ---
  const feedbackReports = [];

  router.get('/feedback', (req, res) => {
    const byCategory = {};
    for (const item of feedbackReports) {
      byCategory[item.category] = (byCategory[item.category] || 0) + 1;
    }
    res.json({
      total: feedbackReports.length,
      summaryByCategory: byCategory,
      reports: feedbackReports.slice(-100).reverse(),
    });
  });

  router.post('/feedback', (req, res) => {
    const { userId, mastiId, displayName, category, message, rating, diagnostics } = req.body || {};
    if (!message || !String(message).trim()) {
      return res.status(400).json({ error: 'Feedback message is required' });
    }
    const report = {
      id: `fb_${Date.now()}_${feedbackReports.length + 1}`,
      userId: userId || 'usr_guest',
      mastiId: mastiId || 'MP-GUEST',
      displayName: displayName || 'MastiPlayer',
      category: category || 'Bug Report',
      rating: Number(rating || 5),
      message: String(message).trim(),
      diagnostics: diagnostics || null,
      createdAt: Date.now(),
    };
    feedbackReports.push(report);
    res.status(201).json({ ok: true, report, total: feedbackReports.length });
  });

  // --- Modular AI Assistant Framework (Memory, Tasks, Schedules, Privacy, Live Search & Intent Actions) ---
  router.get('/assistant/state', (req, res) => {
    const userId = String(req.query.userId || 'usr_guest');
    res.json(assistantService.getState(userId));
  });

  router.post('/assistant/preferences', (req, res) => {
    try {
      const userId = String(req.body?.userId || 'usr_guest');
      res.json(assistantService.updatePreferences(userId, req.body));
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/assistant/tasks', (req, res) => {
    try {
      const userId = String(req.body?.userId || 'usr_guest');
      res.status(201).json(assistantService.addTask(userId, req.body));
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/assistant/tasks/:taskId/toggle', (req, res) => {
    try {
      const userId = String(req.body?.userId || req.query.userId || 'usr_guest');
      res.json(assistantService.toggleTask(userId, req.params.taskId));
    } catch (err) {
      res.status(404).json({ error: err.message });
    }
  });

  router.delete('/assistant/tasks/:taskId', (req, res) => {
    try {
      const userId = String(req.query.userId || req.body?.userId || 'usr_guest');
      res.json(assistantService.deleteTask(userId, req.params.taskId));
    } catch (err) {
      res.status(404).json({ error: err.message });
    }
  });

  router.delete('/assistant/history', (req, res) => {
    const userId = String(req.query.userId || 'usr_guest');
    res.json(assistantService.clearHistory(userId));
  });

  router.post('/assistant/query', async (req, res) => {
    try {
      const { userId = 'usr_guest', query = '', mode, deviceState = {}, permittedApps = [] } = req.body || {};
      const result = await assistantService.evaluateQuery({
        userId: String(userId),
        query,
        mode,
        deviceState,
        permittedApps,
        authService,
        roomManager,
        monetizationService,
        searchMusicFn: async (q) => (await searchMusicTracks(q)).tracks
      });
      res.status(result.blocked ? 403 : 200).json(result);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  return router;
}

module.exports = { createApiRouter };
