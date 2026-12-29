// Alpine Glide's multiplayer server. Each room code is its own Durable Object, which passes messages between the players in it.
import { DurableObject } from "cloudflare:workers";
import { Room } from "./room.js";

const CODE = /^[A-HJ-NP-Z2-9]{5}$/;

export default {
  async fetch(request, env) {
    const m = new URL(request.url).pathname.match(/^\/room\/([^/]+)$/);
    if (!m) return new Response("Alpine Glide multiplayer is running.");
    if (!CODE.test(m[1])) return new Response("No such room", { status: 404 });
    if (request.headers.get("Upgrade") !== "websocket") return new Response("Open this from the game", { status: 426 });
    return env.ROOMS.get(env.ROOMS.idFromName(m[1])).fetch(request);
  },
};

export class RoomObject extends DurableObject {
  constructor(state, env) {
    super(state, env); this.sockets = new Map(); this.count = 0; this.timer = null;
    this.room = new Room((id, m) => { try { this.sockets.get(id)?.send(JSON.stringify(m)); } catch { /* it is closing, and leaves by itself */ } });
  }
  async fetch() {
    const [client, socket] = Object.values(new WebSocketPair()), id = ++this.count;
    socket.accept();
    let joined = false, gone = false, second = 0, many = 0;
    const end = why => { if (gone) return; gone = true; clearTimeout(slow); this.sockets.delete(id); if (joined) this.room.leave(id, Date.now()); this.plan(); try { socket.close(1000, why); } catch { /* already closed */ } };
    const slow = setTimeout(() => { if (!joined) end("late"); }, 10_000);      // says nothing: not a player
    socket.addEventListener("message", e => {
      if (gone) return;
      const now = Date.now(), s = Math.floor(now / 1000); if (s !== second) { second = s; many = 0; }
      if (typeof e.data !== "string" || e.data.length > 2000 || ++many > 60) return end("rude");
      let m; try { m = JSON.parse(e.data); } catch { return end("rude"); }
      if (m?.t === "ping") { socket.send('{"t":"pong"}'); return; }
      if (!joined) {
        if (m?.t !== "join") return end("rude");
        this.sockets.set(id, socket); const no = this.room.join(id, m, now);
        if (no) { this.sockets.delete(id); socket.send(JSON.stringify({ t: "no", why: no })); return end(no); }
        joined = true; clearTimeout(slow);
      } else this.room.message(id, m, now);
      this.plan();
    });
    socket.addEventListener("close", () => end("bye")); socket.addEventListener("error", () => end("error"));
    return new Response(null, { status: 101, webSocket: client });
  }
  plan() {
    clearTimeout(this.timer); const at = this.room.alarm; if (at === null) return;
    this.timer = setTimeout(() => { this.room.tick(Date.now()); this.plan(); }, Math.max(at - Date.now(), 0) + 20);
  }
}
