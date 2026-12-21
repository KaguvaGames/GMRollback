// A small WebSocket relay for GMRollback_relay. Needs only Node 18 or newer:   node relay.mjs [port]
// It keeps nothing, checks no players and has no encryption: for a public game put it behind a web server that speaks wss://.
import http from "node:http";
import crypto from "node:crypto";

const port = Number(process.argv[2] || 7790), MAX_MESSAGE = 4096, MAX_PLACES = 8, MAX_ROOMS = 1000;
const rooms = new Map();        // name -> array of clients, by place (undefined: free)

const server = http.createServer((_, res) => { res.writeHead(200); res.end("GMRollback relay\n"); });
server.on("upgrade", (request, socket) => {
  const key = request.headers["sec-websocket-key"];
  if (!key) return socket.destroy();
  const accept = crypto.createHash("sha1").update(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest("base64");
  const protocol = (request.headers["sec-websocket-protocol"] || "").split(",")[0].trim();
  socket.write("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: " + accept + "\r\n" + (protocol ? "Sec-WebSocket-Protocol: " + protocol + "\r\n" : "") + "\r\n");
  socket.setNoDelay(true);
  const client = { socket, room: null, place: -1 };
  let data = Buffer.alloc(0), parts = [];
  socket.on("data", (chunk) => {
    data = Buffer.concat([data, chunk]);
    while (data.length >= 2) {
      const last = data[0] & 128, code = data[0] & 15, masked = data[1] & 128;
      let length = data[1] & 127, at = 2;
      if (length === 126) { if (data.length < 4) return; length = data.readUInt16BE(2); at = 4; }
      if (length === 127 || length > MAX_MESSAGE || !masked) return socket.destroy();
      if (data.length < at + 4 + length) return;
      const mask = data.subarray(at, at + 4), body = Buffer.from(data.subarray(at + 4, at + 4 + length));
      for (let i = 0; i < length; i++) body[i] ^= mask[i & 3];
      data = data.subarray(at + 4 + length);
      if (code === 8) return socket.end(frame(8, body));
      if (code === 9) { socket.write(frame(10, body)); continue; }
      if (code === 10) continue;
      parts.push(body);
      if (parts.reduce((n, p) => n + p.length, 0) > MAX_MESSAGE) return socket.destroy();
      if (last) { const whole = Buffer.concat(parts); parts = []; message(client, whole); }
    }
  });
  socket.on("close", () => leave(client));
  socket.on("error", () => socket.destroy());
});

function frame(code, body) {
  const head = body.length < 126 ? Buffer.from([128 | code, body.length]) : Buffer.from([128 | code, 126, body.length >> 8, body.length & 255]);
  return Buffer.concat([head, body]);
}
const send = (client, body) => { if (client && client.socket.writable && client.socket.writableLength < 262144) client.socket.write(frame(2, body)); };

function message(client, body) {
  if (client.room === null) {
    const name = body.toString("utf8").replace(/\0+$/, "").slice(0, 64), room = rooms.get(name) || [];
    let place = 0;
    while (room[place]) place++;
    if (place >= MAX_PLACES || (!rooms.has(name) && rooms.size >= MAX_ROOMS)) return client.socket.destroy();
    room[place] = client; rooms.set(name, room);
    client.room = name; client.place = place;
    return tell(room);
  }
  if (body.length < 2) return;
  const other = rooms.get(client.room)?.[body[0]];
  if (!other || other === client) return;
  body[0] = client.place;
  send(other, body);
}
function leave(client) {
  const room = rooms.get(client.room);
  if (!room || room[client.place] !== client) return;
  room[client.place] = undefined;
  if (room.some(Boolean)) tell(room); else rooms.delete(client.room);
}
function tell(room) {
  const here = room.filter(Boolean).length;
  room.forEach((c, place) => c && send(c, Buffer.from([255, place, here])));
}
server.listen(port, () => console.log("relay on port " + server.address().port));
