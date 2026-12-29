const { checkContentSafety } = require('../services/inboxService');

function attachSocketHandlers(io, { authService, syncEngine, roomManager, monetizationService, inboxService }) {
  const pendingDisconnectTimers = new Map();
  const recentVoiceFrames = new Map();
  const VOICE_REPLAY_WINDOW_MS = 400;
  const VOICE_BACKPRESSURE_BYTES = 24576;

  const isRoomModerator = (room, actorId) => {
    if (!room || !actorId) return false;
    return (
      room.ownerId === actorId ||
      Boolean(room.superAdmins && room.superAdmins.has(actorId)) ||
      Boolean(room.admins && room.admins.has(actorId))
    );
  };

  const getSocketBufferedBytes = (sock) => {
    const raw = sock?.conn?.transport?.socket;
    const n = raw?._socket?.bufferedAmount ?? raw?.bufferedAmount ?? 0;
    return Number.isFinite(n) ? n : 0;
  };

  const emitVoiceFrameToSocket = (sock, payload) => {
    if (!sock || !sock.connected) return false;
    // Skip frames only when a WebSocket send pipe is severely backed up (>24KB),
    // preventing multi-second stale audio buildup without breaking polling fallback.
    if (getSocketBufferedBytes(sock) > VOICE_BACKPRESSURE_BYTES) {
      return false;
    }
    sock.emit('voice:relay_frame', payload);
    return true;
  };

  const cacheVoiceFrame = (rId, senderId, payload) => {
    if (!rId || !senderId) return;
    let bySender = recentVoiceFrames.get(rId);
    if (!bySender) {
      bySender = new Map();
      recentVoiceFrames.set(rId, bySender);
    }
    const now = Date.now();
    const list = (bySender.get(senderId) || []).filter((item) => now - item.ts <= VOICE_REPLAY_WINDOW_MS);
    list.push({ ts: now, payload });
    if (list.length > 2) list.splice(0, list.length - 2);
    bySender.set(senderId, list);
  };

  const replayRecentVoiceFrames = (sock, rId, receiverId) => {
    const bySender = recentVoiceFrames.get(rId);
    if (!bySender || !sock || !sock.connected) return;
    const now = Date.now();
    for (const [senderId, list] of bySender.entries()) {
      if (senderId === receiverId) continue;
      const fresh = list.filter((item) => now - item.ts <= VOICE_REPLAY_WINDOW_MS);
      if (fresh.length === 0) {
        bySender.delete(senderId);
        continue;
      }
      bySender.set(senderId, fresh);
      for (const item of fresh) {
        emitVoiceFrameToSocket(sock, item.payload);
      }
    }
  };

  const clearPendingLeave = (rId, uId) => {
    if (!uId) return;
    const suffix = `::${uId}`;
    for (const [k, timer] of Array.from(pendingDisconnectTimers.entries())) {
      if (k === `${rId}::${uId}` || k.endsWith(suffix)) {
        clearTimeout(timer);
        pendingDisconnectTimers.delete(k);
      }
    }
  };

  const lastOnlineNoticeAt = new Map();
  function notifyFollowersAndFriends(actorUser, payload) {
    if (!authService || !actorUser) return;
    try {
      const summary = authService.getSocialSummary(actorUser.id);
      const targets = new Map();
      for (const u of [...(summary.friends || []), ...(summary.followers || [])]) {
        if (u?.id && u.id !== actorUser.id) targets.set(u.id, u);
      }
      for (const targetId of targets.keys()) {
        io.to(`user:${targetId}`).emit('friend:online_notice', payload);
      }
      lastOnlineNoticeAt.set(actorUser.id, Date.now());
    } catch (_) {}
  }

  io.on('connection', (socket) => {
    let currentRoomId = null;
    let currentUserId = null;
    const socketIp = String(
      socket.handshake?.headers?.['x-forwarded-for'] || socket.handshake?.address || ''
    ).split(',')[0].trim().replace(/^::ffff:/i, '');

    socket.on('user:online', ({ userId, userProfile, mastiId, displayName, avatarUrl, roomTitle } = {}, ack) => {
      let canonicalUser = null;
      let personalRoom = null;
      if (authService) {
        if (userProfile || displayName || mastiId || (userId && !authService.getUserById(userId))) {
          canonicalUser = authService.upsertSyncedUser({
            ...(userProfile && typeof userProfile === 'object' ? userProfile : {}),
            id: userId || userProfile?.id,
            mastiId: mastiId || userProfile?.mastiId,
            displayName: displayName || userProfile?.displayName,
            avatarUrl: avatarUrl || userProfile?.avatarUrl,
            clientIp: socketIp
          });
        } else if (userId) {
          canonicalUser = authService.getUserById(userId);
        }
        const effectiveId = canonicalUser?.id || userId;
        if (effectiveId) {
          clearPendingLeave('all', effectiveId);
          const wasOffline = !authService.isUserOnline(effectiveId);
          currentUserId = effectiveId;
          socket.join(`user:${effectiveId}`);
          authService.markUserOnline(effectiveId, socket.id, socketIp);
          if (canonicalUser && roomManager) {
            const ens = roomManager.ensureUserPersonalRoom(canonicalUser, { title: roomTitle });
            personalRoom = ens ? roomManager.getRoomSnapshot(ens.id, effectiveId) : null;
            for (const rm of roomManager.rooms.values()) {
              if (rm.viewers && rm.viewers.has(effectiveId)) {
                if (!socket.rooms.has(rm.id)) {
                  socket.join(rm.id);
                }
                replayRecentVoiceFrames(socket, rm.id, effectiveId);
              }
            }
            const touchedRooms = roomManager.syncUserProfileAcrossRooms(canonicalUser);
            for (const rm of touchedRooms) {
              io.to(rm.id).emit('room:seats_updated', { seats: rm.seats });
            }
          }
          io.emit('users:presence', {
            userId: effectiveId,
            mastiId: canonicalUser?.mastiId,
            displayName: canonicalUser?.displayName,
            isOnline: true
          });
          io.emit('rooms:updated', { reason: 'user_online', userId: effectiveId });
          const lastNotifiedAt = lastOnlineNoticeAt.get(effectiveId) || 0;
          if (canonicalUser && (wasOffline || Date.now() - lastNotifiedAt > 45000)) {
            notifyFollowersAndFriends(canonicalUser, {
              userId: effectiveId,
              mastiId: canonicalUser.mastiId,
              displayName: canonicalUser.displayName,
              avatarUrl: canonicalUser.avatarUrl || '',
              roomId: personalRoom?.id || null,
              roomTitle: personalRoom?.title || '',
              event: 'online',
              timestamp: Date.now()
            });
          }
        }
      }
      if (typeof ack === 'function') {
        ack({ ok: true, user: canonicalUser, personalRoom });
      }
    });

    socket.on('portal:invite_to_room', ({ targetUserId, roomId, roomTitle, fromUserId, fromName, fromMastiId } = {}, ack) => {
      if (!targetUserId || !roomId) {
        if (typeof ack === 'function') ack({ ok: false, error: 'Target user and room are required' });
        return;
      }
      const sender = authService?.getUserById(fromUserId || currentUserId);
      const room = roomManager?.getRoom(roomId);
      const payload = {
        fromUserId: sender?.id || fromUserId || currentUserId,
        fromName: sender?.displayName || fromName || 'Friend',
        fromMastiId: sender?.mastiId || fromMastiId || '',
        fromAvatarUrl: sender?.avatarUrl || '',
        roomId,
        roomTitle: room?.title || roomTitle || `${sender?.displayName || 'User'}'s Room`,
        timestamp: Date.now()
      };
      io.to(`user:${targetUserId}`).emit('portal:room_invite', payload);
      const deliveredOnline = Boolean(authService && authService.isUserOnline(targetUserId));
      if (typeof ack === 'function') ack({ ok: true, deliveredOnline, invite: payload });
    });

    // NTP-style RTT & clock offset measurement (+ keepalive clears pending leave on Realme/Android 6)
    socket.on('sync:ping', (payload = {}, ack) => {
      if (currentUserId) {
        clearPendingLeave(currentRoomId || 'all', currentUserId);
        authService?.markUserOnline(currentUserId, socket.id, socketIp);
      }
      const serverTimeMs = Date.now();
      const response = {
        clientSentAtMs: payload.clientSentAtMs || serverTimeMs,
        serverTimeMs
      };
      if (typeof ack === 'function') ack(response);
      else socket.emit('sync:pong', response);
    });

    socket.on('room:join', ({ roomId, userId, roomPin }, ack) => {
      try {
        clearPendingLeave(roomId, userId);
        if (currentRoomId && currentRoomId !== roomId) {
          socket.leave(currentRoomId);
          roomManager.leaveRoom(currentRoomId, currentUserId);
        }
        const snapshot = roomManager.joinRoom(roomId, userId, Date.now(), roomPin);
        currentRoomId = roomId;
        currentUserId = userId;
        socket.join(roomId);
        socket.join(`user:${userId}`);
        if (authService && userId) {
          authService.markUserOnline(userId, socket.id);
          io.emit('users:presence', { userId, isOnline: true, roomId });
        }

        const latestVisitor = snapshot.visitorHistory && snapshot.visitorHistory[0];
        const joinedUser = authService ? authService.getUserById(userId) : null;
        socket.to(roomId).emit('room:viewer_joined', {
          userId,
          mastiId: latestVisitor?.mastiId || 'MP-GUEST',
          displayName: latestVisitor?.displayName || 'Guest',
          avatarUrl: latestVisitor?.avatarUrl || joinedUser?.avatarUrl || '',
          gender: joinedUser?.gender || 'Male',
          activeFrameId: latestVisitor?.activeFrameId || 'frame_starter_glow',
          activeEntryId: joinedUser?.activeEntryId || 'entry_bugatti_drift',
          rechargeLevel: joinedUser?.rechargeLevel || 1,
          viewerCount: snapshot.viewerCount,
          visitorHistory: (snapshot.visitorHistory || []).slice(0, 15)
        });
        io.to(roomId).emit('room:visitors_updated', {
          roomId,
          viewerCount: snapshot.viewerCount,
          visitorHistory: (snapshot.visitorHistory || []).slice(0, 15),
          seats: snapshot.seats
        });
        io.emit('rooms:updated', { reason: 'room_joined', roomId });
        if (joinedUser) {
          notifyFollowersAndFriends(joinedUser, {
            userId: joinedUser.id,
            mastiId: joinedUser.mastiId,
            displayName: joinedUser.displayName,
            avatarUrl: joinedUser.avatarUrl || '',
            roomId,
            roomTitle: snapshot.title || 'Live Room',
            event: 'room_opened',
            timestamp: Date.now()
          });
        }
        replayRecentVoiceFrames(socket, roomId, userId);
        if (typeof ack === 'function') ack({ ok: true, room: snapshot });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on('room:leave', (_, ack) => {
      if (currentRoomId && currentUserId) {
        const leftRoomId = currentRoomId;
        roomManager.leaveRoom(leftRoomId, currentUserId);
        socket.to(leftRoomId).emit('room:viewer_left', { userId: currentUserId });
        const room = roomManager.getRoom(leftRoomId);
        if (room) {
          io.to(leftRoomId).emit('room:seats_updated', { seats: room.seats });
        }
        io.emit('rooms:updated', { reason: 'presence_changed', roomId: leftRoomId });
        socket.leave(leftRoomId);
        currentRoomId = null;
      }
      if (typeof ack === 'function') ack({ ok: true });
    });

    // Real-time 2-Player Royal Carrom Match Sync inside Room
    const ensureCarrom = (room) => {
      if (!room.carromState) {
        room.carromState = {
          hostUserId: null,
          hostName: 'Player 1',
          guestUserId: null,
          guestName: 'Open Seat',
          turn: 'white',
          hostScore: 0,
          guestScore: 0,
          strikerX: 0.5,
          discs: null,
          status: 'Join White or Black seat to play!',
          updatedAt: Date.now()
        };
      }
      return room.carromState;
    };

    socket.on('carrom:state', ({ roomId } = {}, ack) => {
      const room = roomManager.getRoom(roomId || currentRoomId);
      if (!room) {
        if (typeof ack === 'function') ack({ ok: false, error: 'Room not found' });
        return;
      }
      if (typeof ack === 'function') ack({ ok: true, carrom: ensureCarrom(room) });
    });

    socket.on('carrom:join', ({ roomId, userId, displayName, preferredRole } = {}, ack) => {
      const targetRoomId = roomId || currentRoomId;
      const room = roomManager.getRoom(targetRoomId);
      if (!room) {
        if (typeof ack === 'function') ack({ ok: false, error: 'Room not found' });
        return;
      }
      const c = ensureCarrom(room);
      const uid = userId || currentUserId;
      const user = authService?.getUserById(uid);
      const name = displayName || user?.displayName || 'Player';
      if (preferredRole === 'white' || (!c.hostUserId && preferredRole !== 'black')) {
        if (c.guestUserId === uid) {
          c.guestUserId = null;
          c.guestName = 'Open Seat';
        }
        c.hostUserId = uid;
        c.hostName = name;
      } else if (preferredRole === 'black' || !c.guestUserId) {
        if (c.hostUserId === uid) {
          c.hostUserId = null;
          c.hostName = 'Player 1';
        }
        c.guestUserId = uid;
        c.guestName = name;
      }
      c.status = c.hostUserId && c.guestUserId
        ? `LIVE 2P Match: ${c.hostName} (White) vs ${c.guestName} (Black)`
        : 'Waiting for opponent in room...';
      c.updatedAt = Date.now();
      io.to(targetRoomId).emit('carrom:updated', { carrom: c });
      if (typeof ack === 'function') ack({ ok: true, carrom: c });
    });

    socket.on('carrom:leave', ({ roomId, userId } = {}, ack) => {
      const targetRoomId = roomId || currentRoomId;
      const room = roomManager.getRoom(targetRoomId);
      if (room?.carromState) {
        const uid = userId || currentUserId;
        const c = room.carromState;
        if (c.hostUserId === uid) {
          c.hostUserId = null;
          c.hostName = 'Player 1';
        }
        if (c.guestUserId === uid) {
          c.guestUserId = null;
          c.guestName = 'Open Seat';
        }
        c.status = 'Player left table.';
        c.updatedAt = Date.now();
        io.to(targetRoomId).emit('carrom:updated', { carrom: c });
      }
      if (typeof ack === 'function') ack({ ok: true });
    });

    socket.on('carrom:aim', ({ roomId, userId, strikerX, dragDx, dragDy } = {}) => {
      const targetRoomId = roomId || currentRoomId;
      if (!targetRoomId) return;
      const room = roomManager.getRoom(targetRoomId);
      if (room) ensureCarrom(room).strikerX = Number(strikerX ?? 0.5);
      socket.to(targetRoomId).emit('carrom:aim', {
        userId: userId || currentUserId,
        strikerX: Number(strikerX ?? 0.5),
        dragDx: dragDx == null ? null : Number(dragDx),
        dragDy: dragDy == null ? null : Number(dragDy)
      });
    });

    socket.on('carrom:shot', ({ roomId, userId, byRole, strikerX, strikerY, vx, vy } = {}) => {
      const targetRoomId = roomId || currentRoomId;
      if (!targetRoomId) return;
      io.to(targetRoomId).emit('carrom:shot', {
        userId: userId || currentUserId,
        byRole: byRole || 'white',
        strikerX: Number(strikerX ?? 0.5),
        strikerY: Number(strikerY ?? 0.825),
        vx: Number(vx ?? 0),
        vy: Number(vy ?? 0)
      });
    });

    socket.on('carrom:sync_snapshot', ({ roomId, discs, hostScore, guestScore, turn, status, strikerX } = {}) => {
      const targetRoomId = roomId || currentRoomId;
      const room = roomManager.getRoom(targetRoomId);
      if (!room) return;
      const c = ensureCarrom(room);
      if (Array.isArray(discs)) c.discs = discs;
      if (typeof hostScore === 'number') c.hostScore = hostScore;
      if (typeof guestScore === 'number') c.guestScore = guestScore;
      if (turn === 'white' || turn === 'black') c.turn = turn;
      if (typeof strikerX === 'number') c.strikerX = strikerX;
      if (typeof status === 'string' && status) c.status = status;
      c.updatedAt = Date.now();
      socket.to(targetRoomId).emit('carrom:updated', { carrom: c });
    });

    socket.on('carrom:reset', ({ roomId, hostScore, guestScore } = {}, ack) => {
      const targetRoomId = roomId || currentRoomId;
      const room = roomManager.getRoom(targetRoomId);
      if (room) {
        const c = ensureCarrom(room);
        c.discs = null;
        c.turn = 'white';
        c.hostScore = Number(hostScore ?? 0);
        c.guestScore = Number(guestScore ?? 0);
        c.strikerX = 0.5;
        c.status = 'New Royal Carrom Match Ready!';
        c.updatedAt = Date.now();
        io.to(targetRoomId).emit('carrom:updated', { carrom: c, reset: true });
        if (typeof ack === 'function') ack({ ok: true, carrom: c });
      }
    });

    // Server-side Game Matchmaking Lobby (Invite -> Join -> Ready -> Auto Play Together for Ludo & Carrom)
    const ensureLobby = (room, gameId) => {
      const gid = gameId === 'ludo' ? 'ludo' : 'carrom';
      if (!room.gameLobbies) room.gameLobbies = {};
      if (!room.gameLobbies[gid]) {
        room.gameLobbies[gid] = {
          gameId: gid,
          phase: 'idle',
          players: { p1: null, p2: null },
          invitedUserIds: [],
          turn: 'p1',
          redTokens: [-1, -1, -1, -1],
          yellowTokens: [-1, -1, -1, -1],
          p1Dice: null,
          p2Dice: null,
          status: `Invite or Join to play ${gid === 'ludo' ? 'Royal Ludo' : 'Royal Carrom'}!`,
          updatedAt: Date.now()
        };
      }
      return room.gameLobbies[gid];
    };

    socket.on('game:lobby_state', ({ roomId, gameId } = {}, ack) => {
      const room = roomManager.getRoom(roomId || currentRoomId);
      if (!room) {
        if (typeof ack === 'function') ack({ ok: false, error: 'Room not found' });
        return;
      }
      const lobby = ensureLobby(room, gameId);
      if (typeof ack === 'function') ack({ ok: true, lobby });
    });

    socket.on('game:invite', ({ roomId, gameId = 'ludo', fromUserId, fromName, targetUserId } = {}, ack) => {
      const targetRoomId = roomId || currentRoomId;
      const room = roomManager.getRoom(targetRoomId);
      if (!room) {
        if (typeof ack === 'function') ack({ ok: false, error: 'Room not found' });
        return;
      }
      const lobby = ensureLobby(room, gameId);
      const senderId = fromUserId || currentUserId;
      const sender = authService?.getUserById(senderId);
      const senderName = fromName || sender?.displayName || 'Player';
      if (!lobby.players.p1) {
        lobby.players.p1 = {
          userId: senderId,
          displayName: senderName,
          avatarUrl: sender?.avatarUrl || '',
          ready: true
        };
      }
      if (targetUserId && !lobby.invitedUserIds.includes(targetUserId)) {
        lobby.invitedUserIds.push(targetUserId);
      }
      lobby.phase = lobby.players.p1 && lobby.players.p2 ? 'ready' : 'waiting';
      const gameLabel = lobby.gameId === 'ludo' ? 'Royal Ludo' : 'Royal Carrom';
      lobby.status = targetUserId
        ? `${senderName} invited opponent to ${gameLabel}! Tap Join & Play.`
        : `${senderName} opened ${gameLabel} Challenge! Tap Join to Play.`;
      lobby.updatedAt = Date.now();

      const invitePayload = {
        roomId: targetRoomId,
        roomTitle: room.title || 'Live Room',
        gameId: lobby.gameId,
        gameLabel,
        autoOpen: true,
        fromUserId: senderId,
        fromName: senderName,
        fromMastiId: sender?.mastiId || '',
        fromAvatarUrl: sender?.avatarUrl || '',
        lobby,
        timestamp: Date.now()
      };
      if (targetUserId) {
        io.to(`user:${targetUserId}`).emit('game:invite_received', invitePayload);
        io.to(`user:${targetUserId}`).emit('portal:room_invite', invitePayload);
      } else {
        socket.to(targetRoomId).emit('game:invite_received', invitePayload);
      }
      io.to(targetRoomId).emit('room:chat_message', {
        id: `sys_gm_${Date.now()}`,
        userId: senderId,
        displayName: 'Game Arena',
        text: `🎮 ${senderName} invited you to ${gameLabel}! Open Arcade -> ${gameLabel} & tap Join!`,
        type: 'system',
        timestamp: Date.now()
      });
      io.to(targetRoomId).emit('game:lobby_updated', { lobby });
      if (typeof ack === 'function') ack({ ok: true, lobby });
    });

    socket.on('game:join', ({ roomId, gameId = 'ludo', userId, displayName, slot, autoReady = true } = {}, ack) => {
      const targetRoomId = roomId || currentRoomId;
      const room = roomManager.getRoom(targetRoomId);
      if (!room) {
        if (typeof ack === 'function') ack({ ok: false, error: 'Room not found' });
        return;
      }
      const lobby = ensureLobby(room, gameId);
      const uid = userId || currentUserId;
      const user = authService?.getUserById(uid);
      const name = displayName || user?.displayName || 'Player';
      const entry = {
        userId: uid,
        displayName: name,
        avatarUrl: user?.avatarUrl || '',
        ready: Boolean(autoReady)
      };
      if (slot === 'p1' || (!lobby.players.p1 && slot !== 'p2' && lobby.players.p2?.userId !== uid)) {
        if (lobby.players.p2?.userId === uid) lobby.players.p2 = null;
        lobby.players.p1 = entry;
      } else {
        if (lobby.players.p1?.userId === uid) lobby.players.p1 = null;
        lobby.players.p2 = entry;
      }
      if (lobby.players.p1 && lobby.players.p2 && lobby.players.p1.ready && lobby.players.p2.ready) {
        lobby.phase = 'playing';
        lobby.status = `🔴 Match LIVE: ${lobby.players.p1.displayName} vs ${lobby.players.p2.displayName}!`;
        io.to(targetRoomId).emit('game:match_started', { gameId: lobby.gameId, lobby });
      } else if (lobby.players.p1 && lobby.players.p2) {
        lobby.phase = 'ready';
        lobby.status = `${lobby.players.p2.displayName} joined! Press Ready / Play to begin.`;
      } else {
        lobby.phase = 'waiting';
        lobby.status = `${name} is Ready! Waiting for Player 2...`;
      }
      lobby.updatedAt = Date.now();
      io.to(targetRoomId).emit('game:lobby_updated', { lobby });
      if (typeof ack === 'function') ack({ ok: true, lobby });
    });

    socket.on('game:ready', ({ roomId, gameId = 'ludo', userId, ready = true } = {}, ack) => {
      const targetRoomId = roomId || currentRoomId;
      const room = roomManager.getRoom(targetRoomId);
      if (!room) {
        if (typeof ack === 'function') ack({ ok: false, error: 'Room not found' });
        return;
      }
      const lobby = ensureLobby(room, gameId);
      const uid = userId || currentUserId;
      if (lobby.players.p1?.userId === uid) lobby.players.p1.ready = Boolean(ready);
      if (lobby.players.p2?.userId === uid) lobby.players.p2.ready = Boolean(ready);
      if (lobby.players.p1 && lobby.players.p2 && lobby.players.p1.ready && lobby.players.p2.ready) {
        lobby.phase = 'playing';
        lobby.status = `🎮 Both Players Ready! Match Started (${lobby.players.p1.displayName} vs ${lobby.players.p2.displayName})`;
        io.to(targetRoomId).emit('game:match_started', { gameId: lobby.gameId, lobby });
      } else {
        lobby.status = 'Waiting for other player to be Ready...';
      }
      lobby.updatedAt = Date.now();
      io.to(targetRoomId).emit('game:lobby_updated', { lobby });
      if (typeof ack === 'function') ack({ ok: true, lobby });
    });

    socket.on('game:reset', ({ roomId, gameId = 'ludo' } = {}, ack) => {
      const targetRoomId = roomId || currentRoomId;
      const room = roomManager.getRoom(targetRoomId);
      if (room) {
        const lobby = ensureLobby(room, gameId);
        lobby.turn = 'p1';
        lobby.redTokens = [-1, -1, -1, -1];
        lobby.yellowTokens = [-1, -1, -1, -1];
        lobby.p1Dice = null;
        lobby.p2Dice = null;
        lobby.phase = (lobby.players.p1 && lobby.players.p2) ? 'playing' : 'waiting';
        lobby.status = lobby.phase === 'playing' ? 'New Match Started!' : 'Waiting for opponent...';
        lobby.updatedAt = Date.now();
        io.to(targetRoomId).emit('game:lobby_updated', { lobby, reset: true });
        if (typeof ack === 'function') ack({ ok: true, lobby });
      }
    });

    socket.on('ludo:roll', ({ roomId, userId, byRole, dice, rolling = false } = {}) => {
      const targetRoomId = roomId || currentRoomId;
      if (!targetRoomId) return;
      const room = roomManager.getRoom(targetRoomId);
      if (room) {
        const lobby = ensureLobby(room, 'ludo');
        if (!rolling && typeof dice === 'number') {
          if (byRole === 'p2') lobby.p2Dice = dice;
          else lobby.p1Dice = dice;
        }
        lobby.updatedAt = Date.now();
      }
      socket.to(targetRoomId).emit('ludo:roll', {
        userId: userId || currentUserId,
        byRole: byRole || 'p1',
        dice: typeof dice === 'number' ? dice : null,
        rolling: Boolean(rolling)
      });
    });

    socket.on('ludo:sync_snapshot', ({ roomId, redTokens, yellowTokens, turn, p1Dice, p2Dice, status } = {}) => {
      const targetRoomId = roomId || currentRoomId;
      const room = roomManager.getRoom(targetRoomId);
      if (!room) return;
      const lobby = ensureLobby(room, 'ludo');
      if (Array.isArray(redTokens)) lobby.redTokens = redTokens;
      if (Array.isArray(yellowTokens)) lobby.yellowTokens = yellowTokens;
      if (turn === 'p1' || turn === 'p2') lobby.turn = turn;
      if (p1Dice !== undefined) lobby.p1Dice = p1Dice;
      if (p2Dice !== undefined) lobby.p2Dice = p2Dice;
      if (typeof status === 'string' && status) lobby.status = status;
      lobby.updatedAt = Date.now();
      socket.to(targetRoomId).emit('ludo:updated', { lobby });
    });

    // Real-time Play / Pause / Seek / Share Movie / ABR Quality Sync (Host / Admin / Super Admin only)
    socket.on('media:action', ({ roomId, userId, action, positionMs, playbackRate, quality, mediaUrl, mediaType, title, durationMs }, ack) => {
      try {
        const room = roomManager.getRoom(roomId || currentRoomId);
        if (!room) throw new Error('Room not found');
        const actorId = userId || currentUserId;
        if (!isRoomModerator(room, actorId)) {
          throw new Error('Only Host, Admin, or Super Admin can control room music and video');
        }
        if (room.id && !socket.rooms.has(room.id)) {
          socket.join(room.id);
          currentRoomId = room.id;
        }
        const mediaSnapshot = syncEngine.applyAction(room.media, {
          action,
          positionMs,
          playbackRate,
          quality,
          mediaUrl,
          mediaType,
          title,
          durationMs
        });
        io.to(room.id).emit('media:sync', {
          actorUserId: actorId,
          action,
          media: mediaSnapshot
        });
        if (typeof ack === 'function') ack({ ok: true, media: mediaSnapshot });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    // Display / Screen Sharing state broadcast for room (Host / Admin / Super Admin only)
    socket.on('screen:share_start', ({ roomId, userId, label }, ack) => {
      const targetRoomId = roomId || currentRoomId;
      const room = targetRoomId ? roomManager.getRoom(targetRoomId) : null;
      const actorId = userId || currentUserId;
      if (!room || !isRoomModerator(room, actorId)) {
        if (typeof ack === 'function') {
          ack({ ok: false, error: 'Only Host, Admin, or Super Admin can control room music and video' });
        }
        return;
      }
      io.to(targetRoomId).emit('screen:share_started', {
        roomId: targetRoomId,
        userId: actorId,
        label: label || 'Display Share Live'
      });
      if (typeof ack === 'function') ack({ ok: true });
    });

    socket.on('screen:share_stop', ({ roomId, userId }, ack) => {
      const targetRoomId = roomId || currentRoomId;
      const room = targetRoomId ? roomManager.getRoom(targetRoomId) : null;
      const actorId = userId || currentUserId;
      if (!room || !isRoomModerator(room, actorId)) {
        if (typeof ack === 'function') {
          ack({ ok: false, error: 'Only Host, Admin, or Super Admin can control room music and video' });
        }
        return;
      }
      io.to(targetRoomId).emit('screen:share_stopped', {
        roomId: targetRoomId,
        userId: actorId
      });
      if (typeof ack === 'function') ack({ ok: true });
    });

    socket.on('media:drift_check', ({ roomId, clientPositionMs }, ack) => {
      const room = roomManager.getRoom(roomId || currentRoomId);
      if (!room) {
        if (typeof ack === 'function') ack({ ok: false, error: 'Room not found' });
        return;
      }
      const report = syncEngine.evaluateDrift(room.media, Number(clientPositionMs || 0));
      if (typeof ack === 'function') ack({ ok: true, ...report });
    });

    // 10-Seat Voice Stage & Audio Controls
    socket.on('seat:take', ({ roomId, userId, seatIndex, mastiId, displayName, avatarUrl, deviceId } = {}, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        const effectiveUid = userId || currentUserId;
        clearPendingLeave(targetRoomId, effectiveUid);
        if (targetRoomId && !socket.rooms.has(targetRoomId)) {
          socket.join(targetRoomId);
          currentRoomId = targetRoomId;
        }
        const seat = roomManager.takeSeat(targetRoomId, effectiveUid, seatIndex, {
          mastiId,
          displayName,
          avatarUrl,
          deviceId,
          clientIp: socketIp
        });
        const clearedElsewhere = roomManager.leaveOtherRoomSeats(targetRoomId, effectiveUid, deviceId);
        for (const other of clearedElsewhere) {
          io.to(other.id).emit('room:seats_updated', { seats: other.seats });
        }
        const room = roomManager.getRoom(targetRoomId);
        io.to(targetRoomId).emit('room:seats_updated', { seats: room.seats });
        io.emit('rooms:updated', { reason: 'seat_taken', roomId: targetRoomId });
        if (typeof ack === 'function') ack({ ok: true, seat, seats: room.seats });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on('seat:premute', ({ roomId, actorId, seatIndex, preMuted }, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        const seat = roomManager.setSeatPreMute(targetRoomId, actorId || currentUserId, seatIndex, preMuted);
        const room = roomManager.getRoom(targetRoomId);
        io.to(targetRoomId).emit('room:seats_updated', { seats: room.seats });
        if (typeof ack === 'function') ack({ ok: true, seat });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on('seat:lock', ({ roomId, actorId, seatIndex, isLocked }, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        const seat = roomManager.setSeatLock(targetRoomId, actorId || currentUserId, seatIndex, isLocked);
        const room = roomManager.getRoom(targetRoomId);
        io.to(targetRoomId).emit('room:seats_updated', { seats: room.seats });
        if (typeof ack === 'function') ack({ ok: true, seat });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on('room:update_notice', ({ roomId, actorId, notice, noticeFont }, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        const updated = roomManager.updateRoomNotice(targetRoomId, actorId || currentUserId, notice, noticeFont);
        io.to(targetRoomId).emit('room:notice_updated', updated);
        if (typeof ack === 'function') ack({ ok: true, ...updated });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on('seat:resize', ({ roomId, ownerId, count }, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        const result = roomManager.setSeatCount(targetRoomId, ownerId || currentUserId, count);
        io.to(targetRoomId).emit('room:seat_count_updated', result);
        if (typeof ack === 'function') ack({ ok: true, ...result });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on('seat:leave', ({ roomId, userId, targetUserId, actorId } = {}, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        if (targetRoomId && !socket.rooms.has(targetRoomId)) {
          socket.join(targetRoomId);
          currentRoomId = targetRoomId;
        }
        const room = roomManager.getRoom(targetRoomId);
        const dropUid = targetUserId || userId || currentUserId;
        if (targetUserId && targetUserId !== (actorId || currentUserId) && room && !roomManager.isModerator(room, actorId || currentUserId)) {
          throw new Error('Only room owner or admin can drop users from mic seat');
        }
        roomManager.leaveSeat(targetRoomId, dropUid);
        if (targetUserId && targetUserId !== (actorId || currentUserId)) {
          io.to(`user:${dropUid}`).emit('seat:dropped', {
            roomId: targetRoomId,
            actorId: actorId || currentUserId,
            userId: dropUid
          });
        }
        if (room) {
          io.to(targetRoomId).emit('room:seats_updated', { seats: room.seats });
        }
        io.emit('rooms:updated', { reason: 'seat_left', roomId: targetRoomId });
        if (typeof ack === 'function') ack({ ok: true });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on('seat:audio_state', ({ roomId, userId, isMuted, isSpeakerOn, voiceChanger, noiseCancellation, isSpeaking }, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        const seat = roomManager.updateSeatAudio(targetRoomId, userId || currentUserId, {
          isMuted,
          isSpeakerOn,
          voiceChanger,
          noiseCancellation,
          isSpeaking
        });
        io.to(targetRoomId).emit('seat:audio_updated', seat);
        if (typeof ack === 'function') ack({ ok: true, seat });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    // WebRTC P2P HD Voice Mesh Signaling
    socket.on('webrtc:offer', ({ targetUserId, sdp, roomId }) => {
      io.to(`user:${targetUserId}`).emit('webrtc:offer', {
        fromUserId: currentUserId,
        roomId: roomId || currentRoomId,
        sdp
      });
    });

    socket.on('webrtc:answer', ({ targetUserId, sdp, roomId }) => {
      io.to(`user:${targetUserId}`).emit('webrtc:answer', {
        fromUserId: currentUserId,
        roomId: roomId || currentRoomId,
        sdp
      });
    });

    socket.on('webrtc:ice-candidate', ({ targetUserId, candidate, roomId }) => {
      io.to(`user:${targetUserId}`).emit('webrtc:ice-candidate', {
        fromUserId: currentUserId,
        roomId: roomId || currentRoomId,
        candidate
      });
    });

    // Built-in 16kHz IMA-ADPCM Cloud Voice Relay (works behind symmetric Jio/Airtel NATs & Vivo/Android 6-17)
    socket.on('voice:relay_frame', ({ roomId, userId, seq, codec, data } = {}) => {
      const targetRoomId = roomId || currentRoomId;
      if (!targetRoomId || !data) return;
      const room = roomManager?.getRoom(targetRoomId);
      const senderId = userId || currentUserId || 'unknown';
      if (senderId !== 'unknown') {
        clearPendingLeave(targetRoomId, senderId);
        if (!currentUserId) currentUserId = senderId;
        if (authService && !authService.isUserOnline(senderId)) {
          authService.markUserOnline(senderId, socket.id, socketIp);
        }
      }
      if (room && !socket.rooms.has(targetRoomId)) {
        socket.join(targetRoomId);
        currentRoomId = targetRoomId;
      }
      if (room) {
        if (!room.voiceRelayStats) {
          room.voiceRelayStats = { totalFrames: 0, lastFrameAt: 0, byUser: {} };
        }
        const now = Date.now();
        room.voiceRelayStats.totalFrames += 1;
        room.voiceRelayStats.lastFrameAt = now;
        const prev = room.voiceRelayStats.byUser[senderId] || { txFrames: 0, lastTxAt: 0 };
        prev.txFrames += 1;
        prev.lastTxAt = now;
        room.voiceRelayStats.byUser[senderId] = prev;
      }
      const relayPayload = {
        roomId: targetRoomId,
        fromUserId: senderId,
        seq: Number(seq || 0),
        codec: codec || 'adpcm16k',
        data
      };
      cacheVoiceFrame(targetRoomId, senderId, relayPayload);
      const inRoomSockets = io.sockets.adapter.rooms.get(targetRoomId);
      if (inRoomSockets) {
        for (const sid of inRoomSockets) {
          if (sid === socket.id) continue;
          emitVoiceFrameToSocket(io.sockets.sockets.get(sid), relayPayload);
        }
      }
      if (room && room.viewers) {
        for (const viewerId of room.viewers.keys()) {
          if (viewerId === senderId) continue;
          const userSids = io.sockets.adapter.rooms.get(`user:${viewerId}`);
          if (!userSids) continue;
          let hasRoomSocket = false;
          if (inRoomSockets) {
            for (const sid of userSids) {
              if (inRoomSockets.has(sid)) {
                hasRoomSocket = true;
                break;
              }
            }
          }
          if (!hasRoomSocket) {
            for (const sid of userSids) {
              if (sid === socket.id) continue;
              const viewerSock = io.sockets.sockets.get(sid);
              viewerSock?.join(targetRoomId);
              emitVoiceFrameToSocket(viewerSock, relayPayload);
            }
          }
        }
      }
    });

    // 3-Minute Preview Enforcement & Owner Approval / Gift Unlock
    socket.on('room:preview_check', ({ roomId, userId }, ack) => {
      try {
        const status = roomManager.getPreviewStatus(roomId || currentRoomId, userId || currentUserId);
        if (typeof ack === 'function') ack({ ok: true, status });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on('room:request_access', ({ roomId, userId }, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        const reqInfo = roomManager.requestOwnerApproval(targetRoomId, userId || currentUserId);
        const room = roomManager.getRoom(targetRoomId);
        io.to(`user:${room.ownerId}`).emit('room:approval_requested', {
          roomId: targetRoomId,
          requesterId: userId || currentUserId,
          pendingApprovals: Array.from(room.pendingApprovals)
        });
        if (typeof ack === 'function') ack({ ok: true, ...reqInfo });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on('room:approve_access', ({ roomId, ownerId, targetUserId }, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        const viewer = roomManager.approveViewer(targetRoomId, ownerId || currentUserId, targetUserId);
        io.to(`user:${targetUserId}`).emit('room:preview_unlocked', {
          roomId: targetRoomId,
          userId: targetUserId,
          reason: 'owner_approved'
        });
        if (typeof ack === 'function') ack({ ok: true, viewer });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on('room:set_access_mode', ({ roomId, ownerId, accessMode }, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        const result = roomManager.setAccessMode(targetRoomId, ownerId || currentUserId, accessMode);
        io.to(targetRoomId).emit('room:access_updated', result);
        if (typeof ack === 'function') ack({ ok: true, ...result });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on('room:viewer_control', ({ roomId, ownerId, targetUserId, decision }, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        const result = roomManager.controlViewerAccess(targetRoomId, ownerId || currentUserId, targetUserId, decision);
        io.to(`user:${targetUserId}`).emit('room:access_updated', result);
        if (typeof ack === 'function') ack({ ok: true, ...result });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on('room:assign_role', ({ roomId, ownerId, targetUserId, role }, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        const actorId = ownerId || currentUserId;
        if (targetRoomId && !socket.rooms.has(targetRoomId)) {
          socket.join(targetRoomId);
          currentRoomId = targetRoomId;
        }
        const result = roomManager.assignRole(targetRoomId, actorId, targetUserId, role);
        const room = roomManager.getRoom(targetRoomId);
        const actorUser = authService?.getUserById(actorId);
        const targetUser = authService?.getUserById(targetUserId);
        const actorName = actorUser?.displayName || 'Owner';
        const targetName = targetUser?.displayName || targetUserId;
        const targetMid = targetUser?.mastiId ? ` (${targetUser.mastiId})` : '';
        const roleLabel =
          role === 'super_admin'
            ? `⭐ ${actorName} made ${targetName}${targetMid} Super Admin! They can now sit on the Super Admin seat.`
            : role === 'admin'
              ? `🛡️ ${actorName} made ${targetName}${targetMid} Room Admin.`
              : `ℹ️ ${actorName} removed Admin role from ${targetName}${targetMid}.`;
        const noticeMsg = roomManager.addChatMessage(targetRoomId, actorId, roleLabel, 'system');
        io.to(targetRoomId).emit('room:roles_updated', {
          ...result,
          targetUserId,
          targetName,
          role,
          noticeText: roleLabel
        });
        io.to(targetRoomId).emit('room:chat_message', noticeMsg);
        if (room) io.to(targetRoomId).emit('room:seats_updated', { seats: room.seats });
        if (typeof ack === 'function') ack({ ok: true, ...result, noticeText: roleLabel });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on(
      'room:update_settings',
      (
        {
          roomId,
          actorId,
          title,
          coverUrl,
          activeSeatCount,
          stageStyle,
          isLocked,
          roomPin,
          superAdminSeatEnabled,
          roomThemeId,
          customBgUrl
        },
        ack
      ) => {
        try {
          const targetRoomId = roomId || currentRoomId;
          if (targetRoomId && !socket.rooms.has(targetRoomId)) {
            socket.join(targetRoomId);
            currentRoomId = targetRoomId;
          }
          const result = roomManager.updateRoomSettings(targetRoomId, actorId || currentUserId, {
            title,
            coverUrl,
            activeSeatCount,
            stageStyle,
            isLocked,
            roomPin,
            superAdminSeatEnabled,
            roomThemeId,
            customBgUrl
          });
          const room = roomManager.getRoom(targetRoomId);
          io.to(targetRoomId).emit('room:settings_updated', result);
          if (result.auditMessage) {
            io.to(targetRoomId).emit('room:chat_message', result.auditMessage);
          }
          if (room && typeof superAdminSeatEnabled === 'boolean') {
            io.to(targetRoomId).emit('room:seats_updated', { seats: room.seats });
          }
          io.emit('rooms:updated', { reason: 'settings_updated', roomId: targetRoomId });
          if (typeof ack === 'function') ack({ ok: true, ...result });
        } catch (err) {
          if (typeof ack === 'function') ack({ ok: false, error: err.message });
        }
      }
    );

    socket.on('room:assign_admin', ({ roomId, ownerId, targetUserId, makeAdmin }, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        if (targetRoomId && !socket.rooms.has(targetRoomId)) {
          socket.join(targetRoomId);
          currentRoomId = targetRoomId;
        }
        const result = roomManager.assignAdmin(targetRoomId, ownerId || currentUserId, targetUserId, makeAdmin);
        io.to(targetRoomId).emit('room:admins_updated', result);
        if (typeof ack === 'function') ack({ ok: true, ...result });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on('room:kick_user', ({ roomId, actorId, targetUserId, hours }, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        const result = roomManager.kickViewer(targetRoomId, actorId || currentUserId, targetUserId, hours);
        const room = roomManager.getRoom(targetRoomId);
        io.to(`user:${targetUserId}`).emit('room:kicked', result);
        if (room) io.to(targetRoomId).emit('room:seats_updated', { seats: room.seats });
        if (typeof ack === 'function') ack({ ok: true, ...result });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on('room:mod_mute', ({ roomId, actorId, targetUserId, muted }, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        const seat = roomManager.muteSeatByModerator(targetRoomId, actorId || currentUserId, targetUserId, muted);
        const room = roomManager.getRoom(targetRoomId);
        io.to(targetRoomId).emit('room:seats_updated', { seats: room.seats });
        if (typeof ack === 'function') ack({ ok: true, seat });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    // Live Chat & Private Messaging (protected by Safety Filter)
    socket.on('room:chat', ({ roomId, userId, text, clientMsgId }, ack) => {
      try {
        const safety = checkContentSafety({ text });
        if (!safety.safe) {
          throw new Error(safety.reason);
        }
        const targetRoomId = roomId || currentRoomId;
        if (targetRoomId && !socket.rooms.has(targetRoomId)) {
          socket.join(targetRoomId);
          currentRoomId = targetRoomId;
        }
        const msg = roomManager.addChatMessage(targetRoomId, userId || currentUserId, text, 'chat', clientMsgId || null);
        io.to(targetRoomId).emit('room:chat_message', msg);
        if (typeof ack === 'function') ack({ ok: true, message: msg });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    socket.on('dm:send', ({ toUserId, fromUserId, text, type = 'text' }, ack) => {
      try {
        if (inboxService && authService) {
          const result = inboxService.sendMessage(
            { fromUserId: fromUserId || currentUserId, toUserId, type, text },
            authService
          );
          io.to(`user:${toUserId}`).emit('dm:received', result.message);
          io.to(`user:${result.message.fromUserId}`).emit('dm:received', result.message);
          if (typeof ack === 'function') ack({ ok: true, ...result });
          return;
        }
        const safety = checkContentSafety({ text });
        if (!safety.safe) {
          if (typeof ack === 'function') ack({ ok: false, error: safety.reason });
          return;
        }
        const dm = {
          fromUserId: fromUserId || currentUserId,
          toUserId,
          text: String(text || '').slice(0, 500),
          timestamp: Date.now()
        };
        io.to(`user:${toUserId}`).emit('dm:received', dm);
        io.to(`user:${dm.fromUserId}`).emit('dm:received', dm);
        if (typeof ack === 'function') ack({ ok: true, dm });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    // Gifting & Lucky Gift in real-time (supports bulk quantity + Send-to-All-on-Mic)
    socket.on('room:send_gift', ({ roomId, senderId, recipientId, recipientIds, giftId, quantity }, ack) => {
      try {
        const targetRoomId = roomId || currentRoomId;
        const tx = monetizationService.sendGift({
          senderId: senderId || currentUserId,
          recipientId,
          recipientIds,
          giftId,
          quantity
        });
        roomManager.unlockViewerByGift(targetRoomId, tx.senderId);
        tx.roomId = targetRoomId;
        tx.topContributors = roomManager.recordGiftContribution(targetRoomId, tx.senderId, tx.spentCoins);
        io.to(targetRoomId).emit('room:gift', tx);
        io.to(`user:${tx.senderId}`).emit('room:preview_unlocked', {
          roomId: targetRoomId,
          userId: tx.senderId,
          reason: 'gift_sent'
        });
        if (typeof ack === 'function') ack({ ok: true, transaction: tx });
      } catch (err) {
        if (typeof ack === 'function') ack({ ok: false, error: err.message });
      }
    });

    // Tap-to-Like Floating Hearts & Hello Yo Live Mic Seat Emoji Reactions
    socket.on('room:like_heart', ({ roomId, userId, count }, ack) => {
      const targetRoomId = roomId || currentRoomId;
      if (targetRoomId) {
        io.to(targetRoomId).emit('room:like_heart_burst', {
          roomId: targetRoomId,
          userId: userId || currentUserId,
          count: Math.max(1, Math.min(10, Number(count || 1)))
        });
      }
      if (typeof ack === 'function') ack({ ok: true });
    });

    socket.on('room:seat_emoji', ({ roomId, userId, seatIndex, emoji, emojiId, label, displayName }, ack) => {
      const targetRoomId = roomId || currentRoomId;
      if (targetRoomId && (emoji || emojiId)) {
        const sender = authService?.getUserById(userId || currentUserId);
        io.to(targetRoomId).emit('room:seat_emoji_burst', {
          roomId: targetRoomId,
          userId: userId || currentUserId,
          displayName: displayName || sender?.displayName || 'Guest',
          seatIndex: typeof seatIndex === 'number' ? seatIndex : -1,
          emoji: String(emoji || '✨').slice(0, 260),
          emojiId: String(emojiId || '').slice(0, 260),
          label: String(label || '').slice(0, 48)
        });
      }
      if (typeof ack === 'function') ack({ ok: true });
    });

    socket.on('disconnect', () => {
      let offlineUserId = null;
      if (authService) {
        const offline = authService.markSocketOffline(socket.id);
        if (offline && !offline.isOnline) {
          offlineUserId = offline.userId;
          io.emit('users:presence', { userId: offline.userId, isOnline: false });
        }
      }
      const targetUserId = currentUserId || offlineUserId;
      if (targetUserId) {
        const leftRoomId = currentRoomId || 'all';
        clearPendingLeave(leftRoomId, targetUserId);
        const timer = setTimeout(() => {
          pendingDisconnectTimers.delete(`${leftRoomId}::${targetUserId}`);
          if (authService && authService.isUserOnline(targetUserId)) return;
          const touched = roomManager.leaveAllRooms(targetUserId);
          for (const room of touched) {
            io.to(room.id).emit('room:viewer_left', { userId: targetUserId });
            io.to(room.id).emit('room:seats_updated', { seats: room.seats });
            io.emit('rooms:updated', { reason: 'presence_changed', roomId: room.id });
          }
        }, 90000);
        if (typeof timer.unref === 'function') timer.unref();
        pendingDisconnectTimers.set(`${leftRoomId}::${targetUserId}`, timer);
      }
    });
  });
}

module.exports = { attachSocketHandlers };
