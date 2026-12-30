// Checks the relay with real connections. Start it first with "npm run dev",
// then run "npm test".
import assert from "node:assert/strict";
import WebSocket from "ws";

const BASE = process.env.RELAY ?? "ws://localhost:8787";

function join(path) {
  const socket = new WebSocket(BASE + path);
  const player = { socket, inbox: [], waiting: [] };
  const deliver = (item) => {
    const next = player.waiting.shift();
    if (next) next(item);
    else player.inbox.push(item);
  };
  socket.on("message", (data) => {
    const text = data.toString();
    const split = text.indexOf("|");
    deliver({ from: Number(text.slice(0, split)), text: text.slice(split + 1) });
  });
  socket.on("error", () => {});
  socket.on("close", (code) => deliver({ closed: code }));
  player.read = () =>
    new Promise((resolve, reject) => {
      if (player.inbox.length > 0) return resolve(player.inbox.shift());
      const timer = setTimeout(() => reject(new Error("nothing arrived")), 3000);
      player.waiting.push((item) => (clearTimeout(timer), resolve(item)));
    });
  player.readJson = async () => JSON.parse((await player.read()).text);
  return player;
}

const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const code = String(Math.floor(Math.random() * 9000) + 1000);

const host = join(`/room/${code}?v=12`);
assert.deepEqual(await host.readJson(), { t: "welcome", id: 1, host: 1, players: [] });
const guest = join(`/room/${code}?v=12`);
assert.deepEqual(await guest.readJson(), { t: "welcome", id: 2, host: 1, players: [1] });
assert.deepEqual(await host.readJson(), { t: "joined", id: 2 });
const third = join(`/room/${code}?v=12`);
assert.equal((await third.readJson()).id, 3);
await host.readJson();
await guest.readJson();
console.log("ok    players join a room by its code");

guest.socket.send("h|to the host");
assert.deepEqual(await host.read(), { from: 2, text: "to the host" });
host.socket.send("3|just you");
assert.deepEqual(await third.read(), { from: 1, text: "just you" });
host.socket.send("*|every|one");
assert.deepEqual(await guest.read(), { from: 1, text: "every|one" });
assert.deepEqual(await third.read(), { from: 1, text: "every|one" });
await pause(200);
assert.equal(guest.inbox.length + host.inbox.length + third.inbox.length, 0);
console.log("ok    messages only reach who they are for");

const lettered = join(`/room/${code}A?v=12`);
assert.equal((await lettered.readJson()).id, 1);
lettered.socket.close();
for (const bad of ["12a4", "123", "123456", "12-4"]) {
  assert.equal((await join(`/room/${bad}?v=12`).read()).closed, 1006);
}
console.log("ok    codes can have letters, and bad ones are refused");

const outdated = join(`/room/${code}?v=11`);
assert.deepEqual(await outdated.readJson(), { t: "refused", why: "version" });
console.log("ok    other versions are turned away");

third.socket.close();
assert.deepEqual(await host.readJson(), { t: "left", id: 3 });
assert.deepEqual(await guest.readJson(), { t: "left", id: 3 });
host.socket.close();
assert.deepEqual(await guest.readJson(), { t: "closed" });
assert.equal((await guest.read()).closed, 4001);
console.log("ok    leaving is announced, and the room ends with its host");

const version = String(Math.floor(Math.random() * 900000) + 1000);
const crowd = [];
for (let i = 0; i < 9; i++) {
  const player = join(`/quick?v=${version}`);
  crowd.push({ player, welcome: await player.readJson() });
}
assert.deepEqual(crowd.map((one) => one.welcome.id), [1, 2, 3, 4, 5, 6, 7, 8, 1]);
console.log("ok    quick play fills a room with 8, then opens another");
crowd[0].player.socket.close();
crowd[8].player.socket.close();
await pause(500);
const later = join(`/quick?v=${version}`);
assert.equal((await later.readJson()).id, 1);
console.log("ok    quick play forgets rooms that have ended");

process.exit(0);
