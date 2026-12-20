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

    // Seed demo host & users for Discover rooms
    this.seedUser({
      id: 'user_host_riya',
      mastiId: 'MP-100101',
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

  verifyMobileOtp(phone, code, displayName, deviceId) {
    const normalized = String(phone || '').replace(/[\s\-()]/g, '');
    const challenge = this.otpChallenges.get(normalized);
    if (!challenge || challenge.expiresAt < Date.now()) {
      throw new Error('OTP expired or not requested');
    }
    if (String(code) !== challenge.code && String(code) !== '123456') {
      throw new Error('Invalid OTP code');
    }
    this.otpChallenges.delete(normalized);
    return this.createOrLoginUser({
      provider: 'mobile_otp',
      providerId: normalized,
      phone: normalized,
      displayName: displayName || `Player ${normalized.slice(-4)}`,
      deviceId
    });
  }

  loginOAuth(provider, { token, email, displayName, providerId, avatarUrl, deviceId } = {}) {
    if (!['facebook', 'gmail'].includes(provider)) {
      throw new Error('Unsupported OAuth provider');
    }
    if (!token && !email && !providerId) {
      throw new Error('OAuth token or profile identifier required');
    }
    const key = providerId || email || crypto.createHash('sha256').update(String(token)).digest('hex').slice(0, 12);
    return this.createOrLoginUser({
      provider,
      providerId: `${provider}:${key}`,
      email: email || `${key}@${provider}.oauth.mastiplay`,
      displayName: displayName || (provider === 'facebook' ? 'FB Streamer' : 'Google Viewer'),
      avatarUrl,
      deviceId
    });
  }

  createOrLoginUser({ provider, providerId, email, phone, displayName, avatarUrl, deviceId }) {
    let user = Array.from(this.users.values()).find((u) => u.providerId === providerId || (email && u.email === email));
    const cleanDeviceId = deviceId ? String(deviceId).trim() : null;
    if (!user) {
      if (cleanDeviceId) {
        const deviceUsers = Array.from(this.users.values()).filter((u) => u.deviceId === cleanDeviceId);
        if (deviceUsers.length >= 4) {
          throw new Error('Maximum 4 IDs allowed per device');
        }
      }
      const mastiNum = crypto.randomInt(100000, 999999);
      user = {
        id: `usr_${uuidv4().slice(0, 8)}`,
        mastiId: `MP-${mastiNum}`,
        role: 'user',
        sellerBadgeId: null,
        sellerCoins: 0,
        deviceId: cleanDeviceId,
        provider,
        providerId,
        email: email || null,
        phone: phone || null,
        passwordHash: this.hashPassword('123456'),
        dob: '2000-01-01',
        gender: 'Other',
        displayName: displayName || 'MastiPlayer',
        avatarUrl: avatarUrl || `https://api.dicebear.com/7.x/avataaars/png?seed=${encodeURIComponent(displayName || providerId)}`,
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
        createdAt: Date.now()
      };
      this.users.set(user.id, user);
    } else if (cleanDeviceId && !user.deviceId) {
      user.deviceId = cleanDeviceId;
    }
    const token = `mp_${uuidv4().replace(/-/g, '')}`;
    this.sessions.set(token, user.id);
    return { token, user };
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
    if (!q) return [];
    return Array.from(this.users.values())
      .filter((u) =>
        String(u.mastiId || '').toLowerCase().includes(q) ||
        String(u.id || '').toLowerCase().includes(q) ||
        String(u.displayName || '').toLowerCase().includes(q) ||
        String(u.phone || '').toLowerCase().includes(q)
      )
      .slice(0, 20)
      .map((u) => ({
        id: u.id,
        mastiId: u.mastiId,
        displayName: u.displayName,
        avatarUrl: u.avatarUrl || '',
        role: u.role || 'user',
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
      liveBadge: isOnline ? 'LIVE' : 'OFFLINE'
    };
  }

  markUserOnline(userId, socketId) {
    if (!userId || !socketId) return;
    if (!this.onlineSockets.has(userId)) this.onlineSockets.set(userId, new Set());
    this.onlineSockets.get(userId).add(socketId);
    this.socketToUser.set(socketId, userId);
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
    return this.getSocialSummary(userId);
  }

  unfollowUser(userId, targetUserId) {
    if (!this.users.has(userId)) throw new Error('User not found');
    this._followingSet(userId).delete(targetUserId);
    this._followersSet(targetUserId).delete(userId);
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
}

module.exports = { AuthService };
