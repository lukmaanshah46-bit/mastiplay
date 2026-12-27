const { ABR_PROFILES } = require('../config/branding');

/**
 * Computes authoritative playback state with NTP-style time progression and drift tolerance.
 * Any client can determine exact target position:
 *   targetPositionMs = isPlaying ? positionMs + (serverNowMs - anchorServerTimeMs) * playbackRate : positionMs
 */
class SyncEngine {
  constructor({ driftToleranceMs = 650 } = {}) {
    this.driftToleranceMs = driftToleranceMs;
  }

  createInitialMediaState({
    mediaUrl = 'https://media.w3.org/2010/05/bunny/movie.mp4',
    mediaType = 'video',
    title = 'MastiPlay Live Cinema',
    durationMs = 596000,
    maxQuality = '720p',
    minQuality = '144p',
    selectedQuality = '360p'
  } = {}) {
    return {
      mediaUrl,
      mediaType,
      title,
      durationMs,
      isPlaying: false,
      positionMs: 0,
      playbackRate: 1.0,
      anchorServerTimeMs: Date.now(),
      maxQuality,
      minQuality,
      selectedQuality,
      availableQualities: ABR_PROFILES.map((p) => p.label),
      version: 1
    };
  }

  computeLivePositionMs(state, nowMs = Date.now()) {
    if (!state.isPlaying) {
      return Math.max(0, Math.min(state.durationMs || Number.MAX_SAFE_INTEGER, state.positionMs));
    }
    const elapsedMs = Math.max(0, nowMs - state.anchorServerTimeMs) * (state.playbackRate || 1.0);
    const nextPos = state.positionMs + elapsedMs;
    if (state.durationMs && nextPos >= state.durationMs) {
      return state.durationMs;
    }
    return Math.max(0, Math.round(nextPos));
  }

  _expireEndedAudioIfNeeded(state, nowMs = Date.now()) {
    if (state && state.isPlaying && state.mediaType === 'audio') {
      const elapsed = Math.max(0, nowMs - (state.anchorServerTimeMs || nowMs)) + (state.positionMs || 0);
      const maxDur = state.audioDurationMs || 45000;
      if (elapsed >= maxDur) {
        state.isPlaying = false;
        state.mediaType = 'video';
        state.mediaUrl = '';
        state.positionMs = 0;
        state.anchorServerTimeMs = nowMs;
      }
    }
  }

  applyAction(state, { action, positionMs, playbackRate, quality, mediaUrl, mediaType, title, durationMs, nowMs = Date.now() }) {
    const currentPos = this.computeLivePositionMs(state, nowMs);
    const nextRate = typeof playbackRate === 'number' && playbackRate > 0 ? playbackRate : state.playbackRate;

    switch (action) {
      case 'share_movie': {
        if (typeof mediaUrl === 'string' && mediaUrl.trim()) {
          state.mediaUrl = mediaUrl.trim();
        }
        if (typeof title === 'string' && title.trim()) {
          state.title = title.trim();
        }
        state.mediaType = mediaType === 'audio' ? 'audio' : 'video';
        if (state.mediaType === 'audio') {
          const isPreview = /itunes\.apple\.com|dzcdn\.net/i.test(state.mediaUrl || '');
          state.audioDurationMs = Number(durationMs) > 0 ? Number(durationMs) : (isPreview ? 35000 : 240000);
        }
        state.positionMs = 0;
        state.isPlaying = true;
        state.anchorServerTimeMs = nowMs;
        break;
      }
      case 'play': {
        if (typeof mediaUrl === 'string' && mediaUrl.trim()) {
          state.mediaUrl = mediaUrl.trim();
        }
        if (typeof title === 'string' && title.trim()) {
          state.title = title.trim();
        }
        if (mediaType === 'audio' || mediaType === 'video') {
          state.mediaType = mediaType;
        }
        if (state.mediaType === 'audio') {
          const isPreview = /itunes\.apple\.com|dzcdn\.net/i.test(state.mediaUrl || '');
          state.audioDurationMs = Number(durationMs) > 0 ? Number(durationMs) : (isPreview ? 35000 : 240000);
        }
        state.positionMs = typeof positionMs === 'number' ? Math.max(0, positionMs) : currentPos;
        state.isPlaying = true;
        state.playbackRate = nextRate;
        state.anchorServerTimeMs = nowMs;
        break;
      }
      case 'pause': {
        state.positionMs = typeof positionMs === 'number' ? Math.max(0, positionMs) : currentPos;
        state.isPlaying = false;
        state.anchorServerTimeMs = nowMs;
        if (state.mediaType === 'audio') {
          state.mediaUrl = '';
          state.mediaType = 'video';
        }
        break;
      }
      case 'stop': {
        state.positionMs = 0;
        state.isPlaying = false;
        state.mediaUrl = '';
        state.mediaType = 'video';
        state.anchorServerTimeMs = nowMs;
        break;
      }
      case 'seek': {
        if (typeof positionMs !== 'number' || Number.isNaN(positionMs)) {
          throw new Error('seek requires numeric positionMs');
        }
        state.positionMs = Math.max(0, Math.min(state.durationMs || Number.MAX_SAFE_INTEGER, Math.round(positionMs)));
        state.anchorServerTimeMs = nowMs;
        break;
      }
      case 'rate': {
        state.positionMs = currentPos;
        state.playbackRate = nextRate;
        state.anchorServerTimeMs = nowMs;
        break;
      }
      case 'quality': {
        const valid = ['auto', ...ABR_PROFILES.map((p) => p.label)];
        if (valid.includes(quality)) {
          state.selectedQuality = quality;
        }
        break;
      }
      default:
        throw new Error(`Unsupported playback action: ${action}`);
    }

    state.version += 1;
    return this.snapshot(state, nowMs);
  }

  /**
   * Recommends ABR tier from 720p down to 144p based on measured bandwidth (kbps) & RTT (ms).
   */
  recommendQuality({ bandwidthKbps = 1500, rttMs = 80 } = {}) {
    // Penalize effective bandwidth when packet latency is high
    const penaltyFactor = rttMs > 400 ? 0.55 : rttMs > 200 ? 0.75 : 0.92;
    const effectiveKbps = bandwidthKbps * penaltyFactor;

    for (const profile of ABR_PROFILES) {
      if (effectiveKbps >= profile.bitrateKbps) {
        return profile;
      }
    }
    return ABR_PROFILES[ABR_PROFILES.length - 1]; // 144p floor
  }

  evaluateDrift(state, clientPositionMs, nowMs = Date.now()) {
    const serverPositionMs = this.computeLivePositionMs(state, nowMs);
    const driftMs = serverPositionMs - clientPositionMs;
    return {
      serverPositionMs,
      clientPositionMs,
      driftMs,
      needsSeekCorrection: Math.abs(driftMs) > this.driftToleranceMs
    };
  }

  snapshot(state, nowMs = Date.now()) {
    this._expireEndedAudioIfNeeded(state, nowMs);
    return {
      ...state,
      computedPositionMs: this.computeLivePositionMs(state, nowMs),
      serverTimeMs: nowMs,
      driftToleranceMs: this.driftToleranceMs
    };
  }
}

module.exports = { SyncEngine };
