const { v4: uuidv4 } = require('uuid');

const MAX_SEATS = 22; // Seat 0 = Owner, Seat 1 = Super Admin VIP Seat, Seats 2..21 = Public Seats 1..20
const MAX_SUPER_ADMINS = 4;
const MAX_NORMAL_ADMINS = 30;
const FREE_PREVIEW_SECONDS = 180; // 3-minute free preview
const SEED_ROOM_IDS = new Set([
  'room_bollywood_live',
  'room_cricket_lounge',
  'room_music_adda',
  'room_comedy_cinema'
]);

class RoomManager {
  constructor(syncEngine, authService) {
    this.syncEngine = syncEngine;
    this.authService = authService;
    this.rooms = new Map();
    this._onChange = null;
    this.seedRooms();
  }

  setOnChange(cb) {
    this._onChange = typeof cb === 'function' ? cb : null;
  }

  _notifyChange() {
    if (this._onChange) this._onChange();
  }

  personalRoomIdForUser(userId) {
    const clean = String(userId || '').replace(/[^a-zA-Z0-9_-]/g, '');
    return `room_u_${clean}`;
  }

  ensureUserPersonalRoom(user, { title, category } = {}) {
    if (!user || !user.id) return null;
    const canonicalId = this.personalRoomIdForUser(user.id);
    const existing =
      this.rooms.get(canonicalId) ||
      Array.from(this.rooms.values()).find((r) => r.ownerId === user.id && !SEED_ROOM_IDS.has(r.id));
    if (existing) {
      existing.ownerName = user.displayName || existing.ownerName;
      existing.ownerMastiId = user.mastiId || existing.ownerMastiId;
      if (user.avatarUrl && (!existing.coverUrl || existing.coverUrl.includes('picsum.photos'))) {
        existing.coverUrl = user.avatarUrl;
      }
      const ownerSeat = existing.seats?.[0];
      if (ownerSeat && ownerSeat.userId === user.id) {
        if (user.displayName) ownerSeat.displayName = user.displayName;
        if (user.avatarUrl) ownerSeat.avatarUrl = user.avatarUrl;
        if (user.activeFrameId) ownerSeat.activeFrameId = user.activeFrameId;
      }
      if (title && String(title).trim()) existing.title = String(title).trim();
      if (category && String(category).trim()) existing.category = String(category).trim();
      return existing;
    }
    return this.createRoom({
      id: canonicalId,
      title: (title && String(title).trim()) || `${user.displayName}'s Live Room`,
      category: category || 'Voice Party',
      ownerId: user.id,
      ownerName: user.displayName,
      coverUrl: user.avatarUrl || 'https://picsum.photos/seed/mastiplay/640/360'
    });
  }

  exportState() {
    const allRooms = [];
    for (const r of this.rooms.values()) {
      allRooms.push({
        id: r.id,
        title: r.title,
        category: r.category,
        ownerId: r.ownerId,
        ownerMastiId: r.ownerMastiId,
        ownerName: r.ownerName,
        coverUrl: r.coverUrl,
        roomThemeId: r.roomThemeId || '',
        customBgUrl: r.customBgUrl || '',
        superAdminSeatEnabled: r.superAdminSeatEnabled !== false,
        activeSeatCount: r.activeSeatCount,
        stageStyle: r.stageStyle,
        isLocked: Boolean(r.isLocked),
        roomPin: r.roomPin || '',
        accessMode: r.accessMode || 'preview_3m',
        superAdmins: Array.from(r.superAdmins || []),
        admins: Array.from(r.admins || []),
        blockedViewers: Array.from(r.blockedViewers || []),
        mediaUrl: r.media?.mediaUrl,
        mediaTitle: r.media?.title,
        durationMs: r.media?.durationMs
      });
    }
    return allRooms;
  }

  importState(savedRooms) {
    if (!Array.isArray(savedRooms)) return;
    for (const sr of savedRooms) {
      if (!sr || !sr.id || !sr.ownerId) continue;
      const room = this.createRoom(sr);
      if (sr.coverUrl) room.coverUrl = sr.coverUrl;
      if (typeof sr.roomThemeId === 'string') room.roomThemeId = sr.roomThemeId;
      if (typeof sr.customBgUrl === 'string') room.customBgUrl = sr.customBgUrl;
      if (typeof sr.superAdminSeatEnabled === 'boolean') room.superAdminSeatEnabled = sr.superAdminSeatEnabled;
      room.activeSeatCount = sr.activeSeatCount || 10;
      room.stageStyle = sr.stageStyle || 'mehfil';
      room.isLocked = Boolean(sr.isLocked);
      room.roomPin = sr.roomPin || '';
      room.accessMode = sr.accessMode || 'preview_3m';
      if (Array.isArray(sr.superAdmins)) {
        room.superAdmins = new Set(sr.superAdmins.map(String));
      }
      if (Array.isArray(sr.admins)) {
        room.admins = new Set(sr.admins.map(String));
      }
      if (Array.isArray(sr.blockedViewers)) {
        room.blockedViewers = new Set(sr.blockedViewers.map(String));
      }
    }
  }

  seedRooms() {
    this.createRoom({
      id: 'room_bollywood_live',
      title: 'Bollywood Night & Voice Party',
      category: 'Movies',
      ownerId: 'user_host_riya',
      ownerName: 'Riya Verma',
      coverUrl: 'https://picsum.photos/seed/masti1/640/360',
      mediaUrl: 'https://media.w3.org/2010/05/bunny/movie.mp4',
      mediaTitle: 'Big Buck Bunny (720p Full Film)',
      durationMs: 596000
    });

    this.createRoom({
      id: 'room_cricket_lounge',
      title: 'IPL Fever & Greedy Lounge',
      category: 'Gaming & Cricket',
      ownerId: 'user_host_arjun',
      ownerName: 'Arjun Kapoor',
      coverUrl: 'https://picsum.photos/seed/masti2/640/360',
      mediaUrl: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
      mediaTitle: 'Stadium & Action HD Stream (Adaptive ABR)',
      durationMs: 653000
    });

    this.createRoom({
      id: 'room_music_adda',
      title: 'Late Night Bollywood Jam & Voice',
      category: 'Music & Voice',
      ownerId: 'user_host_riya',
      ownerName: 'Riya Verma',
      coverUrl: 'https://picsum.photos/seed/masti3/640/360',
      mediaUrl: 'https://media.w3.org/2010/05/sintel/trailer.mp4',
      mediaTitle: 'Sintel Action & Live Concert Mix (HD)',
      durationMs: 15000
    });

    this.createRoom({
      id: 'room_comedy_cinema',
      title: 'Weekend Comedy Watch Party',
      category: 'Movies',
      ownerId: 'user_host_arjun',
      ownerName: 'Arjun Kapoor',
      coverUrl: 'https://picsum.photos/seed/masti4/640/360',
      mediaUrl: 'https://archive.org/download/charlie_chaplin_film_fest/charlie_chaplin_film_fest.mp4',
      mediaTitle: 'Charlie Chaplin Classic Comedy Premiere',
      durationMs: 60000
    });
  }

  createRoom({ id, personal = false, title, category = 'Entertainment', ownerId, ownerName, coverUrl, mediaUrl, mediaTitle, durationMs }) {
    if (personal && ownerId) {
      const user = this.authService.getUserById(ownerId);
      if (user) return this.ensureUserPersonalRoom(user, { title, category });
    }
    const roomId = id || (ownerId && !SEED_ROOM_IDS.has(id) ? this.personalRoomIdForUser(ownerId) : `room_${uuidv4().slice(0, 8)}`);
    if (this.rooms.has(roomId)) {
      const existing = this.rooms.get(roomId);
      if (title && String(title).trim()) existing.title = String(title).trim();
      if (category && String(category).trim()) existing.category = String(category).trim();
      return existing;
    }
    const seats = Array.from({ length: MAX_SEATS }, (_, idx) => ({
      seatIndex: idx,
      userId: null,
      displayName: null,
      avatarUrl: null,
      activeFrameId: null,
      frameLevel: 1,
      isMuted: false,
      preMuted: false,
      isLocked: false,
      isSpeakerOn: true,
      voiceChanger: 'normal',
      noiseCancellation: true,
      isSpeaking: false
    }));

    // Seat 0 belongs to room owner
    const owner = this.authService.getUserById(ownerId);
    seats[0] = {
      ...seats[0],
      userId: ownerId,
      mastiId: owner?.mastiId || 'MP-100000',
      displayName: owner?.displayName || ownerName || 'Host',
      avatarUrl: owner?.avatarUrl || null,
      activeFrameId: owner?.activeFrameId || 'frame_starter_glow',
      frameLevel: owner?.frameLevels?.[owner?.activeFrameId] || 1
    };

    const room = {
      id: roomId,
      title: title || 'MastiPlay Party Room',
      category,
      ownerId,
      ownerMastiId: owner?.mastiId || 'MP-100000',
      ownerName: owner?.displayName || ownerName || 'Host',
      coverUrl: coverUrl || 'https://picsum.photos/seed/mastiplay/640/360',
      maxSeats: MAX_SEATS,
      activeSeatCount: 10, // Presets: 2 (Couple), 5, 10, 15, or 20 seats
      superAdminSeatEnabled: true,
      roomThemeId: '',
      customBgUrl: '',
      stageStyle: 'mehfil', // 'couple' | 'mehfil' | 'party'
      isLocked: false,
      roomPin: '',
      notice: '',
      noticeFont: 'classic',
      noticeUpdatedAt: 0,
      noticeUpdatedBy: '',
      carromState: {
        hostUserId: null,
        hostName: 'Player 1',
        guestUserId: null,
        guestName: 'Open Seat',
        turn: 'white',
        hostScore: 0,
        guestScore: 0,
        strikerX: 0.5,
        discs: null,
        status: 'Join White or Black seat to start a Royal 2-Player Match!',
        updatedAt: Date.now()
      },
      gameLobbies: {
        carrom: {
          gameId: 'carrom',
          phase: 'idle',
          players: { p1: null, p2: null },
          invitedUserIds: [],
          turn: 'p1',
          status: 'Invite a friend or Join seat to play Carrom together!',
          updatedAt: Date.now()
        },
        ludo: {
          gameId: 'ludo',
          phase: 'idle',
          players: { p1: null, p2: null },
          invitedUserIds: [],
          turn: 'p1',
          redTokens: [-1, -1, -1, -1],
          yellowTokens: [-1, -1, -1, -1],
          p1Dice: null,
          p2Dice: null,
          status: 'Invite a friend or Join seat to play Royal Ludo together!',
          updatedAt: Date.now()
        }
      },
      syncVersion: 1,
      freePreviewSeconds: FREE_PREVIEW_SECONDS,
      accessMode: 'preview_3m', // 'preview_3m' | 'open_all' | 'approved_only'
      seats,
      viewers: new Map(), // userId -> { joinedAtMs, unlocked, blocked, unlockReason, approvalRequested }
      visitorHistory: [], // [{ userId, mastiId, displayName, avatarUrl, joinedAtMs }]
      roomContributors: new Map(), // userId -> { userId, mastiId, displayName, avatarUrl, totalCoins }
      superAdmins: new Set(), // Max 4 Super Admins (title, DP, seats, media + moderation)
      admins: new Set(), // Max 30 Normal Admins (kick, boot, block, mute)
      kickedViewers: new Map(), // userId -> kickedUntilMs
      pendingApprovals: new Set(),
      blockedViewers: new Set(),
      chatMessages: [
        {
          id: `msg_${uuidv4().slice(0, 6)}`,
          userId: ownerId,
          displayName: owner?.displayName || ownerName || 'Host',
          text: 'Room live • 10-seat HD voice active.',
          type: 'system',
          timestamp: Date.now()
        }
      ],
      media: this.syncEngine.createInitialMediaState({
        mediaUrl,
        title: mediaTitle || title,
        durationMs
      }),
      createdAt: Date.now()
    };

    room.viewers.set(ownerId, {
      userId: ownerId,
      joinedAtMs: Date.now(),
      unlocked: true,
      unlockReason: 'owner',
      approvalRequested: false
    });

    this.rooms.set(roomId, room);
    if (!SEED_ROOM_IDS.has(roomId)) {
      this._notifyChange();
    }
    return room;
  }

  listRooms() {
    return Array.from(this.rooms.values())
      .map((r) => {
        const owner = this.authService.getUserById(r.ownerId);
        const ownerOnline = this.authService.isUserOnline(r.ownerId);
        const ownerIsDemo = owner ? Boolean(owner.isDemo) : SEED_ROOM_IDS.has(r.id);
        const occupiedSeats = r.seats.filter((s) => s.userId !== null).length;
        const isLive = ownerOnline || occupiedSeats > 0 || r.viewers.size > 0;
        return {
          id: r.id,
          title: r.title,
          category: r.category,
          ownerId: r.ownerId,
          ownerMastiId: r.ownerMastiId || 'MP-100000',
          ownerName: r.ownerName,
          ownerOnline,
          isLive,
          ownerIsDemo,
          coverUrl: r.coverUrl,
          roomThemeId: r.roomThemeId || '',
          customBgUrl: r.customBgUrl || '',
          superAdminSeatEnabled: r.superAdminSeatEnabled !== false,
          occupiedSeats,
          maxSeats: r.maxSeats,
          viewerCount: r.viewers.size,
          isLocked: Boolean(r.isLocked),
          isPlaying: r.media.isPlaying,
          maxQuality: r.media.maxQuality,
          minQuality: r.media.minQuality
        };
      })
      .sort((a, b) => {
        if (a.isLive !== b.isLive) return a.isLive ? -1 : 1;
        if (a.ownerOnline !== b.ownerOnline) return a.ownerOnline ? -1 : 1;
        if (a.ownerIsDemo !== b.ownerIsDemo) return a.ownerIsDemo ? 1 : -1;
        return (b.viewerCount + b.occupiedSeats) - (a.viewerCount + a.occupiedSeats);
      });
  }

  getRoom(roomId) {
    return this.rooms.get(roomId) || null;
  }

  joinRoom(roomId, userId, nowMs = Date.now(), roomPin = '', profileMeta = null) {
    let room = this.rooms.get(roomId);
    if (!room && String(roomId || '').startsWith('room_u_')) {
      const targetOwnerId = String(roomId).slice('room_u_'.length);
      const targetOwner = this.authService.getUserById(targetOwnerId);
      if (targetOwner) {
        room = this.ensureUserPersonalRoom(targetOwner);
      }
    }
    if (!room) throw new Error('Room not found');
    let user = this.authService.getUserById(userId);
    if (!user && userId) {
      user = this.authService.upsertSyncedUser({
        ...(profileMeta && typeof profileMeta === 'object' ? profileMeta : {}),
        id: userId,
        displayName: profileMeta?.displayName || 'MastiPlayer'
      });
    }
    if (!user) throw new Error('User not found');

    if (room.isLocked && userId !== room.ownerId && !this.isSuperAdmin(room, userId)) {
      if (String(roomPin || '').trim() !== String(room.roomPin || '').trim()) {
        throw new Error('Room is Private Locked. Enter valid Room PIN');
      }
    }

    const kickedUntil = room.kickedViewers.get(userId);
    if (kickedUntil && kickedUntil > nowMs && userId !== room.ownerId) {
      const minsLeft = Math.ceil((kickedUntil - nowMs) / 60000);
      throw new Error(`Kicked out of room (${minsLeft} min remaining)`);
    }
    if (kickedUntil && kickedUntil <= nowMs) {
      room.kickedViewers.delete(userId);
    }

    if (!room.viewers.has(userId)) {
      const isOwner = userId === room.ownerId;
      room.viewers.set(userId, {
        userId,
        mastiId: user.mastiId || 'MP-GUEST',
        displayName: user.displayName,
        joinedAtMs: nowMs,
        unlocked: isOwner,
        unlockReason: isOwner ? 'owner' : null,
        approvalRequested: false
      });
    }
    for (const s of room.seats) {
      if (s.userId === user.id) {
        s.mastiId = user.mastiId || s.mastiId;
        if (user.deviceId) s.deviceId = user.deviceId;
        if (user.deviceModel) s.deviceModel = user.deviceModel;
        if (user.displayName && user.displayName !== 'MastiPlayer') s.displayName = user.displayName;
        if (user.avatarUrl) s.avatarUrl = user.avatarUrl;
        if (user.activeFrameId) s.activeFrameId = user.activeFrameId;
      }
    }
    const alreadySeated = room.seats.some((s) => s.userId === user.id || (user.deviceId && s.deviceId && s.deviceId === user.deviceId));
    if (user.id === room.ownerId && !alreadySeated && room.seats[0] && room.seats[0].userId === null) {
      room.seats[0].userId = user.id;
      room.seats[0].mastiId = user.mastiId || room.ownerMastiId || 'MP-100000';
      room.seats[0].deviceId = user.deviceId || null;
      room.seats[0].deviceModel = user.deviceModel || null;
      room.seats[0].displayName = user.displayName || room.ownerName || 'Host';
      room.seats[0].avatarUrl = user.avatarUrl || room.coverUrl;
      room.seats[0].activeFrameId = user.activeFrameId || 'frame_starter_glow';
    }
    this._bumpSyncVersion(room);

    // Record visitor entry so room owner/users can see every ID that visited
    room.visitorHistory.unshift({
      userId: user.id,
      mastiId: user.mastiId || 'MP-GUEST',
      displayName: user.displayName,
      avatarUrl: user.avatarUrl,
      activeFrameId: user.activeFrameId,
      joinedAtMs: nowMs
    });
    if (room.visitorHistory.length > 50) room.visitorHistory.pop();

    return this.getRoomSnapshot(roomId, userId, nowMs);
  }

  leaveOtherRoomSeats(keepRoomId, userId, deviceId = null) {
    if (!userId) return [];
    const touchedRooms = [];
    for (const [rId, room] of this.rooms.entries()) {
      if (rId === keepRoomId) continue;
      let changed = false;
      for (const seat of room.seats || []) {
        if (seat.userId === userId || (deviceId && seat.deviceId && seat.deviceId === deviceId)) {
          this._clearSeat(seat);
          changed = true;
        }
      }
      if (room.viewers.delete(userId)) changed = true;
      if (changed) {
        this._bumpSyncVersion(room);
        touchedRooms.push(room);
      }
    }
    if (touchedRooms.length > 0) this._notifyChange();
    return touchedRooms;
  }

  leaveAllRooms(userId) {
    if (!userId) return [];
    const user = this.authService.getUserById(userId);
    const deviceId = user?.deviceId || null;
    const touchedRooms = [];
    for (const room of this.rooms.values()) {
      let changed = false;
      if (room.viewers.delete(userId)) changed = true;
      if (room.pendingApprovals.delete(userId)) changed = true;
      for (const seat of room.seats || []) {
        if (seat.userId === userId || (deviceId && seat.deviceId && seat.deviceId === deviceId)) {
          this._clearSeat(seat);
          changed = true;
        }
      }
      if (changed) {
        this._bumpSyncVersion(room);
        touchedRooms.push(room);
      }
    }
    if (touchedRooms.length > 0) this._notifyChange();
    return touchedRooms;
  }

  _clearSeat(seat) {
    if (!seat) return;
    seat.userId = null;
    seat.mastiId = null;
    seat.deviceId = null;
    seat.deviceModel = null;
    seat.displayName = null;
    seat.avatarUrl = null;
    seat.activeFrameId = null;
    seat.frameLevel = 1;
    seat.isMuted = false;
    seat.isSpeaking = false;
    seat.voiceChanger = 'normal';
  }

  leaveRoom(roomId, userId) {
    const room = this.rooms.get(roomId);
    if (!room) return;
    const user = this.authService.getUserById(userId);
    room.viewers.delete(userId);
    room.pendingApprovals.delete(userId);
    for (const seat of room.seats) {
      if (seat.userId === userId || (user?.deviceId && seat.deviceId && seat.deviceId === user.deviceId)) {
        this._clearSeat(seat);
      }
    }
    this._bumpSyncVersion(room);
  }

  _bumpSyncVersion(room) {
    if (!room) return 1;
    room.syncVersion = (room.syncVersion || 1) + 1;
    return room.syncVersion;
  }

  takeSeat(roomId, userId, preferredSeatIndex = null, profileMeta = null) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    let user = this.authService.getUserById(userId);
    if (!user && userId) {
      user = this.authService.upsertSyncedUser({
        ...(profileMeta && typeof profileMeta === 'object' ? profileMeta : {}),
        id: userId,
        displayName: profileMeta?.displayName || 'MastiPlayer'
      });
    } else if (user && profileMeta && typeof profileMeta === 'object') {
      if (profileMeta.deviceId && !user.deviceId) user.deviceId = String(profileMeta.deviceId).trim();
      if (profileMeta.displayName && profileMeta.displayName !== 'MastiPlayer' && user.displayName === 'MastiPlayer') {
        user.displayName = String(profileMeta.displayName).trim().slice(0, 32);
      }
      if (profileMeta.avatarUrl && (!user.avatarUrl || user.avatarUrl.includes('dicebear.com'))) {
        user.avatarUrl = String(profileMeta.avatarUrl).trim();
      }
    }
    if (!user) throw new Error('User not found');

    const hasPreferred = preferredSeatIndex !== null && preferredSeatIndex !== undefined;
    const targetIdx = hasPreferred ? Number(preferredSeatIndex) : null;

    const validateSeatAccess = (idx) => {
      if (idx === 0 && room.ownerId !== user.id) {
        throw new Error('Seat 0 is reserved exclusively for Room Owner');
      }
      if (idx === 1) {
        if (room.superAdminSeatEnabled === false) {
          throw new Error('Super Admin seat is currently turned off');
        }
        if (!room.superAdmins.has(user.id)) {
          throw new Error('This VIP seat is reserved exclusively for Super Admins');
        }
      }
    };

    if (hasPreferred) {
      validateSeatAccess(targetIdx);
      const candidate = room.seats[targetIdx];
      if (!candidate) throw new Error('Seat index out of range');
      if (candidate.isLocked && !this.isModerator(room, user.id)) {
        throw new Error('Seat is locked by Room Admin');
      }
      const isSelfSeat = candidate.userId === user.id || (user.deviceId && candidate.deviceId === user.deviceId);
      if (candidate.userId !== null && !isSelfSeat) {
        throw new Error('Seat is already occupied');
      }
    }

    // Check if user or same physical device is already on a seat
    const matchingSeats = room.seats.filter(
      (s) => s.userId === user.id || (user.deviceId && s.deviceId && s.deviceId === user.deviceId)
    );
    if (!hasPreferred && matchingSeats.length === 1) {
      const only = matchingSeats[0];
      only.userId = user.id;
      only.mastiId = user.mastiId || 'MP-GUEST';
      only.deviceId = user.deviceId || only.deviceId || null;
      only.deviceModel = user.deviceModel || only.deviceModel || null;
      only.displayName = user.displayName;
      only.avatarUrl = user.avatarUrl;
      only.activeFrameId = user.activeFrameId;
      return only;
    }
    if (hasPreferred && matchingSeats.length === 1 && matchingSeats[0].seatIndex === targetIdx) {
      const same = matchingSeats[0];
      same.userId = user.id;
      same.mastiId = user.mastiId || 'MP-GUEST';
      same.deviceId = user.deviceId || same.deviceId || null;
      same.deviceModel = user.deviceModel || same.deviceModel || null;
      same.displayName = user.displayName;
      same.avatarUrl = user.avatarUrl;
      same.activeFrameId = user.activeFrameId;
      return same;
    }

    // Clear ALL prior seats held by this user or physical device so a user can NEVER duplicate across seats
    for (const s of matchingSeats) {
      if (!hasPreferred || s.seatIndex !== targetIdx) {
        this._clearSeat(s);
      }
    }

    let targetSeat = null;
    if (hasPreferred) {
      const candidate = room.seats[targetIdx];
      if (!candidate) throw new Error('Seat index out of range');
      if (candidate.userId !== null && candidate.userId !== user.id) throw new Error('Seat is already occupied');
      targetSeat = candidate;
    } else {
      targetSeat = room.seats.slice(2).find((s) => s.userId === null && !s.isLocked);
    }

    if (!targetSeat) {
      throw new Error(`Room is full (maximum ${MAX_SEATS - 2} guest seats occupied)`);
    }

    targetSeat.userId = user.id;
    targetSeat.mastiId = user.mastiId || 'MP-GUEST';
    targetSeat.deviceId = user.deviceId || null;
    targetSeat.deviceModel = user.deviceModel || null;
    targetSeat.displayName = user.displayName;
    targetSeat.avatarUrl = user.avatarUrl;
    targetSeat.activeFrameId = user.activeFrameId;
    targetSeat.frameLevel = user.frameLevels?.[user.activeFrameId] || 1;
    targetSeat.isMuted = Boolean(targetSeat.preMuted);
    targetSeat.isSpeakerOn = true;
    targetSeat.voiceChanger = 'normal';
    targetSeat.noiseCancellation = true;
    this._bumpSyncVersion(room);
    return targetSeat;
  }

  leaveSeat(roomId, userId) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    const user = this.authService.getUserById(userId);
    let cleared = null;
    for (const s of room.seats) {
      if (s.userId === userId || (user?.deviceId && s.deviceId && s.deviceId === user.deviceId)) {
        this._clearSeat(s);
        if (!cleared) cleared = s;
      }
    }
    if (!cleared) return null;
    this._bumpSyncVersion(room);
    return cleared;
  }

  updateSeatAudio(roomId, userId, { isMuted, isSpeakerOn, voiceChanger, noiseCancellation, isSpeaking }) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    const seat = room.seats.find((s) => s.userId === userId);
    if (!seat) throw new Error('User is not on a seat');

    if (typeof isMuted === 'boolean') {
      if (!isMuted && seat.preMuted) {
        throw new Error('Seat is locked muted by room admin');
      }
      seat.isMuted = isMuted;
    }
    if (typeof isSpeakerOn === 'boolean') seat.isSpeakerOn = isSpeakerOn;
    if (typeof voiceChanger === 'string') seat.voiceChanger = voiceChanger;
    if (typeof noiseCancellation === 'boolean') seat.noiseCancellation = noiseCancellation;
    if (typeof isSpeaking === 'boolean') seat.isSpeaking = isSpeaking;
    return seat;
  }

  getPreviewStatus(roomId, userId, nowMs = Date.now()) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    const viewer = room.viewers.get(userId);
    if (room.blockedViewers.has(userId) && userId !== room.ownerId) {
      return {
        unlocked: false,
        blocked: true,
        accessMode: room.accessMode,
        elapsedSeconds: 0,
        remainingSeconds: 0,
        requiresUnlock: true,
        approvalRequested: false
      };
    }
    if (room.accessMode === 'open_all') {
      return {
        unlocked: true,
        blocked: false,
        accessMode: room.accessMode,
        unlockReason: 'owner_open_all',
        elapsedSeconds: 0,
        remainingSeconds: null,
        requiresUnlock: false,
        approvalRequested: false
      };
    }
    if (!viewer) {
      const requiresImmediateLock = room.accessMode === 'approved_only';
      return {
        unlocked: false,
        blocked: false,
        accessMode: room.accessMode,
        elapsedSeconds: 0,
        remainingSeconds: requiresImmediateLock ? 0 : FREE_PREVIEW_SECONDS,
        requiresUnlock: requiresImmediateLock,
        approvalRequested: false
      };
    }
    if (viewer.unlocked || userId === room.ownerId) {
      return {
        unlocked: true,
        blocked: false,
        accessMode: room.accessMode,
        unlockReason: viewer.unlockReason || 'owner',
        elapsedSeconds: Math.floor((nowMs - viewer.joinedAtMs) / 1000),
        remainingSeconds: null,
        requiresUnlock: false,
        approvalRequested: false
      };
    }

    if (room.accessMode === 'approved_only') {
      return {
        unlocked: false,
        blocked: false,
        accessMode: room.accessMode,
        elapsedSeconds: Math.floor((nowMs - viewer.joinedAtMs) / 1000),
        remainingSeconds: 0,
        requiresUnlock: true,
        approvalRequested: viewer.approvalRequested
      };
    }

    const elapsedSeconds = Math.max(0, Math.floor((nowMs - viewer.joinedAtMs) / 1000));
    const remainingSeconds = Math.max(0, FREE_PREVIEW_SECONDS - elapsedSeconds);
    return {
      unlocked: false,
      blocked: false,
      accessMode: room.accessMode,
      elapsedSeconds,
      remainingSeconds,
      requiresUnlock: remainingSeconds === 0,
      approvalRequested: viewer.approvalRequested
    };
  }

  isSuperAdmin(room, userId) {
    return room.ownerId === userId || room.superAdmins.has(userId);
  }

  isModerator(room, userId) {
    return this.isSuperAdmin(room, userId) || room.admins.has(userId);
  }

  assignRole(roomId, ownerId, targetUserId, role = 'admin') {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    if (room.ownerId !== ownerId) throw new Error('Only room owner can assign room roles');
    if (targetUserId === room.ownerId) throw new Error('Owner already has full privileges');

    room.superAdmins.delete(targetUserId);
    room.admins.delete(targetUserId);

    if (role === 'super_admin') {
      if (room.superAdmins.size >= MAX_SUPER_ADMINS) {
        throw new Error(`Maximum ${MAX_SUPER_ADMINS} Super Admins allowed per room`);
      }
      room.superAdmins.add(targetUserId);
    } else if (role === 'admin') {
      if (room.admins.size >= MAX_NORMAL_ADMINS) {
        throw new Error(`Maximum ${MAX_NORMAL_ADMINS} Admins allowed per room`);
      }
      room.admins.add(targetUserId);
    }

    if (role !== 'super_admin' && room.seats[1]?.userId === targetUserId) {
      room.seats[1].userId = null;
      room.seats[1].mastiId = null;
      room.seats[1].displayName = null;
      room.seats[1].avatarUrl = null;
      room.seats[1].isMuted = false;
      room.seats[1].isSpeaking = false;
      room.seats[1].voiceChanger = 'normal';
    }

    this._bumpSyncVersion(room);
    this._notifyChange();
    return {
      roomId,
      superAdmins: Array.from(room.superAdmins),
      admins: Array.from(room.admins)
    };
  }

  assignAdmin(roomId, ownerId, targetUserId, makeAdmin = true) {
    return this.assignRole(roomId, ownerId, targetUserId, makeAdmin ? 'admin' : 'none');
  }

  syncPersistedRoles(roomId, ownerId, { superAdmins = [], admins = [] } = {}) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    if (room.ownerId !== ownerId) throw new Error('Only room owner can restore room roles');
    let changed = false;
    if (Array.isArray(superAdmins)) {
      for (const rawId of superAdmins) {
        const uid = String(rawId || '').trim();
        if (!uid || uid === room.ownerId) continue;
        if (!room.superAdmins.has(uid) && room.superAdmins.size < MAX_SUPER_ADMINS) {
          room.admins.delete(uid);
          room.superAdmins.add(uid);
          changed = true;
        }
      }
    }
    if (Array.isArray(admins)) {
      for (const rawId of admins) {
        const uid = String(rawId || '').trim();
        if (!uid || uid === room.ownerId || room.superAdmins.has(uid)) continue;
        if (!room.admins.has(uid) && room.admins.size < MAX_NORMAL_ADMINS) {
          room.admins.add(uid);
          changed = true;
        }
      }
    }
    if (changed) {
      this._bumpSyncVersion(room);
      this._notifyChange();
    }
    return {
      roomId,
      superAdmins: Array.from(room.superAdmins),
      admins: Array.from(room.admins)
    };
  }

  updateRoomSettings(
    roomId,
    actorId,
    { title, coverUrl, activeSeatCount, stageStyle, isLocked, roomPin, superAdminSeatEnabled, roomThemeId, customBgUrl }
  ) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    const isAdminOnlyThemeEdit =
      title === undefined &&
      activeSeatCount === undefined &&
      stageStyle === undefined &&
      isLocked === undefined &&
      roomPin === undefined &&
      superAdminSeatEnabled === undefined &&
      (roomThemeId !== undefined || customBgUrl !== undefined || coverUrl !== undefined);

    if (isAdminOnlyThemeEdit) {
      if (!this.isModerator(room, actorId)) {
        throw new Error('Only room owner, Super Admin, or Admin can change room theme or background DP');
      }
    } else if (!this.isSuperAdmin(room, actorId)) {
      throw new Error('Only room owner or Super Admin can update room title, DP, or seats');
    }

    if (typeof customBgUrl === 'string' && customBgUrl.trim().toLowerCase().startsWith('data:image/gif')) {
      const actorUser = this.authService.getUserById(actorId);
      if (actorUser && !this.authService.getFeatureEntitlements(actorUser).canUseGifTheme) {
        throw new Error('GIF Background Themes unlock after 7-day free trial at Recharge Level 5');
      }
    }

    const themeOrBgChanged = [];
    if (typeof title === 'string' && title.trim()) {
      room.title = title.trim().slice(0, 60);
    }
    if (typeof coverUrl === 'string' && coverUrl.trim()) {
      room.coverUrl = coverUrl.trim();
      themeOrBgChanged.push('Room DP');
    }
    if (typeof roomThemeId === 'string') {
      room.roomThemeId = roomThemeId.trim().slice(0, 80);
      themeOrBgChanged.push(room.roomThemeId === 'custom_gif' ? 'Custom GIF/Photo Theme' : `Theme (${room.roomThemeId || 'Default'})`);
    }
    if (typeof customBgUrl === 'string') {
      room.customBgUrl = customBgUrl.trim();
      if (!themeOrBgChanged.includes('Custom GIF/Photo Theme')) {
        themeOrBgChanged.push(room.customBgUrl ? 'Background Photo/GIF' : 'Cleared Custom Background');
      }
    }
    if (typeof superAdminSeatEnabled === 'boolean') {
      room.superAdminSeatEnabled = superAdminSeatEnabled;
      if (!superAdminSeatEnabled && room.seats[1]?.userId) {
        room.seats[1].userId = null;
        room.seats[1].mastiId = null;
        room.seats[1].displayName = null;
        room.seats[1].avatarUrl = null;
        room.seats[1].isMuted = false;
        room.seats[1].isSpeaking = false;
        room.seats[1].voiceChanger = 'normal';
      }
    }
    if ([2, 5, 10, 15, 20].includes(Number(activeSeatCount))) {
      room.activeSeatCount = Number(activeSeatCount);
    }
    if (['couple', 'mehfil', 'party', 'throne'].includes(stageStyle)) {
      room.stageStyle = stageStyle;
    }
    if (typeof isLocked === 'boolean') {
      room.isLocked = isLocked;
    }
    if (typeof roomPin === 'string' && roomPin.trim()) {
      room.roomPin = roomPin.trim().slice(0, 8);
    }
    this._bumpSyncVersion(room);

    const actor = this.authService.getUserById(actorId);
    const updatedByName = actor?.displayName || 'Moderator';
    const updatedByMastiId = actor?.mastiId || '';
    const updatedByRole =
      room.ownerId === actorId ? 'Owner' : (room.superAdmins.has(actorId) ? 'Super Admin' : 'Admin');
    let auditText = '';
    let auditMessage = null;
    if (themeOrBgChanged.length > 0) {
      const idTag = updatedByMastiId ? ` (${updatedByMastiId})` : '';
      auditText = `🎨 ${updatedByRole} ${updatedByName}${idTag} changed ${themeOrBgChanged.join(' & ')}`;
      auditMessage = this.addChatMessage(roomId, actorId, auditText, 'system');
    }

    this._notifyChange();
    return {
      roomId,
      title: room.title,
      coverUrl: room.coverUrl,
      roomThemeId: room.roomThemeId || '',
      customBgUrl: room.customBgUrl || '',
      superAdminSeatEnabled: room.superAdminSeatEnabled !== false,
      activeSeatCount: room.activeSeatCount,
      stageStyle: room.stageStyle,
      isLocked: Boolean(room.isLocked),
      updatedById: actorId || '',
      updatedByName,
      updatedByMastiId,
      updatedByRole,
      auditText,
      auditMessage
    };
  }

  syncUserProfileAcrossRooms(user) {
    if (!user || !user.id) return [];
    const touchedRooms = [];
    for (const room of this.rooms.values()) {
      let changed = false;
      if (room.ownerId === user.id) {
        if (user.displayName && room.ownerName !== user.displayName) {
          room.ownerName = user.displayName;
          changed = true;
        }
        if (user.avatarUrl && (!room.coverUrl || room.coverUrl.includes('picsum.photos')) && room.coverUrl !== user.avatarUrl) {
          room.coverUrl = user.avatarUrl;
          changed = true;
        }
      }
      for (const seat of room.seats || []) {
        if (seat.userId === user.id) {
          if (user.mastiId && seat.mastiId !== user.mastiId) {
            seat.mastiId = user.mastiId;
            changed = true;
          }
          if (user.deviceId && seat.deviceId !== user.deviceId) {
            seat.deviceId = user.deviceId;
            changed = true;
          }
          if (user.deviceModel && seat.deviceModel !== user.deviceModel) {
            seat.deviceModel = user.deviceModel;
            changed = true;
          }
          if (user.displayName && user.displayName !== 'MastiPlayer' && seat.displayName !== user.displayName) {
            seat.displayName = user.displayName;
            changed = true;
          }
          if (typeof user.avatarUrl === 'string' && user.avatarUrl && seat.avatarUrl !== user.avatarUrl) {
            seat.avatarUrl = user.avatarUrl;
            changed = true;
          }
          if (user.activeFrameId && seat.activeFrameId !== user.activeFrameId) {
            seat.activeFrameId = user.activeFrameId;
            changed = true;
          }
        }
      }
      for (const visitor of room.visitorHistory || []) {
        if (visitor.userId === user.id) {
          if (user.displayName && visitor.displayName !== user.displayName) {
            visitor.displayName = user.displayName;
            changed = true;
          }
          if (typeof user.avatarUrl === 'string' && visitor.avatarUrl !== user.avatarUrl) {
            visitor.avatarUrl = user.avatarUrl;
            changed = true;
          }
        }
      }
      if (changed) {
        this._bumpSyncVersion(room);
        touchedRooms.push(room);
      }
    }
    if (touchedRooms.length > 0) this._notifyChange();
    return touchedRooms;
  }

  kickViewer(roomId, actorId, targetUserId, hours = 1, nowMs = Date.now()) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    if (!this.isModerator(room, actorId)) throw new Error('Only owner or admin can kick users');
    if (targetUserId === room.ownerId) throw new Error('Cannot kick room owner');
    const numericHours = Number(hours);
    const validHours = Number.isFinite(numericHours) && numericHours > 0 && numericHours <= 72 ? numericHours : 1;
    const untilMs = nowMs + Math.round(validHours * 3600 * 1000);
    room.kickedViewers.set(targetUserId, untilMs);
    this.leaveRoom(roomId, targetUserId);
    return { roomId, targetUserId, hours: validHours, kickedUntilMs: untilMs };
  }

  muteSeatByModerator(roomId, actorId, targetUserId, muted = true) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    if (!this.isModerator(room, actorId)) throw new Error('Only owner or admin can mute speakers');
    const seat = room.seats.find((s) => s.userId === targetUserId);
    if (!seat) throw new Error('Target user is not seated');
    seat.isMuted = Boolean(muted);
    return seat;
  }

  unblockViewer(roomId, actorId, targetUserId) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    if (!this.isModerator(room, actorId)) throw new Error('Only owner or admin can unblock users');
    room.blockedViewers.delete(targetUserId);
    room.kickedViewers.delete(targetUserId);
    return { roomId, targetUserId, blocked: false };
  }

  setAccessMode(roomId, ownerId, accessMode) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    if (!this.isModerator(room, ownerId)) throw new Error('Only room owner or admin can change access mode');
    if (!['preview_3m', 'open_all', 'approved_only'].includes(accessMode)) {
      throw new Error('Invalid access mode');
    }
    room.accessMode = accessMode;
    return { roomId, accessMode };
  }

  controlViewerAccess(roomId, ownerId, targetUserId, decision) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    if (!this.isModerator(room, ownerId)) throw new Error('Only room owner or admin can control viewer access');
    const viewer = room.viewers.get(targetUserId);

    if (decision === 'block') {
      room.blockedViewers.add(targetUserId);
      if (viewer) {
        viewer.unlocked = false;
        viewer.unlockReason = 'blocked_by_owner';
      }
    } else if (decision === 'require_gift') {
      room.blockedViewers.delete(targetUserId);
      if (viewer) {
        viewer.unlocked = false;
        viewer.unlockReason = null;
      }
    } else if (decision === 'continue') {
      room.blockedViewers.delete(targetUserId);
      if (viewer) {
        viewer.unlocked = true;
        viewer.unlockReason = 'owner_approved';
      }
      room.pendingApprovals.delete(targetUserId);
    }
    return { roomId, targetUserId, decision };
  }

  requestOwnerApproval(roomId, userId) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    const viewer = room.viewers.get(userId);
    if (!viewer) throw new Error('Viewer has not joined room');
    viewer.approvalRequested = true;
    room.pendingApprovals.add(userId);
    return { roomId, userId, pendingCount: room.pendingApprovals.size };
  }

  approveViewer(roomId, ownerId, targetUserId) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    if (room.ownerId !== ownerId) throw new Error('Only room owner can approve viewers');
    const viewer = room.viewers.get(targetUserId);
    if (!viewer) throw new Error('Target viewer not in room');

    viewer.unlocked = true;
    viewer.unlockReason = 'owner_approved';
    viewer.approvalRequested = false;
    room.pendingApprovals.delete(targetUserId);
    return viewer;
  }

  unlockViewerByGift(roomId, userId) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    const viewer = room.viewers.get(userId);
    if (!viewer) return null;
    viewer.unlocked = true;
    viewer.unlockReason = 'gift_sent';
    viewer.approvalRequested = false;
    room.pendingApprovals.delete(userId);
    return viewer;
  }

  addChatMessage(roomId, userId, text, type = 'chat', clientMsgId = null) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    const user = this.authService.getUserById(userId);
    const message = {
      id: `msg_${uuidv4().slice(0, 8)}`,
      ...(clientMsgId ? { clientMsgId: String(clientMsgId) } : {}),
      userId,
      displayName: user?.displayName || 'Guest',
      avatarUrl: user?.avatarUrl || null,
      text: String(text || '').slice(0, 500),
      type,
      timestamp: Date.now()
    };
    room.chatMessages.push(message);
    if (room.chatMessages.length > 100) {
      room.chatMessages.shift();
    }
    return message;
  }

  setSeatPreMute(roomId, actorId, seatIndex, preMuted) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    if (!this.isModerator(room, actorId)) throw new Error('Only owner or admin can lock seat mic');
    const seat = room.seats[seatIndex];
    if (!seat) throw new Error('Seat index out of range');
    seat.preMuted = Boolean(preMuted);
    if (seat.preMuted) seat.isMuted = true;
    this._bumpSyncVersion(room);
    return seat;
  }

  setSeatLock(roomId, actorId, seatIndex, locked) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    if (!this.isModerator(room, actorId)) throw new Error('Only owner, super admin, or admin can lock a seat');
    const seat = room.seats[seatIndex];
    if (!seat) throw new Error('Seat index out of range');
    seat.isLocked = Boolean(locked);
    this._bumpSyncVersion(room);
    return seat;
  }

  updateRoomNotice(roomId, actorId, noticeText = '', noticeFont = 'classic') {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    if (!this.isModerator(room, actorId)) throw new Error('Only owner, super admin, or admin can edit Room Notice');
    const actor = this.authService.getUserById(actorId);
    const cleaned = String(noticeText || '').trim().slice(0, 2000);
    const allowedFonts = new Set(['classic', 'royal_serif', 'neon_mono', 'script', 'bold_poster']);
    const fontKey = allowedFonts.has(String(noticeFont || '').trim()) ? String(noticeFont).trim() : 'classic';
    room.notice = cleaned;
    room.noticeFont = fontKey;
    room.noticeUpdatedAt = Date.now();
    room.noticeUpdatedBy = actor?.displayName || room.ownerName || 'Admin';
    this._bumpSyncVersion(room);
    this._notifyChange();
    return {
      roomId: room.id,
      notice: room.notice,
      noticeFont: room.noticeFont,
      noticeUpdatedAt: room.noticeUpdatedAt,
      noticeUpdatedBy: room.noticeUpdatedBy
    };
  }

  setSeatCount(roomId, ownerId, count) {
    const room = this.rooms.get(roomId);
    if (!room) throw new Error('Room not found');
    if (!this.isSuperAdmin(room, ownerId)) throw new Error('Only room owner or Super Admin can resize seats');
    const clamped = [2, 5, 10, 15, 20].includes(Number(count)) ? Number(count) : 10;
    room.activeSeatCount = clamped;
    return { roomId, activeSeatCount: clamped, seats: room.seats };
  }

  recordGiftContribution(roomId, senderId, coins) {
    const room = this.rooms.get(roomId);
    if (!room || !senderId) return [];
    if (!room.roomContributors) room.roomContributors = new Map();
    const user = this.authService.getUserById(senderId);
    const prev = room.roomContributors.get(senderId) || {
      userId: senderId,
      mastiId: user?.mastiId || 'MP-GUEST',
      displayName: user?.displayName || 'Guest',
      avatarUrl: user?.avatarUrl || '',
      totalCoins: 0
    };
    prev.displayName = user?.displayName || prev.displayName;
    prev.avatarUrl = user?.avatarUrl || prev.avatarUrl;
    prev.totalCoins += Math.max(0, Number(coins || 0));
    room.roomContributors.set(senderId, prev);
    return this.getTopContributors(roomId);
  }

  getTopContributors(roomId) {
    const room = this.rooms.get(roomId);
    if (!room || !room.roomContributors) return [];
    return Array.from(room.roomContributors.values())
      .sort((a, b) => b.totalCoins - a.totalCoins)
      .slice(0, 10)
      .map((entry, idx) => ({ ...entry, rank: idx + 1 }));
  }

  getRoomSnapshot(roomId, viewerUserId = null, nowMs = Date.now(), { lite = false, sinceVersion = 0 } = {}) {
    const room = this.rooms.get(roomId);
    if (!room) return null;
    const ver = room.syncVersion || 1;
    if (lite && sinceVersion > 0 && sinceVersion === ver) {
      return {
        id: room.id,
        unchanged: true,
        syncVersion: ver,
        viewerCount: room.viewers.size,
        media: this.syncEngine.snapshot(room.media, nowMs)
      };
    }
    return {
      id: room.id,
      syncVersion: ver,
      title: room.title,
      category: room.category,
      ownerId: room.ownerId,
      ownerMastiId: room.ownerMastiId || 'MP-100000',
      ownerName: room.ownerName,
      coverUrl: room.coverUrl,
      roomThemeId: room.roomThemeId || '',
      customBgUrl: room.customBgUrl || '',
      superAdminSeatEnabled: room.superAdminSeatEnabled !== false,
      maxSeats: room.maxSeats,
      activeSeatCount: room.activeSeatCount || 10,
      stageStyle: room.stageStyle || 'mehfil',
      isLocked: Boolean(room.isLocked),
      notice: room.notice || '',
      noticeFont: room.noticeFont || 'classic',
      noticeUpdatedAt: room.noticeUpdatedAt || 0,
      noticeUpdatedBy: room.noticeUpdatedBy || '',
      accessMode: room.accessMode || 'preview_3m',
      freePreviewSeconds: room.freePreviewSeconds,
      seats: room.seats,
      viewerCount: room.viewers.size,
      superAdmins: Array.from(room.superAdmins),
      admins: Array.from(room.admins),
      blockedViewers: Array.from(room.blockedViewers),
      visitorHistory: lite ? [] : room.visitorHistory.slice(0, 30),
      topContributors: this.getTopContributors(roomId),
      pendingApprovals: Array.from(room.pendingApprovals),
      chatMessages: room.chatMessages.slice(-40),
      media: this.syncEngine.snapshot(room.media, nowMs),
      voiceRelayStats: room.voiceRelayStats || { totalFrames: 0, lastFrameAt: 0, byUser: {} },
      previewStatus: viewerUserId ? this.getPreviewStatus(roomId, viewerUserId, nowMs) : null
    };
  }

  removeUserEverywhere(userId) {
    if (!userId) return;
    let changed = false;
    for (const [roomId, room] of Array.from(this.rooms.entries())) {
      if (room.ownerId === userId && !SEED_ROOM_IDS.has(roomId)) {
        this.rooms.delete(roomId);
        changed = true;
        continue;
      }
      let roomDirty = false;
      for (const seat of room.seats || []) {
        if (seat.userId === userId) {
          seat.userId = null;
          seat.displayName = null;
          seat.avatarUrl = null;
          seat.activeFrameId = null;
          seat.activeMicRingId = null;
          seat.isMuted = true;
          seat.isSpeaking = false;
          seat.giftScore = 0;
          roomDirty = true;
        }
      }
      if (room.viewers.delete(userId)) roomDirty = true;
      if (room.superAdmins.delete(userId)) roomDirty = true;
      if (room.admins.delete(userId)) roomDirty = true;
      if (room.pendingApprovals.delete(userId)) roomDirty = true;
      if (roomDirty) {
        this._bumpRoomSyncVersion(room);
        changed = true;
      }
    }
    if (changed) this._notifyChange();
  }
}

module.exports = { RoomManager, MAX_SEATS, FREE_PREVIEW_SECONDS };
