import test from 'node:test'; import assert from 'node:assert/strict'; import { Room, cleanCode } from './room.mjs';
const setup = () => { const out = []; return { out, room: new Room({ send: (c, d) => out.push([c, typeof d === 'string' ? JSON.parse(d) : d]), drop: c => out.push([c, 'drop']) }) }; };
const hello = (id, v = 1) => JSON.stringify({ t: 'hello', v, card: { id, name: id } });
test('join, relay, late plan, leave', () => {
  const { out, room } = setup();
  room.text('a', hello('ann'), 0); assert.equal(out[0][1].t, 'welcome'); room.text('a', JSON.stringify({ t: 'plan', plan: { routeID: 'x', rules: 'together' } }), 1);
  out.length = 0; room.text('b', hello('bo'), 2);
  assert.equal(out[0][1].plan.routeID, 'x'); assert.deepEqual(out[0][1].peers.map(p => p.card.id), ['ann']); assert.equal(out[1][1].t, 'join');
  out.length = 0; room.binary('a', new Uint8Array(17).fill(7).buffer, 3); assert.equal(out.length, 1); assert.equal(out[0][0], 'b'); assert.equal(out[0][1].length, 19); assert.equal(out[0][1][0], 1);
  out.length = 0; room.left('a'); assert.deepEqual(out, [['b', { t: 'leave', peer: 1 }]]);
});
test('coming back replaces the old connection; wrong version refused', () => {
  const { out, room } = setup(); room.text('a', hello('ann'), 0); room.text('a2', hello('ann'), 1);
  assert.equal(room.members.size, 1); assert.ok(out.some(o => o[0] === 'a' && o[1] === 'drop')); room.text('c', hello('cy', 9), 2); assert.equal(room.members.size, 1);
});
test('floods and junk are ignored', () => {
  const { out, room } = setup(); room.text('a', hello('ann'), 0); room.text('b', hello('bo'), 0); out.length = 0;
  for (let i = 0; i < 500; i++) room.binary('a', new ArrayBuffer(17), 1); assert.ok(out.length <= 40);
  for (const j of ['', '{', 'null', '[]', '1', '{"t":"plan"}', '{"t":"hello"}']) room.text('zz', j, 2); assert.equal(room.members.size, 2);
});
test('codes', () => { assert.equal(cleanCode('ab3-x9k'), 'AB3X9K'); assert.equal(cleanCode('ABC10O'), null); assert.equal(cleanCode('../../x'), null); });
