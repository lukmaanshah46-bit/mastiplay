const http = require('http');
const path = require('path');
const zlib = require('zlib');
const express = require('express');
const cors = require('cors');
const { Server } = require('socket.io');

const { BrandingStore } = require('./config/branding');
const { PersistenceStore } = require('./services/persistenceStore');
const { AuthService } = require('./services/authService');
const { SyncEngine } = require('./services/syncEngine');
const { RoomManager } = require('./services/roomManager');
const { MonetizationService } = require('./services/monetizationService');
const { MiniGamesService } = require('./services/miniGamesService');
const { ApkCatalogService } = require('./services/apkCatalogService');
const { InboxService } = require('./services/inboxService');
const { AssistantService } = require('./services/assistantService');
const { VideoCatalogService } = require('./services/videoCatalogService');
const { createApiRouter } = require('./routes/api');
const { attachSocketHandlers } = require('./socket/socketHandler');

function createMastiPlayApp(options = {}) {
  const app = express();
  app.use(cors());
  app.use(express.json({ limit: '6mb' }));
  // Serve dynamic transparent animated emojis & future server stickers with zero-APK-update caching
  app.use('/emojis', express.static(path.resolve(__dirname, '../public/emojis'), { maxAge: '7d' }));
  // Lightweight gzip compression for JSON API responses to cut mobile data consumption cleanly
  app.use('/api', (req, res, next) => {
    const ae = String(req.headers['accept-encoding'] || '');
    if (!ae.includes('gzip') || req.path.includes('/app-update/apk') || req.path.includes('/download')) {
      return next();
    }
    const origJson = res.json.bind(res);
    res.json = (body) => {
      const payload = Buffer.from(JSON.stringify(body));
      if (payload.length < 512) {
        return origJson(body);
      }
      return zlib.gzip(payload, (err, compressed) => {
        if (err || res.headersSent) return origJson(body);
        res.setHeader('Content-Type', 'application/json; charset=utf-8');
        res.setHeader('Content-Encoding', 'gzip');
        res.setHeader('Vary', 'Accept-Encoding');
        res.send(compressed);
      });
    };
    next();
  });

  const server = http.createServer(app);
  const io = new Server(server, {
    cors: { origin: '*', methods: ['GET', 'POST', 'PUT'] },
    maxHttpBufferSize: 8 * 1024 * 1024,
    // Low-network voice tuning: disable per-message zlib deflate overhead on 324B ADPCM frames
    // and tolerate 2G/3G cellular handoffs without dropping the real-time voice socket.
    perMessageDeflate: false,
    httpCompression: false,
    pingTimeout: 60000,
    pingInterval: 20000,
    connectTimeout: 25000
  });

  const brandingStore = new BrandingStore();
  const isTestEnv = process.env.NODE_ENV === 'test' || process.argv.some((a) => a.includes('.test.js'));
  const defaultStorePath = path.resolve(__dirname, '../../data/mastiplay-store.json');
  const storePath =
    options.persistencePath !== undefined
      ? options.persistencePath
      : options.disablePersistence || isTestEnv
        ? null
        : defaultStorePath;
  const persistence = new PersistenceStore(storePath);

  const authService = new AuthService();
  const syncEngine = new SyncEngine({ driftToleranceMs: options.driftToleranceMs || 650 });
  const roomManager = new RoomManager(syncEngine, authService);
  const monetizationService = new MonetizationService(authService, { rng: options.rng, brandingStore });
  const miniGamesService = new MiniGamesService(authService, { rng: options.rng });
  const apkCatalogService = new ApkCatalogService();
  const inboxService = new InboxService();
  const assistantService = new AssistantService();
  const videoCatalogService = new VideoCatalogService();

  const saved = persistence.load();
  if (saved) {
    authService.importState(saved.auth);
    roomManager.importState(saved.rooms);
    inboxService.importState(saved.inbox);
    brandingStore.importState(saved.branding);
    monetizationService.importState(saved.monetization);
  }
  const persistAll = () =>
    persistence.scheduleSave(() => ({
      auth: authService.exportState(),
      rooms: roomManager.exportState(),
      inbox: inboxService.exportState(),
      branding: brandingStore.exportState(),
      monetization: monetizationService.exportState()
    }));
  authService.setOnChange(persistAll);
  roomManager.setOnChange(persistAll);
  inboxService.setOnChange(persistAll);
  brandingStore.setOnChange(persistAll);
  monetizationService.setOnChange(persistAll);

  // Serve Laptop/Web Admin Control Panel at /admin (and / redirect)
  const adminHtmlPath = path.resolve(__dirname, 'public/admin.html');
  app.get('/admin', (req, res) => {
    res.sendFile(adminHtmlPath);
  });
  app.get('/', (req, res) => {
    res.redirect('/admin');
  });

  // Public Google Play Console compliance pages
  app.get('/privacy-policy', (req, res) => {
    res.type('html').send(`<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>MastiPlay Privacy Policy</title>
<style>body{font-family:system-ui,-apple-system,sans-serif;max-width:760px;margin:32px auto;padding:0 18px;background:#0d091a;color:#eef;line-height:1.6}h1,h2{color:#ffd54f}a{color:#00e5ff}</style></head>
<body>
<h1>MastiPlay Privacy Policy</h1>
<p>Effective Date: December 2026</p>
<h2>1. Information We Collect</h2>
<p>MastiPlay collects only the account details you provide (display name, email or phone identifier, gender/date-of-birth, and optional profile image), room activity, virtual coins/store items, and device identifiers needed to keep multi-device sessions synced.</p>
<h2>2. Device Permissions Used</h2>
<ul>
<li><strong>Microphone (RECORD_AUDIO):</strong> Used strictly when you join a live voice seat in a room to transmit your voice via WebRTC.</li>
<li><strong>Media Access (READ_MEDIA_AUDIO / READ_MEDIA_VIDEO):</strong> Used only when you choose local music or video files for watch-party playback in your room.</li>
<li><strong>Notifications (POST_NOTIFICATIONS):</strong> Used for active voice session status and room invites.</li>
</ul>
<h2>3. Safety &amp; Content Moderation</h2>
<p>MastiPlay filters abusive or unsafe text and media uploads, provides room blocking/kick controls, and restricts age-sensitive usage cleanly.</p>
<h2>4. Data Sharing &amp; Deletion</h2>
<p>We do not sell your personal data to third-party advertisers. You may permanently delete your account inside the app (<strong>Me Tab &rarr; Delete My Account</strong>) or online via <a href="/account-delete">/account-delete</a>.</p>
</body></html>`);
  });

  app.get('/account-delete', (req, res) => {
    res.type('html').send(`<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>MastiPlay Account Deletion</title>
<style>body{font-family:system-ui,-apple-system,sans-serif;max-width:640px;margin:32px auto;padding:0 18px;background:#0d091a;color:#eef;line-height:1.6}h1{color:#ff5252}input,button{padding:10px 14px;border-radius:8px;border:1px solid #445;font-size:15px}input{width:100%;box-sizing:border-box;background:#17102c;color:#fff;margin:10px 0}button{background:#ff2e93;color:#fff;border:none;font-weight:bold;cursor:pointer}</style></head>
<body>
<h1>Delete Your MastiPlay Account</h1>
<p>Enter your Masti ID (example: <code>MP-100101</code>) or internal User ID to permanently delete your profile, personal room, and active session.</p>
<form id="delForm">
<input id="uid" name="userId" placeholder="MP-xxxxxx or User ID" required />
<button type="submit">Permanently Delete Account</button>
</form>
<p id="status"></p>
<script>
document.getElementById('delForm').addEventListener('submit', async (e) => {
  e.preventDefault();
  const val = document.getElementById('uid').value.trim();
  const st = document.getElementById('status');
  st.textContent = 'Deleting...';
  const r = await fetch('/api/users/delete-account', {method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({userId:val})});
  const j = await r.json();
  st.textContent = r.ok ? 'Account deleted permanently.' : (j.error || 'Could not delete account');
});
</script>
</body></html>`);
  });

  app.use(
    '/api',
    createApiRouter({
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
    })
  );

  attachSocketHandlers(io, { authService, syncEngine, roomManager, monetizationService, inboxService });

  return {
    app,
    server,
    io,
    services: {
      brandingStore,
      authService,
      syncEngine,
      roomManager,
      monetizationService,
      miniGamesService,
      apkCatalogService,
      inboxService,
      assistantService,
      videoCatalogService
    }
  };
}

if (require.main === module) {
  const port = Number(process.env.PORT || 4000);
  const { server } = createMastiPlayApp();
  server.listen(port, () => {
    console.log(`MastiPlay backend running on http://localhost:${port}`);
  });
}

module.exports = { createMastiPlayApp };
