# Voice Escape v2.5 — 寫實照片恐怖密室引擎（itch.io / GitHub Pages 專用精修版）

## v2.5 修正與升級項目
1. **徹底解決網頁版中文字變方框（□□□）**：內建 `assets/fonts/DroidSansFallbackFull.ttf`（僅 3.9 MB），已在 `project.godot` 與暗黑主題全域掛載。
2. **全面換裝 13 張寫實電影級恐怖場景照與特寫**：三個場景包（台灣老宅、廢棄療養院、歐美古宅）皆含「狀態變化前後」的對照寫實底圖與特寫線索照，所有熱點座標已對齊實際物件位置。
3. **全螢幕沉浸式暗黑 UI**：移除原本上下灰條與除錯欄，改為全螢幕手電筒實景畫面＋半透明懸浮 HUD，將選包、外部 `.zip` 匯入、房號連線與模擬語音收進右上角「選單 / 連線 / 換場景」。
4. **附帶 `export_presets.cfg`**：已預先設好 `Thread Support = OFF` 與 `*.json, *.jpg, *.png, *.webp, *.ttf` 匯出白名單，一鍵即可匯出給 itch.io。

## 一分鐘更新到 itch.io (`slashman413.itch.io/voice-escape-v2`)
1. 解壓縮並用 Godot 4.3+ 開啟 `project.godot`（第一次打開會自動匯入字型與圖片，約 5 秒）。
2. 點選上方選單 **Project → Export**，直接選擇已建好的 **Web (itch.io / GitHub Pages)**，按下 **Export Project** 匯出到 `build/web/index.html`。
3. 將 `build/web/` 內的所有檔案壓縮成一個 `.zip`，上傳覆蓋到你的 itch.io 專案並勾選「This file will be played in the browser」即可！
