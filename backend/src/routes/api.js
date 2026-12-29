const fs = require('fs');
const path = require('path');
const express = require('express');
const { VOICE_CHANGERS } = require('../config/branding');
const { listServerEmojis } = require('../config/emojis');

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

  const remoteConfig = {
    version: 1,
    updatedAt: Date.now(),
    voice: {
      prebufferFrames: 3,
      plcMaxFrames: 10,
      plcMaxMs: 420,
      vadThreshold: 180,
      hangoverFrames: 50,
      keepaliveSec: 12,
      graceSec: 60,
      micGainBoost: 1.0
    },
    ui: {
      holoEmojiScale: 1.34,
      noticeMaxLength: 2000,
      emptySeatModOnlyLock: true
    },
    notifications: {
      followerOnlineAlertsEnabled: true,
      friendRoomAlertsEnabled: true
    },
    games: {
      carromEnabled: true,
      ludoEnabled: true,
      defaultStakeCoins: 20
    }
  };

  router.get('/health', (req, res) => {
    res.json({
      ok: true,
      service: 'mastiplay-backend',
      appName: brandingStore.getConfig().branding.appName,
      remoteConfigVersion: remoteConfig.version,
      timestamp: Date.now()
    });
  });

  // Live server-controlled parameters so audio/UI/alerts can be tuned without pushing a new APK
  router.get('/remote-config', (req, res) => {
    res.set({ 'Cache-Control': 'no-store, no-cache, must-revalidate' });
    res.json({ ok: true, config: remoteConfig });
  });

  router.post('/remote-config', (req, res) => {
    try {
      const patch = req.body && typeof req.body === 'object' ? req.body : {};
      if (patch.voice && typeof patch.voice === 'object') Object.assign(remoteConfig.voice, patch.voice);
      if (patch.ui && typeof patch.ui === 'object') Object.assign(remoteConfig.ui, patch.ui);
      if (patch.notifications && typeof patch.notifications === 'object') {
        Object.assign(remoteConfig.notifications, patch.notifications);
      }
      if (patch.games && typeof patch.games === 'object') Object.assign(remoteConfig.games, patch.games);
      remoteConfig.version += 1;
      remoteConfig.updatedAt = Date.now();
      if (io) io.emit('remote:config_updated', { config: remoteConfig });
      res.json({ ok: true, config: remoteConfig });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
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

  router.get('/emojis', (req, res) => {
    const emojis = listServerEmojis().map((e) => ({
      ...e,
      fullUrl: e.assetUrl.startsWith('http') ? e.assetUrl : `${getPublicOrigin(req)}${e.assetUrl}`
    }));
    res.set('Cache-Control', 'no-cache');
    res.json({ ok: true, count: emojis.length, emojis });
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

  const getClientIp = (req) =>
    String(req.headers['x-forwarded-for'] || req.ip || req.socket?.remoteAddress || '')
      .split(',')[0]
      .trim()
      .replace(/^::ffff:/i, '');

  router.post('/auth/otp/verify', (req, res) => {
    try {
      const session = authService.verifyMobileOtp(req.body.phone, req.body.code, req.body.displayName, req.body.deviceId, {
        ...req.body,
        clientIp: getClientIp(req)
      });
      res.json(session);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/auth/oauth/:provider', (req, res) => {
    try {
      const session = authService.loginOAuth(req.params.provider, {
        ...req.body,
        clientIp: getClientIp(req)
      });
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

  const getPublicOrigin = (req) => {
    const proto = String(req.headers['x-forwarded-proto'] || req.protocol || 'https').split(',')[0].trim();
    const host = String(req.headers['x-forwarded-host'] || req.get('host') || '').split(',')[0].trim();
    return host ? `${proto}://${host}` : '';
  };

  router.post('/users/sync', (req, res) => {
    try {
      const incomingBody = { ...(req.body || {}) };
      if (typeof incomingBody.avatarUrl === 'string' && incomingBody.avatarUrl.startsWith('data:image/') && incomingBody.avatarUrl.length > 16384 && incomingBody.id) {
        const origin = getPublicOrigin(req);
        if (origin) {
          incomingBody.avatarUrl = authService.storeAvatarDataUrl(incomingBody.id, incomingBody.avatarUrl, origin);
        }
      }
      const user = authService.upsertSyncedUser({
        ...incomingBody,
        clientIp: getClientIp(req)
      });
      const personal = roomManager.ensureUserPersonalRoom(user, {
        title: req.body?.roomTitle,
        category: req.body?.roomCategory
      });
      const touched = roomManager.syncUserProfileAcrossRooms(user);
      const personalRoom = personal ? roomManager.getRoomSnapshot(personal.id, user.id) : null;
      if (io) {
        io.emit('users:presence', {
          userId: user.id,
          mastiId: user.mastiId,
          displayName: user.displayName,
          avatarUrl: user.avatarUrl || '',
          isOnline: authService.isUserOnline(user.id)
        });
        for (const rm of touched) {
          io.to(rm.id).emit('room:seats_updated', { seats: rm.seats });
        }
        io.emit('rooms:updated', { reason: 'user_sync', userId: user.id });
      }
      res.json({ ok: true, user: authService.withEntitlements(user), personalRoom });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/portal/invite', (req, res) => {
    const { fromUserId, targetUserId, roomId, roomTitle } = req.body || {};
    if (!targetUserId || !roomId) {
      return res.status(400).json({ error: 'targetUserId and roomId are required' });
    }
    const sender = authService.getUserById(fromUserId);
    const room = roomManager.getRoom(roomId);
    const payload = {
      fromUserId: sender?.id || fromUserId || '',
      fromName: sender?.displayName || 'User',
      fromMastiId: sender?.mastiId || '',
      fromAvatarUrl: sender?.avatarUrl || '',
      roomId,
      roomTitle: room?.title || roomTitle || `${sender?.displayName || 'User'}'s Room`,
      timestamp: Date.now()
    };
    if (io) {
      io.to(`user:${targetUserId}`).emit('portal:room_invite', payload);
    }
    res.json({
      ok: true,
      deliveredOnline: authService.isUserOnline(targetUserId),
      invite: payload
    });
  });

  const makeFallbackPngAvatar = (seedText = 'M') => {
    const zlib = require('zlib');
    const palette = [
      [108, 92, 231],
      [255, 46, 147],
      [0, 184, 148],
      [225, 112, 85],
      [9, 132, 227]
    ];
    let h = 0;
    for (let i = 0; i < seedText.length; i += 1) h = (h * 31 + seedText.charCodeAt(i)) >>> 0;
    const [r, g, b] = palette[h % palette.length];
    const w = 32;
    const raw = Buffer.alloc(w * (1 + w * 4));
    for (let y = 0; y < w; y += 1) {
      const rowStart = y * (1 + w * 4);
      raw[rowStart] = 0;
      for (let x = 0; x < w; x += 1) {
        const dx = x - 15.5;
        const dy = y - 15.5;
        const inRing = Math.abs(Math.sqrt(dx * dx + dy * dy) - 10) < 2.2;
        const off = rowStart + 1 + x * 4;
        raw[off] = inRing ? 255 : r;
        raw[off + 1] = inRing ? 213 : g;
        raw[off + 2] = inRing ? 79 : b;
        raw[off + 3] = 255;
      }
    }
    const idatData = zlib.deflateSync(raw);
    const crcTable = new Uint32Array(256);
    for (let n = 0; n < 256; n += 1) {
      let c = n;
      for (let k = 0; k < 8; k += 1) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
      crcTable[n] = c >>> 0;
    }
    const chunk = (type, data) => {
      const len = Buffer.alloc(4);
      len.writeUInt32BE(data.length, 0);
      const tBuf = Buffer.from(type, 'ascii');
      const full = Buffer.concat([tBuf, data]);
      let crc = 0xffffffff;
      for (let i = 0; i < full.length; i += 1) crc = crcTable[(crc ^ full[i]) & 0xff] ^ (crc >>> 8);
      const crcBuf = Buffer.alloc(4);
      crcBuf.writeUInt32BE((crc ^ 0xffffffff) >>> 0, 0);
      return Buffer.concat([len, full, crcBuf]);
    };
    const ihdr = Buffer.alloc(13);
    ihdr.writeUInt32BE(w, 0);
    ihdr.writeUInt32BE(w, 4);
    ihdr[8] = 8;
    ihdr[9] = 6;
    return Buffer.concat([
      Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
      chunk('IHDR', ihdr),
      chunk('IDAT', idatData),
      chunk('IEND', Buffer.alloc(0))
    ]);
  };

  router.get('/users/:userId/avatar', (req, res) => {
    const blob = authService.getAvatarBlob(req.params.userId);
    if (!blob) {
      const u = authService.getUserById(req.params.userId);
      const png = makeFallbackPngAvatar(u?.displayName || req.params.userId);
      res.set({
        'Content-Type': 'image/png',
        'Cache-Control': 'public, max-age=120',
        'Content-Length': String(png.length)
      });
      return res.send(png);
    }
    res.set({
      'Content-Type': blob.mime,
      'Cache-Control': 'public, max-age=86400',
      'Content-Length': String(blob.buffer.length)
    });
    res.send(blob.buffer);
  });

  router.put('/users/:userId/profile', (req, res) => {
    try {
      const body = { ...(req.body || {}) };
      if (typeof body.avatarUrl === 'string' && body.avatarUrl.startsWith('data:image/') && body.avatarUrl.length > 16384) {
        const origin = getPublicOrigin(req);
        if (origin) {
          body.avatarUrl = authService.storeAvatarDataUrl(req.params.userId, body.avatarUrl, origin);
        }
      }
      const user = authService.updateUserProfile(req.params.userId, body);
      roomManager.ensureUserPersonalRoom(user);
      const touched = roomManager.syncUserProfileAcrossRooms(user);
      if (io) {
        io.emit('users:presence', {
          userId: user.id,
          displayName: user.displayName,
          avatarUrl: user.avatarUrl || '',
          isOnline: authService.isUserOnline(user.id)
        });
        for (const rm of touched) {
          io.to(rm.id).emit('room:seats_updated', { seats: rm.seats });
        }
        io.emit('rooms:updated', { reason: 'profile_updated', userId: user.id });
      }
      res.json({ user: authService.withEntitlements(user) });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.get('/users/live', (req, res) => {
    const viewerId = req.query.viewerId ? String(req.query.viewerId) : null;
    const allUsers = authService.listAllUsersWithPresence(viewerId);
    const liveRooms = roomManager.listRooms();
    const enriched = allUsers.map((u) => {
      const personalId = roomManager.personalRoomIdForUser(u.id);
      const hosted =
        liveRooms.find((r) => r.id === personalId) ||
        liveRooms.find((r) => r.ownerId === u.id) ||
        null;
      return { ...u, room: hosted };
    });
    res.set('Cache-Control', 'no-store, no-cache, must-revalidate');
    res.json({
      users: enriched,
      onlineCount: enriched.filter((u) => u.isOnline).length,
      realUsersCount: enriched.filter((u) => !u.isDemo).length
    });
  });

  router.get('/users/search', (req, res) => {
    const q = String(req.query.q || '').trim();
    const viewerId = req.query.viewerId ? String(req.query.viewerId) : null;
    const matches = authService.searchUsers(q);
    const liveRooms = roomManager.listRooms();
    const enriched = matches.map((u) => {
      const fullUser = authService.getUserById(u.id);
      const summary = fullUser ? authService.summarizeUser(fullUser, viewerId) : u;
      const personalId = roomManager.personalRoomIdForUser(u.id);
      const hosted =
        liveRooms.find((r) => r.id === personalId) ||
        liveRooms.find((r) => r.ownerId === u.id) ||
        null;
      return { ...summary, room: hosted };
    });
    res.set('Cache-Control', 'no-store, no-cache, must-revalidate');
    res.json({ users: enriched });
  });

  router.get('/devices/summary', (req, res) => {
    res.set('Cache-Control', 'no-store, no-cache, must-revalidate');
    res.json(authService.getDeviceDirectorySummary());
  });

  // --- Laptop / Web Admin Control Panel APIs (Owner Master Key Auth) ---
  const requireAdminPin = (req, res, next) => {
    const pin = String(
      req.headers['x-owner-pin'] || req.query.ownerPin || req.body?.ownerPin || ''
    ).trim();
    if (pin !== 'MASTI-OWNER-786') {
      return res.status(403).json({ error: 'Invalid Owner Master Key' });
    }
    next();
  };

  router.post('/admin/login', requireAdminPin, (req, res) => {
    res.json({ ok: true, role: 'owner', appName: brandingStore.branding.appName });
  });

  router.get('/admin/overview', requireAdminPin, (req, res) => {
    res.set('Cache-Control', 'no-store, no-cache, must-revalidate');
    const cfg = brandingStore.getConfig();
    const users = authService.listAllUsersWithPresence(null);
    const devices = authService.getDeviceDirectorySummary();
    const rooms = roomManager.listRooms();
    res.json({
      ok: true,
      serverVersion: '1.0.25',
      branding: cfg.branding,
      launchInfo: cfg.launchInfo,
      themes: cfg.themes,
      dpFrames: cfg.dpFrames,
      gifts: monetizationService.getCatalog().gifts,
      devices,
      users,
      rooms,
      coinLedger: authService.coinLedger.slice(0, 60)
    });
  });

  router.put('/admin/branding', requireAdminPin, (req, res) => {
    const branding = brandingStore.updateBranding(req.body || {});
    if (io) io.emit('branding:updated', branding);
    res.json({ ok: true, ...brandingStore.getConfig() });
  });

  router.put('/admin/launch', requireAdminPin, (req, res) => {
    const launchInfo = brandingStore.updateLaunchInfo(req.body || {});
    if (io) io.emit('branding:updated', brandingStore.branding);
    res.json({ ok: true, launchInfo });
  });

  router.post('/admin/themes', requireAdminPin, (req, res) => {
    try {
      const theme = brandingStore.addOrUpdateTheme(req.body || {});
      if (io) io.emit('branding:updated', brandingStore.branding);
      res.status(201).json({ ok: true, theme, themes: brandingStore.themes });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.delete('/admin/themes/:id', requireAdminPin, (req, res) => {
    try {
      const themes = brandingStore.removeTheme(req.params.id);
      if (io) io.emit('branding:updated', brandingStore.branding);
      res.json({ ok: true, themes });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/admin/frames', requireAdminPin, (req, res) => {
    try {
      const frame = brandingStore.addOrUpdateFrame(req.body || {});
      if (io) io.emit('branding:updated', brandingStore.branding);
      res.status(201).json({ ok: true, frame, dpFrames: brandingStore.dpFrames });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/admin/gifts', requireAdminPin, (req, res) => {
    try {
      const gift = monetizationService.addOrUpdateGift(req.body || {});
      res.status(201).json({ ok: true, gift, gifts: monetizationService.getCatalog().gifts });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.delete('/admin/gifts/:id', requireAdminPin, (req, res) => {
    try {
      const gifts = monetizationService.removeGift(req.params.id);
      res.json({ ok: true, gifts });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/admin/rooms/update', requireAdminPin, (req, res) => {
    try {
      const { roomId, title, coverUrl, isLocked, roomPin, activeSeatCount } = req.body || {};
      const room = roomManager.getRoom(roomId);
      if (!room) return res.status(404).json({ error: 'Room not found' });
      const updated = roomManager.updateRoomSettings(roomId, room.ownerId, {
        title,
        coverUrl,
        isLocked,
        roomPin,
        activeSeatCount
      });
      if (io) {
        io.to(roomId).emit('room:settings_updated', updated);
        io.emit('rooms:updated', { reason: 'admin_updated', roomId });
      }
      res.json({ ok: true, room: updated });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/admin/users/reset-password', requireAdminPin, (req, res) => {
    try {
      const { targetMastiId, newPassword } = req.body || {};
      const owner = Array.from(authService.users.values()).find((u) => u.role === 'owner');
      if (!owner) return res.status(400).json({ error: 'Owner account not initialized' });
      res.json(authService.resetPasswordByOwner({ ownerId: owner.id, targetMastiId, newPassword }));
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/admin/coins/grant', requireAdminPin, (req, res) => {
    try {
      const { targetMastiId, amount, makeSeller = false } = req.body || {};
      const owner = Array.from(authService.users.values()).find((u) => u.role === 'owner');
      if (!owner) return res.status(400).json({ error: 'Owner account not initialized' });
      if (makeSeller) {
        const result = authService.assignSellerAndCoins({ ownerId: owner.id, targetMastiId, coinsToSeller: amount });
        return res.json({ ok: true, ...result });
      }
      const result = authService.transferSellerToUser({ sellerId: owner.id, targetMastiId, amount });
      res.json({ ok: true, ...result });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/admin/features/live-dp', requireAdminPin, (req, res) => {
    try {
      const { targetMastiId, granted = true } = req.body || {};
      const updated = authService.grantLiveDpByMastiId({ targetMastiId, granted });
      if (io) {
        io.to(`user:${updated.id}`).emit('user:updated', authService.withEntitlements(updated));
      }
      res.json({ ok: true, user: authService.withEntitlements(updated) });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/admin/store/items', requireAdminPin, (req, res) => {
    try {
      const { category = 'entry', ...rest } = req.body || {};
      const item = brandingStore.addOrUpdateStoreItem(category, rest);
      if (io) io.emit('branding:updated', brandingStore.branding);
      res.status(201).json({ ok: true, category, item, config: brandingStore.getConfig() });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/store/purchase', (req, res) => {
    try {
      const { userId, category, itemId } = req.body || {};
      const user = authService.getUserById(userId);
      if (!user) return res.status(404).json({ ok: false, error: 'User not found' });
      const cfg = brandingStore.getConfig();
      const pool =
        category === 'entry'
          ? cfg.entryEffects
          : category === 'frame'
            ? cfg.dpFrames
            : category === 'bubble'
              ? cfg.chatBubbles
              : category === 'mic_ring'
                ? cfg.micRings
                : cfg.themes;
      const item = (pool || []).find((x) => x.id === itemId);
      if (!item) return res.status(404).json({ ok: false, error: 'Store item not found' });

      if (!Array.isArray(user.unlockedStoreItems)) user.unlockedStoreItems = [];
      const storeKey = `${category}:${itemId}`;
      const price = Math.max(0, Number(item.priceCoins || 0));
      const ent = authService.getFeatureEntitlements(user);
      const alreadyOwned =
        price === 0 ||
        ent.isNewUserTrialActive ||
        user.unlockedStoreItems.includes(storeKey) ||
        (category === 'frame' && (user.frameLevels?.[itemId] || 0) > 0);
      if (!alreadyOwned) {
        if ((user.coins || 0) < price) {
          return res.status(400).json({ ok: false, error: `Need ${price} coins to unlock ${item.name}` });
        }
        user.coins -= price;
        user.unlockedStoreItems.push(storeKey);
      }

      if (category === 'entry') user.activeEntryId = itemId;
      else if (category === 'frame') {
        user.activeFrameId = itemId;
        if (!user.frameLevels) user.frameLevels = {};
        if (!user.frameLevels[itemId]) user.frameLevels[itemId] = 1;
      } else if (category === 'bubble') user.activeBubbleId = itemId;
      else if (category === 'mic_ring') user.activeMicRingId = itemId;
      else if (category === 'theme') user.activeThemeId = itemId;

      authService._notifyChange();
      const touched = roomManager.syncUserProfileAcrossRooms(user);
      if (io) {
        const fullUser = authService.withEntitlements(user);
        io.to(`user:${user.id}`).emit('user:updated', fullUser);
        for (const rm of touched) {
          io.to(rm.id).emit('room:seats_updated', { seats: rm.seats });
        }
      }
      res.json({ ok: true, equipped: itemId, category, user: authService.withEntitlements(user) });
    } catch (err) {
      res.status(400).json({ ok: false, error: err.message });
    }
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
      if (io && req.body.targetUserId) {
        io.to(`user:${req.body.targetUserId}`).emit('social:updated', { fromUserId: req.body.userId });
        io.to(`user:${req.body.userId}`).emit('social:updated', { targetUserId: req.body.targetUserId });
        const actor = authService.getUserById(req.body.userId);
        if (actor && authService.isUserOnline(req.body.userId)) {
          const room = roomManager.getRoom(`room_u_${actor.id}`);
          io.to(`user:${req.body.targetUserId}`).emit('friend:online_notice', {
            userId: actor.id,
            mastiId: actor.mastiId,
            displayName: actor.displayName,
            avatarUrl: actor.avatarUrl || '',
            roomId: room?.id || null,
            roomTitle: room?.title || '',
            event: 'followed_you',
            timestamp: Date.now()
          });
        }
      }
      res.json(summary);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/social/unfollow', (req, res) => {
    try {
      const summary = authService.unfollowUser(req.body.userId, req.body.targetUserId);
      if (io && req.body.targetUserId) {
        io.to(`user:${req.body.targetUserId}`).emit('social:updated', { fromUserId: req.body.userId });
      }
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
        io.to(`user:${result.message.fromUserId}`).emit('dm:received', result.message);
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
      res.json({ user: authService.withEntitlements(user) });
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
    res.set('Cache-Control', 'no-store, no-cache, must-revalidate');
    res.json({ rooms, categories, voiceChangers: VOICE_CHANGERS });
  });

  router.post('/rooms', (req, res) => {
    try {
      const room = roomManager.createRoom(req.body);
      if (io) {
        io.emit('rooms:updated', { reason: 'room_created', roomId: room.id, ownerId: room.ownerId });
      }
      res.status(201).json({ room: roomManager.getRoomSnapshot(room.id, room.ownerId) });
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.get('/rooms/:roomId', (req, res) => {
    const reqUserId = req.query.userId ? String(req.query.userId) : null;
    const room = roomManager.getRoom(req.params.roomId);
    if (io && room && reqUserId && room.viewers.has(reqUserId)) {
      io.in(`user:${reqUserId}`).socketsJoin(room.id);
    }
    const snapshot = roomManager.getRoomSnapshot(req.params.roomId, reqUserId, Date.now(), {
      lite: req.query.lite === '1',
      sinceVersion: Number(req.query.sinceVersion || 0)
    });
    if (!snapshot) return res.status(404).json({ error: 'Room not found' });
    res.json({ room: snapshot });
  });

  router.get('/rooms/:roomId/voice-stats', (req, res) => {
    const room = roomManager.getRoom(req.params.roomId);
    if (!room) return res.status(404).json({ error: 'Room not found' });
    res.json({
      ok: true,
      roomId: room.id,
      voiceRelayStats: room.voiceRelayStats || { totalFrames: 0, lastFrameAt: 0, byUser: {} }
    });
  });

  router.post('/rooms/:roomId/seats/take', (req, res) => {
    try {
      const { userId, seatIndex, mastiId, displayName, avatarUrl, deviceId } = req.body || {};
      const seat = roomManager.takeSeat(req.params.roomId, userId, seatIndex, {
        mastiId,
        displayName,
        avatarUrl,
        deviceId,
        clientIp: getClientIp(req)
      });
      const room = roomManager.getRoom(req.params.roomId);
      if (io && room) {
        io.to(room.id).emit('room:seats_updated', { seats: room.seats });
        io.emit('rooms:updated', { reason: 'seat_taken', roomId: room.id });
      }
      res.json({ ok: true, seat, seats: room?.seats || [] });
    } catch (err) {
      res.status(400).json({ ok: false, error: err.message });
    }
  });

  router.post('/rooms/:roomId/assign-role', (req, res) => {
    try {
      const { ownerId, targetUserId, role = 'admin' } = req.body || {};
      const result = roomManager.assignRole(req.params.roomId, ownerId, targetUserId, role);
      const room = roomManager.getRoom(req.params.roomId);
      const actorUser = authService.getUserById(ownerId);
      const targetUser = authService.getUserById(targetUserId);
      const actorName = actorUser?.displayName || 'Owner';
      const targetName = targetUser?.displayName || targetUserId;
      const targetMid = targetUser?.mastiId ? ` (${targetUser.mastiId})` : '';
      const roleLabel =
        role === 'super_admin'
          ? `⭐ ${actorName} made ${targetName}${targetMid} Super Admin! They can now sit on the Super Admin seat.`
          : role === 'admin'
            ? `🛡️ ${actorName} made ${targetName}${targetMid} Room Admin.`
            : `ℹ️ ${actorName} removed Admin role from ${targetName}${targetMid}.`;
      const noticeMsg = roomManager.addChatMessage(req.params.roomId, ownerId, roleLabel, 'system');
      if (io && room) {
        io.to(room.id).emit('room:roles_updated', {
          ...result,
          targetUserId,
          targetName,
          role,
          noticeText: roleLabel
        });
        io.to(room.id).emit('room:chat_message', noticeMsg);
        io.to(room.id).emit('room:seats_updated', { seats: room.seats });
      }
      res.json({ ok: true, ...result, noticeText: roleLabel });
    } catch (err) {
      res.status(400).json({ ok: false, error: err.message });
    }
  });

  router.post('/rooms/:roomId/sync-roles', (req, res) => {
    try {
      const { ownerId, superAdmins = [], admins = [] } = req.body || {};
      const result = roomManager.syncPersistedRoles(req.params.roomId, ownerId, { superAdmins, admins });
      const room = roomManager.getRoom(req.params.roomId);
      if (io && room) {
        io.to(room.id).emit('room:roles_updated', result);
        io.to(room.id).emit('room:seats_updated', { seats: room.seats });
      }
      res.json({ ok: true, ...result });
    } catch (err) {
      res.status(400).json({ ok: false, error: err.message });
    }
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
  const recentGamingWins = [];
  const emitGameResult = (body, gameName, result) => {
    if (body?.roomId && io) {
      io.to(body.roomId).emit('game:result', result);
    }
    const won = Number(result?.winCoins ?? result?.payout ?? result?.wonCoins ?? 0);
    if (won > 0) {
      const player = authService.getUserById(body?.userId);
      const ticker = {
        id: `gw_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`,
        userId: body?.userId || '',
        mastiId: player?.mastiId || '',
        playerName: player?.displayName || body?.displayName || 'Player',
        gameName,
        winCoins: won,
        timestamp: Date.now()
      };
      recentGamingWins.unshift(ticker);
      if (recentGamingWins.length > 40) recentGamingWins.pop();
      if (io) {
        io.emit('game:win_ticker', ticker);
      }
    }
  };

  router.get('/games/catalog', (req, res) => {
    res.json(miniGamesService.getCatalog());
  });

  router.get('/games/recent-wins', (req, res) => {
    res.json({ wins: recentGamingWins });
  });

  router.post('/games/greedy/play', (req, res) => {
    try {
      const result = miniGamesService.playGreedyRound(req.body);
      emitGameResult(req.body, 'Greedy Wheel', result);
      res.json(result);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/games/cricket/play', (req, res) => {
    try {
      const result = miniGamesService.playCricketBall(req.body);
      emitGameResult(req.body, 'Cricket', result);
      res.json(result);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/games/teenpatti/play', (req, res) => {
    try {
      const result = miniGamesService.playTeenPattiRound(req.body);
      emitGameResult(req.body, 'Teen Patti', result);
      res.json(result);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/games/dragon-tiger/play', (req, res) => {
    try {
      const result = miniGamesService.playDragonTigerRound(req.body);
      emitGameResult(req.body, 'Dragon vs Tiger', result);
      res.json(result);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/games/lucky777/play', (req, res) => {
    try {
      const result = miniGamesService.playLucky777Spin(req.body);
      emitGameResult(req.body, 'Lucky 777', result);
      res.json(result);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.post('/games/board/play', (req, res) => {
    try {
      const result = miniGamesService.settleBoardGame(req.body);
      const label = result.game === 'ludo' ? 'Royal Ludo' : 'Masti Carrom';
      emitGameResult(req.body, label, result);
      res.json(result);
    } catch (err) {
      res.status(400).json({ error: err.message });
    }
  });

  router.get('/rooms/:roomId/game-lobby', (req, res) => {
    const room = roomManager.getRoom(req.params.roomId);
    if (!room) return res.status(404).json({ error: 'Room not found' });
    res.json({ ok: true, gameLobbies: room.gameLobbies || {}, carromState: room.carromState || null });
  });

  router.post('/rooms/:roomId/game-lobby/invite', (req, res) => {
    const room = roomManager.getRoom(req.params.roomId);
    if (!room) return res.status(404).json({ error: 'Room not found' });
    const { gameId = 'ludo', fromUserId, targetUserId } = req.body || {};
    const gid = gameId === 'ludo' ? 'ludo' : 'carrom';
    if (!room.gameLobbies) room.gameLobbies = {};
    const lobby = room.gameLobbies[gid] || { gameId: gid, phase: 'waiting', players: { p1: null, p2: null }, invitedUserIds: [] };
    const sender = authService.getUserById(fromUserId || room.ownerId);
    if (targetUserId && !lobby.invitedUserIds.includes(targetUserId)) {
      lobby.invitedUserIds.push(targetUserId);
    }
    lobby.phase = lobby.players.p1 && lobby.players.p2 ? 'ready' : 'waiting';
    lobby.updatedAt = Date.now();
    room.gameLobbies[gid] = lobby;
    const payload = {
      roomId: room.id,
      roomTitle: room.title,
      gameId: gid,
      fromUserId: sender?.id || fromUserId || room.ownerId,
      fromName: sender?.displayName || 'Player',
      lobby,
      timestamp: Date.now()
    };
    if (io) {
      if (targetUserId) io.to(`user:${targetUserId}`).emit('game:invite_received', payload);
      io.to(room.id).emit('game:lobby_updated', { lobby });
    }
    res.json({ ok: true, lobby });
  });

  router.put('/rooms/:roomId/notice', (req, res) => {
    try {
      const { actorId, notice, noticeFont } = req.body || {};
      const updated = roomManager.updateRoomNotice(req.params.roomId, actorId, notice, noticeFont);
      if (io) io.to(req.params.roomId).emit('room:notice_updated', updated);
      res.json({ ok: true, ...updated });
    } catch (err) {
      res.status(403).json({ error: err.message });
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
            badge: 'Low-Data AAC'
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
            badge: 'Low-Data MP3'
          });
        }
      }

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
    const lang = req.query.lang || 'all';
    const result = await videoCatalogService.searchMovies(q, lang);
    res.json(result);
  });

  router.get('/videos/livetv', async (req, res) => {
    const result = await videoCatalogService.listLiveTvChannels({
      category: req.query.category || 'all',
      q: req.query.q || ''
    });
    res.json(result);
  });

  // Zero-egress HLS manifest filter: enforces maxHeight (144p..720p, default 480p normal mode)
  // and prioritizes Dual-Audio track matching requested lang without proxying heavy TS video segments.
  router.get('/videos/hls-proxy', async (req, res) => {
    const targetRaw = String(req.query.url || '').trim();
    if (!targetRaw || !/^https?:\/\//i.test(targetRaw)) {
      return res.status(400).send('#EXTM3U\n# INVALID URL');
    }
    let parsedUrl;
    try {
      parsedUrl = new URL(targetRaw);
    } catch {
      return res.status(400).send('#EXTM3U\n# MALFORMED URL');
    }
    const hostLow = parsedUrl.hostname.toLowerCase();
    if (
      hostLow === 'localhost' ||
      hostLow === '127.0.0.1' ||
      hostLow.startsWith('10.') ||
      hostLow.startsWith('192.168.') ||
      hostLow.startsWith('169.254.') ||
      hostLow.endsWith('.local')
    ) {
      return res.status(403).send('#EXTM3U\n# FORBIDDEN HOST');
    }

    const reqHeight = Number(req.query.maxHeight || 480);
    const maxHeight = Number.isFinite(reqHeight) ? Math.min(Math.max(reqHeight, 144), 720) : 480;
    const wantedLang = String(req.query.lang || '').trim().toLowerCase();

    try {
      const upstream = await fetch(parsedUrl.toString(), {
        headers: { 'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36' },
        signal: AbortSignal.timeout(6500)
      });
      if (!upstream.ok) {
        return res.status(502).send(`#EXTM3U\n# UPSTREAM ${upstream.status}`);
      }
      const finalBase = upstream.url || parsedUrl.toString();
      const text = await upstream.text();
      if (!text.includes('#EXTM3U')) {
        return res.redirect(302, finalBase);
      }

      const resolveUri = (rel) => {
        try {
          return new URL(rel.trim(), finalBase).toString();
        } catch {
          return rel.trim();
        }
      };

      const lines = text.split(/\r?\n/);
      const isMaster = text.includes('#EXT-X-STREAM-INF');
      if (!isMaster) {
        // Rewrite media playlist URIs directly to CDN
        const out = lines.map((line) => {
          const trimmed = line.trim();
          if (!trimmed) return line;
          if (trimmed.startsWith('#')) {
            return line.replace(/URI="([^"]+)"/g, (_, u) => `URI="${resolveUri(u)}"`);
          }
          return resolveUri(trimmed);
        });
        res.set('Content-Type', 'application/vnd.apple.mpegurl; charset=utf-8');
        res.set('Cache-Control', 'no-cache');
        return res.send(out.join('\n'));
      }

      const headerLines = [];
      const audioLines = [];
      const variants = [];
      for (let i = 0; i < lines.length; i += 1) {
        const line = lines[i].trim();
        if (!line) continue;
        if (line.startsWith('#EXT-X-MEDIA:') && line.includes('TYPE=AUDIO')) {
          let rewritten = line.replace(/URI="([^"]+)"/g, (_, u) => `URI="${resolveUri(u)}"`);
          if (wantedLang && wantedLang !== 'auto') {
            const langMatches =
              rewritten.toLowerCase().includes(`language="${wantedLang}`) ||
              rewritten.toLowerCase().includes(`name="${wantedLang}`);
            if (langMatches) {
              rewritten = rewritten.replace(/DEFAULT=(YES|NO)/gi, 'DEFAULT=YES').replace(/AUTOSELECT=(YES|NO)/gi, 'AUTOSELECT=YES');
              if (!/DEFAULT=/i.test(rewritten)) rewritten += ',DEFAULT=YES';
            } else {
              rewritten = rewritten.replace(/DEFAULT=YES/gi, 'DEFAULT=NO');
            }
          }
          audioLines.push(rewritten);
          continue;
        }
        if (line.startsWith('#EXT-X-STREAM-INF:')) {
          let nextUri = '';
          while (i + 1 < lines.length) {
            const cand = lines[++i].trim();
            if (cand && !cand.startsWith('#')) {
              nextUri = resolveUri(cand);
              break;
            }
          }
          if (!nextUri) continue;
          const resMatch = line.match(/RESOLUTION=(\d+)x(\d+)/i);
          const bwMatch = line.match(/BANDWIDTH=(\d+)/i);
          const height = resMatch ? Number(resMatch[2]) : 480;
          const bw = bwMatch ? Number(bwMatch[1]) : 800000;
          variants.push({ inf: line, uri: nextUri, height, bw });
          continue;
        }
        if (line.startsWith('#')) {
          headerLines.push(line.replace(/URI="([^"]+)"/g, (_, u) => `URI="${resolveUri(u)}"`));
        }
      }

      // Filter strictly <= maxHeight (never above 720p); if none fit, pick lowest available <= 720p or smallest overall
      const underCap = variants.filter((v) => v.height <= 720 && v.height <= maxHeight);
      const under720 = variants.filter((v) => v.height <= 720);
      const chosen = underCap.length
        ? underCap.sort((a, b) => b.bw - a.bw)
        : (under720.length
            ? [under720.sort((a, b) => a.bw - b.bw)[0]]
            : (variants.length ? [variants.sort((a, b) => a.bw - b.bw)[0]] : []));

      const finalManifest = [
        ...headerLines,
        ...audioLines,
        ...chosen.flatMap((v) => [v.inf, v.uri])
      ].join('\n');
      res.set('Content-Type', 'application/vnd.apple.mpegurl; charset=utf-8');
      res.set('Cache-Control', 'no-cache');
      return res.send(finalManifest);
    } catch (_) {
      return res.redirect(302, parsedUrl.toString());
    }
  });

  // --- App-in-App APK Catalog & In-App Self-Update ---
  router.get('/app-update', (req, res) => {
    res.set({
      'Cache-Control': 'no-store, no-cache, must-revalidate, proxy-revalidate',
      Pragma: 'no-cache',
      Expires: '0'
    });
    const currentCode = Number(req.query.currentVersionCode || 1);
    const currentVersionName = String(req.query.currentVersionName || '').trim();
    const abiRaw = String(req.query.abi || 'arm64-v8a').toLowerCase();
    const isX86 = abiRaw.includes('x86_64') || abiRaw.includes('x86');
    const isArm32 = !isX86 && (abiRaw.includes('armeabi-v7a') || abiRaw === 'arm' || abiRaw.includes('armv7'));

    let abiKey = isX86 ? 'x86_64' : isArm32 ? 'armeabi-v7a' : 'arm64-v8a';
    let latestVersionCode = isX86 ? 9044 : isArm32 ? 6044 : 7044;
    const arm32Candidates = [
      path.resolve(__dirname, '../../../mobile/build/app/outputs/flutter-apk/app-armeabi-v7a-direct-release.apk'),
      path.resolve(__dirname, '../../../mobile/build/app/outputs/apk/direct/release/app-direct-armeabi-v7a-release.apk'),
      path.resolve(__dirname, '../../updates/MastiPlay-arm32.apk')
    ];
    const arm64Candidates = [
      path.resolve(__dirname, '../../../mobile/build/app/outputs/flutter-apk/app-arm64-v8a-direct-release.apk'),
      path.resolve(__dirname, '../../../mobile/build/app/outputs/apk/direct/release/app-direct-arm64-v8a-release.apk'),
      path.resolve(__dirname, '../../updates/MastiPlay.apk')
    ];
    const x86Candidates = [
      path.resolve(__dirname, '../../../mobile/build/app/outputs/flutter-apk/app-x86_64-direct-release.apk'),
      path.resolve(__dirname, '../../../mobile/build/app/outputs/apk/direct/release/app-direct-x86_64-release.apk'),
      path.resolve(__dirname, '../../updates/MastiPlay-x86_64.apk')
    ];

    let candidates = isX86 ? x86Candidates : isArm32 ? arm32Candidates : arm64Candidates;
    let stagedApk = candidates.find((p) => fs.existsSync(p));
    // Fallback if a 32-bit binary was not staged separately
    if (!stagedApk && isArm32) {
      stagedApk = arm64Candidates.find((p) => fs.existsSync(p));
      if (stagedApk) {
        abiKey = 'arm64-v8a';
        latestVersionCode = 7044;
      }
    }
    const apkSizeBytes = stagedApk ? fs.statSync(stagedApk).size : 0;
    const apkSizeKb = apkSizeBytes > 0 ? Math.round(apkSizeBytes / 1024) : 0;
    const apkSizeMb = apkSizeBytes > 0 ? (apkSizeBytes / (1024 * 1024)).toFixed(2) : '0.00';
    const apkSizeLabel = apkSizeBytes > 0
      ? (apkSizeBytes >= 1024 * 1024 ? `${apkSizeMb} MB (${apkSizeKb} KB)` : `${apkSizeKb} KB`)
      : 'Size pending build';
    const fixes = [
      '4 HD Transparent Animated Room Emojis (Cry Tears, Naughty Monkey, Tom Cat Tease, Watching Angry)',
      'Zero-Update Server Emoji Catalog: New Animated Stickers Load Directly From Server Without App Update',
      'Live TV Pro: Free Hindi Songs, Punjabi, Cricket Sports & Dual-Audio Discovery Channels (144p–720p, Normal 480p)',
      'Adaptive Non-Cutting Voice + Auto-Mute on Incoming Phone/WhatsApp Call + Couple Giant Heart 3D Kiss'
    ];
    const latestVersionName = '1.0.42';
    const baseCurrent = currentCode >= 5000 ? (currentCode % 1000) : currentCode;
    const baseLatest = latestVersionCode >= 5000 ? (latestVersionCode % 1000) : latestVersionCode;
    const isSameOrNewerName = Boolean(currentVersionName && currentVersionName === latestVersionName);
    const isSameOrNewerBase = currentCode >= 5000 && baseCurrent >= baseLatest;
    const updateAvailable = !isSameOrNewerName && !isSameOrNewerBase && (latestVersionCode > currentCode);

    res.json({
      packageName: 'com.mastiplay.mastiplay_app',
      currentVersionCode: currentCode,
      abi: abiKey,
      latestVersionName,
      latestVersionCode,
      latestOnly: true,
      updateAvailable,
      apkSizeBytes,
      apkSizeKb,
      apkSizeMb,
      apkSizeLabel,
      fixes,
      releaseNotes: `Update Size: ${apkSizeLabel}\n• ${fixes.join('\n• ')}`,
      apkDownloadUrl: `/api/app-update/apk?abi=${abiKey}&v=${latestVersionCode}&ver=${latestVersionName}`
    });
  });

  const serveApkDownload = (req, res) => {
    res.set({
      'Cache-Control': 'no-store, no-cache, must-revalidate, proxy-revalidate',
      Pragma: 'no-cache',
      Expires: '0'
    });
    const ua = String(req.headers['user-agent'] || '').toLowerCase();
    const abiRaw = String(req.query.abi || (ua.includes('armv7') || ua.includes('armeabi') || ua.includes('android 6.') || ua.includes('cph1859') ? 'armeabi-v7a' : 'arm64-v8a')).toLowerCase();
    const isX86 = abiRaw.includes('x86_64') || abiRaw.includes('x86');
    const isArm32 = !isX86 && (abiRaw.includes('armeabi-v7a') || abiRaw === 'arm' || abiRaw.includes('armv7'));
    const candidates = isX86
      ? [
          path.resolve(__dirname, '../../../mobile/build/app/outputs/flutter-apk/app-x86_64-direct-release.apk'),
          path.resolve(__dirname, '../../../mobile/build/app/outputs/apk/direct/release/app-direct-x86_64-release.apk'),
          path.resolve(__dirname, '../../updates/MastiPlay-x86_64.apk')
        ]
      : isArm32
        ? [
            path.resolve(__dirname, '../../../mobile/build/app/outputs/flutter-apk/app-armeabi-v7a-direct-release.apk'),
            path.resolve(__dirname, '../../../mobile/build/app/outputs/apk/direct/release/app-direct-armeabi-v7a-release.apk'),
            path.resolve(__dirname, '../../updates/MastiPlay-arm32.apk'),
            path.resolve(__dirname, '../../../mobile/build/app/outputs/flutter-apk/app-arm64-v8a-direct-release.apk'),
            path.resolve(__dirname, '../../../mobile/build/app/outputs/apk/direct/release/app-direct-arm64-v8a-release.apk'),
            path.resolve(__dirname, '../../updates/MastiPlay.apk')
          ]
        : [
            path.resolve(__dirname, '../../../mobile/build/app/outputs/flutter-apk/app-arm64-v8a-direct-release.apk'),
            path.resolve(__dirname, '../../../mobile/build/app/outputs/apk/direct/release/app-direct-arm64-v8a-release.apk'),
            path.resolve(__dirname, '../../updates/MastiPlay.apk')
          ];
    const existing = candidates.find((p) => fs.existsSync(p));
    if (!existing) {
      return res.status(404).json({ error: 'No APK binary staged on server yet' });
    }
    const labelAbi = isX86 ? 'x86_64' : isArm32 ? 'armeabi-v7a' : 'arm64';
    res.download(existing, `MastiPlay-${labelAbi}-1.0.42.apk`);
  };

  router.get('/app-update/apk', serveApkDownload);
  router.get('/app-update/download-latest', serveApkDownload);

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

  // --- Google Play Compliance: Account Deletion ---
  router.post('/users/delete-account', (req, res) => {
    const identifier = req.body?.userId || req.body?.mastiId || '';
    const result = authService.deleteUserAccount(identifier);
    if (!result) {
      return res.status(404).json({ error: 'Account not found' });
    }
    roomManager.removeUserEverywhere(result.deletedUserId);
    if (io) io.emit('rooms:changed', { rooms: roomManager.listRooms() });
    res.json(result);
  });

  router.delete('/users/:userId', (req, res) => {
    const result = authService.deleteUserAccount(req.params.userId);
    if (!result) {
      return res.status(404).json({ error: 'Account not found' });
    }
    roomManager.removeUserEverywhere(result.deletedUserId);
    if (io) io.emit('rooms:changed', { rooms: roomManager.listRooms() });
    res.json(result);
  });

  return router;
}

module.exports = { createApiRouter };
