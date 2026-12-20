# MastiPlay — Complete Architecture, Developer & Handoff Guide

## 1. Project Overview
MastiPlay is a cross-platform social watch-party, multi-seat WebRTC voice room, virtual coin economy, mini-game, and App-in-App APK platform targeting **Android 5.0 (API 21)** through **Android 16/17 (API 37)**.

- **Repository Root**: `C:\Users\lukman\.gemini\antigravity\scratch\mastiplay`
- **Flutter Mobile + Android Native**: `mobile/`
- **Node.js + Express + Socket.io Backend**: `backend/`
- **Deployment / Tunnel Scripts**: `backend/Dockerfile`, `render.yaml`, `tools/cloudflared.exe`

---

## 2. Architecture Diagram & Data Flow

```
+-------------------------------------------------------------------+
|                   Flutter Mobile App (Android)                    |
|  - AuthScreen (Mobile Auto-OTP, User ID+Pass, Gmail, Facebook)    |
|  - HomeShell (5 Tabs: Home, Discover, My Room, Gaming, Me)        |
|  - RoomScreen (2/5/10/15/20 Seats, Chat, YouTube 480p, Screen,    |
|                Phone Video, Gifts, Room Settings, Admin Controls) |
+-------------------------+-----------------------+-----------------+
                          |                       |
           MethodChannel  |                       | HTTP / Socket.io
      com.mastiplay/native_engine                 | (REST + WebRTC)
                          v                       v
+----------------------------------+    +---------------------------+
|     Android Kotlin Layer         |    |   Node.js Backend (:4000) |
|  - MainActivity.kt               |    |  - authService.js         |
|  - MastiAudioEngine.kt (16k DSP) |    |  - roomManager.js         |
|  - MastiVoiceForegroundService.kt|    |  - monetizationService.js |
|  - ApkPluginInstaller.kt         |    |  - syncEngine.js          |
|  - YouTubePlatformViewFactory.kt |    |  - miniGamesService.js    |
|  - LauncherBrandingManager.kt    |    |  - apkCatalogService.js   |
+----------------------------------+    |  - socketHandler.js       |
                                        +---------------------------+
```

---

## 3. Step-by-Step Codebase Map (Where to Customize Everything)

### A. Backend (`backend/`)
1. **Authentication, Roles, Device Limit & Coin Economy** — `backend/src/services/authService.js`
   - Generates unique 6-digit MastiPlay IDs (`MP-XXXXXX`) and `sha256` passwords (`hashPassword`).
   - Enforces **Max 4 Accounts Per Device** (`deviceId` tracking inside `createOrLoginUser`).
   - **3-Role Coin Hierarchy**:
     - `owner` (Master Treasury + Minting + Promotes Sellers + Views Device/User Directory + Password Reset by `MP-...` ID). Master Claim Key: `MASTI-OWNER-786`.
     - `seller` (Distinct `SL-XXXXXX` badge + `sellerCoins` stock): Transfers coins to target User `MP-...` IDs (`transferSellerToUser`).
     - `user` (Receives coins, gifts, plays games).
   - **Levels System**:
     - `rechargeLevel` & `rechargePoints`: Increases on Coin Seller transfers and top-up purchases.
     - `sendingLevel` & `sendingPoints`: Increases on sending gifts in rooms.
     - **CP (Couple Partnership) Level**: `pairCp({ userId, targetMastiId })` links two accounts and levels up on couple gifts (`gift_couple`, `gift_ring`, `gift_heart`) or gifting between partners.

2. **Live Rooms, 20-Seat Layouts, Moderation & Private Lock** — `backend/src/services/roomManager.js`
   - `MAX_SEATS = 20` (presets: `2` Couple Mode, `5`, `10`, `15`, `20`).
   - **Admin Limits**: `MAX_SUPER_ADMINS = 4` (room title, DP, seats, media, lock), `MAX_NORMAL_ADMINS = 30` (mute, kick 1h/2h/3h, block/unblock).
   - **Private Room Lock**: `room.isLocked` + `room.roomPin` checked inside `joinRoom(roomId, userId, nowMs, roomPin)`.
   - **Traffic Ranking**: `listRooms()` sorts Discover rooms descending by `(viewerCount + occupiedSeats)`.

3. **Monetization, Gifts, Themes & DP Frames** — `backend/src/services/monetizationService.js` & `backend/src/config/branding.js`
   - Gifts (`GIFT_CATALOG`), Lucky multipliers (`0x` to `50x`), Payment intents (`phonepe`, `google_pay`, `global_card`), Paid/Free Themes, and Upgradable Animated DP Frames (`gif`/`webp`).

4. **HTTP REST API & OTA / Feedback Endpoints** — `backend/src/routes/api.js`
   - Auth: `/api/auth/otp/request`, `/api/auth/otp/verify`, `/api/auth/oauth/:provider`, `/api/auth/login-id`, `/api/users/:userId/profile`.
   - Coins & Owner: `/api/coins/claim-owner`, `/api/coins/owner/assign-seller`, `/api/coins/seller/transfer`, `/api/coins/ledger/:userId`, `/api/owner/directory`, `/api/owner/reset-password`, `/api/cp/pair`.
   - OTA Self-Update: `/api/app-update?currentVersionCode=2` and `/api/app-update/apk`.
   - Feedback & Bug Tracker: `GET/POST /api/feedback` (aggregates category counts + stores client diagnostic logs).

5. **Real-Time Socket.io Signaling & Media Sync** — `backend/src/socket/socketHandler.js` & `backend/src/services/syncEngine.js`
   - Events: `sync:ping`, `room:join`, `room:leave`, `media:action`, `seat:take`, `seat:leave`, `seat:audio_state`, `seat:pre_mute`, `seat:resize`, `room:chat`, `room:gift`, `room:update_settings`, `room:assign_role`, `room:kick`, `room:unblock`, `screen:share_start`, `screen:share_stop`, `webrtc:offer`, `webrtc:answer`, `webrtc:ice-candidate`.

---

### B. Flutter Mobile App (`mobile/lib/`)
1. `lib/main.dart` — App theme, ChangeNotifier `AppState` bootstrap.
2. `lib/services/api_client.dart` — Server base URLs (`defaultPublicServerUrl` + `127.0.0.1` + `10.0.2.2` fallbacks) and JSON helpers.
3. `lib/services/native_bridge.dart` — `MethodChannel('com.mastiplay/native_engine')` bridge to Kotlin audio DSP, APK installer, `SharedPreferences`, gallery pickers, launcher branding, and YouTube WebView controls.
4. `lib/services/realtime_service.dart` — Socket.io client, NTP drift correction, and WebRTC P2P voice + screen-share streaming.
5. `lib/models/masti_models.dart` — `MastiTheme`, `DpFrame`, `MastiUser` (with role, levels, CP, seller stock, local avatar), `SeatInfo`, `RoomSummary`, `GiftItem`, `ApkPluginItem`.
6. `lib/state/app_state.dart` — Persistent session/deviceId storage (`SharedPreferences`), permitted apps filter, instant `getOrCreateMyRoom()`, Coin/Owner/CP actions, Feedback & diagnostics tracker.
7. `lib/screens/auth_screen.dart` — Animated couple hero banner, Instant Auto-OTP phone login, `ID / Pass` login, Gmail/Facebook OAuth, Server Settings.
8. `lib/screens/home_shell.dart` — Startup OTA update popup, 5-Tab `NavigationBar` (`Home`, `Discover`, `My Room`, `Gaming`, `Me`), Profile editor (Name, Gallery DP, DOB, Gender, Password), CP pairing, Owner/Seller Coin panels, Permitted Apps selector with real icons & search, Feedback & Bug Stats, Server URL manager.
9. `lib/screens/room_screen.dart` — In-Room **YouTube WebView (`480p Max Cap`)**, Mini/Normal/Fullscreen rotation, Video ON/OFF toggle, Screen Share, Phone Video picker, Royal Car entry banner, 2–20 seat customizable stages (`Couple`, `Mehfil`, `Female`, `Party`), live mic RMS equalizer bars, DP vs Mic isolated taps, `@Mention` bottom chat, Emoji reactions, Room Settings (Title, Seats, Style, Custom Photo Background, Private Room PIN Lock).

---

### C. Android Kotlin Layer (`mobile/android/app/src/main/kotlin/com/mastiplay/mastiplay_app/`)
1. `MainActivity.kt` — Registers MethodChannel, EventChannel (`com.mastiplay/apk_events`), and `YouTubePlatformViewFactory` (`com.mastiplay/youtube_webview`).
2. `MastiAudioEngine.kt` — Dedicated high-priority `VoiceDSP` thread (`16kHz`, `NoiseSuppressor`, `AcousticEchoCanceler`, `AutomaticGainControl`, 5 voice presets), isolated from `VideoPlayer`.
3. `MastiVoiceForegroundService.kt` — Keeps voice & mic active when minimized or screen-locked (`PARTIAL_WAKE_LOCK`); safely checks runtime `RECORD_AUDIO` permission before enabling `FOREGROUND_SERVICE_TYPE_MICROPHONE` on Android 14+.
4. `ApkPluginInstaller.kt` — Reads installed non-system apps with real 72x72 PNG icons, scans local `.apk` files, installs APKs via `FileProvider` + `PackageInstaller.Session`, launches permitted apps in split-screen adjacent mode (`FLAG_ACTIVITY_LAUNCH_ADJACENT`), downloads & applies in-app self-updates.
5. `YouTubePlatformViewFactory.kt` — Native WebView loading `https://m.youtube.com` inside `RoomScreen` and injecting a **480p max quality cap** (`yt-player-quality` & `setPlaybackQualityRange('tiny', 'large')`) to conserve user mobile data.
6. `AppUpdateReceiver.kt` — Listens for `MY_PACKAGE_REPLACED` and auto-relaunches MastiPlay cleanly after in-app OTA update installation without clearing user session/chats.

---

## 4. Build, Test & Deploy Commands (Windows)

### Backend Tests & Server
```powershell
cd C:\Users\lukman\.gemini\antigravity\scratch\mastiplay\backend
npm test
node src/server.js
```

### Flutter Analysis & Tests
```powershell
cd C:\Users\lukman\.gemini\antigravity\scratch\mastiplay\mobile
flutter analyze --no-pub --no-fatal-infos
flutter test --no-pub
```

### Compact Release ABI-Split APK Build (~51 MB)
```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
cd C:\Users\lukman\.gemini\antigravity\scratch\mastiplay\mobile\android
.\gradlew.bat assembleRelease "-Pflutter.androidSdkRoot=C:\Users\lukman\AppData\Local\Android\sdk" "-Pflutter.installedNdkVersions=28.2.13676358" "-Psplit-per-abi=true" "-Ptree-shake-icons=true" "-Ptarget-platform=android-arm64,android-x64"
```
- **Phone APK (`arm64-v8a`)**: `mobile/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`
- **Emulator / BlueStacks APK (`x86_64`)**: `mobile/build/app/outputs/flutter-apk/app-x86_64-release.apk`

---

## 5. Free Production Hosting & App Distribution Options
- **Backend Hosting (24/7 Free/Starter)**: Deploy `backend/` using the included `Dockerfile` or `render.yaml` on **Render.com** or **Koyeb / Railway** and update `ApiClient.defaultPublicServerUrl` to your permanent HTTPS domain.
- **Free App Stores & OTA Updates**: Upload APKs to **GitHub Releases** (100% free CDN + JSON update metadata), **Aptoide**, or **Uptodown** (no $25 Google Play registration fee).
- **Third-Party Voice Room Mini-Game SDKs**: When ready to embed multiplayer mini-games with zero local backend game logic load, **Sud.tech** (approx. $0.12–$0.40/MAU/month depending on game type) or **ZEGOCLOUD MiniGameEngine** host and run games directly from their servers and connect via your single coin wallet API.
- **App Acquisition / Selling Marketplaces**: Once user metrics (MAU, retention, revenue) are established, list source code + backend + branding IP on **Flippa.com** or **Acquire.com**.
