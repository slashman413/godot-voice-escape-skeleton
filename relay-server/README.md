# Voice Escape Relay（雙人連線中繼）

極簡 WebSocket 房間轉發：`/room/<房號>`，每房上限 2 人，先到者為房主。
遊戲狀態由房主判定，relay 只轉發訊息，不存任何資料。

**公開 relay 已部署**（2026-12-30）：`wss://voice-escape-relay.slashman413.workers.dev`
（Cloudflare Worker + Durable Object `ROOMS`→`RoomRelay`，SQLite 免費額度），
已內建遊戲 `DEFAULT_RELAY_URL`，玩家免設定。以下為自架方式。

## 方式一：Cloudflare Worker（推薦，免費、自帶 wss）
```sh
cd relay-server/cloudflare-worker
npx wrangler login
npx wrangler deploy
```
部署後得到 `https://voice-escape-relay.<你的子網域>.workers.dev`，
遊戲內中繼網址填 `wss://voice-escape-relay.<你的子網域>.workers.dev`。
之後把同一網址填進 `autoload/NetworkManager.gd` 的 `DEFAULT_RELAY_URL`
並重新部署 itch，玩家就零設定：一鍵建立房間、交換 6 碼房號即可。

## 方式二：Node 自架
```sh
cd relay-server
npm install
PORT=8787 npm start   # ws://0.0.0.0:8787/room/<CODE>
```
itch.io 網頁版是 https，只能連 `wss://`，所以 Node 版需再套一層
TLS 反向代理（Caddy/Nginx/Cloudflare Tunnel），把 `wss://你的網域`
轉到 `ws://127.0.0.1:8787`。桌面版可直接連 `ws://127.0.0.1:8787` 本機測試。

## 協定
- 連上後收到 `welcome {peer_id, host_id, peers}`；他人進出收到
  `peer_joined` / `peer_left`（含新 `host_id`，房主離線自動遷移）。
- 送出 `{type:"relay", target:"host"|"others"|<peer_id>, payload:{...}}`，
  對方收到 `{type:"relay", from:<peer_id>, payload}`。
- 對講機語音訊息走同一轉發：payload `{cmd:"voice_msg", id, seq, total, mime, dur_ms, data}`（base64 分 16K 字元 chunk，10 秒 opus 約 3 chunk），target `others`；relay 不需改版、不儲存。
- 房間滿 2 人時第三人以 close code 1008 `room full` 拒絕；
  Node 版另有 15 秒 ping 心跳清除死連線，釋放座位給重連。
