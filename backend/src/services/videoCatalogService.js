const CURATED_LIVE_TV = [
  {
    id: 'tv_9xm',
    name: '9XM Bollywood Music',
    category: 'Music',
    country: 'IN',
    streamUrl: 'https://wiselp.wiseplayout.com/9XM/master.m3u8',
    badge: 'LIVE TV • IN',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_9x_jalwa',
    name: '9X Jalwa Evergreen Hits',
    category: 'Music',
    country: 'IN',
    streamUrl: 'https://wiselp.wiseplayout.com/9X_Jalwa/master.m3u8',
    badge: 'LIVE TV • IN',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_9x_jhakaas',
    name: '9X Jhakaas',
    category: 'Music',
    country: 'IN',
    streamUrl: 'https://wiselp.wiseplayout.com/9X_Jhakaas/master.m3u8',
    badge: 'LIVE TV • IN',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_7s_music',
    name: '7S Music',
    category: 'Music',
    country: 'IN',
    streamUrl: 'https://cdn.pishow.tv/ott/live/1257/master.m3u8',
    badge: 'LIVE TV • IN',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_7x_music',
    name: '7X Punjabi Music',
    category: 'Music',
    country: 'IN',
    streamUrl: 'https://7xshreeshyam.akamaized.net/7XPunjabi/index.m3u8',
    badge: 'LIVE TV • IN',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_4tv_news',
    name: '4TV News',
    category: 'News',
    country: 'IN',
    streamUrl: 'https://cdn.pishow.tv/ott/live/1007/master.m3u8',
    badge: 'LIVE TV • News',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_9plus_news',
    name: '9 Plus News',
    category: 'News',
    country: 'IN',
    streamUrl: 'https://stream.ottlive.co.in/9plusnews/index.m3u8',
    badge: 'LIVE TV • News',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_00s_replay',
    name: '00s Replay Cinema & Hits',
    category: 'Movies',
    country: 'GLOBAL',
    streamUrl: 'https://jmp2.uk/plu-62ba60f059624e000781c436.m3u8',
    badge: 'LIVE TV • Movies',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_vip_cinema',
    name: 'Masti VIP Cinema Showcase HD',
    category: 'VIP',
    country: 'IN',
    streamUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/TearsOfSteel.mp4',
    badge: 'VIP • 25 Coins',
    accessTier: 'vip',
    unlockCoins: 25
  }
];

const CURATED_ONLINE_MOVIES = [
  {
    id: 'mov_tears_of_steel',
    title: 'Tears of Steel — Sci-Fi Action Feature (HD)',
    year: '2012',
    category: 'Action / Sci-Fi',
    streamUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/TearsOfSteel.mp4',
    type: 'mp4',
    badge: 'Direct HD MP4'
  },
  {
    id: 'mov_sintel',
    title: 'Sintel — Epic Fantasy Action Film (HD)',
    year: '2010',
    category: 'Action / Fantasy',
    streamUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/Sintel.mp4',
    type: 'mp4',
    badge: 'Direct HD MP4'
  },
  {
    id: 'mov_big_buck_bunny',
    title: 'Big Buck Bunny — Comedy Animated Film (HD)',
    year: '2008',
    category: 'Comedy / Family',
    streamUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4',
    type: 'mp4',
    badge: 'Direct HD MP4'
  },
  {
    id: 'mov_elephants_dream',
    title: 'Elephants Dream — Classic Sci-Fi Cinema',
    year: '2006',
    category: 'Classic / Sci-Fi',
    streamUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ElephantsDream.mp4',
    type: 'mp4',
    badge: 'Direct HD MP4'
  },
  {
    id: 'mov_subaru_rally',
    title: 'Drift & Speed Action Showcase (HD)',
    year: '2024',
    category: 'Action',
    streamUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/SubaruOutbackOnStreetAndDirt.mp4',
    type: 'mp4',
    badge: 'Direct HD MP4'
  },
  {
    id: 'mov_for_bigger_blazes',
    title: 'For Bigger Blazes — Action Cinema Trailer & Feature',
    year: '2024',
    category: 'Action / Thrill',
    streamUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerBlazes.mp4',
    type: 'mp4',
    badge: 'Direct HD MP4'
  },
  {
    id: 'mov_for_bigger_escapes',
    title: 'For Bigger Escapes — Adventure Film HD',
    year: '2024',
    category: 'Adventure',
    streamUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerEscapes.mp4',
    type: 'mp4',
    badge: 'Direct HD MP4'
  },
  {
    id: 'mov_bullrun',
    title: 'We Are Going On Bullrun — Road Thriller',
    year: '2023',
    category: 'Thriller',
    streamUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/WeAreGoingOnBullrun.mp4',
    type: 'mp4',
    badge: 'Direct HD MP4'
  }
];

class VideoCatalogService {
  constructor() {
    this.movieCache = new Map();
    this.tvCache = { ts: 0, channels: [] };
  }

  async searchMovies(rawQuery) {
    const q = String(rawQuery || '').trim();
    const isDefault = !q || /^(latest|all|featured|trending|popular)$/i.test(q);
    const effectiveQ = isDefault ? 'classic movie' : q;
    const cacheKey = (isDefault ? '__latest__' : q.toLowerCase());
    const cached = this.movieCache.get(cacheKey);
    if (cached && Date.now() - cached.ts < 5 * 60 * 1000) {
      return { query: q || 'Latest Movies', movies: cached.movies, cached: true };
    }

    const movies = [];
    const seen = new Set();
    const pushMovie = (m) => {
      if (!m || !m.streamUrl || seen.has(m.streamUrl)) return;
      seen.add(m.streamUrl);
      movies.push(m);
    };

    // 1. Instant Curated Direct HD MP4 Cinema (always playable directly in ExoPlayer!)
    const tokens = effectiveQ.toLowerCase().split(/\s+/).filter(Boolean);
    const ranked = [...CURATED_ONLINE_MOVIES].sort((a, b) => {
      const hayA = `${a.title} ${a.category} ${a.year}`.toLowerCase();
      const hayB = `${b.title} ${b.category} ${b.year}`.toLowerCase();
      const scoreA = tokens.reduce((acc, t) => acc + (hayA.includes(t) ? 1 : 0), 0);
      const scoreB = tokens.reduce((acc, t) => acc + (hayB.includes(t) ? 1 : 0), 0);
      return scoreB - scoreA;
    });
    for (const m of ranked) {
      pushMovie(m);
    }

    // 2. Live Multi-Source Search Pipeline (Archive Direct MP4 + Dailymotion + YouTube 480p + Plex)
    try {
      const archQuery = encodeURIComponent(effectiveQ);
      const [archRes, dmRes] = await Promise.allSettled([
        fetch(
          `https://archive.org/advancedsearch.php?q=(${archQuery})+AND+mediatype:(movies)&fl[]=identifier,title,year,creator&rows=8&output=json`,
          { signal: AbortSignal.timeout(4000) }
        ).then((r) => r.json()),
        fetch(
          `https://api.dailymotion.com/videos?search=${archQuery}&fields=id,title,duration,url&limit=6`,
          { signal: AbortSignal.timeout(4000) }
        ).then((r) => r.json())
      ]);

      if (archRes.status === 'fulfilled' && Array.isArray(archRes.value?.response?.docs)) {
        const docs = archRes.value.response.docs.slice(0, 5);
        const resolved = await Promise.allSettled(
          docs.map(async (doc) => {
            if (!doc?.identifier || !doc?.title) return null;
            const meta = await fetch(`https://archive.org/metadata/${encodeURIComponent(doc.identifier)}/files`, {
              signal: AbortSignal.timeout(3000)
            }).then((r) => (r.ok ? r.json() : null));
            const files = Array.isArray(meta?.result) ? meta.result : [];
            const mp4 =
              files.find((f) => /\.mp4$/i.test(String(f.name || '')) && !/\.ia\.mp4$/i.test(String(f.name || ''))) ||
              files.find((f) => /\.mp4$/i.test(String(f.name || '')));
            if (!mp4?.name) return null;
            return {
              id: `arch_${doc.identifier}`,
              title: String(doc.title),
              year: String(doc.year || 'Archive'),
              category: 'Archive Direct Cinema',
              streamUrl: `https://archive.org/download/${encodeURIComponent(doc.identifier)}/${encodeURIComponent(mp4.name)}`,
              type: 'mp4',
              badge: 'Direct MP4'
            };
          })
        );
        for (const r of resolved) {
          if (r.status === 'fulfilled' && r.value) pushMovie(r.value);
        }
      }

      if (dmRes.status === 'fulfilled' && Array.isArray(dmRes.value?.list)) {
        for (const item of dmRes.value.list) {
          if (!item?.id || !item?.title) continue;
          pushMovie({
            id: `dm_${item.id}`,
            title: String(item.title),
            year: item.duration ? `${Math.max(1, Math.round(item.duration / 60))}m` : 'Online',
            category: 'Dailymotion Stream',
            streamUrl: `https://www.dailymotion.com/embed/video/${encodeURIComponent(item.id)}?autoplay=1`,
            type: 'web',
            badge: 'Dailymotion Player'
          });
        }
      }
    } catch (_) {}

    // 3. Built-in YouTube 480p Cinema & Official Free Stream Fallback (always available)
    const cleanTopic = q || 'Bollywood Full Movie';
    pushMovie({
      id: `yt_search_${encodeURIComponent(cacheKey).slice(0, 24)}`,
      title: `Watch "${cleanTopic}" on YouTube Cinema (480p)`,
      year: 'Latest & Old',
      category: 'YouTube Search',
      streamUrl: `https://m.youtube.com/results?search_query=${encodeURIComponent(`${cleanTopic} full movie`)}`,
      type: 'youtube',
      badge: 'YouTube 480p'
    });
    pushMovie({
      id: `plex_search_${encodeURIComponent(cacheKey).slice(0, 20)}`,
      title: `Find "${cleanTopic}" on Plex Free Cinema`,
      year: 'Official FTA',
      category: 'Ad-Supported Official',
      streamUrl: `https://watch.plex.tv/search?query=${encodeURIComponent(cleanTopic)}`,
      type: 'web',
      badge: 'Plex Free Web'
    });

    this.movieCache.set(cacheKey, { ts: Date.now(), movies });
    if (this.movieCache.size > 60) {
      const first = this.movieCache.keys().next().value;
      this.movieCache.delete(first);
    }
    return { query: cleanTopic, movies, cached: false };
  }

  async listLiveTvChannels({ category = 'all', q = '' } = {}) {
    let all = [...CURATED_LIVE_TV];
    const now = Date.now();

    if (this.tvCache.channels.length > 0 && now - this.tvCache.ts < 30 * 60 * 1000) {
      all = [...CURATED_LIVE_TV, ...this.tvCache.channels];
    } else {
      try {
        const [chRes, stRes] = await Promise.all([
          fetch('https://iptv-org.github.io/api/channels.json', { signal: AbortSignal.timeout(4500) }).then((r) => r.json()),
          fetch('https://iptv-org.github.io/api/streams.json', { signal: AbortSignal.timeout(4500) }).then((r) => r.json())
        ]);
        if (Array.isArray(chRes) && Array.isArray(stRes)) {
          const chMap = new Map();
          for (const c of chRes) {
            if (!c?.id) continue;
            const cats = Array.isArray(c.categories) ? c.categories : [];
            const keep =
              c.country === 'IN' ||
              cats.includes('movies') ||
              cats.includes('music') ||
              cats.includes('news') ||
              cats.includes('entertainment');
            if (keep) chMap.set(c.id, c);
          }

          const seenUrls = new Set(CURATED_LIVE_TV.map((x) => x.streamUrl));
          const dynamic = [];
          for (const s of stRes) {
            if (dynamic.length >= 48) break;
            if (!s?.channel || !s?.url || !/^https:\/\/.*\.m3u8/i.test(s.url)) continue;
            if (seenUrls.has(s.url)) continue;
            const ch = chMap.get(s.channel);
            if (!ch) continue;
            seenUrls.add(s.url);
            const rawCat = Array.isArray(ch.categories) && ch.categories.length ? ch.categories[0] : 'General';
            const niceCat = String(rawCat).charAt(0).toUpperCase() + String(rawCat).slice(1);
            dynamic.push({
              id: `iptv_${ch.id}`,
              name: String(ch.name || ch.id),
              category: niceCat,
              country: String(ch.country || 'GLOBAL'),
              streamUrl: String(s.url),
              badge: `LIVE TV • ${ch.country || 'FTA'}`,
              accessTier: 'free',
              unlockCoins: 0
            });
          }
          if (dynamic.length > 0) {
            this.tvCache = { ts: now, channels: dynamic };
            all = [...CURATED_LIVE_TV, ...dynamic];
          }
        }
      } catch (_) {}
    }

    const catLow = String(category || 'all').trim().toLowerCase();
    const qLow = String(q || '').trim().toLowerCase();
    const filtered = all.filter((ch) => {
      const catOk = catLow === 'all' || String(ch.category || '').toLowerCase() === catLow;
      const qOk =
        !qLow ||
        String(ch.name || '').toLowerCase().includes(qLow) ||
        String(ch.category || '').toLowerCase().includes(qLow) ||
        String(ch.country || '').toLowerCase().includes(qLow);
      return catOk && qOk;
    });
    return { channels: filtered, total: filtered.length };
  }
}

module.exports = { VideoCatalogService, CURATED_LIVE_TV, CURATED_ONLINE_MOVIES };
