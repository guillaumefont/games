// node server/test.mjs: the rooms, with pretend phones.
import assert from "node:assert/strict";
import { Lobby, HURRY } from "./src/lobby.js";

let timers = [];
const later = (f, ms) => (timers.push({ f, ms }), timers[timers.length - 1]);
const never = (t) => (timers = timers.filter((x) => x !== t));
const fire = () => timers.splice(0).forEach((t) => t.f());
const lobby = new Lobby(later, never, () => 5000);
const phone = (track = "a") => {
  const s = { got: [], send: (t) => s.got.push(JSON.parse(t)) };
  lobby.open(s, track);
  lobby.message(s, '{"t":"join"}');
  s.last = (t) => s.got.filter((m) => m.t === t).at(-1);
  s.words = () => s.got.filter(Array.isArray);
  return s;
};
const say = (s, m) => lobby.message(s, JSON.stringify(m));
const word = (seat) => [seat, ...Array(14).fill(1.5)];

const a = phone();
const b = phone();
const other = phone("b");
assert.deepEqual(a.last("room"), { t: "room", you: 0, seats: [true, true, false, false], host: 0 });
assert.equal(b.last("room").you, 1);
assert.deepEqual(other.last("room").seats, [true, false, false, false], "another track is another room");

say(other, { t: "ready" });
assert.ok(other.last("go"), "alone and ready: off at once");

say(a, { t: "ready" });
assert.ok(!a.last("go") && b.last("soon").in === HURRY, "the others are told to hurry");
say(a, word(0));
assert.equal(b.words().length, 0, "nothing is passed on before the start");
say(b, { t: "ready" });
assert.ok(a.last("go") && b.last("go") && timers.length === 0, "all ready: off");

say(a, word(0));
say(a, word(2));
say(a, word(1));
assert.deepEqual(b.words().map((w) => w[0]), [0, 2], "the host speaks for itself and the bots, not for others");
say(b, word(2));
say(b, word(1));
assert.deepEqual(a.words().map((w) => w[0]), [1]);
for (const bad of ["{", "[1,2]", "null", '{"t":9}', JSON.stringify([1, ...Array(14).fill("x")]), "x".repeat(700)]) lobby.message(b, bad);
assert.equal(a.words().length, 1, "junk is dropped");
for (let i = 0; i < 200; i++) say(b, word(1));
assert.ok(a.words().length <= 60, "no flooding");

const c = phone();
const d = phone();
assert.equal(c.last("room").you, 0, "a race under way takes nobody in");
lobby.close(a);
assert.deepEqual(b.last("room"), { t: "room", you: 1, seats: [false, true, false, false], host: 1 }, "the host left: the next one is host");

say(d, { t: "ready" });
fire();
assert.ok(d.last("go") && !c.last("go"), "whoever isn't ready in time stays at the gate");
assert.deepEqual(d.last("room").seats, [false, true, false, false]);
assert.deepEqual(c.last("room"), { t: "room", you: 0, seats: [true, false, false, false], host: 0 });

const five = [1, 2, 3, 4].map(() => phone());
assert.equal(five[3].last("room").you, 0, "the fifth gets a new room");
five.concat([b, c, d, other]).forEach((s) => lobby.close(s));
assert.equal(lobby.rooms.size, 0, "empty rooms are gone");
console.log("server test: PASS");
