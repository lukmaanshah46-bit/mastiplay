const http = require('http');
const express = require('express');
const cors = require('cors');
const { Server } = require('socket.io');

const { BrandingStore } = require('./config/branding');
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
    cors: { origin: '*', methods: ['GET', 'POST', 'PUT'] }
  });

  const brandingStore = new BrandingStore();
  const authService = new AuthService();
  const syncEngine = new SyncEngine({ driftToleranceMs: options.driftToleranceMs || 650 });
  const roomManager = new RoomManager(syncEngine, authService);
  const monetizationService = new MonetizationService(authService, { rng: options.rng });
  const miniGamesService = new MiniGamesService(authService, { rng: options.rng });
  const apkCatalogService = new ApkCatalogService();
  const inboxService = new InboxService();
  const assistantService = new AssistantService();
  const videoCatalogService = new VideoCatalogService();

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
