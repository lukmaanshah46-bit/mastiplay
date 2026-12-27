const crypto = require('crypto');

const GREEDY_ITEMS = [
  { id: 'tomato', name: 'Tomato', multiplier: 5, weight: 20 },
  { id: 'corn', name: 'Sweet Corn', multiplier: 5, weight: 20 },
  { id: 'carrot', name: 'Carrot', multiplier: 5, weight: 20 },
  { id: 'burger', name: 'Burger', multiplier: 10, weight: 14 },
  { id: 'pizza', name: 'Pizza', multiplier: 15, weight: 12 },
  { id: 'chicken', name: 'Roast', multiplier: 25, weight: 8 },
  { id: 'steak', name: 'Royal Steak', multiplier: 45, weight: 6 }
];

const CRICKET_OUTCOMES = [
  { id: 'dot', label: 'Dot Ball (0)', multiplier: 0, runs: 0, weight: 25 },
  { id: 'single', label: '1 Run', multiplier: 1.5, runs: 1, weight: 28 },
  { id: 'double', label: '2 Runs', multiplier: 2.2, runs: 2, weight: 20 },
  { id: 'four', label: 'Boundary 4!', multiplier: 4, runs: 4, weight: 16 },
  { id: 'six', label: 'Maximum 6!', multiplier: 6, runs: 6, weight: 8 },
  { id: 'wicket', label: 'Clean Bowled!', multiplier: 0, runs: 0, weight: 3 }
];

class MiniGamesService {
  constructor(authService, { rng = null } = {}) {
    this.authService = authService;
    this.rng = rng || (() => crypto.randomInt(0, 10000) / 10000);
    this.greedyRoundNumber = 1;
    this.cricketHistory = [];
  }

  pickWeighted(items) {
    const totalWeight = items.reduce((acc, item) => acc + item.weight, 0);
    let cursor = this.rng() * totalWeight;
    for (const item of items) {
      cursor -= item.weight;
      if (cursor <= 0) return item;
    }
    return items[0];
  }

  getCatalog() {
    return {
      greedyItems: GREEDY_ITEMS,
      cricketOutcomes: CRICKET_OUTCOMES
    };
  }

  playGreedyRound({ userId, bets }) {
    const user = this.authService.getUserById(userId);
    if (!user) throw new Error('User not found');
    if (!Array.isArray(bets) || bets.length === 0) {
      throw new Error('At least one bet is required');
    }

    const totalBet = bets.reduce((sum, b) => sum + Number(b.amount || 0), 0);
    if (totalBet <= 0 || user.coins < totalBet) {
      throw new Error('Insufficient coins for Greedy Gaming round');
    }

    user.coins -= totalBet;
    const winningItem = this.pickWeighted(GREEDY_ITEMS);

    let payout = 0;
    for (const bet of bets) {
      if (bet.itemId === winningItem.id && Number(bet.amount) > 0) {
        payout += Math.round(Number(bet.amount) * winningItem.multiplier);
      }
    }

    if (payout > 0) {
      user.coins += payout;
      user.earnedCoins += payout;
    }

    const result = {
      game: 'greedy_gaming',
      roundNumber: this.greedyRoundNumber++,
      winningItem,
      totalBet,
      payout,
      netDelta: payout - totalBet,
      balance: user.coins,
      timestamp: Date.now()
    };
    return result;
  }

  playCricketBall({ userId, stakeCoins, prediction }) {
    const user = this.authService.getUserById(userId);
    if (!user) throw new Error('User not found');
    const stake = Number(stakeCoins);
    if (!Number.isFinite(stake) || stake <= 0 || user.coins < stake) {
      throw new Error('Invalid stake or insufficient coins');
    }

    user.coins -= stake;
    const outcome = this.pickWeighted(CRICKET_OUTCOMES);

    let payout = 0;
    if (prediction) {
      if (prediction === outcome.id && outcome.multiplier > 0) {
        payout = Math.round(stake * outcome.multiplier);
      } else if (prediction === 'boundary' && (outcome.id === 'four' || outcome.id === 'six')) {
        payout = Math.round(stake * 2.5);
      }
    } else if (outcome.multiplier > 0) {
      payout = Math.round(stake * outcome.multiplier);
    }

    if (payout > 0) {
      user.coins += payout;
      user.earnedCoins += payout;
    }

    const ballResult = {
      game: 'cricket',
      outcome,
      prediction: prediction || 'any_run',
      stakeCoins: stake,
      payout,
      netDelta: payout - stake,
      balance: user.coins,
      timestamp: Date.now()
    };
    this.cricketHistory.unshift(ballResult);
    if (this.cricketHistory.length > 20) this.cricketHistory.pop();
    return ballResult;
  }

  // Real 52-card Fisher-Yates Deck for Teen Patti & Dragon-Tiger
  _drawCards(count = 3) {
    const suits = ['♠', '♥', '♦', '♣'];
    const ranks = [
      { label: '2', val: 2 }, { label: '3', val: 3 }, { label: '4', val: 4 },
      { label: '5', val: 5 }, { label: '6', val: 6 }, { label: '7', val: 7 },
      { label: '8', val: 8 }, { label: '9', val: 9 }, { label: '10', val: 10 },
      { label: 'J', val: 11 }, { label: 'Q', val: 12 }, { label: 'K', val: 13 },
      { label: 'A', val: 14 }
    ];
    const deck = [];
    for (const s of suits) {
      for (const r of ranks) deck.push({ suit: s, label: `${r.label}${s}`, val: r.val });
    }
    for (let i = deck.length - 1; i > 0; i--) {
      const j = Math.floor(this.rng() * (i + 1));
      [deck[i], deck[j]] = [deck[j], deck[i]];
    }
    return deck.slice(0, count);
  }

  // Teen Patti 3-Card Hand Evaluator (Trail 10x, Pure Seq 6x, Seq 4x, Color 3x, Pair 2x)
  playTeenPattiRound({ userId, stakeCoins }) {
    const user = this.authService.getUserById(userId);
    if (!user) throw new Error('User not found');
    const stake = Number(stakeCoins || 20);
    if (!Number.isFinite(stake) || stake <= 0 || user.coins < stake) {
      throw new Error('Invalid stake or insufficient coins');
    }
    user.coins -= stake;
    const cards = this._drawCards(3);
    const vals = cards.map((c) => c.val).sort((a, b) => a - b);
    const sameSuit = cards[0].suit === cards[1].suit && cards[1].suit === cards[2].suit;
    const isTrail = vals[0] === vals[1] && vals[1] === vals[2];
    const isSeq =
      (vals[0] + 1 === vals[1] && vals[1] + 1 === vals[2]) ||
      (vals[0] === 2 && vals[1] === 3 && vals[2] === 14);
    const isPair = vals[0] === vals[1] || vals[1] === vals[2] || vals[0] === vals[2];

    let handRank = 'High Card';
    let multiplier = 0;
    if (isTrail) {
      handRank = 'Trail (Three of a Kind)';
      multiplier = 10;
    } else if (isSeq && sameSuit) {
      handRank = 'Pure Sequence';
      multiplier = 6;
    } else if (isSeq) {
      handRank = 'Sequence (Run)';
      multiplier = 4;
    } else if (sameSuit) {
      handRank = 'Color (Flush)';
      multiplier = 3;
    } else if (isPair) {
      handRank = 'Double Pair';
      multiplier = 2;
    }
    const payout = Math.round(stake * multiplier);
    if (payout > 0) {
      user.coins += payout;
      user.earnedCoins += payout;
    }
    return {
      game: 'teen_patti',
      cards,
      handRank,
      multiplier,
      stakeCoins: stake,
      payout,
      netDelta: payout - stake,
      balance: user.coins,
      timestamp: Date.now()
    };
  }

  // Dragon vs Tiger vs Tie (1.95x / 1.95x / 8x)
  playDragonTigerRound({ userId, stakeCoins, side = 'dragon' }) {
    const user = this.authService.getUserById(userId);
    if (!user) throw new Error('User not found');
    const stake = Number(stakeCoins || 20);
    const choice = ['dragon', 'tiger', 'tie'].includes(String(side)) ? String(side) : 'dragon';
    if (!Number.isFinite(stake) || stake <= 0 || user.coins < stake) {
      throw new Error('Invalid stake or insufficient coins');
    }
    user.coins -= stake;
    const [dragonCard, tigerCard] = this._drawCards(2);
    const winner =
      dragonCard.val > tigerCard.val
        ? 'dragon'
        : tigerCard.val > dragonCard.val
          ? 'tiger'
          : 'tie';
    const multiplier = winner === choice ? (choice === 'tie' ? 8 : 1.95) : 0;
    const payout = Math.round(stake * multiplier);
    if (payout > 0) {
      user.coins += payout;
      user.earnedCoins += payout;
    }
    return {
      game: 'dragon_tiger',
      dragonCard,
      tigerCard,
      choice,
      winner,
      multiplier,
      stakeCoins: stake,
      payout,
      netDelta: payout - stake,
      balance: user.coins,
      timestamp: Date.now()
    };
  }

  // Lucky 777 Triple Reel Slot
  playLucky777Spin({ userId, stakeCoins }) {
    const user = this.authService.getUserById(userId);
    if (!user) throw new Error('User not found');
    const stake = Number(stakeCoins || 20);
    if (!Number.isFinite(stake) || stake <= 0 || user.coins < stake) {
      throw new Error('Invalid stake or insufficient coins');
    }
    user.coins -= stake;
    const reelsTable = [
      { id: '777', icon: '7️⃣', mult: 50, weight: 6 },
      { id: 'diamond', icon: '💎', mult: 25, weight: 10 },
      { id: 'crown', icon: '👑', mult: 12, weight: 16 },
      { id: 'bell', icon: '🔔', mult: 8, weight: 22 },
      { id: 'cherry', icon: '🍒', mult: 5, weight: 46 }
    ];
    const r1 = this.pickWeighted(reelsTable);
    const r2 = this.pickWeighted(reelsTable);
    const r3 = this.pickWeighted(reelsTable);
    let multiplier = 0;
    let label = 'Try Again';
    if (r1.id === r2.id && r2.id === r3.id) {
      multiplier = r1.mult;
      label = `JACKPOT TRIPLE ${r1.icon}!`;
    } else if (r1.id === r2.id || r2.id === r3.id || r1.id === r3.id) {
      multiplier = 2;
      label = 'Double Match 2x!';
    }
    const payout = Math.round(stake * multiplier);
    if (payout > 0) {
      user.coins += payout;
      user.earnedCoins += payout;
    }
    return {
      game: 'lucky_777',
      reels: [r1.icon, r2.icon, r3.icon],
      label,
      multiplier,
      stakeCoins: stake,
      payout,
      netDelta: payout - stake,
      balance: user.coins,
      timestamp: Date.now()
    };
  }

  settleBoardGame({ userId, gameId = 'carrom', stakeCoins = 20, won = false, multiplier = 1.85 }) {
    const user = this.authService.getUserById(userId);
    if (!user) throw new Error('User not found');
    const stake = Math.max(5, Math.min(10000, Number(stakeCoins || 20)));
    if (!Number.isFinite(stake) || user.coins < stake) {
      throw new Error('Invalid stake or insufficient coins');
    }
    user.coins -= stake;
    const safeMult = won ? Math.max(1.2, Math.min(5.0, Number(multiplier || 1.85))) : 0;
    const payout = won ? Math.round(stake * safeMult) : 0;
    if (payout > 0) {
      user.coins += payout;
      user.earnedCoins += payout;
    }
    return {
      game: String(gameId || 'carrom'),
      won: Boolean(won),
      multiplier: safeMult,
      stakeCoins: stake,
      payout,
      netDelta: payout - stake,
      balance: user.coins,
      timestamp: Date.now()
    };
  }
}

module.exports = { MiniGamesService, GREEDY_ITEMS, CRICKET_OUTCOMES };
