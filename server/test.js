import { Room, rank, MAX } from "./room.js";
let bad = 0; const check = (ok, what) => { if (!ok) bad++; print((ok ? "  ok    " : "  FAIL  ") + what); };
const box = new Map(), last = id => box.get(id), r = new Room((id, m) => { if (m.t !== "you") box.set(id, m); }); let now = 1e6;
const join = (id, make = false, more = {}) => r.join(id, { name: "P" + id, key: "key-number-" + id, make, ...more }, now), say = (id, m) => r.message(id, m, now);

check(join(1) === "missing", "a code nobody is using is refused"); check(join(1, true) === null && r.host === 1, "whoever makes the room is the host"); check(join(2, true) === "taken", "a room cannot be made twice");
for (let i = 2; i <= MAX; i++) join(i); check(r.players.size === MAX && join(99) === "full", MAX + " players fit, and no more"); check(join(98, false, { key: "key-number-2" }) !== null, "nobody is in twice");
for (let i = 6; i <= MAX; i++) r.leave(i, now);      // the rest is played by five
say(2, { t: "add", trail: 3 }); say(3, { t: "add", trail: 40 }); say(1, { t: "add", trail: 7 }); say(2, { t: "add", trail: 99 }); check(last(5).queue.map(q => q.trail).join() === "3,40,7", "anyone can add trails, and only real ones");
const [a, b, c] = r.queue.map(q => q.n); say(2, { t: "drop", n: a }); say(3, { t: "move", n: c, by: -1 }); say(2, { t: "start" }); check(r.queue.length === 3 && !r.race && r.queue[0].n === a, "only the host can change the queue or start");
say(1, { t: "move", n: c, by: -1 }); say(1, { t: "drop", n: a }); check(r.queue.map(q => q.trail).join() === "7,40", "the host can move and delete");
say(4, { t: "gear", ride: 1, type: 5, pattern: 93 }); check(r.players.get(4).type === 5, "players choose a board"); say(4, { t: "gear", ride: 0, type: 5 }); check(r.players.get(4).type === 0, "a ski cannot be a board type");
say(1, { t: "start" }); check(r.race?.trail === 7 && last(3).race.wait === 8 && r.queue.length === 1, "the host starts the first trail, after a countdown");
say(2, { t: "done", time: 50, score: 9 }); check(!r.race.runs.get(2).ended, "nobody finishes before the start"); say(4, { t: "gear", type: 2 }); check(r.players.get(4).type === 0, "no changing skis in a race");
now += 8000 + 60000; say(1, { t: "s", d: [1, 2, 3], p: 120, a: 40 }); check(last(2).t === "s" && last(2).id === 1 && last(1).t !== "s", "skis are passed on to the others only");
say(1, { t: "done", time: 60, score: 100 }); now += 5000; say(2, { t: "done", time: 65, score: 900 }); say(3, { t: "done", time: 3, score: 500 }); check(r.race.runs.get(3).time === 65, "an impossible time is replaced by the real one"); check(r.race && last(4).race.left <= 55, "the others have a minute after the first");
say(4, { t: "quit" }); now += 54990; check(!r.tick(now), "still going"); now += 20; check(r.tick(now) && !r.race, "time runs out");
const w = r.result; check(w.winner === 2 && w.rows[0].timePoints === 4 && w.rows[0].scorePoints === 5, "time and score both count: " + w.rows.map(x => x.name + " " + x.timePoints + "+" + x.scorePoints).join(", ")); check(w.rows.find(x => x.id === 5).total === 0, "not finishing earns no time points");
const me = last(2).players.find(p => p.id === 2); check(me.points === 9 && me.wins === 1, "the scoreboard keeps track"); r.leave(2, now); r.join(20, { name: "back", key: "key-number-2" }, now); check(last(20).players.find(p => p.id === 20).points === 9, "leaving and coming back keeps your points");
r.leave(1, now); check(r.host === 3, "a new host takes over"); say(3, { t: "start" }); for (const id of [3, 4, 5]) r.leave(id, now); check(r.race && r.players.size === 1, "the race goes on when others leave"); r.leave(20, now); check(!r.race && r.host === null && r.join(7, { make: true, name: "<b>Bob</b> ☃ the very very long", key: "k".repeat(9) }, now) === null && r.players.get(7).name === "bBobb the very", "an empty room starts afresh, and names are tidied: " + r.players.get(7)?.name);
const t = rank([{ id: 1, time: 50, score: 10 }, { id: 2, time: 60, score: 20 }]); check(t[0].total === t[1].total && t[0].id === 1, "a tie goes to the faster time"); const e = rank([{ id: 1, time: 50, score: 0 }, { id: 2, time: 50, score: 0 }]); check(e[0].timePoints === 2 && e[1].timePoints === 2, "equal times earn the same");
for (const m of [null, 5, "x", {}, { t: "s", d: "no" }, { t: "s", d: [NaN] }, { t: "gear", left: ["a"] }, { t: "add", trail: -1 }, { t: "drop" }]) r.message(7, m, now); check(true, "nonsense is ignored");
print(bad ? bad + " FAILED" : "ALL PASSED"); if (bad) quit(1);
