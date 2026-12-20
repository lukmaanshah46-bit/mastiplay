const crypto = require('crypto');

class ApkCatalogService {
  constructor() {
    this.apks = [
      {
        id: 'mod_greedy_arcade',
        name: 'Greedy Arcade Pro',
        packageName: 'com.mastiplay.plugin.greedy',
        versionName: '2.1.0',
        versionCode: 21,
        minSdk: 21,
        sizeLabel: '4.2 MB',
        sha256: crypto.createHash('sha256').update('com.mastiplay.plugin.greedy:21').digest('hex'),
        description: 'Standalone Greedy Gaming tournament APK module installable directly inside MastiPlay.',
        category: 'Mini-Game APK',
        downloadUrl: '/api/apks/mod_greedy_arcade/package',
        entryMode: 'android_apk'
      },
      {
        id: 'mod_cricket_blitz',
        name: 'Masti Cricket Blitz',
        packageName: 'com.mastiplay.plugin.cricket',
        versionName: '1.8.4',
        versionCode: 18,
        minSdk: 21,
        sizeLabel: '6.8 MB',
        sha256: crypto.createHash('sha256').update('com.mastiplay.plugin.cricket:18').digest('hex'),
        description: 'Interactive 3D-lite Cricket mini-game & live scorecard plugin APK.',
        category: 'Sports APK',
        downloadUrl: '/api/apks/mod_cricket_blitz/package',
        entryMode: 'android_apk'
      },
      {
        id: 'mod_karaoke_fx',
        name: 'Masti Voice FX Studio',
        packageName: 'com.mastiplay.plugin.voicefx',
        versionName: '1.4.0',
        versionCode: 14,
        minSdk: 21,
        sizeLabel: '3.1 MB',
        sha256: crypto.createHash('sha256').update('com.mastiplay.plugin.voicefx:14').digest('hex'),
        description: 'Extra DSP reverb, echo, and voice-pack add-on APK for MastiPlay rooms.',
        category: 'Audio Tool APK',
        downloadUrl: '/api/apks/mod_karaoke_fx/package',
        entryMode: 'android_apk'
      }
    ];
  }

  listApks() {
    return this.apks;
  }

  getApkById(id) {
    return this.apks.find((a) => a.id === id) || null;
  }

  registerApk(payload) {
    if (!payload?.name || !payload?.packageName) {
      throw new Error('APK name and packageName are required');
    }
    const entry = {
      id: payload.id || `mod_${Date.now()}`,
      name: payload.name,
      packageName: payload.packageName,
      versionName: payload.versionName || '1.0.0',
      versionCode: Number(payload.versionCode || 1),
      minSdk: Number(payload.minSdk || 21),
      sizeLabel: payload.sizeLabel || '2.0 MB',
      sha256:
        payload.sha256 ||
        crypto.createHash('sha256').update(`${payload.packageName}:${payload.versionCode || 1}`).digest('hex'),
      description: payload.description || 'Custom MastiPlay internal APK plugin.',
      category: payload.category || 'Custom APK',
      downloadUrl: payload.downloadUrl || '',
      entryMode: 'android_apk'
    };
    this.apks.push(entry);
    return entry;
  }
}

module.exports = { ApkCatalogService };
