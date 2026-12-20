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
}

module.exports = { MiniGamesService, GREEDY_ITEMS, CRICKET_OUTCOMES };
