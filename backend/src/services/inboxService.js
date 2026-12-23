const { v4: uuidv4 } = require('uuid');

const BLOCKED_VULGAR_PATTERNS = [
  /\b(porn|xxx|xvideos|xnxx|pornhub|onlyfans|nude|nudes|naked|hentai|nsfw|boob|boobs|tits|dick|cock|pussy|vagina|penis|fuck|fucking|fucker|bitch|slut|whore|asshole|bastard|sexvideo|sexchat|sexyvideo)\b/i,
  /\b(chut|choot|lund|lauda|gaand|gandu|randi|madarchod|bhenchod|bhosd|bhosdi|chutiya|chutiye|harami|kamina|kamini|nangi|nanga|ashlil|ashleel)\b/i
];

function checkContentSafety({ text = '', mediaName = '', avatarUrl = '', skinRatio = 0 } = {}) {
  const safeAvatarUrl = String(avatarUrl || '').startsWith('data:image/')
    ? ''
    : String(avatarUrl || '');
  const combined = `${text || ''} ${mediaName || ''} ${safeAvatarUrl}`.trim();
  for (const rx of BLOCKED_VULGAR_PATTERNS) {
    if (rx.test(combined)) {
      return {
        safe: false,
        reason: 'Blocked by MastiPlay Safety Filter: Vulgar or explicit content is not allowed.'
      };
    }
  }
  const ratio = Number(skinRatio || 0);
  if (!Number.isNaN(ratio) && ratio > 0.62) {
    return {
      safe: false,
      reason: 'Blocked by MastiPlay DP/Photo Filter: Explicit or inappropriate image detected.'
    };
  }
  return { safe: true };
}

class InboxService {
  constructor() {
    this.threads = new Map();
    this.nonFriendLimit = 3;
    this._onChange = null;
  }

  setOnChange(cb) {
    this._onChange = typeof cb === 'function' ? cb : null;
  }

  exportState() {
    return Array.from(this.threads.entries()).map(([k, msgs]) => [k, msgs.slice(-100)]);
  }

  importState(savedThreads) {
    if (!Array.isArray(savedThreads)) return;
    for (const [k, msgs] of savedThreads) {
      if (k && Array.isArray(msgs)) {
        this.threads.set(k, msgs.slice(-100));
      }
    }
  }

  _pairKey(a, b) {
    return [String(a), String(b)].sort().join('::');
  }

  getThread(userId, partnerId, authService) {
    const me = authService.getUserById(userId);
    const partner = authService.getUserById(partnerId);
    if (!me || !partner) throw new Error('User not found');

    const key = this._pairKey(userId, partnerId);
    const messages = this.threads.get(key) || [];
    const isFriend = authService.areFriends(userId, partnerId);
    const sentCount = messages.filter((m) => m.fromUserId === userId).length;

    return {
      partner: authService.summarizeUser(partner, userId),
      isFriend,
      limit: isFriend ? null : this.nonFriendLimit,
      sentCount,
      remaining: isFriend ? null : Math.max(0, this.nonFriendLimit - sentCount),
      messages
    };
  }

  listInbox(userId, authService) {
    const me = authService.getUserById(userId);
    if (!me) throw new Error('User not found');

    const threadsOut = [];
    for (const [key, msgs] of this.threads.entries()) {
      if (!msgs.length) continue;
      const parts = key.split('::');
      if (!parts.includes(String(userId))) continue;
      const partnerId = parts[0] === String(userId) ? parts[1] : parts[0];
      const partner = authService.getUserById(partnerId);
      if (!partner) continue;

      const isFriend = authService.areFriends(userId, partnerId);
      const sentCount = msgs.filter((m) => m.fromUserId === userId).length;
      const last = msgs[msgs.length - 1];
      threadsOut.push({
        partner: authService.summarizeUser(partner, userId),
        isFriend,
        limit: isFriend ? null : this.nonFriendLimit,
        sentCount,
        remaining: isFriend ? null : Math.max(0, this.nonFriendLimit - sentCount),
        lastMessage: {
          id: last.id,
          type: last.type,
          text: last.text,
          fromUserId: last.fromUserId,
          timestamp: last.timestamp
        },
        messageCount: msgs.length
      });
    }

    threadsOut.sort((a, b) => (b.lastMessage?.timestamp || 0) - (a.lastMessage?.timestamp || 0));
    return threadsOut;
  }

  sendMessage(
    {
      fromUserId,
      toUserId,
      type = 'text',
      text = '',
      mediaBase64 = '',
      mediaName = '',
      durationSec = 0,
      skinRatio = 0
    },
    authService
  ) {
    const sender = authService.getUserById(fromUserId);
    const recipient = authService.getUserById(toUserId);
    if (!sender || !recipient) {
      const err = new Error('User not found');
      err.statusCode = 404;
      throw err;
    }
    if (fromUserId === toUserId) {
      const err = new Error('Cannot message yourself');
      err.statusCode = 400;
      throw err;
    }

    const cleanType = ['text', 'image', 'screenshot', 'audio'].includes(type) ? type : 'text';
    const cleanText = String(text || '').trim().slice(0, 800);
    const cleanMedia = String(mediaBase64 || '');
    if (cleanType === 'text' && !cleanText) {
      const err = new Error('Message text is required');
      err.statusCode = 400;
      throw err;
    }
    if (cleanType !== 'text' && !cleanMedia && !cleanText) {
      const err = new Error('Media attachment or message text is required');
      err.statusCode = 400;
      throw err;
    }

    const safety = checkContentSafety({ text: cleanText, mediaName, skinRatio });
    if (!safety.safe) {
      const err = new Error(safety.reason);
      err.statusCode = 400;
      err.blockedByFilter = true;
      throw err;
    }

    const key = this._pairKey(fromUserId, toUserId);
    if (!this.threads.has(key)) this.threads.set(key, []);
    const list = this.threads.get(key);

    const isFriend = authService.areFriends(fromUserId, toUserId);
    const sentCount = list.filter((m) => m.fromUserId === fromUserId).length;
    if (!isFriend && sentCount >= this.nonFriendLimit) {
      const err = new Error(
        `Follower message limit (${this.nonFriendLimit}/${this.nonFriendLimit}) reached. Become mutual Friends for unlimited messaging!`
      );
      err.statusCode = 403;
      err.limitReached = true;
      throw err;
    }

    const msg = {
      id: `dm_${uuidv4().slice(0, 8)}`,
      fromUserId,
      toUserId,
      type: cleanType,
      text: cleanText,
      mediaBase64: cleanMedia,
      mediaName: String(mediaName || '').slice(0, 80),
      durationSec: Number(durationSec || 0),
      timestamp: Date.now()
    };
    list.push(msg);
    if (this._onChange) this._onChange();

    const newSentCount = sentCount + 1;
    return {
      message: msg,
      isFriend,
      limit: isFriend ? null : this.nonFriendLimit,
      sentCount: newSentCount,
      remaining: isFriend ? null : Math.max(0, this.nonFriendLimit - newSentCount)
    };
  }
}

module.exports = { InboxService, checkContentSafety };
