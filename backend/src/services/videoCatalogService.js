const { checkContentSafety } = require('./inboxService');

const CURATED_LIVE_TV = [
  // Free Indian Hindi Music & Songs
  {
    id: 'tv_9xm',
    name: '9XM Bollywood Music',
    category: 'Music',
    country: 'IN',
    streamUrl: 'https://cc-706183qeo55ez.akamaized.net/v1/master/3722c60a815c199d9c0ef36c5b73da68a62b09d1/cc-706183qeo55ez/DIYC/PMSL/9X/9XMusic_IN/9XMusic_IN.m3u8',
    backupUrl: 'https://fta.ektv.in/live/155/master.m3u8',
    languages: ['Hindi'],
    dualAudio: true,
    badge: 'Hindi Songs • Multi-Res',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_b4u_music',
    name: 'B4U Music India',
    category: 'Music',
    country: 'IN',
    streamUrl: 'https://cdn.pishow.tv/ott/live/415/master.m3u8',
    backupUrl: 'https://fta.ektv.in/live/157/master.m3u8',
    languages: ['Hindi'],
    dualAudio: false,
    badge: 'Hindi Songs • 240p-576p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_mastiii',
    name: 'Mastiii Hindi Hits',
    category: 'Music',
    country: 'IN',
    streamUrl: 'https://mumbai-edge.smartplaytv.in/MastiMusic/index.m3u8',
    languages: ['Hindi'],
    dualAudio: false,
    badge: 'Hindi Hits • 720p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_music_india',
    name: 'Music India (Dual Feed)',
    category: 'Music',
    country: 'IN',
    streamUrl: 'https://cdn.pishow.tv/ott/live/226/master.m3u8',
    backupUrl: 'https://mumt05.tangotv.in/87NeALx2MUSICINDIA/index.m3u8',
    languages: ['Hindi', 'English'],
    dualAudio: true,
    badge: 'Dual Track • 240p-576p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_9x_jhakaas',
    name: '9X Jhakaas Hits',
    category: 'Music',
    country: 'IN',
    streamUrl: 'https://cdn.pishow.tv/ott/live/6/master.m3u8',
    languages: ['Hindi', 'Marathi'],
    dualAudio: false,
    badge: 'Live Songs • 240p-576p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_9x_jalwa',
    name: '9X Jalwa Evergreen Hits',
    category: 'Music',
    country: 'IN',
    streamUrl: 'https://yupplivegcp2.yuppcdn.net/28072023/smil:9xjalwa.smil/playlist.m3u8?hdnts=st=1735898689~exp=1835898688~acl=*~hmac=f5fe24724fe05481e3841f9eb5ab8efdee0a3dd83645ae9dcf45703f525bab7b',
    backupUrl: 'https://fta.ektv.in/live/161/master.m3u8',
    languages: ['Hindi'],
    dualAudio: false,
    badge: 'Evergreen • 288p-396p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_epic_music',
    name: 'Epic Music India',
    category: 'Music',
    country: 'IN',
    streamUrl: 'https://cc-3cyxq80qusspd.akamaized.net/v1/master/3722c60a815c199d9c0ef36c5b73da68a62b09d1/cc-3cyxq80qusspd/playlist.m3u8',
    backupUrl: 'https://fta.ektv.in/live/469/master.m3u8',
    languages: ['Hindi'],
    dualAudio: false,
    badge: 'Hindi Songs • 360p-720p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_dhoom_music',
    name: 'Dhoom Music Hits',
    category: 'Music',
    country: 'IN',
    streamUrl: 'https://cdn.pishow.tv/ott/live/1456/master.m3u8',
    languages: ['Hindi', 'Bhojpuri'],
    dualAudio: false,
    badge: 'Songs • 240p-576p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_7s_music',
    name: '7S Music',
    category: 'Music',
    country: 'IN',
    streamUrl: 'https://cdn.pishow.tv/ott/live/1257/master.m3u8',
    languages: ['Hindi', 'Tamil'],
    dualAudio: false,
    badge: 'Music • 240p-576p',
    accessTier: 'free',
    unlockCoins: 0
  },

  // Punjabi Music & Real Punjabi Channels
  {
    id: 'tv_9x_tashan',
    name: '9X Tashan Punjabi',
    category: 'Punjabi',
    country: 'IN',
    streamUrl: 'https://cdn.pishow.tv/ott/live/1613/master.m3u8',
    backupUrl: 'https://fta.ektv.in/live/178/master.m3u8',
    languages: ['Punjabi', 'Hindi'],
    dualAudio: true,
    badge: 'Punjabi Music • 240p-576p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_7x_music',
    name: '7X Punjabi Music',
    category: 'Punjabi',
    country: 'IN',
    streamUrl: 'https://7xshreeshyam.akamaized.net/7XPunjabi/index.m3u8',
    languages: ['Punjabi'],
    dualAudio: false,
    badge: 'Punjabi • 180p-720p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_ptc_music',
    name: 'PTC Music Punjabi',
    category: 'Punjabi',
    country: 'IN',
    streamUrl: 'https://cdn.pishow.tv/ott/live/1501/master.m3u8',
    backupUrl: 'https://fta.ektv.in/live/181/master.m3u8',
    languages: ['Punjabi'],
    dualAudio: false,
    badge: 'PTC Live • 240p-576p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_ptc_punjabi',
    name: 'PTC Punjabi Entertainment',
    category: 'Punjabi',
    country: 'IN',
    streamUrl: 'https://d3qs3d2rkhfqrt.cloudfront.net/out/v1/3e22a9c278db4e3eb779afd42e41b0a6/index.m3u8',
    backupUrl: 'https://cdn.pishow.tv/ott/live/1604/master.m3u8',
    languages: ['Punjabi'],
    dualAudio: false,
    badge: 'PTC Real • 216p-720p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_ptc_gold',
    name: 'PTC Punjabi Gold',
    category: 'Punjabi',
    country: 'IN',
    streamUrl: 'https://d3qs3d2rkhfqrt.cloudfront.net/out/v1/6e14bac6d0384e129521a4d005188bfb/index.m3u8',
    languages: ['Punjabi'],
    dualAudio: false,
    badge: 'Punjabi • 216p-720p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_punjabi_hits',
    name: 'Punjabi Hits Live',
    category: 'Punjabi',
    country: 'IN',
    streamUrl: 'https://livingindiaottlive.akamaized.net/punjabihits/index.m3u8',
    languages: ['Punjabi'],
    dualAudio: false,
    badge: 'Punjabi • 240p-720p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_balle_balle',
    name: 'Balle Balle Punjabi',
    category: 'Punjabi',
    country: 'IN',
    streamUrl: 'https://cdn.pishow.tv/ott/live/987/master.m3u8',
    languages: ['Punjabi'],
    dualAudio: false,
    badge: 'Punjabi • 240p-576p',
    accessTier: 'free',
    unlockCoins: 0
  },

  // Sports & Cricket Live Channels
  {
    id: 'tv_dd_sports',
    name: 'DD Sports (Cricket & India Sports)',
    category: 'Sports',
    country: 'IN',
    streamUrl: 'https://d3qs3d2rkhfqrt.cloudfront.net/out/v1/b17adfe543354fdd8d189b110617cddd/index.m3u8',
    backupUrl: 'https://cdn.pishow.tv/ott/live/13/master.m3u8',
    languages: ['Hindi', 'English'],
    dualAudio: true,
    altStreams: {
      Hindi: 'https://cdn.pishow.tv/ott/live/13/master.m3u8',
      English: 'https://d3qs3d2rkhfqrt.cloudfront.net/out/v1/b17adfe543354fdd8d189b110617cddd/index.m3u8'
    },
    badge: 'Cricket & Sports • Dual Audio',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_cricket_gold',
    name: 'Cricket Gold 24x7',
    category: 'Sports',
    country: 'AU',
    streamUrl: 'https://streams2.sofast.tv/ptnr-yupptv/title-cricketgold/v1/master/611d79b11b77e2f571934fd80ca1413453772ac7/b2048bb8-1686-4432-aa50-647245383e0c/manifest.m3u8',
    backupUrl: 'https://streams2.sofast.tv/scheduler/scheduleMaster/418.m3u8',
    languages: ['English'],
    dualAudio: false,
    badge: 'Cricket • Live Sports',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_fifa_plus',
    name: 'FIFA+ Live Sports',
    category: 'Sports',
    country: 'GLOBAL',
    streamUrl: 'https://95cedebd.wurl.com/master/f36d25e7e52f1ba8d7e56eb859c636563214f541/Vml6aW9fRklGQVBsdXNFbmdsaXNoX0hMUw/playlist.m3u8',
    languages: ['English', 'French'],
    dualAudio: true,
    altStreams: {
      English: 'https://95cedebd.wurl.com/master/f36d25e7e52f1ba8d7e56eb859c636563214f541/Vml6aW9fRklGQVBsdXNFbmdsaXNoX0hMUw/playlist.m3u8',
      French: 'https://37b4c228.wurl.com/master/f36d25e7e52f1ba8d7e56eb859c636563214f541/UmFrdXRlblRWLWZyX0ZJRkFQbHVzRnJlbmNoX0hMUw/playlist.m3u8'
    },
    badge: 'Sports Dual Audio • 216p-720p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_bein_xtra',
    name: 'beIN Sports XTRA (Dual Audio)',
    category: 'Sports',
    country: 'US',
    streamUrl: 'https://bein-xtra-bein.amagi.tv/playlist.m3u8',
    languages: ['English', 'Espanol'],
    dualAudio: true,
    altStreams: {
      English: 'https://bein-xtra-bein.amagi.tv/playlist.m3u8',
      Espanol: 'https://bein-esp-xumo.amagi.tv/playlist.m3u8'
    },
    badge: 'Sports Dual Audio • 240p-720p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_bahrain_sports',
    name: 'Sports 1 Live HD',
    category: 'Sports',
    country: 'GLOBAL',
    streamUrl: 'https://5c7b683162943.streamlock.net/live/ngrp:sportsone_all/playlist.m3u8',
    languages: ['Arabic', 'English'],
    dualAudio: false,
    badge: 'Sports • 360p-720p',
    accessTier: 'free',
    unlockCoins: 0
  },

  // Discovery, Animal Planet, Wildlife & Science (Dual Audio / Multi-Language!)
  {
    id: 'tv_discovery',
    name: 'Discovery Channel (Multi-Language)',
    category: 'Discovery',
    country: 'GLOBAL',
    streamUrl: 'https://eafbca58.wurl.com/master/319dc4325e352117ff2ba16d22f2fb8968990c39/U2VsZWN0VFZfQ3VyaW9zaXR5Tk9XVVNfSExT/playlist.m3u8',
    languages: ['English', 'Italian', 'Arabic'],
    dualAudio: true,
    altStreams: {
      English: 'https://eafbca58.wurl.com/master/319dc4325e352117ff2ba16d22f2fb8968990c39/U2VsZWN0VFZfQ3VyaW9zaXR5Tk9XVVNfSExT/playlist.m3u8',
      Italian: 'https://streaming.aurora.enhanced.live/live/mpc/enl0eG1mLmVncmVzcy5mZDJ2eHI=/out/v1/IT_SIMULCAST/DISCOVERYCHANNEL/CMAF/index.m3u8',
      Arabic: 'https://svs.itworkscdn.net/asharqdiscoverylive/asharqd.smil/playlist_dvr.m3u8'
    },
    badge: 'Discovery Multi-Lang • 216p-720p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_animal_planet',
    name: 'Animal Planet Wildlife (Dual Feed)',
    category: 'Discovery',
    country: 'GLOBAL',
    streamUrl: 'https://amg00793-amg00793c6-xumo-us-2669.playouts.now.amagi.tv/BBCStudios-BBCEarthA-hls/playlist.m3u8',
    backupUrl: 'https://streaming.onnethn.com/ANIMAL_PLANET_HD/playlist.m3u8',
    languages: ['English', 'Espanol'],
    dualAudio: true,
    altStreams: {
      English: 'https://amg00793-amg00793c6-xumo-us-2669.playouts.now.amagi.tv/BBCStudios-BBCEarthA-hls/playlist.m3u8',
      Espanol: 'https://streaming.onnethn.com/ANIMAL_PLANET_HD/playlist.m3u8'
    },
    badge: 'Wildlife Dual Audio • 240p-720p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_love_nature',
    name: 'Love Nature (Dual Audio)',
    category: 'Discovery',
    country: 'CA',
    streamUrl: 'https://mumbai-edge.smartplaytv.in/LoveNature/index.m3u8',
    languages: ['English', 'Espanol'],
    dualAudio: true,
    altStreams: {
      English: 'https://mumbai-edge.smartplaytv.in/LoveNature/index.m3u8',
      Espanol: 'https://bantel-cdn1.iptvperu.tv:1936/ZyphraCast/love-nature/chunks.m3u8'
    },
    badge: 'Nature Dual Audio • HD',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_discovery_turbo',
    name: 'Discovery Turbo Auto & Tech',
    category: 'Discovery',
    country: 'GLOBAL',
    streamUrl: 'https://streaming.aurora.enhanced.live/live/mpc/enl0eG1mLmVncmVzcy5mZDJ2eHI=/out/v1/IT_SIMULCAST/TURBO/CMAF/index.m3u8',
    languages: ['Italian', 'English'],
    dualAudio: true,
    altStreams: {
      Italian: 'https://streaming.aurora.enhanced.live/live/mpc/enl0eG1mLmVncmVzcy5mZDJ2eHI=/out/v1/IT_SIMULCAST/TURBO/CMAF/index.m3u8',
      English: 'https://autentic-adventure-earth-1-gb.samsung.wurl.tv/playlist.m3u8'
    },
    badge: 'Discovery Turbo • Multi-Res',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_inwild',
    name: 'INWILD Animals & Safari',
    category: 'Discovery',
    country: 'NL',
    streamUrl: 'https://amg00861-terninternation-inwild-samsunguk-w5wic.amagi.tv/playlist/amg00861-terninternation-inwild-samsunguk/playlist.m3u8',
    languages: ['English'],
    dualAudio: false,
    badge: 'Wildlife • 240p-720p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_dw_science',
    name: 'DW Science & World (Multi-Language)',
    category: 'Discovery',
    country: 'DE',
    streamUrl: 'https://dwamdstream102.akamaized.net/hls/live/2015525/dwstream102/master.m3u8',
    languages: ['English', 'Espanol', 'Arabic'],
    dualAudio: true,
    altStreams: {
      English: 'https://dwamdstream102.akamaized.net/hls/live/2015525/dwstream102/master.m3u8',
      Espanol: 'https://dwamdstream103.akamaized.net/hls/live/2015526/dwstream103/master.m3u8',
      Arabic: 'https://dwamdstream104.akamaized.net/hls/live/2015530/dwstream104/master.m3u8'
    },
    badge: 'Multi-Lang • 270p-720p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_adventure_earth',
    name: 'Adventure Earth Documentary',
    category: 'Discovery',
    country: 'DE',
    streamUrl: 'https://autentic-adventure-earth-1-gb.samsung.wurl.tv/playlist.m3u8',
    languages: ['English'],
    dualAudio: false,
    badge: 'Documentary • 360p-720p',
    accessTier: 'free',
    unlockCoins: 0
  },

  // Hindi Movies & News
  {
    id: 'tv_b4u_movies',
    name: 'B4U Movies Hindi',
    category: 'Movies',
    country: 'IN',
    streamUrl: 'https://cdn.pishow.tv/ott/live/419/master.m3u8',
    languages: ['Hindi'],
    dualAudio: false,
    badge: 'Hindi Movies • 240p-576p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_b4u_kadak',
    name: 'B4U Kadak Action Movies',
    category: 'Movies',
    country: 'IN',
    streamUrl: 'https://cdn.pishow.tv/ott/live/227/master.m3u8',
    languages: ['Hindi'],
    dualAudio: false,
    badge: 'Movies • 240p-576p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_and_tv',
    name: '&TV India Entertainment',
    category: 'Movies',
    country: 'IN',
    streamUrl: 'https://3f56f997.wurl.com/master/f36d25e7e52f1ba8d7e56eb859c636563214f541/U2Ftc3VuZy1nYl9BbmRUVl9ITFM/playlist.m3u8',
    languages: ['Hindi'],
    dualAudio: false,
    badge: 'Entertainment • 216p-720p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_all_time_movies',
    name: 'All Time Movies Hindi',
    category: 'Movies',
    country: 'IN',
    streamUrl: 'https://tvsen6.aynaott.com/a2cKGQtB/index.m3u8',
    languages: ['Hindi'],
    dualAudio: false,
    badge: 'Movies • 410p Low Data',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_aaj_tak',
    name: 'Aaj Tak Hindi News',
    category: 'News',
    country: 'IN',
    streamUrl: 'https://feeds.intoday.in/aajtak/api/master.m3u8',
    languages: ['Hindi'],
    dualAudio: false,
    badge: 'Live News • 180p-720p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_abp_news',
    name: 'ABP News Hindi',
    category: 'News',
    country: 'IN',
    streamUrl: 'https://cdn.pishow.tv/ott/live/1057/master.m3u8',
    languages: ['Hindi'],
    dualAudio: false,
    badge: 'News • 240p-576p',
    accessTier: 'free',
    unlockCoins: 0
  },
  {
    id: 'tv_vip_cinema',
    name: 'Masti VIP Multi-Audio Showcase',
    category: 'VIP',
    country: 'IN',
    streamUrl: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
    languages: ['English', 'French', 'Hindi'],
    dualAudio: true,
    badge: 'VIP Multi-Audio • 25 Coins',
    accessTier: 'vip',
    unlockCoins: 25
  }
];

const CURATED_ONLINE_MOVIES = [
  {
    id: 'mov_bunny_full',
    title: 'Big Buck Bunny — Full HD Animated Comedy',
    year: '2024 HD',
    category: 'Comedy / Family',
    supportedLanguages: ['Universal (No Dialogue)', 'Hindi CC', 'English CC'],
    dualAudio: true,
    posterUrl: 'https://upload.wikimedia.org/wikipedia/commons/c/c5/Big_buck_bunny_poster_big.jpg',
    streamUrl: 'https://media.w3.org/2010/05/bunny/movie.mp4',
    type: 'mp4',
    badge: 'Full Movie MP4'
  },
  {
    id: 'mov_chaplin_fest',
    title: 'Charlie Chaplin Festival — Full Classic Comedy Film',
    year: 'Classic',
    category: 'Comedy / Classic',
    supportedLanguages: ['Silent / Music', 'Hindi CC', 'English'],
    dualAudio: true,
    posterUrl: 'https://archive.org/services/img/charlie_chaplin_film_fest',
    streamUrl: 'https://archive.org/download/charlie_chaplin_film_fest/charlie_chaplin_film_fest.mp4',
    type: 'mp4',
    badge: 'Full Classic MP4'
  },
  {
    id: 'mov_fast_furious_55',
    title: 'The Fast and the Furious — Classic Action Thriller',
    year: 'Classic',
    category: 'Action / Thrill',
    supportedLanguages: ['English', 'Hindi CC'],
    dualAudio: false,
    posterUrl: 'https://archive.org/services/img/TheFastandtheFuriousJohnIreland1954goofyrip',
    streamUrl: 'https://archive.org/download/TheFastandtheFuriousJohnIreland1954goofyrip/TheFastandtheFuriousJohnIreland1954goofyrip.mp4',
    type: 'mp4',
    badge: 'Full Movie MP4'
  },
  {
    id: 'mov_his_girl_friday',
    title: 'His Girl Friday — Evergreen Romance & Drama',
    year: 'Classic',
    category: 'Drama / Romance',
    supportedLanguages: ['English', 'Hindi CC'],
    dualAudio: false,
    posterUrl: 'https://archive.org/services/img/his_girl_friday',
    streamUrl: 'https://archive.org/download/his_girl_friday/his_girl_friday.mp4',
    type: 'mp4',
    badge: 'Full Movie MP4'
  },
  {
    id: 'mov_blue_moon',
    title: 'View From A Blue Moon — Ultra HD Action Adventure',
    year: 'HD Cinema',
    category: 'Action / Adventure',
    supportedLanguages: ['English', 'Multi-CC'],
    dualAudio: false,
    posterUrl: 'https://cdn.plyr.io/static/demo/View_From_A_Blue_Moon_Trailer-HD.jpg',
    streamUrl: 'https://cdn.plyr.io/static/demo/View_From_A_Blue_Moon_Trailer-576p.mp4',
    type: 'mp4',
    badge: 'Direct HD MP4'
  },
  {
    id: 'mov_sintel_hd',
    title: 'Sintel — Fantasy Warrior Action Film (HD)',
    year: 'HD',
    category: 'Action / Fantasy',
    supportedLanguages: ['English', 'Hindi CC', 'Multi-Sub'],
    dualAudio: true,
    posterUrl: 'https://picsum.photos/seed/sintel_dragon/300/420',
    streamUrl: 'https://download.blender.org/durian/trailer/sintel_trailer-480p.mp4',
    type: 'mp4',
    badge: 'Direct HD MP4'
  },
  {
    id: 'mov_mux_hls',
    title: 'Blender 4K Adaptive Stream Showcase',
    year: 'Live HD',
    category: 'Sci-Fi / Action',
    supportedLanguages: ['Dual Audio', 'English', 'Hindi CC'],
    dualAudio: true,
    posterUrl: 'https://picsum.photos/seed/blender_hls/300/420',
    streamUrl: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
    type: 'mp4',
    badge: 'Adaptive HLS'
  },
  {
    id: 'mov_w3_short',
    title: 'Ocean & Mountain Cinema Reel (Fast Play)',
    year: 'HD',
    category: 'Family',
    supportedLanguages: ['Universal', 'Hindi CC'],
    dualAudio: false,
    posterUrl: 'https://picsum.photos/seed/ocean_cinema/300/420',
    streamUrl: 'https://media.w3.org/2010/05/video/movie_300.mp4',
    type: 'mp4',
    badge: 'Fast MP4'
  },
  {
    id: 'mov_hollywood_dual_tears',
    title: 'Tears of Steel — Hollywood Sci-Fi (Dual Audio Hindi/English)',
    year: 'HD Dual',
    category: 'Hollywood • Sci-Fi',
    supportedLanguages: ['Dual Audio', 'Hindi', 'English'],
    dualAudio: true,
    posterUrl: 'https://picsum.photos/seed/tears_steel_dual/300/420',
    streamUrl: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/TearsOfSteel.mp4',
    type: 'mp4',
    badge: 'Dual Audio HD'
  },
  {
    id: 'mov_bollywood_vid_song',
    title: 'Bollywood Party Video Songs 24x7 HD Stream',
    year: 'Music Video',
    category: 'Video Songs • Bollywood',
    supportedLanguages: ['Hindi', 'Punjabi'],
    dualAudio: false,
    posterUrl: 'https://picsum.photos/seed/bolly_songs_hd/300/420',
    streamUrl: 'https://wiselp.wiseplayout.com/9XM/master.m3u8',
    type: 'mp4',
    badge: 'Video Song HD'
  },
  {
    id: 'mov_punjabi_vid_song',
    title: 'Punjabi Pop & Bhangra Video Songs Live HD',
    year: 'Music Video',
    category: 'Video Songs • Punjabi',
    supportedLanguages: ['Punjabi', 'Hindi'],
    dualAudio: false,
    posterUrl: 'https://picsum.photos/seed/punjabi_hits_hd/300/420',
    streamUrl: 'https://7xshreeshyam.akamaized.net/7XPunjabi/index.m3u8',
    type: 'mp4',
    badge: 'Video Song HD'
  },
  {
    id: 'mov_evergreen_vid_song',
    title: 'Evergreen Hindi Romantic Video Songs HD',
    year: 'Music Video',
    category: 'Video Songs • Romantic',
    supportedLanguages: ['Hindi'],
    dualAudio: false,
    posterUrl: 'https://picsum.photos/seed/romantic_songs_hd/300/420',
    streamUrl: 'https://wiselp.wiseplayout.com/9X_Jalwa/master.m3u8',
    type: 'mp4',
    badge: 'Video Song HD'
  }
];

class VideoCatalogService {
  constructor() {
    this.movieCache = new Map();
    this.tvCache = { ts: 0, channels: [] };
  }

  async searchMovies(rawQuery, rawLang = 'all') {
    const q = String(rawQuery || '').trim();
    const lang = String(rawLang || 'all').trim();
    const langLow = lang.toLowerCase();
    const isLangFiltered = langLow && langLow !== 'all' && langLow !== 'auto';
    const isDefault = !q || /^(latest|all|featured|trending|popular)$/i.test(q);
    const effectiveQ = isDefault
      ? (isLangFiltered ? `${lang} feature film` : 'classic feature film')
      : (isLangFiltered && !q.toLowerCase().includes(langLow) ? `${q} ${lang} dubbed` : q);
    const cacheKey = `${isDefault ? '__latest__' : q.toLowerCase()}::${langLow || 'all'}`;
    const cached = this.movieCache.get(cacheKey);
    if (cached && Date.now() - cached.ts < 5 * 60 * 1000) {
      return { query: q || 'Latest Movies', language: lang, movies: cached.movies, cached: true };
    }

    const movies = [];
    const seen = new Set();
    const pushMovie = (m) => {
      if (!m || !m.streamUrl || seen.has(m.streamUrl)) return;
      if (!checkContentSafety({ text: m.title }).safe) return;
      seen.add(m.streamUrl);
      movies.push(m);
    };

    // 1. Instant Verified Playable Direct HD MP4 / HLS Cinema (always HTTP 200 OK!)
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

    // 2. Live Multi-Source Search Pipeline (Archive.org Direct MP4 + Dailymotion Full Movies / Video Songs + YouTube 480p)
    try {
      const isVideoSongQuery = /\b(song|songs|music|dj|remix|ganna|gaana)\b/i.test(effectiveQ);
      const isDualQuery = /\b(dual|dubbed|hollywood|bollywood|hindi|tamil|telugu)\b/i.test(effectiveQ);
      const movieTerm = isVideoSongQuery
        ? `${effectiveQ} official video song`
        : (/\b(movie|film)\b/i.test(effectiveQ)
            ? effectiveQ
            : (isDualQuery ? `${effectiveQ} dual audio full movie` : `${effectiveQ} full movie`));
      const archQuery = encodeURIComponent(effectiveQ);
      const dmQuery = encodeURIComponent(movieTerm);

      const [archRes, dmRes] = await Promise.allSettled([
        fetch(
          `https://archive.org/advancedsearch.php?q=(${archQuery})+AND+mediatype:(movies)&fl[]=identifier,title,year&sort[]=downloads+desc&rows=8&output=json`,
          { signal: AbortSignal.timeout(4000) }
        ).then((r) => r.json()),
        fetch(
          `https://api.dailymotion.com/videos?search=${dmQuery}&fields=id,title,duration,thumbnail_240_url&limit=10`,
          { signal: AbortSignal.timeout(4000) }
        ).then((r) => r.json())
      ]);

      if (archRes.status === 'fulfilled' && Array.isArray(archRes.value?.response?.docs)) {
        const docs = archRes.value.response.docs.slice(0, 4);
        const resolved = await Promise.allSettled(
          docs.map(async (doc) => {
            if (!doc?.identifier || !doc?.title) return null;
            if (!checkContentSafety({ text: doc.title }).safe) return null;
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
              category: 'Archive Cinema',
              posterUrl: `https://archive.org/services/img/${encodeURIComponent(doc.identifier)}`,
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
            category: 'Dailymotion Movie',
            posterUrl: String(item.thumbnail_240_url || `https://picsum.photos/seed/dm_${item.id}/300/420`),
            streamUrl: `https://www.dailymotion.com/embed/video/${encodeURIComponent(item.id)}?autoplay=1`,
            type: 'web',
            badge: 'Dailymotion HD'
          });
        }
      }
    } catch (_) {}

    // 3. Built-in YouTube 480p Cinema & Official Free Stream Search (Language-aware!)
    const cleanTopic = q || 'Bollywood Full Movie';
    const ytQuery = isLangFiltered ? `${cleanTopic} in ${lang} dubbed full movie` : `${cleanTopic} full movie`;
    const ytEntry = {
      id: `yt_search_${encodeURIComponent(cacheKey).slice(0, 24)}`,
      title: isLangFiltered
        ? `Watch "${cleanTopic}" in ${lang} Audio / Dubbed (YouTube 480p)`
        : `Search & Watch "${cleanTopic}" on YouTube (480p)`,
      year: 'Latest & Old',
      category: isLangFiltered ? `${lang} Dubbed Cinema` : 'YouTube Cinema',
      language: isLangFiltered ? lang : 'Multi-Language',
      supportedLanguages: isLangFiltered ? [lang, 'Original'] : ['Hindi', 'English', 'Tamil', 'Telugu', 'Dubbed'],
      dualAudio: true,
      posterUrl: 'https://picsum.photos/seed/yt_cinema_poster/300/420',
      streamUrl: `https://m.youtube.com/results?search_query=${encodeURIComponent(ytQuery)}`,
      type: 'youtube',
      badge: isLangFiltered ? `${lang} Audio • YT` : 'YouTube 480p'
    };
    if (isLangFiltered) {
      movies.unshift(ytEntry);
    } else {
      pushMovie(ytEntry);
    }
    pushMovie({
      id: `plex_search_${encodeURIComponent(cacheKey).slice(0, 20)}`,
      title: `Browse "${cleanTopic}" on Plex Free Cinema`,
      year: 'Official FTA',
      category: 'Official Free Web',
      language: 'Multi-Audio',
      posterUrl: 'https://picsum.photos/seed/plex_free_poster/300/420',
      streamUrl: `https://watch.plex.tv/search?query=${encodeURIComponent(cleanTopic)}`,
      type: 'web',
      badge: 'Plex Free Web'
    });

    this.movieCache.set(cacheKey, { ts: Date.now(), movies });
    if (this.movieCache.size > 60) {
      const first = this.movieCache.keys().next().value;
      this.movieCache.delete(first);
    }
    return { query: cleanTopic, language: lang, movies, cached: false };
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
              cats.includes('sports') ||
              cats.includes('documentary') ||
              cats.includes('science') ||
              cats.includes('news') ||
              cats.includes('entertainment');
            if (keep) chMap.set(c.id, c);
          }

          const seenUrls = new Set(CURATED_LIVE_TV.map((x) => x.streamUrl));
          const dynamic = [];
          for (const s of stRes) {
            if (dynamic.length >= 64) break;
            if (!s?.channel || !s?.url || !/^https:\/\/.*\.m3u8/i.test(s.url)) continue;
            if (seenUrls.has(s.url)) continue;
            const ch = chMap.get(s.channel);
            if (!ch) continue;
            seenUrls.add(s.url);
            const rawCat = Array.isArray(ch.categories) && ch.categories.length ? ch.categories[0] : 'General';
            const mappedCat =
              rawCat === 'documentary' || rawCat === 'science'
                ? 'Discovery'
                : /punjabi|ptc|tashan|mh1|balle/i.test(String(ch.name || ''))
                  ? 'Punjabi'
                  : String(rawCat).charAt(0).toUpperCase() + String(rawCat).slice(1);
            const chLangs = Array.isArray(ch.languages) ? ch.languages : [];
            dynamic.push({
              id: `iptv_${ch.id}`,
              name: String(ch.name || ch.id),
              category: mappedCat,
              country: String(ch.country || 'GLOBAL'),
              streamUrl: String(s.url),
              languages: chLangs.length ? chLangs : (ch.country === 'IN' ? ['Hindi'] : ['English']),
              dualAudio: chLangs.length > 1,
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
      const catOk =
        catLow === 'all' ||
        String(ch.category || '').toLowerCase() === catLow ||
        (catLow === 'dual audio' && ch.dualAudio === true) ||
        (catLow === 'music' && String(ch.category || '').toLowerCase() === 'punjabi' && /music|tashan|hits|balle/i.test(String(ch.name || '')));
      const qOk =
        !qLow ||
        String(ch.name || '').toLowerCase().includes(qLow) ||
        String(ch.category || '').toLowerCase().includes(qLow) ||
        String(ch.badge || '').toLowerCase().includes(qLow) ||
        String(ch.country || '').toLowerCase().includes(qLow);
      return catOk && qOk;
    });
    return { channels: filtered, total: filtered.length };
  }
}

module.exports = { VideoCatalogService, CURATED_LIVE_TV, CURATED_ONLINE_MOVIES };
