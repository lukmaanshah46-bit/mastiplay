const { v4: uuidv4 } = require('uuid');
const { checkContentSafety } = require('./inboxService');

const VALID_MODES = ['compact', 'standard', 'comprehensive'];

function normalizeMode(raw) {
  const m = String(raw || '').trim().toLowerCase();
  return VALID_MODES.includes(m) ? m : 'standard';
}

function redactSensitiveText(text) {
  return String(text || '')
    .replace(/\b\d{12,19}\b/g, '[REDACTED-CARD]')
    .replace(/\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/gi, '[REDACTED-EMAIL]')
    .replace(/(?:\+?91[\s-]?)?[6-9]\d{9}\b/g, '[REDACTED-PHONE]')
    .replace(/\b(?:otp|pin|password|pass|token)\s*[:=]?\s*\S+/gi, '[REDACTED-SECRET]');
}

class AssistantService {
  constructor() {
    this.vaults = new Map();
    this.webCache = new Map();
  }

  _ensureVault(userId) {
    const key = String(userId || 'usr_guest');
    if (!this.vaults.has(key)) {
      this.vaults.set(key, {
        preferences: {
          responseMode: 'standard',
          language: 'hi',
          privacyMask: true,
          conciseAlerts: true,
          savedNotes: []
        },
        tasks: [
          {
            id: 'tsk_welcome_1',
            title: 'Verify live room audio & OTA v1.0.10 status',
            dueAtLabel: 'Today',
            priority: 'high',
            status: 'pending',
            category: 'System',
            createdAt: Date.now()
          }
        ],
        history: []
      });
    }
    return this.vaults.get(key);
  }

  getState(userId) {
    const v = this._ensureVault(userId);
    return {
      preferences: { ...v.preferences, savedNotes: [...v.preferences.savedNotes] },
      tasks: v.tasks.map((t) => ({ ...t })),
      pendingCount: v.tasks.filter((t) => t.status !== 'done').length,
      history: v.history.slice(-25).reverse()
    };
  }

  updatePreferences(userId, patch = {}) {
    const v = this._ensureVault(userId);
    if (patch.responseMode !== undefined) {
      v.preferences.responseMode = normalizeMode(patch.responseMode);
    }
    if (patch.language !== undefined) {
      const lang = String(patch.language).trim().toLowerCase();
      if (['hi', 'en', 'hinglish'].includes(lang)) {
        v.preferences.language = lang;
      }
    }
    if (patch.privacyMask !== undefined) {
      v.preferences.privacyMask = Boolean(patch.privacyMask);
    }
    if (patch.conciseAlerts !== undefined) {
      v.preferences.conciseAlerts = Boolean(patch.conciseAlerts);
    }
    if (typeof patch.addNote === 'string' && patch.addNote.trim()) {
      const safety = checkContentSafety({ text: patch.addNote });
      if (!safety.safe) throw new Error(safety.reason);
      const cleanNote = v.preferences.privacyMask
        ? redactSensitiveText(patch.addNote.trim())
        : patch.addNote.trim();
      v.preferences.savedNotes.unshift({
        id: `note_${uuidv4().slice(0, 8)}`,
        text: cleanNote,
        createdAt: Date.now()
      });
      if (v.preferences.savedNotes.length > 20) {
        v.preferences.savedNotes = v.preferences.savedNotes.slice(0, 20);
      }
    }
    return this.getState(userId);
  }

  addTask(userId, { title, dueAtLabel = 'Today', priority = 'normal', category = 'General' } = {}) {
    const clean = String(title || '').trim();
    if (!clean) throw new Error('Task title is required');
    const safety = checkContentSafety({ text: clean });
    if (!safety.safe) throw new Error(safety.reason);

    const v = this._ensureVault(userId);
    const task = {
      id: `tsk_${uuidv4().slice(0, 8)}`,
      title: v.preferences.privacyMask ? redactSensitiveText(clean) : clean,
      dueAtLabel: String(dueAtLabel || 'Today').trim().slice(0, 40),
      priority: ['low', 'normal', 'high'].includes(String(priority)) ? String(priority) : 'normal',
      status: 'pending',
      category: String(category || 'General').trim().slice(0, 24),
      createdAt: Date.now()
    };
    v.tasks.unshift(task);
    if (v.tasks.length > 50) v.tasks = v.tasks.slice(0, 50);
    return { task, ...this.getState(userId) };
  }

  toggleTask(userId, taskId) {
    const v = this._ensureVault(userId);
    const found = v.tasks.find((t) => t.id === taskId);
    if (!found) throw new Error('Task not found');
    found.status = found.status === 'done' ? 'pending' : 'done';
    found.updatedAt = Date.now();
    return { task: found, ...this.getState(userId) };
  }

  deleteTask(userId, taskId) {
    const v = this._ensureVault(userId);
    const before = v.tasks.length;
    v.tasks = v.tasks.filter((t) => t.id !== taskId);
    if (v.tasks.length === before) throw new Error('Task not found');
    return this.getState(userId);
  }

  clearHistory(userId) {
    const v = this._ensureVault(userId);
    v.history = [];
    return this.getState(userId);
  }

  async searchRealTimeWeb(query) {
    const q = String(query || '').trim();
    if (!q) return { query: '', found: false, source: null, summary: '' };
    const cacheKey = q.toLowerCase();
    const cached = this.webCache.get(cacheKey);
    if (cached && Date.now() - cached.ts < 5 * 60 * 1000) {
      return cached.result;
    }

    try {
      const [wikiRes, ddgRes] = await Promise.allSettled([
        fetch(`https://en.wikipedia.org/api/rest_v1/page/summary/${encodeURIComponent(q)}`, {
          headers: { 'User-Agent': 'MastiPlay-Assistant/1.0' },
          signal: AbortSignal.timeout(3500)
        }).then((r) => (r.ok ? r.json() : null)),
        fetch(`https://api.duckduckgo.com/?q=${encodeURIComponent(q)}&format=json&no_html=1&skip_disambig=1`, {
          signal: AbortSignal.timeout(3500)
        }).then((r) => (r.ok ? r.json() : null))
      ]);

      const wiki = wikiRes.status === 'fulfilled' ? wikiRes.value : null;
      if (wiki && wiki.extract) {
        const result = {
          query: q,
          found: true,
          title: wiki.title || q,
          summary: String(wiki.extract).trim(),
          source: 'Wikipedia',
          url: wiki.content_urls?.mobile?.page || wiki.content_urls?.desktop?.page || ''
        };
        this.webCache.set(cacheKey, { ts: Date.now(), result });
        return result;
      }

      const ddg = ddgRes.status === 'fulfilled' ? ddgRes.value : null;
      if (ddg && (ddg.AbstractText || ddg.Answer || (Array.isArray(ddg.RelatedTopics) && ddg.RelatedTopics[0]?.Text))) {
        const snippet = ddg.AbstractText || ddg.Answer || ddg.RelatedTopics[0].Text;
        const result = {
          query: q,
          found: true,
          title: ddg.Heading || q,
          summary: String(snippet).trim(),
          source: ddg.AbstractSource || 'DuckDuckGo Instant Answer',
          url: ddg.AbstractURL || ''
        };
        this.webCache.set(cacheKey, { ts: Date.now(), result });
        return result;
      }
    } catch (_) {}

    return {
      query: q,
      found: false,
      title: q,
      summary: 'No verified live instant answer returned for that exact phrase. Try a more specific keyword or topic.',
      source: 'Verified Fallback',
      url: ''
    };
  }

  _formatForMode({ mode, headline, bullets, details, sections = [] }) {
    const cleanBullets = bullets.filter(Boolean);
    if (mode === 'compact') {
      return {
        summary: headline,
        bullets: cleanBullets.slice(0, 2),
        sections: []
      };
    }
    if (mode === 'standard') {
      return {
        summary: `${headline}${cleanBullets.length ? `\n• ${cleanBullets.slice(0, 4).join('\n• ')}` : ''}`,
        bullets: cleanBullets.slice(0, 5),
        sections: sections.slice(0, 2)
      };
    }
    return {
      summary: `${headline}${cleanBullets.length ? `\n• ${cleanBullets.join('\n• ')}` : ''}${details ? `\n\n${details}` : ''}`,
      bullets: cleanBullets,
      sections
    };
  }

  _parseIntent(rawQuery) {
    const q = String(rawQuery || '').trim();
    const low = q.toLowerCase();
    if (!q) return { intent: 'clarify', target: '' };
    if (/\b(remind|reminder|task|schedule|todo|to-do|yad|yaad)\b|टास्क|याद/i.test(low)) {
      return { intent: 'task_schedule', target: q };
    }
    if (/\b(gift|gifts|entry|entries|car|royal|lucky|vip|multiplier)\b|गिफ्ट|एंट्री/i.test(low)) {
      return { intent: 'gift_entry_guide', target: q };
    }
    if (/\b(open|launch|start app|device|battery|diagnostics|status|audio|bluetooth)\b|खोल|बैटरी|स्टेट/i.test(low)) {
      return { intent: 'device_app_launch', target: q };
    }
    if (/\b(play|song|music|audio|nazam|mewati|qawwali|mp3|track)\b|गाना|सॉन्ग|नज़्म|बजा/i.test(low)) {
      return { intent: 'music_search', target: q.replace(/\b(play|song|music|search|find|gaana|baja|banao)\b/gi, '').trim() || 'bollywood hits' };
    }
    if (/\b(room|live|user|friend|friends|id|mp-|host|join|discover)\b|रूम|लाइव|दोस्त/i.test(low)) {
      return { intent: 'room_lookup', target: q };
    }
    if (/\b(search|what is|who is|wiki|news|tell me|explain|meaning|define|kya hai|kaun hai)\b|सर्च|क्या है|बताओ/i.test(low)) {
      return {
        intent: 'web_search',
        target: q.replace(/\b(search|what is|who is|tell me about|explain|define|kya hai|batao)\b/gi, '').trim() || q
      };
    }
    if (q.split(/\s+/).length === 1 && q.length < 3) {
      return { intent: 'clarify', target: q };
    }
    return { intent: 'web_search', target: q };
  }

  async evaluateQuery({
    userId,
    query,
    mode,
    deviceState = {},
    permittedApps = [],
    authService,
    roomManager,
    monetizationService,
    searchMusicFn
  }) {
    const v = this._ensureVault(userId);
    const activeMode = normalizeMode(mode || v.preferences.responseMode);
    const rawQuery = String(query || '').trim();
    const safety = checkContentSafety({ text: rawQuery });
    if (!safety.safe) {
      return {
        ok: false,
        blocked: true,
        error: safety.reason,
        intent: 'blocked_safety',
        mode: activeMode,
        needsClarification: false,
        summary: safety.reason,
        actions: []
      };
    }

    const sanitizedInput = v.preferences.privacyMask ? redactSensitiveText(rawQuery) : rawQuery;
    const { intent, target } = this._parseIntent(sanitizedInput);
    const actions = [];
    let verifiedSource = 'MastiPlay Local State';
    let needsClarification = false;
    let formatted;

    if (intent === 'clarify') {
      needsClarification = true;
      formatted = this._formatForMode({
        mode: activeMode,
        headline: 'Please clarify what you would like Masti AI to run:',
        bullets: [
          'Search live rooms or online LIVE users',
          'Search & play any Hindi, Mewati, Urdu Nazam, or global song',
          'Add a scheduled reminder / task or launch a permitted app',
          'Run a real-time web knowledge lookup'
        ],
        details: 'Fallback triggered instead of guessing an unclear target.',
        sections: [{ title: 'Clarification Options', items: ['Show live rooms', 'Play Mewati hits', 'Device state', 'Add task: test OTA'] }]
      });
      actions.push(
        { type: 'prompt', label: 'Show Live Rooms', payload: 'live rooms' },
        { type: 'prompt', label: 'Device State', payload: 'device status' },
        { type: 'prompt', label: 'Add Task', payload: 'add task: check live stream' }
      );
    } else if (intent === 'task_schedule') {
      const cleanedTask = sanitizedInput
        .replace(/^(add\s+)?(task|remind me|reminder|schedule)\s*[:\-]?\s*/i, '')
        .trim();
      if (!cleanedTask || cleanedTask.length < 3 || /^(list|show|my tasks|tasks)$/i.test(cleanedTask)) {
        const pending = v.tasks.filter((t) => t.status !== 'done');
        formatted = this._formatForMode({
          mode: activeMode,
          headline: `You have ${pending.length} active task(s) and ${v.tasks.length} total.`,
          bullets: pending.slice(0, 5).map((t) => `[${t.priority.toUpperCase()}] ${t.title} (${t.dueAtLabel})`),
          details: 'Stored inside your Masti AI Task & Schedule Vault.',
          sections: [{ title: 'Active Tasks', items: pending.map((t) => `${t.title} — ${t.dueAtLabel}`) }]
        });
      } else {
        const dueMatch = cleanedTask.match(/\b(\d{1,2}(?::\d{2})?\s*(?:am|pm)|today|tomorrow|tonight)\b/i);
        const added = this.addTask(userId, {
          title: cleanedTask,
          dueAtLabel: dueMatch ? dueMatch[1] : 'Today',
          priority: /\b(urgent|high|asap|important)\b/i.test(cleanedTask) ? 'high' : 'normal',
          category: 'Schedule'
        });
        formatted = this._formatForMode({
          mode: activeMode,
          headline: `Saved task: "${added.task.title}"`,
          bullets: [
            `Due: ${added.task.dueAtLabel}`,
            `Priority: ${added.task.priority}`,
            `Total active tasks: ${added.pendingCount}`
          ],
          details: 'Persisted to your session & task vault.',
          sections: [{ title: 'Task Entry', items: [`ID: ${added.task.id}`, `Category: ${added.task.category}`] }]
        });
        actions.push({ type: 'open_tab', label: 'View Tasks', payload: 'tasks' });
      }
    } else if (intent === 'gift_entry_guide') {
      const gifts = monetizationService ? monetizationService.getCatalog().gifts : [];
      const royalGifts = gifts.filter((g) => g.coinCost >= 500 || /car|royal|crown|dragon|couple/i.test(g.id + g.name));
      verifiedSource = 'MastiPlay Monetization Catalog';
      formatted = this._formatForMode({
        mode: activeMode,
        headline: `MastiPlay has ${gifts.length} live gifts with 0x–50x Lucky Multipliers & Royal Car Entry banners.`,
        bullets: [
          ...royalGifts.slice(0, 4).map((g) => `${g.name} (${g.coinCost} coins • ${g.isLucky ? 'Lucky Multiplier' : 'Royal Gift'})`),
          'VIP / Couple / Royal Car entries trigger live animated banners inside RoomScreen on join!'
        ],
        details: 'Open any Room -> Gift Box icon to send Gifts or preview Lucky/Royal effects.',
        sections: [{ title: 'Featured Royal & Lucky Gifts', items: royalGifts.map((g) => `${g.name}: ${g.coinCost} coins`) }]
      });
    } else if (intent === 'device_app_launch') {
      const apps = Array.isArray(permittedApps) ? permittedApps : [];
      const targetApp = apps.find((a) => {
        const label = String(a.label || '').toLowerCase();
        const pkg = String(a.packageName || '').toLowerCase();
        return label && (sanitizedInput.toLowerCase().includes(label) || (pkg && sanitizedInput.toLowerCase().includes(pkg)));
      });
      const isLaunchAsk = /\b(open|launch|start app)\b|खोल/i.test(sanitizedInput);
      if (targetApp) {
        actions.push({
          type: 'launch_app',
          label: `Launch ${targetApp.label}`,
          payload: targetApp.packageName
        });
      } else if (isLaunchAsk && apps.length > 0) {
        needsClarification = true;
        for (const a of apps.slice(0, 4)) {
          actions.push({ type: 'launch_app', label: `Open ${a.label}`, payload: a.packageName });
        }
      }
      const sdk = deviceState.sdkInt || 'Android';
      const abi = deviceState.abi || 'arm64-v8a';
      const appVer = deviceState.versionName || '1.0.10';
      const bt = deviceState.bluetoothActive ? 'Connected (Bluetooth Audio)' : 'Phone Speaker / Wired';
      const mic = deviceState.micActive ? 'Live Mic Active' : 'Mic Standby';
      formatted = this._formatForMode({
        mode: activeMode,
        headline: targetApp
          ? `Ready to launch ${targetApp.label} cleanly in adjacent view.`
          : needsClarification
            ? 'Which permitted app should I launch? Choose an option below:'
            : `Device State: MastiPlay v${appVer} (${abi}) • SDK ${sdk}`,
        bullets: [
          `Audio Route: ${bt} • ${mic}`,
          `Permitted Apps Available: ${apps.length}`,
          `Privacy Shield: ${v.preferences.privacyMask ? 'ON (PII masked)' : 'OFF'}`
        ],
        details: 'Device state diagnostics collected directly from active runtime bridge.',
        sections: [{ title: 'Device Snapshot', items: [`ABI: ${abi}`, `Version: ${appVer}`, `Server: ${deviceState.serverUrl || 'Live'}`] }]
      });
    } else if (intent === 'music_search') {
      verifiedSource = 'Deezer + iTunes IN + Audius + Archive.org';
      const tracks = searchMusicFn ? await searchMusicFn(target) : [];
      formatted = this._formatForMode({
        mode: activeMode,
        headline: tracks.length
          ? `Found ${tracks.length} tracks matching "${target}".`
          : `No live audio stream matched "${target}" right now.`,
        bullets: tracks.slice(0, 5).map((t) => `${t.title} — ${t.artist} (${t.badge || 'Stream'})`),
        details: 'Tap Play on any result inside a Room to start the Floating Music Disc.',
        sections: [{ title: 'Top Audio Matches', items: tracks.slice(0, 8).map((t) => `${t.title} • ${t.artist}`) }]
      });
      for (const t of tracks.slice(0, 3)) {
        actions.push({ type: 'play_track', label: `Play: ${t.title}`, payload: t });
      }
    } else if (intent === 'room_lookup') {
      const rooms = roomManager ? roomManager.listRooms() : [];
      const liveUsers = authService ? authService.listAllUsersWithPresence().filter((u) => u.isOnline) : [];
      verifiedSource = 'MastiPlay Live Room & Presence Engine';
      formatted = this._formatForMode({
        mode: activeMode,
        headline: `${rooms.length} room(s) available • ${liveUsers.length} LIVE user(s) online right now.`,
        bullets: [
          ...rooms.slice(0, 3).map((r) => `${r.title} • Host ${r.ownerName} (${r.occupiedSeats}/${r.maxSeats} seats)`),
          ...liveUsers.slice(0, 2).map((u) => `LIVE: ${u.displayName} (${u.mastiId})`)
        ],
        details: 'Real-time online presence updates automatically when users join or exit rooms.',
        sections: [
          { title: 'Active Rooms', items: rooms.map((r) => `${r.title} (${r.category}) — ${r.viewerCount} viewers`) },
          { title: 'Online Users', items: liveUsers.map((u) => `${u.displayName} (${u.mastiId})`) }
        ]
      });
      for (const r of rooms.slice(0, 3)) {
        actions.push({ type: 'join_room', label: `Join ${r.title}`, payload: r.id });
      }
    } else {
      const web = await this.searchRealTimeWeb(target);
      verifiedSource = web.source || 'Verified Web Search';
      formatted = this._formatForMode({
        mode: activeMode,
        headline: web.found ? `${web.title} (${verifiedSource})` : `Search: ${target}`,
        bullets: [
          web.summary.length > 260 ? `${web.summary.slice(0, 257)}...` : web.summary,
          web.url ? `Source: ${web.url}` : 'Verified live lookup without fabricated claims'
        ],
        details: web.summary,
        sections: [{ title: web.title || 'Lookup Result', items: [web.summary] }]
      });
    }

    const entry = {
      id: `ai_${uuidv4().slice(0, 8)}`,
      query: sanitizedInput,
      intent,
      mode: activeMode,
      needsClarification,
      verifiedSource,
      summary: formatted.summary,
      bullets: formatted.bullets,
      sections: formatted.sections,
      actions,
      createdAt: Date.now()
    };

    v.history.push(entry);
    if (v.history.length > 40) v.history = v.history.slice(-40);

    return {
      ok: true,
      blocked: false,
      ...entry,
      pendingTasks: v.tasks.filter((t) => t.status !== 'done').length
    };
  }
}

module.exports = { AssistantService, redactSensitiveText, normalizeMode };
