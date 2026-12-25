// The rules of a room. The same logic as Kit/Sources/GroupRide/RelayRoom.swift: change both.
export const VERSION = 1, STATE_SIZE = 17, CAPACITY = 50, RATE = 40, MAX_TEXT = 1 << 20;
export const cleanCode = s => { const c = String(s).toUpperCase().replace(/[^A-Z0-9]/g, ''); return /^[2-9A-HJKMNP-TV-Z]{6}$/.test(c) ? c : null; };

/** `members` maps a client key to { peer, card, tokens, last }. `send` and `drop` act on client keys. */
export class Room {
  constructor({ send, drop, plan = null, nextPeer = 1, members = new Map(), changed = () => {} }) { Object.assign(this, { send, drop, plan, nextPeer, members, changed }); }
  #all(data, except) { for (const k of this.members.keys()) if (k !== except) this.send(k, data); }
  #allow(c, now) {
    const m = this.members.get(c); if (!m) return true;
    m.tokens = Math.min(RATE, m.tokens + (now - m.last) / 1000 * RATE); m.last = now;
    if (m.tokens < 1) return false; m.tokens -= 1; return true;
  }
  text(c, s, now) {
    if (s.length > MAX_TEXT || !this.#allow(c, now)) return;
    let e; try { e = JSON.parse(s); } catch { return; }
    if (!e || typeof e !== 'object') return;
    if (e.t === 'hello') return this.#hello(c, e, now);
    const m = this.members.get(c); if (!m) return;
    if (e.t === 'ping') this.send(c, JSON.stringify({ t: 'pong', sent: e.sent, now }));
    else if (e.t === 'plan' && e.plan) { this.plan = e.plan; this.changed(); this.#all(JSON.stringify({ t: 'plan', plan: e.plan }), c); }
    else if (e.t === 'say' && typeof e.say === 'string') this.#all(JSON.stringify({ t: 'say', peer: m.peer, say: e.say.slice(0, 200) }), c);
  }
  binary(c, bytes, now) {
    const m = this.members.get(c); if (bytes.byteLength !== STATE_SIZE || !m || !this.#allow(c, now)) return;
    const out = new Uint8Array(STATE_SIZE + 2); out[0] = m.peer & 255; out[1] = m.peer >> 8; out.set(new Uint8Array(bytes), 2);
    this.#all(out, c);
  }
  left(c) { const m = this.members.get(c); if (!m) return; this.members.delete(c); this.#all(JSON.stringify({ t: 'leave', peer: m.peer }), c); }
  #hello(c, e, now) {
    if (this.members.has(c) || !e.card || typeof e.card.id !== 'string') return;
    const refuse = why => { this.send(c, JSON.stringify({ t: 'refused', why })); this.drop(c); };
    if (e.v !== VERSION) return refuse('Your friend has a different version of the app. Update both and try again.');
    const card = { ...e.card, name: String(e.card.name ?? '').slice(0, 24) };
    // The same person coming back after a drop replaces their old connection.
    for (const [k, m] of this.members) if (m.card.id === card.id) { this.left(k); this.drop(k); break; }
    if (this.members.size >= CAPACITY) return refuse('This room is full.');
    const peer = this.nextPeer; this.nextPeer = this.nextPeer % 65000 + 1;
    const peers = [...this.members.values()].map(m => ({ peer: m.peer, card: m.card })).sort((a, b) => a.peer - b.peer);
    this.send(c, JSON.stringify({ t: 'welcome', peer, now, peers, ...(this.plan ? { plan: this.plan } : {}) }));
    this.#all(JSON.stringify({ t: 'join', peer, card }), c);
    this.members.set(c, { peer, card, tokens: RATE, last: now }); this.changed();
  }
}
