# Voice Escape v2 — 2D 寫實照片可匯入場景包引擎（Godot 4.3+）

完整模組化的 **2D 寫實照片恐怖密室逃脫引擎**，內建 **WebSocket 即時多人同步**、**瀏覽器 Web Speech API 語音辨識**、**雙層客製化互動系統**，以及三個玩法截然不同的可玩範例場景包。

## 核心架構（接手維護 3 分鐘看懂）

- `core/pack/PackLoader.gd`：支援從 `res://packs/` 或外部 `.zip` 檔案動態載入 `pack.json` 與圖片。
- `core/interaction/RuleEngine.gd` + `InteractionRegistry.gd`：
  - **第一層（免寫程式）**：在 `pack.json` 自由組合 `inspect`、`pickup`、`use_item`、`keypad`、`toggle`、`view_switch`、`silence_trigger` 與 `when` / `effects` 規則。
  - **第二層（插件擴充）**：繼承 `BaseInteraction.gd` 並向 `InteractionRegistry.register_custom()` 註冊即可新增專屬小遊戲。
- `core/room/RoomView.gd` + `shaders/flashlight_vignette.gdshader`：2D 實景底圖切換、跟隨滑鼠的手電筒光圈、隨理智值加劇的閃爍與暗角、百分比座標熱點。
- `autoload/NetworkManager.gd` + `autoload/GameState.gd`：房主權威狀態同步，支援本機 Node.js 或 Cloudflare Workers 中繼。

## 內建三個玩法完全不同的範例場景包

1. **`packs/taiwan_old_house/`（台灣老宅：古厝神明廳）**：撿火柴 → 點香 → 牆面浮字 → 雙人 6 秒接力唸咒＋禁忌詞。
2. **`packs/abandoned_hospital/`（廢棄療養院：B2 藥局）**：病歷找密碼 → 藥櫃密碼鎖（`4072`）→ 保持絕對安靜 5 秒躲巡房 → 對講機報暗號。
3. **`packs/occult_manor/`（歐美古宅：雙子燭台密室）**：雙邊切換南北燭台開關 → 開啟暗門切換地下密室視角 → 唸出驅魔詞。

## 快速替換為真實照片 & 製作自己的場景包

- 直接把 `packs/<場景包>/images/` 裡的 PNG 換成你從 Unsplash / Pexels 找的真實照片即可（支援 `.png` / `.jpg` / `.webp`）。
- 專案內也附了一份 `sample_external_pack/taiwan_old_house.zip`，啟動遊戲後可直接點左上角 **「匯入外部 .zip 場景包」** 測試外部匯入。
