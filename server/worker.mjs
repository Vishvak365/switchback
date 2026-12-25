// Cloudflare Worker: one Durable Object per room. Sockets hibernate, so an idle room costs nothing.
import { Room, cleanCode } from './room.mjs';
export default {
  async fetch(req, env) {
    const m = new URL(req.url).pathname.match(/^\/room\/([^/]+)$/), code = m && cleanCode(m[1]);
    if (!code) return new Response('Switchback relay', { status: m ? 400 : 200 });
    if (req.headers.get('upgrade') !== 'websocket') return new Response('Expected a WebSocket', { status: 426 });
    return env.ROOM.get(env.ROOM.idFromName(code)).fetch(req);
  }
};
export class RideRoom {
  constructor(state) {
    this.state = state;
    state.blockConcurrencyWhile(async () => {
      const saved = await state.storage.get(['plan', 'nextPeer']), members = new Map();
      for (const ws of state.getWebSockets()) { const m = ws.deserializeAttachment(); if (m) members.set(ws, m); }
      this.room = new Room({ members, plan: members.size ? saved.get('plan') ?? null : null, nextPeer: saved.get('nextPeer') ?? 1,
        send: (ws, d) => { try { ws.send(d); } catch {} }, drop: ws => { try { ws.close(1000, 'replaced'); } catch {} },
        changed: () => { state.storage.put({ plan: this.room.plan, nextPeer: this.room.nextPeer }); for (const [ws, m] of this.room.members) ws.serializeAttachment(m); } });
    });
  }
  async fetch() { const [client, server] = Object.values(new WebSocketPair()); this.state.acceptWebSocket(server); return new Response(null, { status: 101, webSocket: client }); }
  webSocketMessage(ws, msg) { typeof msg === 'string' ? this.room.text(ws, msg, Date.now()) : this.room.binary(ws, msg, Date.now()); }
  async webSocketClose(ws) { await this.#gone(ws); }
  async webSocketError(ws) { await this.#gone(ws); }
  async #gone(ws) { this.room.left(ws); if (!this.room.members.size) { this.room.plan = null; await this.state.storage.deleteAll(); } }
}
