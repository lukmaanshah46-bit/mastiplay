const crypto = require('crypto');
const { v4: uuidv4 } = require('uuid');
const { THEMES, DP_FRAMES } = require('../config/branding');

const GIFT_CATALOG = [
  { id: 'gift_ny_sparkler', name: '2027 Gold Sparkler', coinCost: 30, isLucky: false, icon: 'sparkler' },
  { id: 'gift_ny_popper', name: 'New Year Party Popper', coinCost: 75, isLucky: true, icon: 'popper' },
  { id: 'gift_ny_champagne', name: 'Midnight Celebration', coinCost: 150, isLucky: true, icon: 'champagne' },
  { id: 'gift_ny_fireworks', name: '2027 Grand Fireworks', coinCost: 500, isLucky: true, icon: 'fireworks' },
  { id: 'gift_ny_launch_trophy', name: 'Jan 1 Launch Crown', coinCost: 1200, isLucky: true, icon: 'crown' },
  { id: 'gift_heart', name: 'Glowing Heart', coinCost: 10, isLucky: false, icon: 'heart' },
  { id: 'gift_flower', name: 'Rose Bouquet', coinCost: 25, isLucky: false, icon: 'flower' },
  { id: 'gift_couple', name: 'Couple Love', coinCost: 99, isLucky: false, icon: 'couple' },
  { id: 'gift_ring', name: 'Diamond Ring', coinCost: 199, isLucky: false, icon: 'ring' },
  { id: 'gift_mic_gold', name: 'Golden Mic', coinCost: 50, isLucky: false, icon: 'mic' },
  { id: 'gift_lucky_dice', name: 'Lucky Dice', coinCost: 100, isLucky: true, icon: 'dice' },
  { id: 'gift_lucky_rocket', name: 'Lucky Rocket', coinCost: 250, isLucky: true, icon: 'rocket' },
  { id: 'gift_castle', name: 'Mehfil Castle', coinCost: 500, isLucky: true, icon: 'castle' },
  { id: 'gift_royal_crown', name: 'Masti Crown', coinCost: 1000, isLucky: true, icon: 'crown' }
];

const PAYMENT_PROVIDERS = [
  {
    id: 'phonepe',
    name: 'PhonePe (UPI)',
    regions: ['IN'],
    currencies: ['INR'],
    minAmount: 10,
    coinsPerInr: 10
  },
  {
    id: 'google_pay',
    name: 'Google Pay (UPI / GPay Global)',
    regions: ['IN', 'US', 'UK', 'AE', 'SG', 'GLOBAL'],
    currencies: ['INR', 'USD', 'GBP', 'AED', 'EUR'],
    minAmount: 1,
    coinsPerUsd: 800
  },
  {
    id: 'global_card',
    name: 'Visa / Mastercard / Amex (All Countries)',
    regions: ['GLOBAL'],
    currencies: ['INR', 'USD', 'EUR', 'GBP', 'AED', 'CAD', 'AUD', 'SGD'],
    minAmount: 1,
    coinsPerUsd: 800
  }
];

const CURRENCY_TO_COINS = {
  INR: 10,
  USD: 800,
  EUR: 860,
  GBP: 980,
  AED: 220,
  CAD: 590,
  AUD: 520,
  SGD: 600
};

class MonetizationService {
  constructor(authService, { rng = null, brandingStore = null } = {}) {
    this.authService = authService;
    this.brandingStore = brandingStore;
    this.rng = rng || (() => crypto.randomInt(0, 10000) / 10000);
    this.gifts = GIFT_CATALOG.map((g) => ({ ...g }));
    this.transactions = [];
    this.paymentIntents = new Map();
    this._onChange = null;
  }

  setOnChange(cb) {
    this._onChange = typeof cb === 'function' ? cb : null;
  }

  _notify() {
    if (this._onChange) this._onChange();
  }

  exportState() {
    return { gifts: this.gifts };
  }

  importState(saved) {
    if (saved && Array.isArray(saved.gifts) && saved.gifts.length > 0) {
      this.gifts = saved.gifts;
    }
  }

  addOrUpdateGift(input = {}) {
    const cleanName = String(input.name || '').trim().slice(0, 36);
    if (!cleanName) throw new Error('Gift name is required');
    const cleanId =
      String(input.id || '')
        .trim()
        .toLowerCase()
        .replace(/[^a-z0-9_]/g, '_') ||
      `gift_custom_${cleanName.toLowerCase().replace(/[^a-z0-9]/g, '_').slice(0, 16)}_${Date.now().toString(36).slice(-4)}`;
    const gift = {
      id: cleanId,
      name: cleanName,
      coinCost: Math.max(1, Math.round(Number(input.coinCost || 25))),
      isLucky: Boolean(input.isLucky),
      icon: String(input.icon || 'sparkler').trim()
    };
    const idx = this.gifts.findIndex((g) => g.id === cleanId);
    if (idx >= 0) this.gifts[idx] = gift;
    else this.gifts.unshift(gift);
    this._notify();
    return gift;
  }

  removeGift(giftId) {
    if (this.gifts.length <= 1) throw new Error('At least one gift must remain');
    const before = this.gifts.length;
    this.gifts = this.gifts.filter((g) => g.id !== giftId);
    if (this.gifts.length !== before) this._notify();
    return this.gifts;
  }

  getCatalog() {
    return {
      gifts: this.gifts,
      paymentProviders: PAYMENT_PROVIDERS,
      supportedCurrencies: Object.keys(CURRENCY_TO_COINS)
    };
  }

  rollLuckyMultiplier() {
    const roll = this.rng();
    if (roll >= 0.98) return 50;
    if (roll >= 0.92) return 10;
    if (roll >= 0.80) return 5;
    if (roll >= 0.55) return 2;
    if (roll >= 0.30) return 1;
    return 0;
  }

  sendGift({ senderId, recipientId, giftId }) {
    const sender = this.authService.getUserById(senderId);
    if (!sender) throw new Error('Sender not found');

    const gift = this.gifts.find((g) => g.id === giftId);
    if (!gift) throw new Error('Unknown gift');

    if (sender.coins < gift.coinCost) {
      throw new Error('Insufficient coins');
    }

    sender.coins -= gift.coinCost;
    sender.sendingPoints = (sender.sendingPoints || 0) + gift.coinCost;
    sender.sendingLevel = this.authService.computeLevel(sender.sendingPoints);

    if (sender.cpPartnerId && (recipientId === sender.cpPartnerId || ['gift_couple', 'gift_ring', 'gift_heart'].includes(gift.id))) {
      sender.cpPoints = (sender.cpPoints || 0) + gift.coinCost;
      sender.cpLevel = this.authService.computeLevel(sender.cpPoints);
      const partner = this.authService.getUserById(sender.cpPartnerId);
      if (partner) {
        partner.cpPoints = sender.cpPoints;
        partner.cpLevel = sender.cpLevel;
      }
    }

    let recipientBonus = Math.round(gift.coinCost * 0.6);
    if (recipientId && recipientId !== senderId) {
      const recipient = this.authService.getUserById(recipientId);
      if (recipient) {
        recipient.coins += recipientBonus;
        recipient.earnedCoins += recipientBonus;
      }
    }

    let luckyMultiplier = 0;
    let luckyWinCoins = 0;
    if (gift.isLucky) {
      luckyMultiplier = this.rollLuckyMultiplier();
      luckyWinCoins = gift.coinCost * luckyMultiplier;
      if (luckyWinCoins > 0) {
        sender.coins += luckyWinCoins;
        sender.earnedCoins += luckyWinCoins;
      }
    }

    const tx = {
      id: `tx_${uuidv4().slice(0, 8)}`,
      type: gift.isLucky ? 'lucky_gift' : 'gift',
      senderId,
      recipientId: recipientId || null,
      giftId: gift.id,
      giftName: gift.name,
      spentCoins: gift.coinCost,
      luckyMultiplier,
      luckyWinCoins,
      senderBalance: sender.coins,
      senderSendingLevel: sender.sendingLevel,
      senderCpLevel: sender.cpLevel || 0,
      createdAt: Date.now()
    };
    this.transactions.unshift(tx);
    return tx;
  }

  createPaymentOrder({ userId, providerId, amount, currency = 'INR', countryCode = 'IN' }) {
    const user = this.authService.getUserById(userId);
    if (!user) throw new Error('User not found');

    const provider = PAYMENT_PROVIDERS.find((p) => p.id === providerId);
    if (!provider) throw new Error('Unsupported payment provider');

    const upperCurrency = String(currency).toUpperCase();
    const rate = CURRENCY_TO_COINS[upperCurrency];
    if (!rate) throw new Error(`Unsupported currency: ${upperCurrency}`);

    const numericAmount = Number(amount);
    if (!Number.isFinite(numericAmount) || numericAmount <= 0) {
      throw new Error('Amount must be positive');
    }

    const coinsAwarded = Math.round(numericAmount * rate);
    const order = {
      orderId: `pay_${uuidv4().slice(0, 10)}`,
      userId,
      providerId,
      providerName: provider.name,
      countryCode: String(countryCode).toUpperCase(),
      currency: upperCurrency,
      amount: numericAmount,
      coinsAwarded,
      status: 'pending',
      checkoutUrl: `https://pay.mastiplay.local/checkout/${providerId}/${upperCurrency}`,
      createdAt: Date.now()
    };
    this.paymentIntents.set(order.orderId, order);
    return order;
  }

  confirmPaymentOrder(orderId) {
    const order = this.paymentIntents.get(orderId);
    if (!order) throw new Error('Payment order not found');
    if (order.status === 'completed') return { order, user: this.authService.getUserById(order.userId) };

    const user = this.authService.getUserById(order.userId);
    if (!user) throw new Error('User not found');

    order.status = 'completed';
    order.completedAt = Date.now();
    user.coins += order.coinsAwarded;
    user.rechargePoints = (user.rechargePoints || 0) + order.coinsAwarded;
    user.rechargeLevel = this.authService.computeLevel(user.rechargePoints);

    this.transactions.unshift({
      id: `tx_${uuidv4().slice(0, 8)}`,
      type: 'topup',
      userId: user.id,
      providerId: order.providerId,
      amount: order.amount,
      currency: order.currency,
      coinsAdded: order.coinsAwarded,
      createdAt: Date.now()
    });
    return { order, user };
  }

  unlockTheme({ userId, themeId }) {
    const user = this.authService.getUserById(userId);
    if (!user) throw new Error('User not found');
    const allThemes = this.brandingStore ? this.brandingStore.themes : THEMES;
    const theme = allThemes.find((t) => t.id === themeId);
    if (!theme) throw new Error('Theme not found');

    if (!user.unlockedThemes.includes(themeId)) {
      if (theme.isPaid) {
        if (user.coins < theme.priceCoins) {
          throw new Error('Insufficient coins for paid theme');
        }
        user.coins -= theme.priceCoins;
      }
      user.unlockedThemes.push(themeId);
    }
    user.activeThemeId = themeId;
    return { user, theme };
  }

  upgradeDpFrame({ userId, frameId }) {
    const user = this.authService.getUserById(userId);
    if (!user) throw new Error('User not found');
    const allFrames = this.brandingStore ? this.brandingStore.dpFrames : DP_FRAMES;
    const frame = allFrames.find((f) => f.id === frameId);
    if (!frame) throw new Error('DP Frame not found');

    const currentLevel = user.frameLevels[frameId] || 0;
    if (currentLevel === 0) {
      if (user.coins < frame.priceCoins) throw new Error('Insufficient coins to unlock frame');
      user.coins -= frame.priceCoins;
      user.frameLevels[frameId] = 1;
    } else if (currentLevel < frame.maxLevel) {
      const upgradeCost = frame.upgradeCostCoins * currentLevel;
      if (user.coins < upgradeCost) throw new Error('Insufficient coins to upgrade frame');
      user.coins -= upgradeCost;
      user.frameLevels[frameId] = currentLevel + 1;
    }
    user.activeFrameId = frameId;
    return {
      user,
      frameId,
      level: user.frameLevels[frameId],
      maxLevel: frame.maxLevel
    };
  }
}

module.exports = { MonetizationService, GIFT_CATALOG, PAYMENT_PROVIDERS };
