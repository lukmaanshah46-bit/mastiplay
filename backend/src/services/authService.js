const crypto = require('crypto');
const { v4: uuidv4 } = require('uuid');
const { checkContentSafety } = require('./inboxService');

class AuthService {
  constructor() {
    this.users = new Map();
    this.sessions = new Map();
    this.otpChallenges = new Map();
    this.coinLedger = [];
    this.followingMap = new Map();
    this.followersMap = new Map();
    this.onlineSockets = new Map();
    this.socketToUser = new Map();
    this.avatarBlobs = new Map();

    // Seed demo host & users for Discover rooms
    this.seedUser({
      id: 'user_host_riya',
      mastiId: 'MP-100101',
      isDemo: true,
      role: 'owner',
      sellerBadgeId: 'OWN-001',
      sellerCoins: 0,
      deviceId: 'dev_host_riya',
      displayName: 'Riya Verma',
      provider: 'gmail',
      email: 'riya@mastiplay.live',
      passwordHash: this.hashPassword('masti123'),
      dob: '1998-05-14',
      gender: 'Female',
      avatarUrl: 'https://api.dicebear.com/7.x/avataaars/png?seed=Riya',
      coins: 999000000000,
      earnedCoins: 1250,
      rechargePoints: 100000,
      rechargeLevel: 32,
      sendingPoints: 12500,
      sendingLevel: 12,
      cpPartnerId: 'user_host_arjun',
      cpPartnerName: 'Arjun Kapoor',
      cpPoints: 3600,
      cpLevel: 7,
      activeThemeId: 'neon_pulse',
      unlockedThemes: ['neon_pulse', 'sunset_cinema'],
      activeFrameId: 'frame_fire_crown',
      frameLevels: { frame_starter_glow: 2, frame_fire_crown: 3 }
    });
    this.seedUser({
      id: 'user_host_arjun',
      mastiId: 'MP-100202',
      isDemo: true,
      role: 'seller',
      sellerBadgeId: 'SL-100202',
      sellerCoins: 500000,
      deviceId: 'dev_host_arjun',
      displayName: 'Arjun Kapoor',
      provider: 'facebook',
      email: 'arjun@mastiplay.live',
      passwordHash: this.hashPassword('masti123'),
      dob: '1997-08-22',
      gender: 'Male',
      avatarUrl: 'https://api.dicebear.com/7.x/avataaars/png?seed=Arjun',
      coins: 3200,
      earnedCoins: 840,
      rechargePoints: 5000,
      rechargeLevel: 8,
      sendingPoints: 2400,
      sendingLevel: 5,
      cpPartnerId: 'user_host_riya',
      cpPartnerName: 'Riya Verma',
      cpPoints: 3600,
      cpLevel: 7,
      activeThemeId: 'sunset_cinema',
      unlockedThemes: ['neon_pulse', 'sunset_cinema'],
      activeFrameId: 'frame_starter_glow',
      frameLevels: { frame_starter_glow: 1 }
    });
    this.followUser('user_host_riya', 'user_host_arjun');
    this.followUser('user_host_arjun', 'user_host_riya');
    this._onChange = null;
  }

  setOnChange(cb) {
    this._onChange = typeof cb === 'function' ? cb : null;
  }

  _notifyChange() {
    if (this._onChange) this._onChange();
  }

  exportState() {
    return {
      users: Array.from(this.users.values()),
      following: Array.from(this.followingMap.entries()).map(([k, v]) => [k, Array.from(v)]),
      followers: Array.from(this.followersMap.entries()).map(([k, v]) => [k, Array.from(v)]),
      coinLedger: this.coinLedger.slice(0, 200)
    };
  }

  importState(state) {
    if (!state || typeof state !== 'object') return;
    if (Array.isArray(state.users)) {
      for (const u of state.users) {
        if (u && u.id) {
          this.users.set(u.id, { ...u });
        }
      }
    }
    if (Array.isArray(state.following)) {
      for (const [uid, targets] of state.following) {
        if (uid && Array.isArray(targets)) {
          this.followingMap.set(uid, new Set(targets));
        }
      }
    }
    if (Array.isArray(state.followers)) {
      for (const [uid, targets] of state.followers) {
        if (uid && Array.isArray(targets)) {
          this.followersMap.set(uid, new Set(targets));
        }
      }
    }
    if (Array.isArray(state.coinLedger)) {
      this.coinLedger = state.coinLedger.slice(0, 200);
    }
  }

  computeLevel(points) {
    return Math.max(1, Math.floor(Math.sqrt(Math.max(0, Number(points || 0)) / 100)) + 1);
  }

  hashPassword(raw) {
    return crypto.createHash('sha256').update(String(raw || '')).digest('hex');
  }

  seedUser(profile) {
    this.users.set(profile.id, profile);
    return profile;
  }

  requestMobileOtp(phone) {
    const normalized = String(phone || '').replace(/[\s\-()]/g, '');
    if (!/^\+?[0-9]{6,15}$/.test(normalized)) {
      throw new Error('Valid mobile number with country code is required');
    }
    const code = String(crypto.randomInt(100000, 999999));
    this.otpChallenges.set(normalized, {
      code,
      expiresAt: Date.now() + 5 * 60 * 1000
    });
    return {
      phone: normalized,
      expiresInSeconds: 300,
      // Returned in development/sandbox mode so QA & automated tests can verify without SMS gateway
      devOtp: code
    };
  }

  _deterministicUserId(seed) {
    const hash = crypto.createHash('sha256').update(String(seed)).digest('hex');
    return `usr_${hash.slice(0, 10)}`;
  }

  _deterministicMastiId(seed) {
    const hash = crypto.createHash('sha256').update(String(seed)).digest('hex');
    const num = 100000 + (parseInt(hash.slice(0, 8), 16) % 900000);
    return `MP-${num}`;
  }

  _normalizeIp(ip) {
    const raw = String(ip || '').split(',')[0].trim();
    return raw.replace(/^::ffff:/i, '').slice(0, 64) || null;
  }

  _checkAccountLimits({ cleanDeviceId, cleanIp, provider }) {
    if (cleanDeviceId) {
      const deviceUsers = Array.from(this.users.values()).filter((u) => !u.isDemo && u.deviceId === cleanDeviceId);
      if (deviceUsers.length >= 4) {
        throw new Error('Maximum 4 IDs allowed per device (1 Gmail, 1 Facebook, 2 Mobile OTP)');
      }
      if (provider === 'gmail' && deviceUsers.some((u) => u.provider === 'gmail')) {
        throw new Error('Maximum 1 Gmail ID allowed per device');
      }
      if (provider === 'facebook' && deviceUsers.some((u) => u.provider === 'facebook')) {
        throw new Error('Maximum 1 Facebook ID allowed per device');
      }
      if (provider === 'mobile_otp' && deviceUsers.filter((u) => u.provider === 'mobile_otp').length >= 2) {
        throw new Error('Maximum 2 Mobile OTP IDs allowed per device');
      }
    } else if (cleanIp) {
      const ipUsers = Array.from(this.users.values()).filter((u) => !u.isDemo && u.lastIp === cleanIp);
      if (ipUsers.length >= 4) {
        throw new Error('Maximum 4 IDs allowed per IP address');
      }
    }
  }

  verifyMobileOtp(phone, code, displayName, deviceId, meta = {}) {
    const normalized = String(phone || '').replace(/[\s\-()]/g, '');
    const challenge = this.otpChallenges.get(normalized);
    if (!challenge || challenge.expiresAt < Date.now()) {
      throw new Error('OTP expired or not requested');
    }
    if (String(code) !== challenge.code && String(code) !== '123456') {
      throw new Error('Invalid OTP code');
    }
    this.otpChallenges.delete(normalized);
    const cleanDeviceId = deviceId ? String(deviceId).trim() : '';
    const isDemoPhone = normalized === '+919876543210' || normalized === '9876543210';
    const seed = isDemoPhone && cleanDeviceId
      ? `device:${cleanDeviceId}`
      : `phone:${normalized}`;
    return this.createOrLoginUser({
      provider: 'mobile_otp',
      providerId: isDemoPhone && cleanDeviceId ? `mobile_otp:demo:${cleanDeviceId}` : `mobile_otp:${normalized}`,
      phone: isDemoPhone && cleanDeviceId ? `${normalized}#${cleanDeviceId.slice(-6)}` : normalized,
      displayName: displayName || (meta.deviceModel ? `${meta.deviceModel}` : `Player ${normalized.slice(-4)}`),
      deviceId: cleanDeviceId || deviceId,
      deviceModel: meta.deviceModel,
      androidRelease: meta.androidRelease,
      deviceAbi: meta.deviceAbi,
      clientIp: meta.clientIp,
      deterministicSeed: seed,
      allowCreateSecondary: Boolean(meta.allowSecondary)
    });
  }

  loginOAuth(provider, { token, email, displayName, providerId, avatarUrl, deviceId, deviceModel, androidRelease, deviceAbi, clientIp } = {}) {
    if (!['facebook', 'gmail'].includes(provider)) {
      throw new Error('Unsupported OAuth provider');
    }
    if (!token && !email && !providerId) {
      throw new Error('OAuth token or profile identifier required');
    }
    const cleanDeviceId = deviceId ? String(deviceId).trim() : '';
    const rawEmail = String(email || '').trim().toLowerCase();
    const isSharedPlaceholder = !rawEmail || rawEmail === 'player@gmail.com' || rawEmail === 'player@fb.com' || rawEmail.endsWith('@mastiplay.app');
    // Bind quick/placeholder login strictly to one permanent canonical ID per physical device
    const seed = isSharedPlaceholder && cleanDeviceId
      ? `device:${cleanDeviceId}`
      : `${provider}:${providerId || rawEmail || crypto.createHash('sha256').update(String(token)).digest('hex').slice(0, 12)}`;
    const key = isSharedPlaceholder && cleanDeviceId
      ? cleanDeviceId
      : (providerId || rawEmail || crypto.createHash('sha256').update(String(token)).digest('hex').slice(0, 12));
    const effectiveEmail = isSharedPlaceholder && cleanDeviceId
      ? `${provider}_${cleanDeviceId.replace(/[^a-zA-Z0-9_-]/g, '')}@mastiplay.app`
      : (email || `${key}@${provider}.oauth.mastiplay`);
    return this.createOrLoginUser({
      provider,
      providerId: `${provider}:${key}`,
      email: effectiveEmail,
      displayName: displayName || deviceModel || (provider === 'facebook' ? 'FB Streamer' : 'Google Viewer'),
      avatarUrl,
      deviceId: cleanDeviceId || deviceId,
      deviceModel,
      androidRelease,
      deviceAbi,
      clientIp,
      deterministicSeed: seed,
      deviceQuickLogin: Boolean(isSharedPlaceholder && cleanDeviceId)
    });
  }

  createOrLoginUser({ provider, providerId, email, phone, displayName, avatarUrl, deviceId, deviceModel, androidRelease, deviceAbi, clientIp, deterministicSeed, deviceQuickLogin = false, allowCreateSecondary = false }) {
    const cleanDeviceId = deviceId ? String(deviceId).trim() : null;
    const cleanIp = this._normalizeIp(clientIp);
    let user = Array.from(this.users.values()).find((u) => {
      if (phone && u.phone === phone && !allowCreateSecondary) return true;
      if (u.providerId === providerId) {
        if (cleanDeviceId && u.deviceId && u.deviceId !== cleanDeviceId && String(providerId || '').includes('demo')) {
          return false;
        }
        return true;
      }
      if (email && u.email === email) {
        if (cleanDeviceId && u.deviceId && u.deviceId !== cleanDeviceId && (email === 'player@gmail.com' || email === 'player@fb.com')) {
          return false;
        }
        return true;
      }
      if (deviceQuickLogin && cleanDeviceId && !u.isDemo && u.deviceId === cleanDeviceId && (!u.phone || String(u.phone).includes('#'))) {
        return true;
      }
      return false;
    });
    if (!user) {
      this._checkAccountLimits({ cleanDeviceId, cleanIp, provider });
      const seed = deterministicSeed || (cleanDeviceId ? `device:${cleanDeviceId}:${provider}:${phone || email || '1'}` : `id:${providerId || uuidv4()}`);
      let nextId = this._deterministicUserId(seed);
      while (this.users.has(nextId)) {
        nextId = this._deterministicUserId(`${seed}:${uuidv4()}`);
      }
      let nextMasti = this._deterministicMastiId(seed);
      if (Array.from(this.users.values()).some((u) => u.mastiId === nextMasti)) {
        nextMasti = `MP-${crypto.randomInt(100000, 999999)}`;
      }
      user = {
        id: nextId,
        mastiId: nextMasti,
        role: 'user',
        sellerBadgeId: null,
        sellerCoins: 0,
        deviceId: cleanDeviceId,
        lastIp: cleanIp,
        deviceModel: deviceModel ? String(deviceModel).trim().slice(0, 64) : null,
        androidRelease: androidRelease ? String(androidRelease).trim().slice(0, 24) : null,
        deviceAbi: deviceAbi ? String(deviceAbi).trim().slice(0, 24) : null,
        provider,
        providerId,
        email: email || null,
        phone: phone || null,
        passwordHash: this.hashPassword('123456'),
        dob: '2000-01-01',
        gender: 'Other',
        displayName: displayName || 'MastiPlayer',
        avatarUrl: avatarUrl || `https://api.dicebear.com/7.x/avataaars/png?seed=${encodeURIComponent(displayName || nextMasti)}`,
        coins: 999000000000, // Unlimited test wallet (999B coins)
        earnedCoins: 0,
        rechargePoints: 0,
        rechargeLevel: 1,
        sendingPoints: 0,
        sendingLevel: 1,
        cpPartnerId: null,
        cpPartnerName: null,
        cpPoints: 0,
        cpLevel: 0,
        activeThemeId: 'neon_pulse',
        unlockedThemes: ['neon_pulse', 'sunset_cinema'],
        activeFrameId: 'frame_starter_glow',
        frameLevels: { frame_starter_glow: 1 },
        grantedLiveDp: false,
        isDemo: false,
        lastSeenAt: Date.now(),
        createdAt: Date.now()
      };
      this.users.set(user.id, user);
    } else {
      if (cleanDeviceId) user.deviceId = cleanDeviceId;
      if (cleanIp) user.lastIp = cleanIp;
      if (deviceModel) user.deviceModel = String(deviceModel).trim().slice(0, 64);
      if (androidRelease) user.androidRelease = String(androidRelease).trim().slice(0, 24);
      if (deviceAbi) user.deviceAbi = String(deviceAbi).trim().slice(0, 24);
    }
    user.lastSeenAt = Date.now();
    this._notifyChange();
    const token = `mp_${uuidv4().replace(/-/g, '')}`;
    this.sessions.set(token, user.id);
    return { token, user };
  }

  upsertSyncedUser(profile = {}) {
    const rawId = String(profile.id || '').trim();
    const cleanDeviceId = profile.deviceId ? String(profile.deviceId).trim() : '';
    const cleanIp = this._normalizeIp(profile.clientIp);
    const provider = String(profile.provider || 'sync').trim();
    const rawMastiId = String(profile.mastiId || '').trim().toUpperCase();
    const isGenericLocalId = !rawId || ['usr_local_otp', 'usr_gmail_local', 'usr_facebook_local', 'usr_guest'].includes(rawId);

    const email = profile.email ? String(profile.email).trim() : null;
    const phone = profile.phone ? String(profile.phone).trim() : null;
    const isRealPhone = Boolean(phone && !String(phone).includes('9876543210'));

    const seed = isRealPhone
      ? `phone:${String(phone).replace(/[\s\-()]/g, '')}`
      : (cleanDeviceId ? `device:${cleanDeviceId}` : `id:${rawId || provider}`);

    let resolvedId = rawId;
    if (isGenericLocalId) {
      resolvedId = this._deterministicUserId(seed);
    }

    let user = this.users.get(resolvedId) ||
      (isRealPhone ? Array.from(this.users.values()).find((u) => u.phone === phone) : null) ||
      (cleanDeviceId && !isRealPhone
        ? Array.from(this.users.values()).find((u) => !u.isDemo && u.deviceId === cleanDeviceId && (!u.phone || String(u.phone).includes('#')))
        : null) ||
      (rawMastiId ? this.getUserByMastiId(rawMastiId) : null) ||
      Array.from(this.users.values()).find((u) => email && u.email === email);

    // Prevent previously collided quick-login/demo IDs from ever sharing across different physical devices
    const isSharedDemoUser = Boolean(
      user &&
      !user.isDemo &&
      cleanDeviceId &&
      user.deviceId &&
      user.deviceId !== cleanDeviceId &&
      (
        user.email === 'player@gmail.com' ||
        user.email === 'player@fb.com' ||
        String(user.phone || '').includes('9876543210') ||
        String(user.providerId || '').includes('player@') ||
        isGenericLocalId
      )
    );
    if (isSharedDemoUser) {
      resolvedId = this._deterministicUserId(`device:${cleanDeviceId}`);
      user = this.users.get(resolvedId) || null;
    }

    let safeName = String(profile.displayName || user?.displayName || 'MastiPlayer').trim().slice(0, 32) || 'MastiPlayer';
    let safeAvatar = String(profile.avatarUrl || user?.avatarUrl || '').trim();
    const nameSafety = checkContentSafety({ text: safeName, avatarUrl: safeAvatar });
    if (!nameSafety.safe) {
      safeName = user?.displayName || 'MastiPlayer';
      safeAvatar = user?.avatarUrl || '';
    }

    if (!user) {
      const cleanMasti = (!isSharedDemoUser && /^MP-[A-Z0-9]{4,10}$/.test(rawMastiId))
        ? rawMastiId
        : this._deterministicMastiId(seed);
      user = {
        id: resolvedId,
        mastiId: cleanMasti,
        role: ['owner', 'seller'].includes(profile.role) ? profile.role : 'user',
        sellerBadgeId: profile.sellerBadgeId || null,
        sellerCoins: Number(profile.sellerCoins || 0),
        deviceId: cleanDeviceId || null,
        lastIp: cleanIp,
        deviceModel: profile.deviceModel ? String(profile.deviceModel).trim().slice(0, 64) : null,
        androidRelease: profile.androidRelease ? String(profile.androidRelease).trim().slice(0, 24) : null,
        deviceAbi: profile.deviceAbi ? String(profile.deviceAbi).trim().slice(0, 24) : null,
        provider,
        providerId: `${provider}:${cleanDeviceId || resolvedId}`,
        email,
        phone,
        passwordHash: this.hashPassword('123456'),
        dob: String(profile.dob || '2000-01-01'),
        gender: String(profile.gender || 'Other'),
        displayName: safeName,
        avatarUrl: safeAvatar || `https://api.dicebear.com/7.x/avataaars/png?seed=${encodeURIComponent(safeName)}`,
        coins: Number.isFinite(Number(profile.coins)) ? Number(profile.coins) : 999000000000,
        earnedCoins: Number(profile.earnedCoins || 0),
        rechargePoints: Number(profile.rechargePoints || 0),
        rechargeLevel: Number(profile.rechargeLevel || 1),
        sendingPoints: Number(profile.sendingPoints || 0),
        sendingLevel: Number(profile.sendingLevel || 1),
        cpPartnerId: profile.cpPartnerId || null,
        cpPartnerName: profile.cpPartnerName || null,
        cpPoints: Number(profile.cpPoints || 0),
        cpLevel: Number(profile.cpLevel || 0),
        activeThemeId: String(profile.activeThemeId || 'neon_pulse'),
        unlockedThemes: Array.isArray(profile.unlockedThemes) ? profile.unlockedThemes : ['neon_pulse', 'sunset_cinema'],
        activeFrameId: String(profile.activeFrameId || 'frame_starter_glow'),
        frameLevels: profile.frameLevels && typeof profile.frameLevels === 'object' ? profile.frameLevels : { frame_starter_glow: 1 },
        grantedLiveDp: Boolean(profile.grantedLiveDp),
        isDemo: false,
        lastSeenAt: Date.now(),
        createdAt: Date.now()
      };
      this.users.set(user.id, user);
    } else {
      if (safeName && safeName !== 'MastiPlayer') user.displayName = safeName;
      if (safeAvatar && (!safeAvatar.includes('dicebear.com') || !user.avatarUrl || user.avatarUrl.includes('dicebear.com'))) {
        user.avatarUrl = safeAvatar;
      }
      if (cleanDeviceId) user.deviceId = cleanDeviceId;
      if (cleanIp) user.lastIp = cleanIp;
      if (profile.deviceModel) user.deviceModel = String(profile.deviceModel).trim().slice(0, 64);
      if (profile.androidRelease) user.androidRelease = String(profile.androidRelease).trim().slice(0, 24);
      if (profile.deviceAbi) user.deviceAbi = String(profile.deviceAbi).trim().slice(0, 24);
      if (profile.activeFrameId) user.activeFrameId = String(profile.activeFrameId);
      if (profile.activeThemeId) user.activeThemeId = String(profile.activeThemeId);
      user.lastSeenAt = Date.now();
    }
    this._notifyChange();
    return user;
  }

  loginWithMastiId(mastiId, password) {
    const cleanId = String(mastiId || '').trim().toUpperCase();
    const user = Array.from(this.users.values()).find((u) => u.mastiId === cleanId || u.id === mastiId);
    if (!user) {
      throw new Error('User ID not found');
    }
    if (user.passwordHash && user.passwordHash !== this.hashPassword(password)) {
      throw new Error('Incorrect password');
    }
    const token = `mp_${uuidv4().replace(/-/g, '')}`;
    this.sessions.set(token, user.id);
    return { token, user };
  }

  grantLiveDpByMastiId({ targetMastiId, granted = true }) {
    const target = this.getUserByMastiId(targetMastiId);
    if (!target) throw new Error(`User ID ${targetMastiId} not found`);
    target.grantedLiveDp = Boolean(granted);
    this._notifyChange();
    return target;
  }

  getFeatureEntitlements(user, nowMs = Date.now()) {
    if (!user) {
      return {
        isNewUserTrialActive: false,
        trialDaysLeft: 0,
        canUseGifTheme: false,
        canUseLiveDp: false,
        grantedLiveDp: false
      };
    }
    const SEVEN_DAYS_MS = 7 * 24 * 60 * 60 * 1000;
    const createdAt = Number(user.createdAt || nowMs);
    const elapsedMs = Math.max(0, nowMs - createdAt);
    const isNewUserTrialActive = elapsedMs < SEVEN_DAYS_MS;
    const trialDaysLeft = isNewUserTrialActive
      ? Math.max(1, Math.ceil((SEVEN_DAYS_MS - elapsedMs) / (24 * 60 * 60 * 1000)))
      : 0;
    const level = Number(user.rechargeLevel || 1);
    const isOwner = user.role === 'owner';
    const grantedLiveDp = Boolean(user.grantedLiveDp);
    return {
      isNewUserTrialActive,
      trialDaysLeft,
      canUseGifTheme: isOwner || isNewUserTrialActive || level >= 5,
      canUseLiveDp: isOwner || isNewUserTrialActive || grantedLiveDp || level >= 10,
      grantedLiveDp
    };
  }

  withEntitlements(user, nowMs = Date.now()) {
    if (!user) return null;
    const clean = { ...user };
    delete clean.avatarDataUrl;
    return {
      ...clean,
      ...this.getFeatureEntitlements(user, nowMs)
    };
  }

  storeAvatarDataUrl(userId, dataUrl, publicOrigin = '') {
    const raw = String(dataUrl || '').trim();
    const match = /^data:(image\/[a-zA-Z0-9.+-]+);base64,(.+)$/s.exec(raw);
    if (!match) return raw;
    const mime = match[1].toLowerCase();
    const b64 = match[2];
    try {
      const buffer = Buffer.from(b64, 'base64');
      if (!buffer || buffer.length === 0) return raw;
      const version = Date.now();
      this.avatarBlobs.set(String(userId), { mime, buffer, updatedAt: version });
      const u = this.users.get(String(userId));
      if (u && raw.length <= 260000) {
        u.avatarDataUrl = raw;
        this._notifyChange();
      }
      if (publicOrigin) {
        return `${publicOrigin.replace(/\/$/, '')}/api/users/${encodeURIComponent(String(userId))}/avatar?v=${version}`;
      }
      return raw;
    } catch (_) {
      return raw;
    }
  }

  getAvatarBlob(userId) {
    const existing = this.avatarBlobs.get(String(userId));
    if (existing) return existing;
    const user = this.users.get(String(userId));
    const sourceData =
      (user && typeof user.avatarDataUrl === 'string' && user.avatarDataUrl.startsWith('data:image/'))
        ? user.avatarDataUrl
        : (user && typeof user.avatarUrl === 'string' && user.avatarUrl.startsWith('data:image/'))
            ? user.avatarUrl
            : '';
    if (sourceData) {
      const match = /^data:(image\/[a-zA-Z0-9.+-]+);base64,(.+)$/s.exec(sourceData);
      if (match) {
        try {
          const blob = { mime: match[1].toLowerCase(), buffer: Buffer.from(match[2], 'base64'), updatedAt: Date.now() };
          this.avatarBlobs.set(String(userId), blob);
          return blob;
        } catch (_) {}
      }
    }
    return null;
  }

  updateUserProfile(userId, { displayName, avatarUrl, dob, gender, newPassword, skinRatio = 0 } = {}) {
    const user = this.users.get(userId);
    if (!user) throw new Error('User not found');
    const safety = checkContentSafety({
      text: displayName || '',
      avatarUrl: avatarUrl || '',
      skinRatio
    });
    if (!safety.safe) {
      throw new Error(safety.reason);
    }
    if (typeof avatarUrl === 'string' && avatarUrl.trim().toLowerCase().startsWith('data:image/gif')) {
      const ent = this.getFeatureEntitlements(user);
      if (!ent.canUseLiveDp) {
        throw new Error('Live GIF DP unlocks via Owner Grant or Recharge Level 10 after your 7-day free trial');
      }
    }
    if (typeof displayName === 'string' && displayName.trim()) {
      user.displayName = displayName.trim().slice(0, 32);
    }
    if (typeof avatarUrl === 'string') {
      user.avatarUrl = avatarUrl.trim();
    }
    if (typeof dob === 'string' && dob.trim()) {
      user.dob = dob.trim();
    }
    if (typeof gender === 'string' && gender.trim()) {
      user.gender = gender.trim();
    }
    if (typeof newPassword === 'string' && newPassword.trim().length >= 4) {
      user.passwordHash = this.hashPassword(newPassword.trim());
    }
    this._notifyChange();
    return user;
  }

  getUserById(userId) {
    return this.users.get(userId) || null;
  }

  getUserByMastiId(mastiId) {
    const clean = String(mastiId || '').trim().toUpperCase();
    return Array.from(this.users.values()).find((u) => u.mastiId === clean || u.id === mastiId) || null;
  }

  searchUsers(query) {
    const q = String(query || '').trim().toLowerCase();
    const digitsOnly = q.replace(/[^a-z0-9]/g, '');
    if (!q) return [];
    return Array.from(this.users.values())
      .filter((u) => {
        const mid = String(u.mastiId || '').toLowerCase();
        const midNorm = mid.replace(/[^a-z0-9]/g, '');
        return (
          mid.includes(q) ||
          (digitsOnly && midNorm.includes(digitsOnly)) ||
          String(u.id || '').toLowerCase().includes(q) ||
          String(u.displayName || '').toLowerCase().includes(q) ||
          String(u.phone || '').toLowerCase().includes(q) ||
          String(u.email || '').toLowerCase().includes(q)
        );
      })
      .sort((a, b) => {
        const ao = this.isUserOnline(a.id) ? 1 : 0;
        const bo = this.isUserOnline(b.id) ? 1 : 0;
        if (ao !== bo) return bo - ao;
        const ad = a.isDemo ? 1 : 0;
        const bd = b.isDemo ? 1 : 0;
        if (ad !== bd) return ad - bd;
        return (b.lastSeenAt || 0) - (a.lastSeenAt || 0);
      })
      .slice(0, 30)
      .map((u) => ({
        id: u.id,
        mastiId: u.mastiId,
        displayName: u.displayName,
        avatarUrl: u.avatarUrl || '',
        role: u.role || 'user',
        isDemo: Boolean(u.isDemo),
        rechargeLevel: u.rechargeLevel || 1,
        sendingLevel: u.sendingLevel || 1,
        cpLevel: u.cpLevel || 1
      }));
  }

  _followingSet(userId) {
    if (!this.followingMap.has(userId)) this.followingMap.set(userId, new Set());
    return this.followingMap.get(userId);
  }

  _followersSet(userId) {
    if (!this.followersMap.has(userId)) this.followersMap.set(userId, new Set());
    return this.followersMap.get(userId);
  }

  areFriends(userA, userB) {
    if (!userA || !userB || userA === userB) return false;
    return this._followingSet(userA).has(userB) && this._followingSet(userB).has(userA);
  }

  summarizeUser(user, viewerId = null) {
    const iFollow = viewerId ? this._followingSet(viewerId).has(user.id) : false;
    const followsMe = viewerId ? this._followersSet(viewerId).has(user.id) : false;
    const isOnline = this.isUserOnline(user.id);
    return {
      id: user.id,
      mastiId: user.mastiId,
      displayName: user.displayName,
      avatarUrl: user.avatarUrl || '',
      role: user.role || 'user',
      rechargeLevel: user.rechargeLevel || 1,
      sendingLevel: user.sendingLevel || 1,
      cpLevel: user.cpLevel || 1,
      iFollow,
      followsMe,
      isFriend: iFollow && followsMe,
      isOnline,
      liveBadge: isOnline ? 'LIVE' : 'OFFLINE',
      isDemo: Boolean(user.isDemo),
      grantedLiveDp: Boolean(user.grantedLiveDp),
      ...this.getFeatureEntitlements(user),
      lastSeenAt: user.lastSeenAt || user.createdAt || Date.now()
    };
  }

  markUserOnline(userId, socketId, clientIp = null) {
    if (!userId || !socketId) return;
    if (!this.onlineSockets.has(userId)) this.onlineSockets.set(userId, new Set());
    this.onlineSockets.get(userId).add(socketId);
    this.socketToUser.set(socketId, userId);
    const u = this.users.get(userId);
    if (u) {
      u.lastSeenAt = Date.now();
      const ip = this._normalizeIp(clientIp);
      if (ip) u.lastIp = ip;
    }
  }

  markSocketOffline(socketId) {
    const userId = this.socketToUser.get(socketId);
    if (!userId) return null;
    this.socketToUser.delete(socketId);
    const set = this.onlineSockets.get(userId);
    if (set) {
      set.delete(socketId);
      if (set.size === 0) this.onlineSockets.delete(userId);
    }
    return { userId, isOnline: this.isUserOnline(userId) };
  }

  isUserOnline(userId) {
    const set = this.onlineSockets.get(userId);
    return Boolean(set && set.size > 0);
  }

  listAllUsersWithPresence(viewerId = null) {
    return Array.from(this.users.values())
      .map((u) => this.summarizeUser(u, viewerId))
      .sort((a, b) => {
        if (a.isOnline !== b.isOnline) return a.isOnline ? -1 : 1;
        if (a.isDemo !== b.isDemo) return a.isDemo ? 1 : -1;
        if ((b.lastSeenAt || 0) !== (a.lastSeenAt || 0)) {
          return (b.lastSeenAt || 0) - (a.lastSeenAt || 0);
        }
        return String(a.displayName).localeCompare(String(b.displayName));
      });
  }

  followUser(userId, targetUserId) {
    if (!this.users.has(userId) || !this.users.has(targetUserId)) {
      throw new Error('User not found');
    }
    if (userId === targetUserId) {
      throw new Error('Cannot follow yourself');
    }
    this._followingSet(userId).add(targetUserId);
    this._followersSet(targetUserId).add(userId);
    this._notifyChange();
    return this.getSocialSummary(userId);
  }

  unfollowUser(userId, targetUserId) {
    if (!this.users.has(userId)) throw new Error('User not found');
    this._followingSet(userId).delete(targetUserId);
    this._followersSet(targetUserId).delete(userId);
    this._notifyChange();
    return this.getSocialSummary(userId);
  }

  getSocialSummary(userId) {
    if (!this.users.has(userId)) throw new Error('User not found');
    const fSet = this._followingSet(userId);
    const flSet = this._followersSet(userId);
    const following = Array.from(fSet)
      .map((id) => this.users.get(id))
      .filter(Boolean)
      .map((u) => this.summarizeUser(u, userId));
    const followers = Array.from(flSet)
      .map((id) => this.users.get(id))
      .filter(Boolean)
      .map((u) => this.summarizeUser(u, userId));
    const friends = following.filter((u) => u.isFriend);
    return { following, followers, friends };
  }

  claimOwnerRole(userId, ownerPin) {
    if (String(ownerPin || '').trim() !== 'MASTI-OWNER-786') {
      throw new Error('Invalid Owner Master PIN');
    }
    const user = this.users.get(userId);
    if (!user) throw new Error('User not found');
    user.role = 'owner';
    user.sellerBadgeId = user.sellerBadgeId || `OWN-${user.mastiId.replace('MP-', '')}`;
    return user;
  }

  assignSellerAndCoins({ ownerId, targetMastiId, coinsToSeller = 0 }) {
    const owner = this.users.get(ownerId);
    if (!owner || owner.role !== 'owner') {
      throw new Error('Only App Owner can promote sellers and mint coins');
    }
    const target = this.getUserByMastiId(targetMastiId);
    if (!target) throw new Error(`Target Masti ID ${targetMastiId} not found`);

    const amount = Math.max(0, Math.round(Number(coinsToSeller || 0)));
    target.role = 'seller';
    target.sellerBadgeId = `SL-${target.mastiId.replace('MP-', '')}`;
    target.sellerCoins = (target.sellerCoins || 0) + amount;

    const tx = {
      id: `cl_${uuidv4().slice(0, 8)}`,
      type: 'owner_to_seller',
      fromMastiId: owner.mastiId,
      toMastiId: target.mastiId,
      toName: target.displayName,
      amount,
      createdAt: Date.now()
    };
    this.coinLedger.unshift(tx);
    this._notifyChange();
    return { seller: target, tx };
  }

  transferSellerToUser({ sellerId, targetMastiId, amount }) {
    const seller = this.users.get(sellerId);
    if (!seller || !['seller', 'owner'].includes(seller.role)) {
      throw new Error('Only an authorized Coin Seller or App Owner can transfer coins');
    }
    const num = Math.round(Number(amount || 0));
    if (!Number.isFinite(num) || num <= 0) {
      throw new Error('Enter a valid positive coin amount');
    }
    const recipient = this.getUserByMastiId(targetMastiId);
    if (!recipient) throw new Error(`User ID ${targetMastiId} not found`);

    if (seller.role === 'seller') {
      if ((seller.sellerCoins || 0) < num) {
        throw new Error(`Insufficient Seller Stock (${seller.sellerCoins || 0} available)`);
      }
      seller.sellerCoins -= num;
    } else {
      if (seller.coins < num) throw new Error('Insufficient Owner balance');
      seller.coins -= num;
    }

    recipient.coins += num;
    recipient.rechargePoints = (recipient.rechargePoints || 0) + num;
    recipient.rechargeLevel = this.computeLevel(recipient.rechargePoints);

    const tx = {
      id: `cl_${uuidv4().slice(0, 8)}`,
      type: seller.role === 'owner' ? 'owner_to_user' : 'seller_to_user',
      fromMastiId: seller.mastiId,
      fromSellerBadge: seller.sellerBadgeId || seller.mastiId,
      toMastiId: recipient.mastiId,
      toName: recipient.displayName,
      amount: num,
      sellerRemainingCoins: seller.sellerCoins || 0,
      createdAt: Date.now()
    };
    this.coinLedger.unshift(tx);
    this._notifyChange();
    return { seller, recipient, tx };
  }

  resetPasswordByOwner({ ownerId, targetMastiId, newPassword }) {
    const owner = this.users.get(ownerId);
    if (!owner || owner.role !== 'owner') {
      throw new Error('Only App Owner can reset user passwords');
    }
    const target = this.getUserByMastiId(targetMastiId);
    if (!target) throw new Error(`User ID ${targetMastiId} not found`);
    if (!newPassword || String(newPassword).trim().length < 4) {
      throw new Error('New password must be at least 4 characters');
    }
    target.passwordHash = this.hashPassword(String(newPassword).trim());
    return { mastiId: target.mastiId, displayName: target.displayName, reset: true };
  }

  pairCp({ userId, targetMastiId }) {
    const user = this.users.get(userId);
    const partner = this.getUserByMastiId(targetMastiId);
    if (!user || !partner) throw new Error('Partner Masti ID not found');
    if (user.id === partner.id) throw new Error('Cannot form CP pair with yourself');

    user.cpPartnerId = partner.id;
    user.cpPartnerName = partner.displayName;
    user.cpPoints = Math.max(100, user.cpPoints || 0);
    user.cpLevel = this.computeLevel(user.cpPoints);

    partner.cpPartnerId = user.id;
    partner.cpPartnerName = user.displayName;
    partner.cpPoints = user.cpPoints;
    partner.cpLevel = user.cpLevel;
    return { user, partner };
  }

  getOwnerDirectory(ownerId) {
    const requester = this.users.get(ownerId);
    if (!requester || requester.role !== 'owner') {
      throw new Error('Owner access required');
    }
    const deviceCounts = new Map();
    for (const u of this.users.values()) {
      const did = u.deviceId || 'unknown';
      deviceCounts.set(did, (deviceCounts.get(did) || 0) + 1);
    }
    const users = Array.from(this.users.values()).map((u) => ({
      id: u.id,
      mastiId: u.mastiId,
      displayName: u.displayName,
      role: u.role || 'user',
      sellerBadgeId: u.sellerBadgeId || null,
      deviceId: u.deviceId || 'unknown',
      deviceAccountCount: deviceCounts.get(u.deviceId || 'unknown') || 1,
      coins: u.coins,
      sellerCoins: u.sellerCoins || 0,
      rechargeLevel: u.rechargeLevel || 1,
      sendingLevel: u.sendingLevel || 1,
      cpLevel: u.cpLevel || 0,
      cpPartnerName: u.cpPartnerName || null,
      grantedLiveDp: Boolean(u.grantedLiveDp),
      ...this.getFeatureEntitlements(u),
      createdAt: u.createdAt || Date.now()
    }));
    return {
      totalUsers: users.length,
      totalDevices: deviceCounts.size,
      maxIdsPerDevice: 4,
      users,
      ledger: this.coinLedger.slice(0, 50)
    };
  }

  getUserByToken(token) {
    const userId = this.sessions.get(token);
    return userId ? this.users.get(userId) || null : null;
  }

  deleteUserAccount(identifier) {
    const raw = String(identifier || '').trim();
    if (!raw) return null;
    const user = this.users.get(raw) || this.getUserByMastiId(raw);
    if (!user) return null;
    const userId = user.id;

    for (const [token, uid] of this.sessions.entries()) {
      if (uid === userId) this.sessions.delete(token);
    }
    this.followingMap.delete(userId);
    this.followersMap.delete(userId);
    for (const set of this.followingMap.values()) {
      set.delete(userId);
    }
    for (const set of this.followersMap.values()) {
      set.delete(userId);
    }
    this.onlineSockets.delete(userId);
    for (const [sid, uid] of this.socketToUser.entries()) {
      if (uid === userId) this.socketToUser.delete(sid);
    }
    this.users.delete(userId);
    this._notifyChange();
    return {
      ok: true,
      deletedUserId: userId,
      mastiId: user.mastiId || ''
    };
  }

  getDeviceDirectorySummary() {
    const devicesMap = new Map();
    for (const u of this.users.values()) {
      const did = u.deviceId || 'unknown_device';
      if (!devicesMap.has(did)) {
        devicesMap.set(did, {
          deviceId: did,
          deviceModel: u.deviceModel || (u.isDemo ? 'Server Demo Host' : 'Android Device'),
          androidRelease: u.androidRelease || '',
          abi: u.deviceAbi || '',
          isDemo: Boolean(u.isDemo),
          maxIdsPerDevice: 4,
          accountCount: 0,
          onlineCount: 0,
          accounts: []
        });
      }
      const entry = devicesMap.get(did);
      if (u.deviceModel && entry.deviceModel === 'Android Device') {
        entry.deviceModel = u.deviceModel;
      }
      if (u.androidRelease && !entry.androidRelease) entry.androidRelease = u.androidRelease;
      if (u.deviceAbi && !entry.abi) entry.abi = u.deviceAbi;
      const online = this.isUserOnline(u.id);
      entry.accountCount += 1;
      if (online) entry.onlineCount += 1;
      if (u.lastIp && !entry.lastIp) entry.lastIp = u.lastIp;
      entry.accounts.push({
        id: u.id,
        mastiId: u.mastiId,
        displayName: u.displayName,
        provider: u.provider || 'sync',
        lastIp: u.lastIp || null,
        isOnline: online,
        isDemo: Boolean(u.isDemo),
        lastSeenAt: u.lastSeenAt || u.createdAt || Date.now()
      });
    }
    const devices = Array.from(devicesMap.values()).sort((a, b) => {
      if (a.isDemo !== b.isDemo) return a.isDemo ? 1 : -1;
      if (a.onlineCount !== b.onlineCount) return b.onlineCount - a.onlineCount;
      return b.accountCount - a.accountCount;
    });
    return {
      totalDevices: devices.length,
      realDevices: devices.filter((d) => !d.isDemo).length,
      totalUsers: this.users.size,
      maxIdsPerDevice: 4,
      devices
    };
  }
}

module.exports = { AuthService };
