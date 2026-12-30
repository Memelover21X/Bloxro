// Passes messages between the headsets in a room. It knows nothing about the
// game: the first player in a room is its host, and their headset runs the
// match for everyone.
//
//   /quick?v=12       joins any public room with space, or opens a new one
//   /room/1212A?v=12  joins the private room with that code, of 4 or 5 letters or numbers
//
// Players send "TARGET|DATA", where TARGET is a player's number, "h" for the
// host or "*" for everyone else. They receive "SENDER|DATA". Messages from
// sender 0 come from this server.

import { DurableObject } from "cloudflare:workers";

const MAX_PLAYERS = 8;
const MAX_MESSAGE = 16 * 1024;
const MAX_PER_SECOND = 120;
const ROOM_EXPIRES = 3 * 60 * 60 * 1000;

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/") return new Response("The Bloxro relay is running.\n");
    if (request.headers.get("Upgrade") !== "websocket") {
      return new Response("This address is for the game.\n", { status: 426 });
    }
    const version = url.searchParams.get("v") ?? "";
    if (!/^\d{1,6}$/.test(version)) return new Response("Bad version\n", { status: 400 });

    let name = null;
    if (url.pathname === "/quick") {
      const matchmaker = env.MATCHMAKER.get(env.MATCHMAKER.idFromName("main"));
      name = await matchmaker.findRoom(version);
    } else {
      const code = url.pathname.match(/^\/room\/([A-Z0-9]{4,5})$/);
      if (code) name = `private-${code[1]}`;
    }
    if (!name) return new Response("Not found\n", { status: 404 });
    const target = new URL(request.url);
    target.searchParams.set("name", name);
    return env.ROOMS.get(env.ROOMS.idFromName(name)).fetch(new Request(target, request));
  },
};

export class Room extends DurableObject {
  rates = new Map();

  async fetch(request) {
    const url = new URL(request.url);
    const version = url.searchParams.get("v");
    const name = url.searchParams.get("name");
    const [client, server] = Object.values(new WebSocketPair());
    const others = this.players();

    let refusal = null;
    if (others.length >= MAX_PLAYERS) refusal = "full";
    else if (others.some((other) => other.info.version !== version)) refusal = "version";
    if (refusal) {
      server.accept();
      server.send(`0|${JSON.stringify({ t: "refused", why: refusal })}`);
      server.close(4000, refusal);
      return new Response(null, { status: 101, webSocket: client });
    }

    const id = Math.max(0, ...others.map((other) => other.info.id)) + 1;
    const info = { id, version, name, host: others.length === 0 };
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment(info);
    const players = others.map((other) => other.info.id);
    const host = info.host ? id : others.find((other) => other.info.host).info.id;
    server.send(`0|${JSON.stringify({ t: "welcome", id, host, players })}`);
    this.announce(others, { t: "joined", id });
    await this.report(name, version, others.length + 1);
    return new Response(null, { status: 101, webSocket: client });
  }

  webSocketMessage(socket, message) {
    if (typeof message !== "string" || message.length > MAX_MESSAGE) return;
    if (this.isTooFast(socket)) return;
    const split = message.indexOf("|");
    if (split < 1) return;
    const target = message.slice(0, split);
    const sender = socket.deserializeAttachment();
    const outgoing = `${sender.id}|${message.slice(split + 1)}`;
    for (const { socket: other, info } of this.players()) {
      if (other === socket) continue;
      if (target === "*" || (target === "h" && info.host) || target === String(info.id)) {
        this.send(other, outgoing);
      }
    }
  }

  async webSocketClose(socket) {
    await this.leave(socket);
  }

  async webSocketError(socket) {
    await this.leave(socket);
  }

  async leave(socket) {
    const info = socket.deserializeAttachment();
    if (!info || info.gone) return;
    socket.serializeAttachment({ ...info, gone: true });
    this.rates.delete(socket);
    const others = this.players().filter((other) => other.socket !== socket);
    if (info.host) {
      // The match ran on the host's headset, so the room ends with them.
      for (const other of others) {
        other.socket.serializeAttachment({ ...other.info, gone: true });
        this.send(other.socket, `0|${JSON.stringify({ t: "closed" })}`);
        other.socket.close(4001, "host left");
      }
      await this.report(info.name, info.version, 0);
    } else {
      this.announce(others, { t: "left", id: info.id });
      await this.report(info.name, info.version, others.length);
    }
    try {
      socket.close(1000);
    } catch {
      // It was already closed.
    }
  }

  players() {
    return this.ctx
      .getWebSockets()
      .map((socket) => ({ socket, info: socket.deserializeAttachment() }))
      .filter(({ info }) => info && !info.gone);
  }

  announce(players, message) {
    for (const { socket } of players) this.send(socket, `0|${JSON.stringify(message)}`);
  }

  send(socket, text) {
    try {
      socket.send(text);
    } catch {
      // It is closing. leave() will tidy up.
    }
  }

  isTooFast(socket) {
    const second = Math.floor(Date.now() / 1000);
    const rate = this.rates.get(socket);
    if (!rate || rate.second !== second) {
      this.rates.set(socket, { second, count: 1 });
      return false;
    }
    rate.count += 1;
    return rate.count > MAX_PER_SECOND;
  }

  /** Tells the matchmaker how full this room is, if it is a public one. */
  async report(name, version, count) {
    if (!name.startsWith("public-")) return;
    const id = this.env.MATCHMAKER.idFromName("main");
    await this.env.MATCHMAKER.get(id).updateRoom(name, version, count);
  }
}

export class Matchmaker extends DurableObject {
  async findRoom(version) {
    const now = Date.now();
    const rooms = (await this.ctx.storage.get("rooms")) ?? {};
    for (const name of Object.keys(rooms)) {
      if (now - rooms[name].time > ROOM_EXPIRES) delete rooms[name];
    }
    // The fullest room with space, so that players end up together.
    const open = Object.entries(rooms)
      .filter(([, room]) => room.version === version && room.count < MAX_PLAYERS)
      .sort((a, b) => b[1].count - a[1].count);
    const name = open.length > 0 ? open[0][0] : `public-${crypto.randomUUID()}`;
    // Counted now, in case several players ask at the same moment.
    rooms[name] = { version, count: (rooms[name]?.count ?? 0) + 1, time: now };
    await this.ctx.storage.put("rooms", rooms);
    return name;
  }

  async updateRoom(name, version, count) {
    const rooms = (await this.ctx.storage.get("rooms")) ?? {};
    if (count > 0) rooms[name] = { version, count, time: Date.now() };
    else delete rooms[name];
    await this.ctx.storage.put("rooms", rooms);
  }
}
