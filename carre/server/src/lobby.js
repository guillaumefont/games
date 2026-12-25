// The race rooms, without anything of Cloudflare's, so `test.mjs` can run them in Node.
//
// A room has four seats. Riders wait in it at the start gate; when one puts a thumb down the race is
// called: at once if everybody there is ready, else HURRY ms later, and whoever isn't ready by then
// moves to a new room. Seats nobody took are computer riders, ridden by the room's host.
//
// To the server:   {"t":"join"}   sit in a waiting room (sent on opening, and for each new race)
//                  {"t":"ready"}  thumb down
//                  {"t":"leave"}  out of the race
//                  [seat, clock, x, y, z, ...]   where a rider is: passed on to the others as it is
// To the riders:   {"t":"room","you":0,"seats":[true,false,..],"host":0}
//                  {"t":"soon","in":6000}
//                  {"t":"go"}     start the countdown

export const SEATS = 4;
export const HURRY = 6000;
const WORD = 15;             // numbers in a rider's word (Race.pack in the game)
const MOST_ROOMS = 200;
const MOST_WORDS = 60;       // a second, from one phone (a host speaks for its bots too)

export class Lobby {
  constructor(later = setTimeout, never = clearTimeout, now = Date.now) {
    this.later = later;
    this.never = never;
    this.now = now;
    this.rooms = new Set();
    this.at = new Map(); // socket -> {track, room, seat, ready, second, words}
  }

  open(sock, track) {
    this.at.set(sock, { track, room: null, seat: -1, ready: false, second: 0, words: 0 });
  }

  close(sock) {
    this.leave(sock);
    this.at.delete(sock);
  }

  join(sock) {
    const p = this.at.get(sock);
    this.leave(sock);
    let room = [...this.rooms].find((r) => r.track === p.track && !r.started && r.seats.includes(null));
    if (!room) {
      if (this.rooms.size >= MOST_ROOMS) return this.send(sock, { t: "full" });
      room = { track: p.track, seats: Array(SEATS).fill(null), started: false, timer: null };
      this.rooms.add(room);
    }
    p.seat = room.seats.indexOf(null);
    p.room = room;
    p.ready = false;
    room.seats[p.seat] = sock;
    this.tell(room);
  }

  leave(sock) {
    const p = this.at.get(sock);
    const room = p?.room;
    if (!room) return;
    room.seats[p.seat] = null;
    p.room = null;
    p.ready = false;
    if (room.seats.every((s) => !s)) {
      if (room.timer) this.never(room.timer);
      this.rooms.delete(room);
      return;
    }
    this.tell(room);
    if (!room.started) this.call(room);
  }

  tell(room) {
    const seats = room.seats.map((s) => !!s);
    room.seats.forEach((s, you) => s && this.send(s, { t: "room", you, seats, host: this.host(room) }));
  }

  host(room) {
    return room.seats.findIndex((s) => s);
  }

  ready(sock) {
    const p = this.at.get(sock);
    if (!p.room || p.room.started || p.ready) return;
    p.ready = true;
    this.call(p.room);
  }

  call(room) {
    const people = room.seats.filter((s) => s);
    const ready = people.filter((s) => this.at.get(s).ready);
    if (!ready.length) {
      if (room.timer) this.never(room.timer);
      room.timer = null;
      return;
    }
    if (ready.length === people.length) return this.start(room);
    if (room.timer) return;
    room.timer = this.later(() => this.start(room), HURRY);
    people.forEach((s) => this.send(s, { t: "soon", in: HURRY }));
  }

  start(room) {
    if (room.timer) this.never(room.timer);
    room.timer = null;
    room.started = true;
    const late = room.seats.filter((s) => s && !this.at.get(s).ready);
    for (const s of late) {
      const p = this.at.get(s);
      room.seats[p.seat] = null;
      p.room = null;
    }
    if (late.length) this.tell(room);
    room.seats.forEach((s) => s && this.send(s, { t: "go" }));
    late.forEach((s) => this.join(s));
  }

  message(sock, text) {
    const p = this.at.get(sock);
    if (!p || typeof text !== "string" || text.length > 600) return;
    let m;
    try {
      m = JSON.parse(text);
    } catch {
      return;
    }
    if (Array.isArray(m)) return this.word(sock, p, m, text);
    if (m?.t === "join") this.join(sock);
    else if (m?.t === "ready") this.ready(sock);
    else if (m?.t === "leave") this.leave(sock);
  }

  word(sock, p, m, text) {
    if (!p.room?.started || m.length !== WORD || !m.every(Number.isFinite)) return;
    // your own seat, or an empty one if you are the host
    const own = m[0] === p.seat;
    const bot = this.host(p.room) === p.seat && p.room.seats[m[0]] === null;
    if (!own && !bot) return;
    const second = Math.floor(this.now() / 1000);
    if (second !== p.second) {
      p.second = second;
      p.words = 0;
    }
    if (++p.words > MOST_WORDS) return;
    for (const s of p.room.seats) if (s && s !== sock) this.raw(s, text);
  }

  send(sock, m) {
    this.raw(sock, JSON.stringify(m));
  }

  raw(sock, text) {
    try {
      sock.send(text);
    } catch {
      // it is closing: its close event tidies up
    }
  }
}
