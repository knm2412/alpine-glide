// One multiplayer room: who is in it, the trail queue, the race under way and the scoreboard.
// Pure rules with no networking, so the same file runs on Cloudflare and in the game's own tests.

export const MAX = 10;           // players in a room
const QUEUE = 8, COUNTDOWN = 8, LAST = 60, LONGEST = 600;      // seconds: before the start, after the first finisher, and at most
const TRAILS = 48, TYPES = 6;

const whole = (v, lo, hi, or) => Number.isInteger(v) && v >= lo && v <= hi ? v : or;
const tidy = s => (typeof s === "string" ? s : "").replace(/[^\p{L}\p{N} ._'-]/gu, "").replace(/\s+/g, " ").trim().slice(0, 14) || "Player";
const rgb = c => Array.isArray(c) && c.length === 3 && c.every(v => typeof v === "number" && v >= 0 && v <= 1) ? c : [0.1, 0.4, 0.9];

/// Places everyone by time and by score, and adds the two up. With 5 players 1st earns 5, 2nd earns 4 and so on. Equal results earn the same.
export function rank(runs) {
  const n = runs.length;
  const rows = runs.map(r => ({ ...r,
    timePoints: r.time === null ? 0 : n - runs.filter(o => o.time !== null && o.time < r.time).length,
    scorePoints: r.score <= 0 ? 0 : n - runs.filter(o => o.score > r.score).length }));
  for (const r of rows) r.total = r.timePoints + r.scorePoints;
  // A tie goes to the faster time, then to the higher score.
  rows.sort((a, b) => b.total - a.total || (a.time ?? Infinity) - (b.time ?? Infinity) || b.score - a.score);
  return rows;
}

export class Room {
  constructor(send) { this.send = send; this.players = new Map(); this.board = new Map(); this.queue = []; this.next = 1; this.host = null; this.race = null; this.result = null; this.races = 0; }

  /// Returns why someone cannot come in, or null once they are in.
  join(id, m, now) {
    if (m.make && this.players.size) return "taken";
    if (!m.make && !this.players.size) return "missing";
    if (this.players.size >= MAX) return "full";
    const key = typeof m.key === "string" && m.key.length >= 8 && m.key.length <= 64 ? m.key : "p" + id;
    if ([...this.players.values()].some(p => p.key === key)) return "twice";
    const p = { id, key, name: tidy(m.name), ready: false, score: 0 }; this.gear(p, m); this.players.set(id, p);
    if (!this.board.has(key)) this.board.set(key, { points: 0, wins: 0, races: 0 });      // coming back keeps your points
    if (this.host === null) this.host = id;
    this.send(id, { t: "you", id }); this.tell(now); return null;
  }
  gear(p, m) { p.ride = whole(m.ride, 0, 1, p.ride ?? 0); p.type = whole(m.type, 0, TYPES - 1, p.type ?? 0); if (Math.floor(p.type / 3) !== p.ride) p.type = p.ride * 3; if (m.left) p.left = rgb(m.left); if (m.right) p.right = rgb(m.right); p.left ??= rgb(); p.right ??= rgb(); p.pattern = whole(m.pattern, 0, 9999, p.pattern ?? 0); }

  leave(id, now) {
    if (!this.players.delete(id)) return;
    if (this.race) this.race.runs.delete(id);
    if (this.host === id) this.host = this.players.keys().next().value ?? null;      // whoever has been here longest takes over
    if (!this.players.size) { this.race = null; this.queue = []; this.board.clear(); this.result = null; return; }
    this.tell(now); this.tick(now);
  }

  message(id, m, now) {
    const p = this.players.get(id); if (!p || !m || typeof m !== "object") return;
    const host = id === this.host, run = this.race?.runs.get(id);
    switch (m.t) {
      case "s":        // where someone's skis are: passed straight on to the others, never stored
        if (!run || !Array.isArray(m.d) || m.d.length > 20 || !m.d.every(v => typeof v === "number" && Number.isFinite(v))) return;
        if (!run.ended && Number.isInteger(m.p)) run.score = Math.min(Math.max(m.p, 0), 1e7);
        for (const o of this.players.keys()) if (o !== id) this.send(o, { t: "s", id, d: m.d, a: whole(m.a, 0, 5000, 0) });
        return;
      case "done":
        if (!run || run.ended || now < this.race.at) return;
        run.ended = true; run.score = whole(m.score, 0, 1e7, run.score);
        run.time = typeof m.time === "number" && m.time > 5 && m.time < (now - this.race.at) / 1000 + 3 ? Math.round(m.time * 100) / 100 : Math.round((now - this.race.at) / 10) / 100;
        this.race.last ??= now + LAST * 1000; break;
      case "quit": if (!run || run.ended) return; run.ended = true; break;
      case "add": if (this.queue.length >= QUEUE || whole(m.trail, 0, TRAILS - 1, null) === null) return; this.queue.push({ n: this.next++, trail: m.trail, by: p.name }); break;
      case "drop": { if (!host) return; this.queue = this.queue.filter(q => q.n !== m.n); break; }
      case "move": { if (!host) return; const i = this.queue.findIndex(q => q.n === m.n), j = i + (m.by < 0 ? -1 : 1); if (i < 0 || j < 0 || j >= this.queue.length) return; [this.queue[i], this.queue[j]] = [this.queue[j], this.queue[i]]; break; }
      case "gear": if (this.race) return; this.gear(p, m); break;
      case "name": p.name = tidy(m.name); break;
      case "ready": p.ready = m.on === true; break;
      case "start":
        if (!host || this.race || !this.queue.length) return;
        { const q = this.queue.shift(); this.result = null; this.race = { trail: q.trail, at: now + COUNTDOWN * 1000, last: null, runs: new Map([...this.players.values()].map(p => [p.id, { score: 0, time: null, ended: false }])) }; this.races++; }
        for (const o of this.players.values()) o.ready = false;
        break;
      case "stop": if (!host || !this.race) return; for (const r of this.race.runs.values()) r.ended = true; break;
      default: return;
    }
    if (!this.tick(now)) this.tell(now);
  }

  /// Ends the race when everyone is down, or when time is up. Returns true if it ended.
  tick(now) {
    const r = this.race; if (!r) return false;
    if ([...r.runs.values()].some(x => !x.ended) && now < (r.last ?? Infinity) && now < r.at + LONGEST * 1000) return false;
    const rows = rank([...r.runs].map(([id, x]) => ({ id, name: this.players.get(id).name, time: x.time, score: x.score })));
    const won = rows.length && rows[0].total > 0 ? rows[0].id : null;
    for (const x of rows) { const b = this.board.get(this.players.get(x.id).key); b.points += x.total; b.races++; if (x.id === won) b.wins++; }
    this.race = null; this.result = { n: this.races, trail: r.trail, winner: won, rows }; this.tell(now); return true;
  }
  /// When something will happen by itself, in ms, or null.
  get alarm() { const r = this.race; return r ? Math.min(r.last ?? Infinity, r.at + LONGEST * 1000) : null; }

  tell(now) {
    const r = this.race;
    const all = { t: "room", max: MAX, host: this.host, queue: this.queue, result: this.result,
      players: [...this.players.values()].map(p => ({ id: p.id, name: p.name, ride: p.ride, type: p.type, left: p.left, right: p.right, pattern: p.pattern, ready: p.ready, ...this.board.get(p.key) })),
      race: r && { n: this.races, trail: r.trail, wait: Math.max(r.at - now, 0) / 1000, left: r.last ? Math.max(r.last - now, 0) / 1000 : null, runs: [...r.runs].map(([id, x]) => ({ id, time: x.time, score: x.score, ended: x.ended })) } };
    for (const id of this.players.keys()) this.send(id, all);
  }
}
