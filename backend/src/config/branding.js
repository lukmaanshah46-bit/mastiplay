const ABR_PROFILES = [
  { label: '720p', width: 1280, height: 720, bitrateKbps: 2500, tier: 'HD' },
  { label: '480p', width: 854, height: 480, bitrateKbps: 1200, tier: 'SD' },
  { label: '360p', width: 640, height: 360, bitrateKbps: 700, tier: 'Low' },
  { label: '240p', width: 426, height: 240, bitrateKbps: 400, tier: 'Data Saver' },
  { label: '144p', width: 256, height: 144, bitrateKbps: 180, tier: 'Ultra Low' }
];

const VOICE_CHANGERS = [
  { id: 'normal', name: 'Original HD', pitchFactor: 1.0, formantShift: 0, reverbMix: 0.0, robotize: false },
  { id: 'chipmunk', name: 'Chipmunk', pitchFactor: 1.48, formantShift: 0.25, reverbMix: 0.05, robotize: false },
  { id: 'deep_bass', name: 'Deep Bass', pitchFactor: 0.72, formantShift: -0.22, reverbMix: 0.12, robotize: false },
  { id: 'robot', name: 'Cyber Robot', pitchFactor: 1.0, formantShift: 0.0, reverbMix: 0.18, robotize: true },
  { id: 'studio', name: 'Concert Hall', pitchFactor: 1.02, formantShift: 0.04, reverbMix: 0.42, robotize: false }
];

const THEMES = [
  {
    id: 'new_year_2027',
    name: 'New Year 2027 Gala',
    isPaid: false,
    priceCoins: 0,
    primaryHex: '#FF2E93',
    secondaryHex: '#FFB300',
    backgroundHex: '#090616',
    surfaceHex: '#17102C',
    accentHex: '#FFD54F',
    wallpaperUrl: '',
    isDark: true
  },
  {
    id: 'city_skyline_lights',
    name: 'Night City Lights',
    isPaid: false,
    priceCoins: 0,
    primaryHex: '#FF2E93',
    secondaryHex: '#3A86FF',
    backgroundHex: '#070B19',
    surfaceHex: '#121933',
    accentHex: '#00E5FF',
    wallpaperUrl: 'https://images.unsplash.com/photo-1519501025264-65ba15a82390?w=1080&q=80',
    isDark: true
  },
  {
    id: 'neon_metro_city',
    name: 'Midnight City Towers',
    isPaid: false,
    priceCoins: 0,
    primaryHex: '#00E5FF',
    secondaryHex: '#FF2E93',
    backgroundHex: '#060A18',
    surfaceHex: '#101830',
    accentHex: '#FFD54F',
    wallpaperUrl: 'https://images.unsplash.com/photo-1477959858617-67f85cf4f1df?w=1080&q=80',
    isDark: true
  },
  {
    id: 'starry_sky_galaxy',
    name: 'Starry Night Sky',
    isPaid: false,
    priceCoins: 0,
    primaryHex: '#7C4DFF',
    secondaryHex: '#00B0FF',
    backgroundHex: '#06081A',
    surfaceHex: '#111636',
    accentHex: '#FFD54F',
    wallpaperUrl: 'https://images.unsplash.com/photo-1419242902214-272b3f66ee7a?w=1080&q=80',
    isDark: true
  },
  {
    id: 'mystic_forest_nature',
    name: 'Emerald Jungle',
    isPaid: false,
    priceCoins: 0,
    primaryHex: '#00C853',
    secondaryHex: '#1DE9B6',
    backgroundHex: '#05140D',
    surfaceHex: '#0E291C',
    accentHex: '#A7FFEB',
    wallpaperUrl: 'https://images.unsplash.com/photo-1448375240586-882707db888b?w=1080&q=80',
    isDark: true
  },
  {
    id: 'deep_pine_forest',
    name: 'Misty Jungle Woods',
    isPaid: false,
    priceCoins: 0,
    primaryHex: '#00E676',
    secondaryHex: '#00897B',
    backgroundHex: '#04120B',
    surfaceHex: '#0C2418',
    accentHex: '#B9F6CA',
    wallpaperUrl: 'https://images.unsplash.com/photo-1511497584788-876760111969?w=1080&q=80',
    isDark: true
  },
  {
    id: 'neon_pulse',
    name: 'Neon Pulse',
    isPaid: false,
    priceCoins: 0,
    primaryHex: '#FF2E93',
    secondaryHex: '#6C5CE7',
    backgroundHex: '#0D0B1A',
    surfaceHex: '#18142E',
    accentHex: '#00E5FF',
    isDark: true
  },
  {
    id: 'sunset_cinema',
    name: 'Sunset Cinema',
    isPaid: false,
    priceCoins: 0,
    primaryHex: '#FF6B35',
    secondaryHex: '#F7C59F',
    backgroundHex: '#1A110E',
    surfaceHex: '#2B1B15',
    accentHex: '#FFD166',
    isDark: true
  },
  {
    id: 'royal_gold',
    name: 'Royal Gold VIP',
    isPaid: true,
    priceCoins: 500,
    primaryHex: '#F5B041',
    secondaryHex: '#B7950B',
    backgroundHex: '#0F0D08',
    surfaceHex: '#1F1A10',
    accentHex: '#FFE082',
    isDark: true
  },
  {
    id: 'emerald_cricket',
    name: 'Stadium Emerald',
    isPaid: true,
    priceCoins: 350,
    primaryHex: '#00C853',
    secondaryHex: '#1DE9B6',
    backgroundHex: '#071710',
    surfaceHex: '#0F2A1E',
    accentHex: '#B9F6CA',
    isDark: true
  },
  {
    id: 'romantic_rose_hearts',
    name: 'Romantic Couple Hearts',
    isPaid: false,
    priceCoins: 0,
    primaryHex: '#FF2E93',
    secondaryHex: '#FF80AB',
    backgroundHex: '#2B081D',
    surfaceHex: '#460E2F',
    accentHex: '#FFD54F',
    wallpaperUrl: '',
    isDark: true
  },
  {
    id: 'couple_velvet_love',
    name: 'Couple Kiss Velvet',
    isPaid: false,
    priceCoins: 0,
    primaryHex: '#E91E63',
    secondaryHex: '#C2185B',
    backgroundHex: '#1C0518',
    surfaceHex: '#330A29',
    accentHex: '#FF80AB',
    wallpaperUrl: '',
    isDark: true
  }
];

const DP_FRAMES = [
  {
    id: 'frame_starter_glow',
    name: 'Starter Pulse',
    format: 'webp',
    assetUrl: '/assets/frames/starter_pulse.webp',
    previewColor: '#00E5FF',
    level: 1,
    maxLevel: 5,
    upgradeCostCoins: 100,
    priceCoins: 0
  },
  {
    id: 'frame_fire_crown',
    name: 'Blazing Crown',
    format: 'gif',
    assetUrl: '/assets/frames/blazing_crown.gif',
    previewColor: '#FF5722',
    level: 1,
    maxLevel: 5,
    upgradeCostCoins: 250,
    priceCoins: 300
  },
  {
    id: 'frame_cyber_wings',
    name: 'Cyber Phoenix',
    format: 'webp',
    assetUrl: '/assets/frames/cyber_phoenix.webp',
    previewColor: '#E040FB',
    level: 1,
    maxLevel: 5,
    upgradeCostCoins: 400,
    priceCoins: 600
  },
  {
    id: 'frame_new_year_2027',
    name: '2027 Fireworks Crown',
    format: 'gif',
    assetUrl: '/assets/frames/new_year_2027.gif',
    previewColor: '#FFD54F',
    level: 1,
    maxLevel: 5,
    upgradeCostCoins: 150,
    priceCoins: 0
  },
  {
    id: 'frame_royal_diamond',
    name: 'Diamond Aura',
    format: 'gif',
    assetUrl: '/assets/frames/diamond_aura.gif',
    previewColor: '#FFD740',
    level: 1,
    maxLevel: 5,
    upgradeCostCoins: 650,
    priceCoins: 1200
  }
];

const ENTRY_EFFECTS = [
  {
    id: 'entry_iron_mech_flight',
    name: 'Iron Mech Transform & Jet Flight',
    badge: 'Superhero 3D',
    emoji: '🦾',
    primaryHex: '#FF1744',
    secondaryHex: '#00E5FF',
    priceCoins: 0
  },
  {
    id: 'entry_royal_car',
    name: 'Royal Supercar',
    badge: 'VIP Ride',
    emoji: '🏎️',
    primaryHex: '#FF9800',
    secondaryHex: '#FF2E93',
    priceCoins: 0
  },
  {
    id: 'entry_bugatti_drift',
    name: 'Bugatti Neon Night Drift',
    badge: 'VIP Reference',
    emoji: '🏎️',
    primaryHex: '#00E5FF',
    secondaryHex: '#FF2E93',
    priceCoins: 0
  },
  {
    id: 'entry_golden_elephant',
    name: 'Royal Golden Elephant',
    badge: 'Royal 3D',
    emoji: '🐘',
    primaryHex: '#FFD54F',
    secondaryHex: '#FF8F00',
    priceCoins: 500
  },
  {
    id: 'entry_new_year_2027',
    name: '2027 Fireworks Chariot',
    badge: '2027 Gala',
    emoji: '🎆',
    primaryHex: '#FFD54F',
    secondaryHex: '#FF2E93',
    priceCoins: 0
  },
  {
    id: 'entry_dragon_gold',
    name: 'Golden Imperial Dragon',
    badge: 'Mythic',
    emoji: '🐉',
    primaryHex: '#FFC107',
    secondaryHex: '#FF5722',
    priceCoins: 800
  },
  {
    id: 'entry_phoenix_wings',
    name: 'Cyber Phoenix Wings',
    badge: 'Phoenix',
    emoji: '🦅',
    primaryHex: '#E040FB',
    secondaryHex: '#00E5FF',
    priceCoins: 600
  },
  {
    id: 'entry_yacht_vip',
    name: 'Billionaire Yacht',
    badge: 'King',
    emoji: '🛳️',
    primaryHex: '#00E5FF',
    secondaryHex: '#3A86FF',
    priceCoins: 1500
  }
];

const MIC_RINGS = [
  { id: 'ring_neon_pulse', name: 'Neon Pulse Wave', colorHex: '#00E5FF', style: 'double_wave', priceCoins: 0 },
  { id: 'ring_golden_throne', name: 'Royal Gold Halo', colorHex: '#FFD54F', style: 'crown_halo', priceCoins: 300 },
  { id: 'ring_fire_flame', name: 'Blazing Spectrum', colorHex: '#FF5722', style: 'flame_burst', priceCoins: 450 },
  { id: 'ring_pink_couple', name: 'Love Heart Wave', colorHex: '#FF4081', style: 'love_pulse', priceCoins: 400 },
  { id: 'ring_ny_2027', name: '2027 Starlight Ring', colorHex: '#B388FF', style: 'starlight', priceCoins: 600 }
];

const CHAT_BUBBLES = [
  { id: 'bubble_clean_transparent', name: 'Crystal Transparent', colorHex: '#FFFFFF', priceCoins: 0 },
  { id: 'bubble_gold_vip', name: 'Royal Gold Aura', colorHex: '#FFD54F', priceCoins: 250 },
  { id: 'bubble_cyber_cyan', name: 'Cyber Neon Glow', colorHex: '#00E5FF', priceCoins: 350 },
  { id: 'bubble_purple_galaxy', name: 'Galaxy Purple', colorHex: '#B388FF', priceCoins: 400 },
  { id: 'bubble_rose_heart', name: 'Sweetheart Rose', colorHex: '#FF4081', priceCoins: 500 }
];

class BrandingStore {
  constructor() {
    this.branding = {
      appName: 'MastiPlay',
      tagline: 'Watch, Voice Chat & Play Together',
      logoUrl: '/assets/branding/mastiplay_logo.png',
      launcherAlias: 'com.mastiplay.app.LauncherDefault',
      availableLauncherAliases: [
        { id: 'com.mastiplay.app.LauncherDefault', label: 'MastiPlay Classic' },
        { id: 'com.mastiplay.app.LauncherNeon', label: 'MastiPlay Neon' },
        { id: 'com.mastiplay.app.LauncherGold', label: 'MastiPlay VIP Gold' }
      ],
      defaultThemeId: 'new_year_2027',
      updatedAt: Date.now()
    };
    this.launchInfo = {
      targetYear: 2027,
      launchAtIso: '2027-01-01T00:00:00Z',
      title: 'MastiPlay Jan 1 Grand Launch',
      countdownEnabled: true
    };
    this.themes = THEMES.map((t) => ({ ...t }));
    this.dpFrames = DP_FRAMES.map((f) => ({ ...f }));
    this.entryEffects = ENTRY_EFFECTS.map((e) => ({ ...e }));
    this.micRings = MIC_RINGS.map((r) => ({ ...r }));
    this.chatBubbles = CHAT_BUBBLES.map((b) => ({ ...b }));
    this._onChange = null;
  }

  setOnChange(cb) {
    this._onChange = typeof cb === 'function' ? cb : null;
  }

  _notify() {
    if (this._onChange) this._onChange();
  }

  getConfig() {
    return {
      branding: { ...this.branding },
      launchInfo: { ...this.launchInfo },
      themes: this.themes,
      dpFrames: this.dpFrames,
      entryEffects: this.entryEffects,
      micRings: this.micRings,
      chatBubbles: this.chatBubbles,
      abrProfiles: ABR_PROFILES,
      voiceChangers: VOICE_CHANGERS
    };
  }

  updateBranding(patch = {}) {
    if (typeof patch.appName === 'string' && patch.appName.trim()) {
      this.branding.appName = patch.appName.trim().slice(0, 32);
    }
    if (typeof patch.tagline === 'string' && patch.tagline.trim()) {
      this.branding.tagline = patch.tagline.trim().slice(0, 80);
    }
    if (typeof patch.logoUrl === 'string' && patch.logoUrl.trim()) {
      this.branding.logoUrl = patch.logoUrl.trim();
    }
    if (
      typeof patch.launcherAlias === 'string' &&
      this.branding.availableLauncherAliases.some((a) => a.id === patch.launcherAlias)
    ) {
      this.branding.launcherAlias = patch.launcherAlias;
    }
    if (
      typeof patch.defaultThemeId === 'string' &&
      this.themes.some((t) => t.id === patch.defaultThemeId)
    ) {
      this.branding.defaultThemeId = patch.defaultThemeId;
    }
    if (patch.launchInfo && typeof patch.launchInfo === 'object') {
      this.updateLaunchInfo(patch.launchInfo);
    }
    this.branding.updatedAt = Date.now();
    this._notify();
    return { ...this.branding };
  }

  updateLaunchInfo(patch = {}) {
    if (typeof patch.title === 'string' && patch.title.trim()) {
      this.launchInfo.title = patch.title.trim().slice(0, 64);
    }
    if (typeof patch.launchAtIso === 'string' && patch.launchAtIso.trim()) {
      this.launchInfo.launchAtIso = patch.launchAtIso.trim();
    }
    if (typeof patch.countdownEnabled === 'boolean') {
      this.launchInfo.countdownEnabled = patch.countdownEnabled;
    }
    this._notify();
    return { ...this.launchInfo };
  }

  addOrUpdateTheme(input = {}) {
    const cleanName = String(input.name || '').trim().slice(0, 36);
    if (!cleanName) throw new Error('Theme name is required');
    const cleanId =
      String(input.id || '')
        .trim()
        .toLowerCase()
        .replace(/[^a-z0-9_]/g, '_') ||
      `custom_${cleanName.toLowerCase().replace(/[^a-z0-9]/g, '_').slice(0, 18)}_${Date.now().toString(36).slice(-4)}`;
    const hex = (val, fb) => (/^#[0-9a-fA-F]{6}$/.test(String(val || '').trim()) ? String(val).trim().toUpperCase() : fb);
    const price = Math.max(0, Math.round(Number(input.priceCoins || 0)));
    const theme = {
      id: cleanId,
      name: cleanName,
      isPaid: price > 0,
      priceCoins: price,
      primaryHex: hex(input.primaryHex, '#FF2E93'),
      secondaryHex: hex(input.secondaryHex, '#6C5CE7'),
      backgroundHex: hex(input.backgroundHex, '#0B0818'),
      surfaceHex: hex(input.surfaceHex, '#181330'),
      accentHex: hex(input.accentHex, '#FFD54F'),
      wallpaperUrl: String(input.wallpaperUrl || '').trim(),
      isDark: true
    };
    const idx = this.themes.findIndex((t) => t.id === cleanId);
    if (idx >= 0) this.themes[idx] = theme;
    else this.themes.unshift(theme);
    this._notify();
    return theme;
  }

  removeTheme(themeId) {
    if (this.themes.length <= 1) throw new Error('At least one theme must remain');
    const before = this.themes.length;
    this.themes = this.themes.filter((t) => t.id !== themeId);
    if (this.themes.length !== before) this._notify();
    return this.themes;
  }

  addOrUpdateFrame(input = {}) {
    const cleanName = String(input.name || '').trim().slice(0, 36);
    if (!cleanName) throw new Error('Frame name is required');
    const cleanId =
      String(input.id || '')
        .trim()
        .toLowerCase()
        .replace(/[^a-z0-9_]/g, '_') ||
      `frame_${cleanName.toLowerCase().replace(/[^a-z0-9]/g, '_').slice(0, 18)}_${Date.now().toString(36).slice(-4)}`;
    const color = /^#[0-9a-fA-F]{6}$/.test(String(input.previewColor || '').trim())
      ? String(input.previewColor).trim().toUpperCase()
      : '#FFD54F';
    const frame = {
      id: cleanId,
      name: cleanName,
      format: String(input.format || 'gif').toLowerCase() === 'webp' ? 'webp' : 'gif',
      assetUrl: String(input.assetUrl || `/assets/frames/${cleanId}.gif`).trim(),
      previewColor: color,
      level: 1,
      maxLevel: Math.max(1, Math.min(10, Math.round(Number(input.maxLevel || 5)))),
      upgradeCostCoins: Math.max(0, Math.round(Number(input.upgradeCostCoins || 150))),
      priceCoins: Math.max(0, Math.round(Number(input.priceCoins || 0)))
    };
    this.dpFrames.unshift(frame);
    this._notify();
    return frame;
  }

  addOrUpdateStoreItem(category, input = {}) {
    const cleanName = String(input.name || '').trim().slice(0, 40);
    if (!cleanName) throw new Error('Item name is required');
    const cleanId =
      String(input.id || '')
        .trim()
        .toLowerCase()
        .replace(/[^a-z0-9_]/g, '_') ||
      `${category}_${Date.now().toString(36).slice(-5)}`;
    const priceCoins = Math.max(0, Math.round(Number(input.priceCoins || 0)));
    if (category === 'entry') {
      const item = {
        id: cleanId,
        name: cleanName,
        badge: String(input.badge || 'New Entry').slice(0, 20),
        emoji: String(input.emoji || '🏎️').slice(0, 6),
        primaryHex: String(input.primaryHex || '#00E5FF'),
        secondaryHex: String(input.secondaryHex || '#FF2E93'),
        videoUrl: String(input.videoUrl || '').trim(),
        priceCoins
      };
      const idx = this.entryEffects.findIndex((x) => x.id === cleanId);
      if (idx >= 0) this.entryEffects[idx] = item;
      else this.entryEffects.unshift(item);
      this._notify();
      return item;
    }
    if (category === 'bubble') {
      const item = { id: cleanId, name: cleanName, colorHex: String(input.colorHex || '#FFD54F'), priceCoins };
      const idx = this.chatBubbles.findIndex((x) => x.id === cleanId);
      if (idx >= 0) this.chatBubbles[idx] = item;
      else this.chatBubbles.unshift(item);
      this._notify();
      return item;
    }
    if (category === 'mic_ring') {
      const item = {
        id: cleanId,
        name: cleanName,
        colorHex: String(input.colorHex || '#00E5FF'),
        style: String(input.style || 'double_wave'),
        priceCoins
      };
      const idx = this.micRings.findIndex((x) => x.id === cleanId);
      if (idx >= 0) this.micRings[idx] = item;
      else this.micRings.unshift(item);
      this._notify();
      return item;
    }
    return this.addOrUpdateFrame({ ...input, id: cleanId, name: cleanName, priceCoins });
  }

  exportState() {
    return {
      branding: { ...this.branding },
      launchInfo: { ...this.launchInfo },
      themes: this.themes,
      dpFrames: this.dpFrames,
      entryEffects: this.entryEffects,
      micRings: this.micRings,
      chatBubbles: this.chatBubbles
    };
  }

  importState(saved) {
    if (!saved || typeof saved !== 'object') return;
    if (saved.branding && typeof saved.branding === 'object') {
      this.branding = { ...this.branding, ...saved.branding };
    }
    if (saved.launchInfo && typeof saved.launchInfo === 'object') {
      this.launchInfo = { ...this.launchInfo, ...saved.launchInfo };
    }
    if (Array.isArray(saved.themes) && saved.themes.length > 0) {
      this.themes = saved.themes;
    }
    if (Array.isArray(saved.dpFrames) && saved.dpFrames.length > 0) {
      this.dpFrames = saved.dpFrames;
    }
    if (Array.isArray(saved.entryEffects) && saved.entryEffects.length > 0) {
      this.entryEffects = saved.entryEffects;
    }
    if (Array.isArray(saved.micRings) && saved.micRings.length > 0) {
      this.micRings = saved.micRings;
    }
    if (Array.isArray(saved.chatBubbles) && saved.chatBubbles.length > 0) {
      this.chatBubbles = saved.chatBubbles;
    }
  }
}

module.exports = {
  ABR_PROFILES,
  VOICE_CHANGERS,
  THEMES,
  DP_FRAMES,
  BrandingStore
};
