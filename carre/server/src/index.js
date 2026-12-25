// Carre's race server: a Cloudflare Worker that passes the riders' places between the phones of a
// race. One Durable Object holds every room in memory; nothing is stored, no name, no account.
//   wss://<worker>/race?track=<Course.stamp()>
import { DurableObject } from "cloudflare:workers";
import { Lobby } from "./lobby.js";

export class Rooms extends DurableObject {
  lobby = new Lobby();

  async fetch(request) {
    const track = new URL(request.url).searchParams.get("track") || "";
    const [client, sock] = Object.values(new WebSocketPair());
    sock.accept();
    this.lobby.open(sock, track.slice(0, 24));
    sock.addEventListener("message", (e) => this.lobby.message(sock, e.data));
    const gone = () => this.lobby.close(sock);
    sock.addEventListener("close", gone);
    sock.addEventListener("error", gone);
    return new Response(null, { status: 101, webSocket: client });
  }
}

export default {
  fetch(request, env) {
    if (new URL(request.url).pathname !== "/race") return new Response("Carre races\n");
    if (request.headers.get("Upgrade") !== "websocket") return new Response("websocket only\n", { status: 426 });
    return env.ROOMS.get(env.ROOMS.idFromName("all")).fetch(request);
  },
};
