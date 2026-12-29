// Dynamic Server-Driven Animated Emojis Catalog
// Adding a file in backend/public/emojis/ and an entry here publishes new transparent
// animated emojis to ALL installed v1.0.42+ mobile apps immediately WITHOUT an APK update!
const SERVER_ANIMATED_EMOJIS = [
  {
    id: 'srv_cry_tears',
    code: 'SRV:srv_cry_tears',
    label: 'Crying Tears',
    subtitle: 'Sad Cry',
    assetName: 'cry_tears.webp',
    assetUrl: '/emojis/cry_tears.webp',
    bundledAsset: 'assets/emojis/cry_tears.webp',
    fallbackGlyph: '😭',
    category: 'emotions',
    accentHex: '#40C4FF'
  },
  {
    id: 'srv_teasing_monkey',
    code: 'SRV:srv_teasing_monkey',
    label: 'Naughty Monkey',
    subtitle: 'Tease',
    assetName: 'teasing_monkey.webp',
    assetUrl: '/emojis/teasing_monkey.webp',
    bundledAsset: 'assets/emojis/teasing_monkey.webp',
    fallbackGlyph: '😜',
    category: 'fun',
    accentHex: '#FFB300'
  },
  {
    id: 'srv_teasing_cat',
    code: 'SRV:srv_teasing_cat',
    label: 'Tom Cat Tease',
    subtitle: 'Playful Cat',
    assetName: 'teasing_cat.webp',
    assetUrl: '/emojis/teasing_cat.webp',
    bundledAsset: 'assets/emojis/teasing_cat.webp',
    fallbackGlyph: '😼',
    category: 'fun',
    accentHex: '#64B5F6'
  },
  {
    id: 'srv_watching_angry',
    code: 'SRV:srv_watching_angry',
    label: 'Watching You',
    subtitle: 'Warning',
    assetName: 'watching_angry.webp',
    assetUrl: '/emojis/watching_angry.webp',
    bundledAsset: 'assets/emojis/watching_angry.webp',
    fallbackGlyph: '😠',
    category: 'reactions',
    accentHex: '#FF5252'
  }
];

function listServerEmojis() {
  return SERVER_ANIMATED_EMOJIS;
}

module.exports = { SERVER_ANIMATED_EMOJIS, listServerEmojis };
