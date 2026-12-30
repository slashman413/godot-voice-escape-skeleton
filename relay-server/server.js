import { WebSocketServer } from "ws";

const PORT = Number(process.env.PORT || 8787);
const wss = new WebSocketServer({ port: PORT });
const rooms = new Map();

function getOrCreateRoom(code) {
  if (!rooms.has(code)) rooms.set(code, { nextId: 1, hostId: 0, peers: new Map() });
  return rooms.get(code);
}

function broadcast(room, msg, excludeId = 0) {
  const raw = JSON.stringify(msg);
  for (const [id, ws] of room.peers.entries()) {
    if (id !== excludeId && ws.readyState === 1) ws.send(raw);
  }
}

wss.on("connection", (ws, req) => {
  const match = (req.url || "").match(/^\/room\/([A-Za-z0-9_-]{1,32})/);
  if (!match) return ws.close(1008, "Use /room/<ROOM_CODE>");

  const roomCode = match[1].toUpperCase();
  const room = getOrCreateRoom(roomCode);
  if (room.peers.size >= 2) return ws.close(1008, "room full");
  const peerId = room.nextId++;
  if (room.hostId === 0) room.hostId = peerId;
  room.peers.set(peerId, ws);

  const peerList = () => Array.from(room.peers.keys());
  ws.send(JSON.stringify({ type: "welcome", room_code: roomCode, peer_id: peerId, host_id: room.hostId, peers: peerList() }));
  broadcast(room, { type: "peer_joined", peer_id: peerId, host_id: room.hostId, peers: peerList() }, peerId);

  ws.on("message", (data) => {
    let msg;
    try { msg = JSON.parse(data.toString()); } catch { return; }
    if (msg.type !== "relay" || typeof msg.payload !== "object") return;
    const out = JSON.stringify({ type: "relay", from: peerId, payload: msg.payload });
    if (msg.target === "host") {
      const hostWs = room.peers.get(room.hostId);
      if (hostWs && hostWs.readyState === 1) hostWs.send(out);
    } else if (msg.target === "others") {
      for (const [id, client] of room.peers.entries()) {
        if (id !== peerId && client.readyState === 1) client.send(out);
      }
    } else if (typeof msg.target === "number") {
      const targetWs = room.peers.get(msg.target);
      if (targetWs && targetWs.readyState === 1) targetWs.send(out);
    }
  });

  ws.isAlive = true;
  ws.on("pong", () => { ws.isAlive = true; });
  ws.on("close", () => {
    room.peers.delete(peerId);
    if (room.peers.size === 0) return rooms.delete(roomCode);
    if (room.hostId === peerId) room.hostId = room.peers.keys().next().value;
    broadcast(room, { type: "peer_left", peer_id: peerId, host_id: room.hostId, peers: peerList() });
  });
});

// Reap dead sockets so a crashed player's seat frees up for reconnect.
setInterval(() => {
  for (const room of rooms.values()) {
    for (const ws of room.peers.values()) {
      if (ws.isAlive === false) { ws.terminate(); continue; }
      ws.isAlive = false;
      ws.ping();
    }
  }
}, 15000);

console.log(`Voice Escape Relay listening on ws://0.0.0.0:${PORT}/room/<CODE>`);
