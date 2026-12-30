export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const match = url.pathname.match(/^\/room\/([A-Za-z0-9_-]{1,32})/);
    if (!match) return new Response("Use /room/<ROOM_CODE>", { status: 400 });
    const id = env.ROOMS.idFromName(match[1].toUpperCase());
    return env.ROOMS.get(id).fetch(request);
  },
};

export class RoomRelay {
  constructor() { this.nextId = 1; this.hostId = 0; this.peers = new Map(); }
  async fetch(request) {
    if (request.headers.get("Upgrade") !== "websocket") return new Response("Expected WebSocket", { status: 426 });
    const roomCode = new URL(request.url).pathname.split("/")[2].toUpperCase();
    if (this.peers.size >= 2) {
      const [client, server] = Object.values(new WebSocketPair());
      server.accept();
      server.close(1008, "room full");
      return new Response(null, { status: 101, webSocket: client });
    }
    const [client, server] = Object.values(new WebSocketPair());
    server.accept();
    const peerId = this.nextId++;
    if (this.hostId === 0) this.hostId = peerId;
    this.peers.set(peerId, server);
    const peerList = () => Array.from(this.peers.keys());
    const broadcast = (obj, excludeId = 0) => {
      const raw = JSON.stringify(obj);
      for (const [id, ws] of this.peers.entries()) if (id !== excludeId) try { ws.send(raw); } catch {}
    };
    server.send(JSON.stringify({ type: "welcome", room_code: roomCode, peer_id: peerId, host_id: this.hostId, peers: peerList() }));
    broadcast({ type: "peer_joined", peer_id: peerId, host_id: this.hostId, peers: peerList() }, peerId);
    server.addEventListener("message", (event) => {
      let msg;
      try { msg = JSON.parse(event.data); } catch { return; }
      if (msg.type !== "relay" || typeof msg.payload !== "object") return;
      const out = JSON.stringify({ type: "relay", from: peerId, payload: msg.payload });
      if (msg.target === "host") { const h = this.peers.get(this.hostId); if (h) try { h.send(out); } catch {} }
      else if (msg.target === "others") { for (const [id, ws] of this.peers.entries()) if (id !== peerId) try { ws.send(out); } catch {} }
      else if (typeof msg.target === "number") { const t = this.peers.get(msg.target); if (t) try { t.send(out); } catch {} }
    });
    server.addEventListener("close", () => {
      this.peers.delete(peerId);
      if (this.peers.size === 0) { this.hostId = 0; return; }
      if (this.hostId === peerId) this.hostId = this.peers.keys().next().value;
      broadcast({ type: "peer_left", peer_id: peerId, host_id: this.hostId, peers: peerList() });
    });
    return new Response(null, { status: 101, webSocket: client });
  }
}
