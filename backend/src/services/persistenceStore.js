const fs = require('fs');
const path = require('path');

class PersistenceStore {
  constructor(filePath = null) {
    this.filePath = filePath;
    this._timer = null;
  }

  load() {
    if (!this.filePath) return null;
    try {
      if (!fs.existsSync(this.filePath)) return null;
      const raw = fs.readFileSync(this.filePath, 'utf8');
      if (!raw || !raw.trim()) return null;
      return JSON.parse(raw);
    } catch (_) {
      return null;
    }
  }

  saveNow(snapshot) {
    if (!this.filePath) return;
    try {
      fs.mkdirSync(path.dirname(this.filePath), { recursive: true });
      const tmp = `${this.filePath}.tmp`;
      fs.writeFileSync(tmp, JSON.stringify(snapshot, null, 2), 'utf8');
      fs.renameSync(tmp, this.filePath);
    } catch (_) {}
  }

  scheduleSave(getSnapshotFn, delayMs = 250) {
    if (!this.filePath) return;
    if (this._timer) clearTimeout(this._timer);
    this._timer = setTimeout(() => {
      this._timer = null;
      try {
        this.saveNow(getSnapshotFn());
      } catch (_) {}
    }, delayMs);
    if (typeof this._timer.unref === 'function') {
      this._timer.unref();
    }
  }
}

module.exports = { PersistenceStore };
