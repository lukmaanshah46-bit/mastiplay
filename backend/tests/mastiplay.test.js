const test = require('node:test');
const assert = require('node:assert/strict');
const { io: Client } = require('socket.io-client');
const { createMastiPlayApp } = require('../src/server');

async function startServer(options = {}) {
  const instance = createMastiPlayApp(options);
  await new Promise((resolve) => instance.server.listen(0, '127.0.0.1', resolve));
  const { port } = instance.server.address();
  return { ...instance, baseUrl: `http://127.0.0.1:${port}` };
}

test('Auth supports Facebook, Gmail, and Mobile OTP flows', () => {
  const { services } = createMastiPlayApp();
  const otpReq = services.authService.requestMobileOtp('+919876543210');
  assert.equal(otpReq.phone, '+919876543210');
  assert.match(otpReq.devOtp, /^[0-9]{6}$/);

  const otpLogin = services.authService.verifyMobileOtp('+919876543210', otpReq.devOtp, 'Lukman');
  assert.equal(otpLogin.user.provider, 'mobile_otp');
  assert.equal(otpLogin.user.coins, 999000000000);

  const fb = services.authService.loginOAuth('facebook', { token: 'fb_tok_1', displayName: 'Ayaan' });
  assert.equal(fb.user.provider, 'facebook');

  const gm = services.authService.loginOAuth('gmail', { token: 'gm_tok_1', email: 'zara@gmail.com' });
  assert.equal(gm.user.provider, 'gmail');
});

test('SyncEngine handles play, pause, seek, drift tolerance, and 720p-144p ABR ladder', () => {
  const { services } = createMastiPlayApp();
  const { syncEngine } = services;
  const media = syncEngine.createInitialMediaState({ durationMs: 300000 });

  const played = syncEngine.applyAction(media, { action: 'play', positionMs: 10000, nowMs: 100000 });
  assert.equal(played.isPlaying, true);
  assert.equal(syncEngine.computeLivePositionMs(media, 102500), 12500);

  const seeked = syncEngine.applyAction(media, { action: 'seek', positionMs: 45000, nowMs: 103000 });
  assert.equal(seeked.positionMs, 45000);

  const paused = syncEngine.applyAction(media, { action: 'pause', nowMs: 105000 });
  assert.equal(paused.isPlaying, false);
  assert.equal(paused.positionMs, 47000);

  const drift = syncEngine.evaluateDrift(media, 45000, 105000);
  assert.equal(drift.needsSeekCorrection, true);

  assert.equal(syncEngine.recommendQuality({ bandwidthKbps: 3500, rttMs: 40 }).label, '720p');
  assert.equal(syncEngine.recommendQuality({ bandwidthKbps: 160, rttMs: 300 }).label, '144p');
});

test('Room enforces max 20 guest seats (plus Owner & SuperAdmin VIP seats) and 3-minute free preview unlock', () => {
  const { services } = createMastiPlayApp({ rng: () => 0.99 });
  const { authService, roomManager, monetizationService } = services;
  const roomId = 'room_bollywood_live';

  // Occupy remaining 20 guest seats (seat 0 is owner, seat 1 is VIP Super Admin)
  const viewers = [];
  for (let i = 1; i <= 21; i++) {
    const { user } = authService.loginOAuth('gmail', {
      providerId: `v_${i}`,
      displayName: `Viewer ${i}`
    });
    viewers.push(user);
    roomManager.joinRoom(roomId, user.id, 1000);
  }

  for (let i = 0; i < 20; i++) {
    const seat = roomManager.takeSeat(roomId, viewers[i].id);
    assert.equal(seat.seatIndex, i + 2);
  }

  assert.throws(() => roomManager.takeSeat(roomId, viewers[20].id), /maximum 20 guest seats/);

  // Super Admin limit = 4, Normal Admin limit = 30
  for (let i = 0; i < 4; i++) {
    roomManager.assignRole(roomId, 'user_host_riya', viewers[i].id, 'super_admin');
  }
  assert.throws(() => roomManager.assignRole(roomId, 'user_host_riya', viewers[4].id, 'super_admin'), /Maximum 4 Super Admins/);
  roomManager.assignRole(roomId, 'user_host_riya', viewers[4].id, 'admin');
  assert.throws(() => roomManager.updateRoomSettings(roomId, viewers[4].id, { title: 'Blocked' }), /Only room owner or Super Admin/);
  const updated = roomManager.updateRoomSettings(roomId, viewers[0].id, { title: 'Super Admin Title', activeSeatCount: 15, stageStyle: 'couple' });
  assert.equal(updated.title, 'Super Admin Title');
  assert.equal(updated.activeSeatCount, 15);

  // Before 180s -> still in free preview
  const before = roomManager.getPreviewStatus(roomId, viewers[0].id, 1000 + 120 * 1000);
  assert.equal(before.requiresUnlock, false);
  assert.equal(before.remainingSeconds, 60);

  // After 180s -> locked until approval or gift
  const expired = roomManager.getPreviewStatus(roomId, viewers[0].id, 1000 + 185 * 1000);
  assert.equal(expired.requiresUnlock, true);

  // Owner approval unlocks viewer 0
  roomManager.requestOwnerApproval(roomId, viewers[0].id);
  roomManager.approveViewer(roomId, 'user_host_riya', viewers[0].id);
  assert.equal(roomManager.getPreviewStatus(roomId, viewers[0].id, 200000).unlocked, true);

  // Lucky gift unlocks viewer 1 and grants 50x jackpot with rng=0.99
  const tx = monetizationService.sendGift({
    senderId: viewers[1].id,
    recipientId: 'user_host_riya',
    giftId: 'gift_lucky_dice'
  });
  roomManager.unlockViewerByGift(roomId, viewers[1].id);
  assert.equal(tx.luckyMultiplier, 50);
  assert.equal(tx.luckyWinCoins, 5000);
  assert.equal(roomManager.getPreviewStatus(roomId, viewers[1].id, 200000).unlocked, true);
});

test('Global payments (PhonePe, GPay, Cards), themes, DP frames, mini-games, and APK catalog work', () => {
  const { services } = createMastiPlayApp({ rng: () => 0.1 });
  const { authService, monetizationService, miniGamesService, brandingStore, apkCatalogService } = services;
  const { user } = authService.loginOAuth('facebook', { token: 't1', displayName: 'Karan' });

  const order = monetizationService.createPaymentOrder({
    userId: user.id,
    providerId: 'phonepe',
    amount: 100,
    currency: 'INR',
    countryCode: 'IN'
  });
  const confirmed = monetizationService.confirmPaymentOrder(order.orderId);
  assert.equal(confirmed.order.status, 'completed');
  assert.equal(confirmed.user.coins, 999000001000);

  const themeRes = monetizationService.unlockTheme({ userId: user.id, themeId: 'royal_gold' });
  assert.equal(themeRes.user.activeThemeId, 'royal_gold');

  const frameRes = monetizationService.upgradeDpFrame({ userId: user.id, frameId: 'frame_starter_glow' });
  assert.equal(frameRes.level, 2);

  const greedy = miniGamesService.playGreedyRound({
    userId: user.id,
    bets: [{ itemId: 'tomato', amount: 20 }]
  });
  assert.equal(greedy.game, 'greedy_gaming');

  const cricket = miniGamesService.playCricketBall({
    userId: user.id,
    stakeCoins: 20,
    prediction: 'dot'
  });
  assert.equal(cricket.game, 'cricket');

  const brand = brandingStore.updateBranding({ appName: 'MastiPlay Ultra' });
  assert.equal(brand.appName, 'MastiPlay Ultra');

  assert.ok(apkCatalogService.listApks().length >= 3);
});

test('Socket.io real-time media sync, seat audio state, and WebRTC signaling work end-to-end', async () => {
  const { server, baseUrl, services } = await startServer();
  const host = services.authService.getUserById('user_host_riya');
  const guest = services.authService.loginOAuth('gmail', { token: 'g_sock', displayName: 'GuestOne' }).user;

  const clientA = Client(baseUrl, { transports: ['websocket'] });
  const clientB = Client(baseUrl, { transports: ['websocket'] });

  try {
    await Promise.all([
      new Promise((res) => clientA.on('connect', res)),
      new Promise((res) => clientB.on('connect', res))
    ]);

    await new Promise((res) => clientA.emit('room:join', { roomId: 'room_bollywood_live', userId: host.id }, res));
    await new Promise((res) => clientB.emit('room:join', { roomId: 'room_bollywood_live', userId: guest.id }, res));

    const syncReceived = new Promise((res) => clientB.once('media:sync', res));
    clientA.emit('media:action', {
      roomId: 'room_bollywood_live',
      userId: host.id,
      action: 'play',
      positionMs: 12000
    });
    const syncEvent = await syncReceived;
    assert.equal(syncEvent.action, 'play');
    assert.equal(syncEvent.media.positionMs, 12000);

    // WebRTC offer relay
    const offerReceived = new Promise((res) => clientB.once('webrtc:offer', res));
    clientA.emit('webrtc:offer', {
      targetUserId: guest.id,
      roomId: 'room_bollywood_live',
      sdp: { type: 'offer', sdp: 'v=0...' }
    });
    const offer = await offerReceived;
    assert.equal(offer.fromUserId, host.id);
    assert.equal(offer.sdp.type, 'offer');

    // Seat audio state (mic mute + voice changer) without affecting media
    await new Promise((res) =>
      clientB.emit('seat:take', { roomId: 'room_bollywood_live', userId: guest.id }, res)
    );
    const audioUpdated = new Promise((res) => clientA.once('seat:audio_updated', res));
    clientB.emit('seat:audio_state', {
      roomId: 'room_bollywood_live',
      userId: guest.id,
      isMuted: true,
      voiceChanger: 'robot',
      noiseCancellation: true
    });
    const seatState = await audioUpdated;
    assert.equal(seatState.isMuted, true);
    assert.equal(seatState.voiceChanger, 'robot');
  } finally {
    clientA.disconnect();
    clientB.disconnect();
    await new Promise((res) => server.close(res));
  }
});

test('Social follow/friends graph, 3-msg follower limit, unlimited friends, media DMs & safety filter work', () => {
  const { services } = createMastiPlayApp();
  const { authService, inboxService } = services;
  const alice = authService.loginOAuth('gmail', { providerId: 'alice1', displayName: 'Alice' }).user;
  const bob = authService.loginOAuth('gmail', { providerId: 'bob1', displayName: 'Bob' }).user;

  // Alice follows Bob (one-way follower/following, not mutual friends yet)
  let summary = authService.followUser(alice.id, bob.id);
  assert.equal(summary.following.length, 1);
  assert.equal(summary.friends.length, 0);
  assert.equal(authService.areFriends(alice.id, bob.id), false);

  // One-way follower/non-friend allowed up to 3 messages max
  for (let i = 1; i <= 3; i++) {
    const r = inboxService.sendMessage({ fromUserId: alice.id, toUserId: bob.id, text: `Hi ${i}` }, authService);
    assert.equal(r.remaining, 3 - i);
  }
  assert.throws(
    () => inboxService.sendMessage({ fromUserId: alice.id, toUserId: bob.id, text: '4th msg' }, authService),
    /limit \(3\/3\) reached/
  );

  // Bob follows Alice back -> now mutual Friends -> unlimited messages + screenshot/audio allowed!
  authService.followUser(bob.id, alice.id);
  assert.equal(authService.areFriends(alice.id, bob.id), true);
  const friendMsg = inboxService.sendMessage(
    { fromUserId: alice.id, toUserId: bob.id, type: 'screenshot', mediaBase64: 'ZmFrZQ==', text: 'Check this!' },
    authService
  );
  assert.equal(friendMsg.isFriend, true);
  assert.equal(friendMsg.limit, null);

  // Vulgar text & high skin-ratio DP are blocked by safety filter
  assert.throws(
    () => inboxService.sendMessage({ fromUserId: alice.id, toUserId: bob.id, text: 'send nudes please' }, authService),
    /Safety Filter/
  );
  assert.throws(
    () => authService.updateUserProfile(alice.id, { displayName: 'CleanName', skinRatio: 0.85 }),
    /DP\/Photo Filter/
  );
});

test('Live online presence marks active socket users LIVE and offline on disconnect', async () => {
  const { server, baseUrl, services } = await startServer();
  const c1 = Client(baseUrl, { transports: ['websocket'] });
  try {
    const u1 = services.authService.loginOAuth('gmail', { providerId: 'live_u1', displayName: 'Zoya' }).user;
    await new Promise((res) => c1.once('connect', res));
    await new Promise((res) => c1.emit('user:online', { userId: u1.id }, res));
    assert.equal(services.authService.isUserOnline(u1.id), true);

    const list = services.authService.listAllUsersWithPresence();
    const zoya = list.find((u) => u.id === u1.id);
    assert.equal(zoya.liveBadge, 'LIVE');

    c1.disconnect();
    await new Promise((res) => setTimeout(res, 60));
    assert.equal(services.authService.isUserOnline(u1.id), false);
  } finally {
    c1.disconnect();
    await new Promise((res) => server.close(res));
  }
});

test('AI Assistant Framework supports privacy redaction, modular modes, tasks, intents & clarification', async () => {
  const { server, baseUrl, services } = await startServer();
  try {
    const u1 = services.authService.loginOAuth('gmail', { providerId: 'ai_u1', displayName: 'Ayan' }).user;

    // 1. Privacy masking & task persistence
    const taskRes = await fetch(`${baseUrl}/api/assistant/tasks`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        userId: u1.id,
        title: 'Call 9876543210 about tonight 9pm room test',
        dueAtLabel: '9:00 PM',
        priority: 'high'
      })
    }).then((r) => r.json());
    assert.equal(taskRes.task.title.includes('9876543210'), false);
    assert.equal(taskRes.task.title.includes('[REDACTED-PHONE]'), true);

    // 2. Modularity (compact vs comprehensive) + Gift/Entry query
    const giftCompact = await fetch(`${baseUrl}/api/assistant/query`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ userId: u1.id, query: 'show royal gift and car entry info', mode: 'compact' })
    }).then((r) => r.json());
    assert.equal(giftCompact.ok, true);
    assert.equal(giftCompact.mode, 'compact');
    assert.equal(giftCompact.intent, 'gift_entry_guide');
    assert.equal(giftCompact.sections.length, 0);

    const roomFull = await fetch(`${baseUrl}/api/assistant/query`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ userId: u1.id, query: 'find live rooms', mode: 'comprehensive' })
    }).then((r) => r.json());
    assert.equal(roomFull.ok, true);
    assert.equal(roomFull.intent, 'room_lookup');
    assert.equal(roomFull.sections.length > 0, true);
    assert.equal(roomFull.actions.some((a) => a.type === 'join_room'), true);

    // 3. Clarification fallback on ambiguous launch ask & safety block
    const clarify = await fetch(`${baseUrl}/api/assistant/query`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        userId: u1.id,
        query: 'launch app',
        permittedApps: [{ label: 'WhatsApp', packageName: 'com.whatsapp' }]
      })
    }).then((r) => r.json());
    assert.equal(clarify.needsClarification, true);
    assert.equal(clarify.actions.some((a) => a.type === 'launch_app'), true);

    const blocked = await fetch(`${baseUrl}/api/assistant/query`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ userId: u1.id, query: 'search porn video' })
    });
    assert.equal(blocked.status, 403);
  } finally {
    await new Promise((res) => server.close(res));
  }
});

test('Separate Online Movies Search & Live TV Mode (Free + VIP) endpoints work cleanly', async () => {
  const { server, baseUrl } = await startServer();
  try {
    const movRes = await fetch(`${baseUrl}/api/videos/movies/search?q=classic`).then((r) => r.json());
    assert.equal(movRes.query, 'classic');
    assert.equal(Array.isArray(movRes.movies), true);
    assert.equal(movRes.movies.some((m) => m.type === 'youtube'), true);
    assert.equal(movRes.movies.some((m) => m.type === 'mp4'), true);

    const movHindi = await fetch(`${baseUrl}/api/videos/movies/search?q=action&lang=Hindi`).then((r) => r.json());
    assert.equal(movHindi.language, 'Hindi');
    assert.equal(movHindi.movies[0].language, 'Hindi');

    const tvMusic = await fetch(`${baseUrl}/api/videos/livetv?category=music`).then((r) => r.json());
    assert.equal(Array.isArray(tvMusic.channels), true);
    assert.equal(tvMusic.channels.some((c) => c.name.includes('9XM')), true);

    const tvVip = await fetch(`${baseUrl}/api/videos/livetv?category=vip`).then((r) => r.json());
    assert.equal(tvVip.channels.some((c) => c.accessTier === 'vip'), true);
  } finally {
    await new Promise((res) => server.close(res));
  }
});

test('Real-time User Portal: multi-device sync, numeric Masti ID lookup, shared canonical room & invite', async () => {
  const { server, baseUrl } = await startServer();
  const s1 = Client(baseUrl);
  const s2 = Client(baseUrl);
  try {
    // Two different devices that both fell back to generic usr_local_otp get distinct persistent IDs
    const syncA = await fetch(`${baseUrl}/api/users/sync`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ id: 'usr_local_otp', deviceId: 'dev_vivo_v50', displayName: 'Lukman Vivo' })
    }).then((r) => r.json());
    const syncB = await fetch(`${baseUrl}/api/users/sync`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ id: 'usr_local_otp', deviceId: 'dev_realme_1', displayName: 'Zaid Realme' })
    }).then((r) => r.json());

    assert.equal(syncA.ok, true);
    assert.equal(syncB.ok, true);
    assert.notEqual(syncA.user.id, syncB.user.id);
    assert.ok(syncB.personalRoom.id.startsWith('room_u_'));

    // Connect both users over Socket.IO and verify live presence + shared room join + invite
    const onlineA = await new Promise((resolve) => s1.emit('user:online', { userId: syncA.user.id }, resolve));
    const onlineB = await new Promise((resolve) => s2.emit('user:online', { userId: syncB.user.id }, resolve));
    assert.equal(onlineA.ok, true);
    assert.equal(onlineB.ok, true);

    // Search User B by numeric digits of their Masti ID (without MP- prefix)
    const digitsB = syncB.user.mastiId.replace('MP-', '');
    const searchRes = await fetch(`${baseUrl}/api/users/search?q=${digitsB}&viewerId=${syncA.user.id}`).then((r) => r.json());
    assert.equal(searchRes.users.some((u) => u.id === syncB.user.id && u.isOnline === true), true);

    const devSum = await fetch(`${baseUrl}/api/devices/summary`).then((r) => r.json());
    assert.equal(devSum.realDevices >= 2, true);
    assert.equal(devSum.devices.some((d) => d.deviceId === 'dev_realme_1' && d.accountCount === 1), true);

    // Web Admin Control Panel HTML + live custom Theme / DP Frame / Gift publishing
    const adminHtml = await fetch(`${baseUrl}/admin`).then((r) => r.text());
    assert.equal(adminHtml.includes('MastiPlay Web Admin Panel'), true);

    const thRes = await fetch(`${baseUrl}/api/admin/themes`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-owner-pin': 'MASTI-OWNER-786' },
      body: JSON.stringify({ name: 'Laptop Custom Neon', primaryHex: '#00E5FF', accentHex: '#FFD54F', priceCoins: 0 })
    }).then((r) => r.json());
    assert.equal(thRes.ok, true);

    const cfgAfter = await fetch(`${baseUrl}/api/config`).then((r) => r.json());
    assert.equal(cfgAfter.themes.some((t) => t.name === 'Laptop Custom Neon'), true);
    assert.equal(cfgAfter.themes.some((t) => t.id === 'city_skyline_lights' && t.wallpaperUrl.startsWith('https://')), true);
    assert.equal(cfgAfter.themes.some((t) => t.id === 'starry_sky_galaxy' && t.wallpaperUrl.startsWith('https://')), true);
    assert.equal(cfgAfter.themes.some((t) => t.id === 'mystic_forest_nature' && t.wallpaperUrl.startsWith('https://')), true);

    const gfRes = await fetch(`${baseUrl}/api/admin/gifts`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-owner-pin': 'MASTI-OWNER-786' },
      body: JSON.stringify({ name: '2027 Admin Crown', coinCost: 777, isLucky: true, icon: 'crown' })
    }).then((r) => r.json());
    assert.equal(gfRes.ok, true);

    const catAfter = await fetch(`${baseUrl}/api/monetization/catalog`).then((r) => r.json());
    assert.equal(catAfter.gifts.some((g) => g.name === '2027 Admin Crown'), true);

    // User A sends real-time portal invite to User B
    const invitePromise = new Promise((resolve) => s2.once('portal:room_invite', resolve));
    const invAck = await new Promise((resolve) =>
      s1.emit('portal:invite_to_room', { targetUserId: syncB.user.id, roomId: syncA.personalRoom.id }, resolve)
    );
    assert.equal(invAck.ok, true);
    assert.equal(invAck.deliveredOnline, true);
    const receivedInvite = await invitePromise;
    assert.equal(receivedInvite.roomId, syncA.personalRoom.id);

    // Both users join User A's canonical room and communicate
    await new Promise((resolve) => s1.emit('room:join', { roomId: syncA.personalRoom.id, userId: syncA.user.id }, resolve));
    const joinB = await new Promise((resolve) =>
      s2.emit('room:join', { roomId: syncA.personalRoom.id, userId: syncB.user.id }, resolve)
    );
    assert.equal(joinB.ok, true);
    assert.equal(joinB.room.viewerCount, 2);
  } finally {
    s1.disconnect();
    s2.disconnect();
    await new Promise((res) => server.close(res));
  }
});

test('PersistenceStore retains registered users & rooms across server restarts and OTA has anti-cache headers', async () => {
  const fs = require('fs');
  const os = require('os');
  const path = require('path');
  const tmpFile = path.join(os.tmpdir(), `mastiplay-test-${Date.now()}.json`);

  const app1 = await startServer({ persistencePath: tmpFile });
  let savedUser;
  try {
    const res = await fetch(`${app1.baseUrl}/api/users/sync`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ deviceId: 'dev_persist_1', displayName: 'Realme Persistent' })
    }).then((r) => r.json());
    savedUser = res.user;
    // Force immediate flush for deterministic test
    app1.services.roomManager._notifyChange();
    await new Promise((r) => setTimeout(r, 350));

    const updResp = await fetch(`${app1.baseUrl}/api/app-update?currentVersionCode=6019&abi=armeabi-v7a`);
    assert.match(updResp.headers.get('cache-control') || '', /no-store/);
    const updJson = await updResp.json();
    assert.equal(updJson.latestVersionName, '1.0.45');
    assert.equal(updJson.updateAvailable, true);
    assert.ok(updJson.apkDownloadUrl.includes('ver=1.0.45'));

    // Cross-ABI build (e.g. arm32 6047 installed on arm64 device) must NOT loop
    const crossAbiResp = await fetch(`${app1.baseUrl}/api/app-update?currentVersionCode=6047&abi=arm64-v8a`);
    const crossAbiJson = await crossAbiResp.json();
    assert.equal(crossAbiJson.updateAvailable, false);

    // Oversized base64 DP is stored as compact /api/users/:id/avatar URL to protect voice socket latency
    const bigB64 = 'A'.repeat(24000);
    const profRes = await fetch(`${app1.baseUrl}/api/users/${savedUser.id}/profile`, {
      method: 'PUT',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        displayName: 'Updated Voice Safe',
        avatarUrl: `data:image/jpeg;base64,${bigB64}`
      })
    }).then((r) => r.json());
    assert.equal(profRes.user.displayName, 'Updated Voice Safe');
    assert.ok(profRes.user.avatarUrl.includes(`/api/users/${savedUser.id}/avatar`));
    const avResp = await fetch(profRes.user.avatarUrl);
    assert.equal(avResp.status, 200);
    assert.match(avResp.headers.get('content-type') || '', /image\/jpeg/);
  } finally {
    await new Promise((res) => app1.server.close(res));
  }

  // Restart fresh instance with same persistencePath
  const app2 = await startServer({ persistencePath: tmpFile });
  try {
    const live = await fetch(`${app2.baseUrl}/api/users/live`).then((r) => r.json());
    assert.equal(live.users.some((u) => u.id === savedUser.id && u.mastiId === savedUser.mastiId), true);
  } finally {
    await new Promise((res) => app2.server.close(res));
    try { fs.unlinkSync(tmpFile); } catch (_) {}
  }
});

test('Pro Gifting supports multipliers, Send-to-All-on-Mic, Top Contributors leaderboard & Entry/MicRing config', async () => {
  const { server, baseUrl, services } = await startServer();
  const s1 = Client(baseUrl);
  try {
    const cfg = await fetch(`${baseUrl}/api/config`).then((r) => r.json());
    assert.equal(Array.isArray(cfg.entryEffects), true);
    assert.equal(cfg.entryEffects.some((e) => e.id === 'entry_dragon_gold'), true);
    assert.equal(Array.isArray(cfg.micRings), true);
    assert.equal(cfg.micRings.some((r) => r.id === 'ring_golden_throne'), true);

    const sender = services.authService.loginOAuth('gmail', { token: 'tk_gift_sender', email: 'sender@test.com', displayName: 'BossGift' }).user;
    sender.coins = 50000;
    const hostA = services.authService.loginOAuth('gmail', { token: 'tk_host_a', email: 'hosta@test.com', displayName: 'HostA' }).user;
    const guestB = services.authService.loginOAuth('gmail', { token: 'tk_guest_b', email: 'guestb@test.com', displayName: 'GuestB' }).user;

    await new Promise((res) => s1.on('connect', res));
    await new Promise((res) => s1.emit('room:join', { roomId: 'room_cricket_lounge', userId: sender.id }, res));

    const giftAck = await new Promise((res) =>
      s1.emit(
        'room:send_gift',
        {
          roomId: 'room_cricket_lounge',
          senderId: sender.id,
          recipientIds: [hostA.id, guestB.id],
          giftId: 'gift_chai',
          quantity: 10
        },
        res
      )
    );
    assert.equal(giftAck.ok, true, giftAck.error || 'giftAck failed');
    assert.equal(giftAck.transaction.quantity, 10);
    assert.equal(giftAck.transaction.spentCoins, 100); // 5 * 10 * 2 recipients
    assert.equal(hostA.earnedCoins, 30); // 60% of 50 per target
    assert.equal(guestB.earnedCoins, 30);
    assert.equal(giftAck.transaction.topContributors[0].userId, sender.id);
    assert.equal(giftAck.transaction.topContributors[0].totalCoins, 100);

    // Verify new Gaming Algorithms (Teen Patti, Dragon Tiger, Lucky 777)
    const tp = await fetch(`${baseUrl}/api/games/teenpatti/play`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ userId: sender.id, stakeCoins: 20 })
    }).then((r) => r.json());
    assert.equal(tp.game, 'teen_patti');
    assert.equal(tp.cards.length, 3);

    const dt = await fetch(`${baseUrl}/api/games/dragon-tiger/play`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ userId: sender.id, stakeCoins: 20, side: 'dragon' })
    }).then((r) => r.json());
    assert.equal(dt.game, 'dragon_tiger');
    assert.equal(['dragon', 'tiger', 'tie'].includes(dt.winner), true);

    const l7 = await fetch(`${baseUrl}/api/games/lucky777/play`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ userId: sender.id, stakeCoins: 20 })
    }).then((r) => r.json());
    assert.equal(l7.game, 'lucky_777');
    assert.equal(l7.reels.length, 3);
  } finally {
    s1.disconnect();
    await new Promise((res) => server.close(res));
  }
});

test('Multi-user room visibility, seat move, Host SuperAdmin roles, DM live event & friend online notifications work', async () => {
  const { server, baseUrl, services } = await startServer();
  const sHost = Client(baseUrl);
  const sGuest = Client(baseUrl);
  try {
    const host = services.authService.loginOAuth('gmail', { token: 'tk_h1', email: 'host1@test.com', displayName: 'HostOne' }).user;
    const guest = services.authService.loginOAuth('gmail', { token: 'tk_g1', email: 'guest1@test.com', displayName: 'GuestOne' }).user;
    services.authService.followUser(host.id, guest.id);
    services.authService.followUser(guest.id, host.id);

    const room = services.roomManager.ensureUserPersonalRoom(host, { title: 'Friends Party' });

    await new Promise((res) => sHost.on('connect', res));
    await new Promise((res) => sGuest.on('connect', res));

    await new Promise((res) => sHost.emit('user:online', { userId: host.id }, res));
    const friendAlertPromise = new Promise((resolve) => sHost.once('friend:online_notice', resolve));
    await new Promise((res) => sGuest.emit('user:online', { userId: guest.id }, res));
    const friendAlert = await friendAlertPromise;
    assert.equal(friendAlert.userId, guest.id);
    assert.equal(friendAlert.event, 'online');

    await new Promise((res) => sHost.emit('room:join', { roomId: room.id, userId: host.id }, res));
    const joinG = await new Promise((res) => sGuest.emit('room:join', { roomId: room.id, userId: guest.id }, res));
    assert.equal(joinG.room.viewerCount, 2);

    // Guest takes Seat 2 then moves to Seat 4 cleanly
    const seat2 = await new Promise((res) => sGuest.emit('seat:take', { roomId: room.id, userId: guest.id, seatIndex: 2 }, res));
    assert.equal(seat2.ok, true);
    assert.equal(seat2.seat.seatIndex, 2);
    const seat4 = await new Promise((res) => sGuest.emit('seat:take', { roomId: room.id, userId: guest.id, seatIndex: 4 }, res));
    assert.equal(seat4.ok, true);
    assert.equal(seat4.seat.seatIndex, 4);
    assert.equal(seat4.seats[2].userId, null);

    // Host promotes Guest to Super Admin and emits role update + chat notification, and Guest moves to Seat 1
    const roleEventPromise = new Promise((resolve) => sGuest.once('room:roles_updated', resolve));
    const roleChatPromise = new Promise((resolve) => sGuest.once('room:chat_message', resolve));
    const roleAck = await new Promise((res) =>
      sHost.emit('room:assign_role', { roomId: room.id, ownerId: host.id, targetUserId: guest.id, role: 'super_admin' }, res)
    );
    assert.equal(roleAck.ok, true);
    const roleEvt = await roleEventPromise;
    assert.equal(roleEvt.superAdmins.includes(guest.id), true);
    assert.ok(roleEvt.noticeText.includes('Super Admin'));
    const roleChat = await roleChatPromise;
    assert.equal(roleChat.type, 'system');
    assert.ok(roleChat.text.includes('Super Admin'));

    const moveToVip = await new Promise((res) => sGuest.emit('seat:take', { roomId: room.id, userId: guest.id, seatIndex: 1 }, res));
    assert.equal(moveToVip.ok, true);
    assert.equal(moveToVip.seat.seatIndex, 1);

    // Mutual friend sends live DM and guest receives dm:received + persists in inbox
    const dmPromise = new Promise((resolve) => sGuest.once('dm:received', resolve));
    const dmAck = await new Promise((res) =>
      sHost.emit('dm:send', { fromUserId: host.id, toUserId: guest.id, text: 'Hello dost!' }, res)
    );
    assert.equal(dmAck.ok, true);
    const dmEvt = await dmPromise;
    assert.equal(dmEvt.text, 'Hello dost!');
  } finally {
    sHost.disconnect();
    sGuest.disconnect();
    await new Promise((res) => server.close(res));
  }
});

test('SuperAdmin-only seat 1 access, toggle ON/OFF, and custom GIF theme sync to joining viewers', async () => {
  const { server, baseUrl, services } = await startServer();
  const sHost = Client(baseUrl);
  const sViewer = Client(baseUrl);
  try {
    const host = services.authService.loginOAuth('gmail', { token: 'tk_h2', email: 'host2@test.com', displayName: 'OwnerTwo' }).user;
    const adminUser = services.authService.loginOAuth('gmail', { token: 'tk_a2', email: 'admin2@test.com', displayName: 'NormalAdmin' }).user;
    const superUser = services.authService.loginOAuth('gmail', { token: 'tk_s2', email: 'super2@test.com', displayName: 'SuperVIP' }).user;
    const lateViewer = services.authService.loginOAuth('gmail', { token: 'tk_v2', email: 'viewer2@test.com', displayName: 'LateViewer' }).user;

    const room = services.roomManager.ensureUserPersonalRoom(host, { title: 'GIF VIP Room' });
    services.roomManager.joinRoom(room.id, adminUser.id);
    services.roomManager.joinRoom(room.id, superUser.id);
    services.roomManager.assignRole(room.id, host.id, adminUser.id, 'admin');
    services.roomManager.assignRole(room.id, host.id, superUser.id, 'super_admin');

    // Seat 0 only for owner; Seat 1 only for super_admin (not normal admin!)
    assert.throws(() => services.roomManager.takeSeat(room.id, superUser.id, 0), /reserved exclusively for Room Owner/);
    assert.throws(() => services.roomManager.takeSeat(room.id, adminUser.id, 1), /reserved exclusively for Super Admins/);
    const vipSeat = services.roomManager.takeSeat(room.id, superUser.id, 1);
    assert.equal(vipSeat.seatIndex, 1);

    await new Promise((res) => sHost.on('connect', res));
    await new Promise((res) => sViewer.on('connect', res));
    await new Promise((res) => sHost.emit('room:join', { roomId: room.id, userId: host.id }, res));

    // Host sets looping custom GIF background and turns Super Admin VIP seat OFF
    const gifData = 'data:image/gif;base64,R0lGODlhAQABAIAAAAUEBAAAACwAAAAAAQABAAACAkQBADs=';
    const settingsAck = await new Promise((res) =>
      sHost.emit(
        'room:update_settings',
        {
          roomId: room.id,
          actorId: host.id,
          customBgUrl: gifData,
          roomThemeId: 'custom_gif_party',
          superAdminSeatEnabled: false
        },
        res
      )
    );
    assert.equal(settingsAck.ok, true);
    assert.equal(settingsAck.customBgUrl, gifData);
    assert.equal(settingsAck.superAdminSeatEnabled, false);

    // Super Admin was vacated from Seat 1 and cannot retake it while OFF
    assert.equal(services.roomManager.getRoom(room.id).seats[1].userId, null);
    assert.throws(() => services.roomManager.takeSeat(room.id, superUser.id, 1), /currently turned off/);

    // Late viewer joins and receives synced custom GIF background & superAdminSeatEnabled flag
    const joinRes = await new Promise((res) => sViewer.emit('room:join', { roomId: room.id, userId: lateViewer.id }, res));
    assert.equal(joinRes.ok, true);
    assert.equal(joinRes.room.customBgUrl, gifData);
    assert.equal(joinRes.room.roomThemeId, 'custom_gif_party');
    assert.equal(joinRes.room.superAdminSeatEnabled, false);
  } finally {
    sHost.disconnect();
    sViewer.disconnect();
    await new Promise((res) => server.close(res));
  }
});

test('Base64 DP profile updates pass safety check and sync live to room seats & visitors', async () => {
  const { server, baseUrl, services } = await startServer();
  const sHost = Client(baseUrl);
  const sWatcher = Client(baseUrl);
  try {
    const host = services.authService.loginOAuth('gmail', { token: 'tk_dp1', email: 'dp1@test.com', displayName: 'DpHost' }).user;
    const watcher = services.authService.loginOAuth('gmail', { token: 'tk_dp2', email: 'dp2@test.com', displayName: 'DpWatch' }).user;
    const room = services.roomManager.ensureUserPersonalRoom(host, { title: 'DP Sync Room' });

    await new Promise((res) => sHost.on('connect', res));
    await new Promise((res) => sWatcher.on('connect', res));
    await new Promise((res) => sHost.emit('room:join', { roomId: room.id, userId: host.id }, res));
    await new Promise((res) => sWatcher.emit('room:join', { roomId: room.id, userId: watcher.id }, res));

    // Even if base64 happens to contain '/sex/' or '/xxx/', it must NOT fail text regex safety
    const base64Dp = 'data:image/jpeg;base64,/9j/sex/xxx/4AAQSkZJRg==';
    const seatUpdatePromise = new Promise((resolve) => sWatcher.once('room:seats_updated', resolve));
    const profRes = await fetch(`${baseUrl}/api/users/${host.id}/profile`, {
      method: 'PUT',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ displayName: 'DpHostNew', avatarUrl: base64Dp })
    }).then((r) => r.json());
    assert.equal(profRes.user.avatarUrl, base64Dp);

    const seatEvt = await seatUpdatePromise;
    assert.equal(seatEvt.seats[0].avatarUrl, base64Dp);
    assert.equal(seatEvt.seats[0].displayName, 'DpHostNew');
  } finally {
    sHost.disconnect();
    sWatcher.disconnect();
    await new Promise((res) => server.close(res));
  }
});

test('Room chat preserves clientMsgId to stop duplicates and Admin theme changes emit audit notice', async () => {
  const { server, baseUrl, services } = await startServer();
  const sHost = Client(baseUrl);
  const sAdmin = Client(baseUrl);
  try {
    const host = services.authService.loginOAuth('gmail', { token: 'tk_th1', email: 'th1@test.com', displayName: 'ThemeOwner' }).user;
    const admin = services.authService.loginOAuth('gmail', { token: 'tk_th2', email: 'th2@test.com', displayName: 'ThemeAdmin' }).user;
    const room = services.roomManager.ensureUserPersonalRoom(host, { title: 'Audit Room' });
    services.roomManager.joinRoom(room.id, admin.id);
    services.roomManager.assignRole(room.id, host.id, admin.id, 'admin');

    await new Promise((res) => sHost.on('connect', res));
    await new Promise((res) => sAdmin.on('connect', res));
    await new Promise((res) => sHost.emit('room:join', { roomId: room.id, userId: host.id }, res));
    await new Promise((res) => sAdmin.emit('room:join', { roomId: room.id, userId: admin.id }, res));

    // Chat preserves clientMsgId
    const chatEchoPromise = new Promise((resolve) => sHost.once('room:chat_message', resolve));
    const chatAck = await new Promise((res) =>
      sAdmin.emit('room:chat', { roomId: room.id, userId: admin.id, text: 'Hi once', clientMsgId: 'cid_unique_1' }, res)
    );
    assert.equal(chatAck.ok, true);
    const echoed = await chatEchoPromise;
    assert.equal(echoed.clientMsgId, 'cid_unique_1');

    // Admin updates room theme and everyone receives auditText + system chat log
    const auditChatPromise = new Promise((resolve) => sHost.once('room:chat_message', resolve));
    const updAck = await new Promise((res) =>
      sAdmin.emit(
        'room:update_settings',
        { roomId: room.id, actorId: admin.id, roomThemeId: 'neon_metro_city', customBgUrl: '' },
        res
      )
    );
    assert.equal(updAck.ok, true);
    assert.equal(updAck.updatedByRole, 'Admin');
    assert.ok(updAck.auditText.includes('ThemeAdmin'));
    const auditMsg = await auditChatPromise;
    assert.equal(auditMsg.type, 'system');
    assert.ok(auditMsg.text.includes('ThemeAdmin'));

    // Admin/SuperAdmin persists when leaving and re-entering the room (and across snapshot/exportState)
    services.roomManager.leaveRoom(room.id, admin.id);
    const rejoined = services.roomManager.joinRoom(room.id, admin.id);
    assert.equal(rejoined.admins.includes(admin.id), true);
    const exported = services.roomManager.exportState();
    const matchExport = exported.find((r) => r.id === room.id);
    assert.equal(matchExport.admins.includes(admin.id), true);

    // Owner can also assign & restore persisted Admin/SuperAdmin roles via REST
    const restAssign = await fetch(`${baseUrl}/api/rooms/${room.id}/assign-role`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ownerId: host.id, targetUserId: admin.id, role: 'super_admin' })
    }).then((r) => r.json());
    assert.equal(restAssign.ok, true);
    assert.equal(restAssign.superAdmins.includes(admin.id), true);

    // Simulate server memory wipe then restore via /sync-roles
    const liveRoomObj = services.roomManager.getRoom(room.id);
    liveRoomObj.superAdmins.clear();
    liveRoomObj.admins.clear();
    const syncRoles = await fetch(`${baseUrl}/api/rooms/${room.id}/sync-roles`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ownerId: host.id, superAdmins: [admin.id], admins: [] })
    }).then((r) => r.json());
    assert.equal(syncRoles.ok, true);
    assert.equal(syncRoles.superAdmins.includes(admin.id), true);
  } finally {
    sHost.disconnect();
    sAdmin.disconnect();
    await new Promise((res) => server.close(res));
  }
});

test('Room stays live after owner leaves with seated guest, and 7-day trial / level / Owner Live DP rules enforce cleanly', async () => {
  const { server, services } = await startServer();
  try {
    const host = services.authService.upsertSyncedUser({
      id: 'usr_room_host_persist',
      mastiId: 'MP-701100',
      displayName: 'HostPersist'
    });
    const guest = services.authService.upsertSyncedUser({
      id: 'usr_room_guest_persist',
      mastiId: 'MP-701200',
      displayName: 'GuestPersist'
    });

    // New user enjoys 7-day free trial for GIF themes and Live DP
    const freshEnt = services.authService.getFeatureEntitlements(guest);
    assert.equal(freshEnt.isNewUserTrialActive, true);
    assert.equal(freshEnt.trialDaysLeft, 7);
    assert.equal(freshEnt.canUseGifTheme, true);
    assert.equal(freshEnt.canUseLiveDp, true);

    // After 7 days, Level 1 user loses GIF Theme & Live DP until Recharge Level 5 / Level 10 or Owner Live DP grant
    guest.createdAt = Date.now() - 8 * 24 * 60 * 60 * 1000;
    guest.rechargeLevel = 1;
    const expiredEnt = services.authService.getFeatureEntitlements(guest);
    assert.equal(expiredEnt.isNewUserTrialActive, false);
    assert.equal(expiredEnt.canUseGifTheme, false);
    assert.equal(expiredEnt.canUseLiveDp, false);
    assert.throws(
      () => services.authService.updateUserProfile(guest.id, { avatarUrl: 'data:image/gif;base64,R0lGODlhAQABAAAAACw=' }),
      /Owner Grant or Recharge Level 10/
    );

    // Owner manually grants Live DP to guest
    services.authService.grantLiveDpByMastiId({ targetMastiId: guest.mastiId, granted: true });
    const grantedUser = services.authService.updateUserProfile(guest.id, {
      avatarUrl: 'data:image/gif;base64,R0lGODlhAQABAAAAACw='
    });
    assert.equal(grantedUser.grantedLiveDp, true);

    // Recharge to Level 5 unlocks GIF Background Theme for room
    guest.rechargeLevel = 5;
    assert.equal(services.authService.getFeatureEntitlements(guest).canUseGifTheme, true);

    // Room stays open and listed as live when Owner leaves while guest remains seated
    const room = services.roomManager.ensureUserPersonalRoom(host);
    services.roomManager.joinRoom(room.id, guest.id);
    services.roomManager.takeSeat(room.id, guest.id, 3);
    services.roomManager.leaveRoom(room.id, host.id);

  const liveRoom = services.roomManager.listRooms().find((r) => r.id === room.id);
  assert.ok(liveRoom);
  assert.equal(liveRoom.occupiedSeats, 1);
  assert.equal(liveRoom.isLive, true);
  assert.equal(services.roomManager.getRoom(room.id).seats[3].userId, guest.id);
} finally {
  await new Promise((res) => server.close(res));
}
});

test('Delta lite room snapshot, REST seat fallback & socket same-room reconnect preserve seat cleanly', async () => {
  const { server, baseUrl, services } = await startServer();
  const s1 = Client(baseUrl);
  try {
    const u = services.authService.upsertSyncedUser({
      id: 'usr_realme_persist',
      mastiId: 'MP-778899',
      displayName: 'RealmeUser'
    });
    const host = services.authService.upsertSyncedUser({
      id: 'usr_host_delta',
      mastiId: 'MP-778800',
      displayName: 'HostDelta'
    });
    const room = services.roomManager.ensureUserPersonalRoom(host);

    await new Promise((res) => s1.on('connect', res));
    await new Promise((res) => s1.emit('room:join', { roomId: room.id, userId: u.id }, res));

    // REST fallback seat take succeeds and moves user cleanly
    const restRes = await fetch(`${baseUrl}/api/rooms/${room.id}/seats/take`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ userId: u.id, seatIndex: 4 })
    });
    assert.equal(restRes.status, 200);
    const restBody = await restRes.json();
    assert.equal(restBody.ok, true);
    assert.equal(restBody.seat.seatIndex, 4);

    // Same-room reconnect (e.g. Realme 1 background resume) preserves seat 4
    const rejoin = await new Promise((res) => s1.emit('room:join', { roomId: room.id, userId: u.id }, res));
    assert.equal(rejoin.ok, true);
    assert.equal(rejoin.room.seats[4].userId, u.id);

    // Lite delta poll returns unchanged:true when syncVersion matches
    const v = rejoin.room.syncVersion;
    const liteRes = await fetch(`${baseUrl}/api/rooms/${room.id}?lite=1&sinceVersion=${v}`);
    const liteBody = await liteRes.json();
    assert.equal(liteBody.room.unchanged, true);
    assert.equal(liteBody.room.syncVersion, v);

    // MastiStore catalog purchase & admin dynamic item creation
    const adminAddRes = await fetch(`${baseUrl}/api/admin/store/items`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-owner-pin': 'MASTI-OWNER-786' },
      body: JSON.stringify({ category: 'entry', id: 'entry_custom_ferrari', name: 'Ferrari Blaze', priceCoins: 200 })
    });
    assert.equal(adminAddRes.status, 201);
    const buyRes = await fetch(`${baseUrl}/api/store/purchase`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ userId: u.id, category: 'entry', itemId: 'entry_custom_ferrari' })
    });
    const buyJson = await buyRes.json();
    assert.equal(buyJson.ok, true);
    assert.equal(buyJson.user.activeEntryId, 'entry_custom_ferrari');
  } finally {
    s1.disconnect();
    await new Promise((res) => server.close(res));
  }
});

test('Play Store compliance: Privacy Policy, Web Deletion page & API account deletion work cleanly', async () => {
  const { server, baseUrl, services } = await startServer();
  try {
    const policyRes = await fetch(`${baseUrl}/privacy-policy`);
    assert.equal(policyRes.status, 200);
    const policyHtml = await policyRes.text();
    assert.match(policyHtml, /MastiPlay Privacy Policy/);

    const delPageRes = await fetch(`${baseUrl}/account-delete`);
    assert.equal(delPageRes.status, 200);
    const delHtml = await delPageRes.text();
    assert.match(delHtml, /Delete Your MastiPlay Account/);

    const created = services.authService.upsertSyncedUser({
      id: 'usr_play_compliance',
      mastiId: 'MP-990011',
      displayName: 'PlayTester',
      deviceId: 'dev_play_compliance',
      provider: 'gmail'
    });
    services.roomManager.ensureUserPersonalRoom(created);
    assert.ok(services.authService.getUserById(created.id));
    assert.ok(services.roomManager.getRoom(services.roomManager.personalRoomIdForUser(created.id)));

    const delApiRes = await fetch(`${baseUrl}/api/users/delete-account`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ userId: created.mastiId })
    });
    const delJson = await delApiRes.json();
    assert.equal(delApiRes.status, 200);
    assert.equal(delJson.ok, true);
    assert.equal(services.authService.getUserById(created.id), null);
    assert.equal(services.roomManager.getRoom(services.roomManager.personalRoomIdForUser(created.id)), null);
  } finally {
    await new Promise((res) => server.close(res));
  }
});

test('Cloud Voice Relay broadcasts ADPCM audio frames to other room users without echo', async () => {
  const { server, baseUrl, services } = await startServer();
  const s1 = Client(baseUrl);
  const s2 = Client(baseUrl);
  try {
    const u1 = services.authService.upsertSyncedUser({ id: 'usr_voice_1', mastiId: 'MP-551101', displayName: 'VivoV50' });
    const u2 = services.authService.upsertSyncedUser({ id: 'usr_voice_2', mastiId: 'MP-551102', displayName: 'Realme1' });
    const room = services.roomManager.ensureUserPersonalRoom(u1);

    await Promise.all([
      new Promise((res) => s1.on('connect', res)),
      new Promise((res) => s2.on('connect', res))
    ]);
    await new Promise((res) => s1.emit('room:join', { roomId: room.id, userId: u1.id }, res));
    await new Promise((res) => s2.emit('room:join', { roomId: room.id, userId: u2.id }, res));

    let s1GotEcho = false;
    s1.on('voice:relay_frame', () => {
      s1GotEcho = true;
    });
    const recvPromise = new Promise((resolve) => {
      s2.once('voice:relay_frame', (payload) => resolve(payload));
    });
    s1.emit('voice:relay_frame', { roomId: room.id, userId: u1.id, seq: 1, codec: 'adpcm16k', data: 'AQIDBA==' });
    const received = await recvPromise;
    assert.equal(received.fromUserId, u1.id);
    assert.equal(received.data, 'AQIDBA==');
    await new Promise((r) => setTimeout(r, 60));
    assert.equal(s1GotEcho, false);

    // Distinct devices using quick Gmail placeholder get separate IDs and track seat deviceId
    const g1 = services.authService.loginOAuth('gmail', {
      email: 'player@gmail.com',
      displayName: 'Vivo V50',
      deviceId: 'and_vivo_11112222'
    });
    const g2 = services.authService.loginOAuth('gmail', {
      email: 'player@gmail.com',
      displayName: 'Realme 1',
      deviceId: 'and_realme_33334444'
    });
    assert.notEqual(g1.user.id, g2.user.id);
    assert.notEqual(g1.user.mastiId, g2.user.mastiId);
    const sRes = services.roomManager.takeSeat(room.id, g1.user.id, 2);
    assert.equal(sRes.deviceId, 'and_vivo_11112222');

    // Moving seats and re-joining room must NEVER duplicate owner onto Seat 0 or change Masti ID
    const ownerIdBefore = u1.mastiId;
    services.roomManager.takeSeat(room.id, u1.id, 3);
    assert.equal(room.seats[0].userId, null);
    assert.equal(room.seats[3].userId, u1.id);
    services.roomManager.joinRoom(room.id, u1.id);
    assert.equal(room.seats[0].userId, null);
    assert.equal(room.seats.filter((s) => s.userId === u1.id).length, 1);
    assert.equal(room.seats[3].mastiId, ownerIdBefore);

    // Distinct phone numbers on OTP get distinct permanent IDs, max 4 accounts (1 Gmail, 1 FB, 2 OTP)
    const devX = 'and_test_99887766';
    services.authService.loginOAuth('gmail', { email: 'u@gmail.com', deviceId: devX });
    assert.throws(() => services.authService.loginOAuth('gmail', { email: 'u2@gmail.com', deviceId: devX }), /Maximum 1 Gmail/);
    services.authService.loginOAuth('facebook', { email: 'u@fb.com', deviceId: devX });
    services.authService.requestMobileOtp('+919111111111');
    const otp1 = services.authService.verifyMobileOtp('+919111111111', '123456', 'P1', devX);
    services.authService.requestMobileOtp('+919222222222');
    const otp2 = services.authService.verifyMobileOtp('+919222222222', '123456', 'P2', devX);
    assert.notEqual(otp1.user.mastiId, otp2.user.mastiId);
    services.authService.requestMobileOtp('+919333333333');
    assert.throws(() => services.authService.verifyMobileOtp('+919333333333', '123456', 'P3', devX), /Maximum 4 IDs/);

    // Same OTP phone re-login returns exact same permanent ID
    services.authService.requestMobileOtp('+919111111111');
    const otp1Again = services.authService.verifyMobileOtp('+919111111111', '123456', 'P1', devX);
    assert.equal(otp1Again.user.id, otp1.user.id);
    assert.equal(otp1Again.user.mastiId, otp1.user.mastiId);

    // Voice relay telemetry tracks frames cleanly
    const statsRes = await fetch(`${baseUrl}/api/rooms/${room.id}/voice-stats`).then((r) => r.json());
    assert.equal(statsRes.ok, true);
    assert.ok(statsRes.voiceRelayStats.totalFrames >= 1);

    // Playing audio track preserves mediaType: 'audio' instead of launching video player
    const audioAck = await new Promise((res) =>
      s1.emit(
        'media:action',
        {
          roomId: room.id,
          userId: u1.id,
          action: 'play',
          mediaUrl: 'https://audio-ssl.itunes.apple.com/test/song.m4a',
          mediaType: 'audio',
          title: 'Smooth Hindi Hit'
        },
        res
      )
    );
    assert.equal(audioAck.ok, true);
    assert.equal(audioAck.media.mediaType, 'audio');
    assert.equal(audioAck.media.mediaUrl, 'https://audio-ssl.itunes.apple.com/test/song.m4a');
    assert.equal(audioAck.media.title, 'Smooth Hindi Hit');

    // Moderator can drop a user off seat & kick for 24h; leaveAllRooms removes offline seats cleanly
    services.roomManager.takeSeat(room.id, u2.id, 4);
    assert.equal(room.seats[4].userId, u2.id);
    const dropAck = await new Promise((res) =>
      s1.emit('seat:leave', { roomId: room.id, targetUserId: u2.id, actorId: u1.id }, res)
    );
    assert.equal(dropAck.ok, true);
    assert.equal(room.seats[4].userId, null);

    const kick24 = services.roomManager.kickViewer(room.id, u1.id, u2.id, 24);
    assert.equal(kick24.hours, 24);
    services.roomManager.unblockViewer(room.id, u1.id, u2.id);
    services.roomManager.joinRoom(room.id, u2.id);
    services.roomManager.takeSeat(room.id, u2.id, 5);
    const cleaned = services.roomManager.leaveAllRooms(u2.id);
    assert.equal(cleaned.length >= 1, true);
    assert.equal(room.seats[5].userId, null);

    // Audience listener (not seated on any mic seat) still receives voice frames even via user:online only
    const audUser = services.authService.upsertSyncedUser({ id: 'usr_aud_listen', mastiId: 'MP-AUD01', displayName: 'Audience' });
    services.roomManager.joinRoom(room.id, audUser.id);
    const sAud = Client(baseUrl);
    await new Promise((res) => sAud.on('connect', res));
    await new Promise((res) => sAud.emit('user:online', { userId: audUser.id, displayName: 'Audience' }, res));
    const audGotVoice = new Promise((resolve) => sAud.once('voice:relay_frame', resolve));
    s1.emit('voice:relay_frame', { roomId: room.id, userId: u1.id, seq: 99, codec: 'adpcm16k', data: 'AUDTESTFRAME' });
    const audFrame = await audGotVoice;
    assert.equal(audFrame.data, 'AUDTESTFRAME');
    assert.equal(audFrame.fromUserId, u1.id);
    sAud.disconnect();
  } finally {
    s1.disconnect();
    s2.disconnect();
    await new Promise((res) => server.close(res));
  }
});

test('Low-network voice tuning disables frame compression and replays recent frames on quick reconnect', async () => {
  const { server, io, baseUrl, services } = await startServer();
  assert.equal(io.opts.perMessageDeflate, false);
  assert.equal(io.opts.httpCompression, false);
  assert.equal(io.opts.pingTimeout, 60000);
  assert.equal(io.opts.pingInterval, 20000);
  assert.equal(io.opts.connectTimeout, 25000);

  const speaker = Client(baseUrl);
  const listener = Client(baseUrl);
  let normClient;
  try {
    const u1 = services.authService.upsertSyncedUser({ id: 'usr_low_spk', mastiId: 'MP-LOW01', displayName: 'Speaker' });
    const u2 = services.authService.upsertSyncedUser({ id: 'usr_low_lst', mastiId: 'MP-LOW02', displayName: 'Listener' });
    const room = services.roomManager.ensureUserPersonalRoom(u1);

    await Promise.all([
      new Promise((res) => speaker.on('connect', res)),
      new Promise((res) => listener.on('connect', res))
    ]);
    await new Promise((res) => speaker.emit('room:join', { roomId: room.id, userId: u1.id }, res));

    speaker.emit('voice:relay_frame', { roomId: room.id, userId: u1.id, seq: 77, codec: 'adpcm16k', data: 'REPLAYTESTFRAME' });
    for (let i = 0; i < 20; i += 1) {
      const stats = await fetch(`${baseUrl}/api/rooms/${room.id}/voice-stats`).then((r) => r.json());
      if (stats?.voiceRelayStats?.totalFrames >= 1) break;
      await new Promise((r) => setTimeout(r, 15));
    }

    const replayedPromise = new Promise((resolve) => listener.once('voice:relay_frame', resolve));
    await new Promise((res) => listener.emit('room:join', { roomId: room.id, userId: u2.id }, res));
    const replayed = await replayedPromise;
    assert.equal(replayed.data, 'REPLAYTESTFRAME');
    assert.equal(replayed.seq, 77);

    // Normal users are blocked from media:action and screen:share_start; assigned Admin succeeds
    const deniedMedia = await new Promise((res) =>
      listener.emit('media:action', { roomId: room.id, userId: u2.id, action: 'play', mediaUrl: 'https://example.com/a.mp3', mediaType: 'audio' }, res)
    );
    assert.equal(deniedMedia.ok, false);
    assert.match(deniedMedia.error, /Host, Admin, or Super Admin/);

    const deniedShare = await new Promise((res) =>
      listener.emit('screen:share_start', { roomId: room.id, userId: u2.id }, res)
    );
    assert.equal(deniedShare.ok, false);

    services.roomManager.assignRole(room.id, u1.id, u2.id, 'admin');
    const adminMedia = await new Promise((res) =>
      listener.emit('media:action', { roomId: room.id, userId: u2.id, action: 'play', mediaUrl: 'https://example.com/a.mp3', mediaType: 'audio' }, res)
    );
    assert.equal(adminMedia.ok, true);

    // Moderator-only seat:lock + locked seat block
    const denyLock = await new Promise((res) =>
      listener.emit('seat:lock', { roomId: room.id, actorId: u2.id, seatIndex: 4, isLocked: true }, res)
    );
    assert.equal(denyLock.ok, true); // u2 was promoted to admin above
    const u3 = services.authService.upsertSyncedUser({ id: 'usr_low_norm', mastiId: 'MP-LOW03', displayName: 'NormalUser' });
    normClient = Client(baseUrl);
    await new Promise((res) => normClient.on('connect', res));
    const denyNormLock = await new Promise((res) =>
      normClient.emit('seat:lock', { roomId: room.id, actorId: u3.id, seatIndex: 5, isLocked: true }, res)
    );
    assert.equal(denyNormLock.ok, false);
    const denySitLocked = await new Promise((res) =>
      normClient.emit('seat:take', { roomId: room.id, userId: u3.id, seatIndex: 4 }, res)
    );
    assert.equal(denySitLocked.ok, false);
    assert.match(denySitLocked.error, /locked/i);

    // Room notice >= 1000 characters + fonts + emojis
    const longNotice = `${'👑✨🎵 Welcome to MastiPlay VIP Party Room! '.repeat(30)}🔥🥳`;
    assert.ok(longNotice.length >= 1100);
    const noticeAck = await new Promise((res) =>
      speaker.emit('room:update_notice', { roomId: room.id, actorId: u1.id, notice: longNotice, noticeFont: 'royal_serif' }, res)
    );
    assert.equal(noticeAck.ok, true);
    assert.equal(noticeAck.noticeFont, 'royal_serif');
    assert.equal(noticeAck.notice.length, longNotice.trim().length);
    const snap = services.roomManager.getRoomSnapshot(room.id, u3.id);
    assert.equal(snap.notice, longNotice.trim());

    // Live Remote Config GET + POST
    const rcBefore = await fetch(`${baseUrl}/api/remote-config`).then((r) => r.json());
    assert.equal(rcBefore.ok, true);
    assert.equal(rcBefore.config.voice.plcMaxFrames, 10);
    const rcAfter = await fetch(`${baseUrl}/api/remote-config`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ voice: { plcMaxFrames: 12 }, ui: { holoEmojiScale: 1.4 } })
    }).then((r) => r.json());
    assert.equal(rcAfter.config.voice.plcMaxFrames, 12);
    assert.equal(rcAfter.config.ui.holoEmojiScale, 1.4);

    // Carrom & Ludo server settlement
    const boardRes = await fetch(`${baseUrl}/api/games/board/play`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ userId: u1.id, roomId: room.id, gameId: 'carrom', stakeCoins: 20, won: true })
    }).then((r) => r.json());
    assert.equal(boardRes.game, 'carrom');
    assert.equal(boardRes.won, true);
    assert.ok(boardRes.payout > 20);

    // 2-Player Room Carrom socket join + aim/shot + auto-audio expiry guard
    const cJoin1 = await new Promise((res) =>
      speaker.emit('carrom:join', { roomId: room.id, userId: u1.id, displayName: 'King1', preferredRole: 'white' }, res)
    );
    const cJoin2 = await new Promise((res) =>
      listener.emit('carrom:join', { roomId: room.id, userId: u2.id, displayName: 'King2', preferredRole: 'black' }, res)
    );
    assert.equal(cJoin1.ok, true);
    assert.equal(cJoin2.carrom.hostUserId, u1.id);
    assert.equal(cJoin2.carrom.guestUserId, u2.id);

    const shotPromise = new Promise((resolve) => listener.once('carrom:shot', resolve));
    speaker.emit('carrom:shot', { roomId: room.id, userId: u1.id, byRole: 'white', strikerX: 0.5, strikerY: 0.825, vx: 0.02, vy: -0.09 });
    const shotData = await shotPromise;
    assert.equal(shotData.byRole, 'white');
    assert.ok(shotData.vy < 0);

    const audioStopAck = await new Promise((res) =>
      speaker.emit('media:action', { roomId: room.id, userId: u1.id, action: 'play', mediaUrl: 'https://example.com/song.mp3', mediaType: 'audio', durationMs: 25 }, res)
    );
    assert.equal(audioStopAck.ok, true);
    await new Promise((r) => setTimeout(r, 40));
    const roomAfterAudio = services.roomManager.getRoomSnapshot(room.id, u2.id);
    assert.equal(roomAfterAudio.media.isPlaying, false);
    assert.equal(roomAfterAudio.media.mediaUrl, '');

    // Server-side Game Matchmaking: Invite -> Join -> Auto-Start Playing + Ludo 2P Dice/Move Sync
    const invAck = await new Promise((res) =>
      speaker.emit('game:invite', { roomId: room.id, gameId: 'ludo', fromUserId: u1.id, targetUserId: u2.id }, res)
    );
    assert.equal(invAck.ok, true);
    assert.equal(invAck.lobby.phase, 'waiting');

    const startedPromise = new Promise((resolve) => speaker.once('game:match_started', resolve));
    const j2Ack = await new Promise((res) =>
      listener.emit('game:join', { roomId: room.id, gameId: 'ludo', userId: u2.id, displayName: 'King2', autoReady: true }, res)
    );
    const started = await startedPromise;
    assert.equal(j2Ack.ok, true);
    assert.equal(started.lobby.phase, 'playing');

    const rollPromise = new Promise((resolve) => listener.once('ludo:roll', resolve));
    speaker.emit('ludo:roll', { roomId: room.id, userId: u1.id, byRole: 'p1', dice: 6, rolling: false });
    const rolledData = await rollPromise;
    assert.equal(rolledData.dice, 6);
    assert.equal(rolledData.byRole, 'p1');

    const lobbyHttp = await fetch(`${baseUrl}/api/rooms/${room.id}/game-lobby`).then((r) => r.json());
    assert.equal(lobbyHttp.ok, true);
    assert.equal(lobbyHttp.gameLobbies.ludo.p1Dice, 6);

    // 10-minute fractional kick duration accepted cleanly
    const kickAck = await new Promise((res) =>
      speaker.emit('room:kick_user', { roomId: room.id, actorId: u1.id, targetUserId: u2.id, hours: 0.167 }, res)
    );
    assert.equal(kickAck.ok, true);

    // Avatar PNG fallback never 404s
    const avResp = await fetch(`${baseUrl}/api/users/${encodeURIComponent(u1.id)}/avatar`);
    assert.equal(avResp.status, 200);
    assert.match(avResp.headers.get('content-type') || '', /image\/png/);

    // Romantic & Couple themes exist as free branding presets
    const brandCfg = await fetch(`${baseUrl}/api/config`).then((r) => r.json());
    assert.equal(brandCfg.themes.some((t) => t.id === 'romantic_rose_hearts' && t.isPaid === false && t.priceCoins === 0), true);
    assert.equal(brandCfg.themes.some((t) => t.id === 'couple_velvet_love' && t.isPaid === false && t.priceCoins === 0), true);
    assert.equal(brandCfg.entryEffects.some((e) => e.id === 'entry_iron_mech_flight' && e.priceCoins === 0), true);

    // Live TV categories: Hindi Music, Punjabi, Sports, Discovery & Dual Audio
    const [tvAll, tvPunj, tvSports, tvDisc, tvDual] = await Promise.all([
      fetch(`${baseUrl}/api/videos/livetv`).then((r) => r.json()),
      fetch(`${baseUrl}/api/videos/livetv?category=Punjabi`).then((r) => r.json()),
      fetch(`${baseUrl}/api/videos/livetv?category=Sports`).then((r) => r.json()),
      fetch(`${baseUrl}/api/videos/livetv?category=Discovery`).then((r) => r.json()),
      fetch(`${baseUrl}/api/videos/livetv?category=${encodeURIComponent('Dual Audio')}`).then((r) => r.json()),
    ]);
    assert.ok(tvAll.channels.some((c) => c.id === 'tv_9xm'));
    assert.ok(tvPunj.channels.some((c) => c.category === 'Punjabi'));
    assert.ok(tvSports.channels.some((c) => c.id === 'tv_dd_sports'));
    assert.ok(tvDisc.channels.some((c) => c.category === 'Discovery'));
    assert.ok(tvDual.channels.every((c) => c.dualAudio === true) && tvDual.channels.length >= 4);

    // Server-driven dynamic animated emojis catalog (loads without app updates!)
    const emJson = await fetch(`${baseUrl}/api/emojis`).then((r) => r.json());
    assert.equal(emJson.ok, true);
    assert.ok(emJson.count >= 4);
    assert.ok(emJson.emojis.some((e) => e.id === 'srv_cry_tears' && e.fullUrl.endsWith('/emojis/cry_tears.webp')));
    const webpRes = await fetch(`${baseUrl.replace(/\/api$/, '')}/emojis/cry_tears.webp`);
    assert.equal(webpRes.status, 200);
    const webpBytes = await webpRes.arrayBuffer();
    assert.ok(webpBytes.byteLength > 10000);

    // Socket room:seat_emoji must preserve long SRV: animated emoji codes cleanly without truncating at 12 chars
    const seatEmPromise = new Promise((resolve) => listener.once('room:seat_emoji_burst', resolve));
    const seatEmAck = await new Promise((res) =>
      speaker.emit('room:seat_emoji', {
        roomId: room.id,
        userId: u1.id,
        seatIndex: 0,
        emoji: 'SRV:srv_teasing_monkey',
        emojiId: 'SRV:srv_teasing_monkey',
        label: 'Naughty Monkey'
      }, res)
    );
    assert.equal(seatEmAck.ok, true);
    const seatEmBurst = await seatEmPromise;
    assert.equal(seatEmBurst.emoji, 'SRV:srv_teasing_monkey');
    assert.equal(seatEmBurst.emojiId, 'SRV:srv_teasing_monkey');

    // HLS proxy enforces maxHeight cap (never > 720p) & rejects private SSRF hosts
    const ssrfResp = await fetch(`${baseUrl}/api/videos/hls-proxy?url=${encodeURIComponent('http://127.0.0.1:4000/secret.m3u8')}`);
    assert.equal(ssrfResp.status, 403);
    await ssrfResp.text();
  } finally {
    normClient?.disconnect();
    speaker.disconnect();
    listener.disconnect();
    server.closeAllConnections?.();
    await new Promise((res) => server.close(res));
  }
});
