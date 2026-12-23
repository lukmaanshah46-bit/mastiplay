const http = require('http');
const path = require('path');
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

  const server = http.createServer(app);
  const io = new Server(server, {
    cors: { origin: '*', methods: ['GET', 'POST', 'PUT'] },
    maxHttpBufferSize: 8 * 1024 * 1024,
    pingTimeout: 45000,
    pingInterval: 15000,
    connectTimeout: 20000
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
