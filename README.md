# Voice Escape — 語音恐怖密室：六個故事、六個隱藏結局

itch.io 免費遊玩：https://slashman413.itch.io/voice-escape-v2 （瀏覽器直接玩，建議戴耳機、全螢幕）

## 遊戲內容
- 六個場景包：台灣老宅〈阿嬤的名字〉、廢棄療養院〈夜班的人〉、歐美古宅〈叔公的名字〉、廢棄學校〈最後一堂課〉、深夜捷運〈末班車不到站〉、山中溫泉旅館〈湯煙裡的客人〉。
- 每包 16 個房間（含 1 間隱藏房間）、16 份可收集文件、普通／隱藏結局（隱藏結局需集齊 16 份文件；隱藏房 13 份文件開啟）。
- 見咒／唸咒雙方各 15 個謎題點（工具、密碼鎖、順序機關、安靜挑戰、儀式道具…）、各 3 句咒語（開封／退散自救／終局），不必前後配合：鬼魂逼近時自己唸退散咒過關，終局任一側咒語都能完成。單人切換視角完整可玩（各側房間位置會記住），雙人協作亦支援。
- 分層提示：卡住按右上「提示」，越按越具體。內容由 `scripts/build_expansion_packs.py` 從 `scripts/expansion_content/*.json` 生成 pack.json 與場景圖，可重跑。
- 唸咒才能開門：麥克風語音辨識（Chrome + 授權）或打字模擬輸入；咒語拆散藏在文件裡需自行組合，密碼需從文件推理。禁忌詞唸錯有代價。
- 無框微光熱點：可調查處只有微光閃爍，滑鼠移過去才顯示模糊描述，不再有明顯框線與直白提示。
- 劇情演出系統（StoryBeatOverlay）：序章、房間低語、旗標觸發的劇情段落與獨白，故事資料直接維護在各包 `packs/*/pack.json` 的 `story` 區塊。

## 恐怖演出
- 分層 BGM：每包 drone／不協和弦樂簇／走調八音盒三層，隨理智值增厚；隨機遠處事件音（敲門、腳步、呼吸、遠處尖叫、啜泣等）；選單可關 BGM。
- Jump scare：事件觸發點（鬼影走過／影子站立／屍體閃現／鬼臉撲向鏡頭），跳嚇前 2 秒近乎靜默再爆發 sting；理智低時有鬼影 glimpse 與隨機真嚇。選單可關閉（光敏感友善）。
- 各章專屬寫實鬼臉：六包各 3 張、共 18 張（`assets/images/ghost_face_<taiwan|hospital|manor|school|metro|onsen>_<1|2|3>.jpg`，寬 768／JPEG q78、邊緣羽化到黑，後製腳本 `scripts/process_ghost_faces.py`）；鬼臉突襲從該包的 3 張隨機池抽、不連續重複同一張；拿到第 2 份文件後，每 5–10 步隨機一張鬼臉突襲撲滿畫面。
- 手電筒光圈隨理智縮小、燈光閃爍、畫面微扭曲、低理智紅邊脈動。

## 手機支援
- 響應式縮放：字體與觸控目標在手機上保持可讀（≥16 物理 px、按鈕 ≥48px）。
- 原生 DOM 文字輸入覆蓋層（`ui/WebTextInput.gd`）：觸控裝置點輸入框彈出原生鍵盤，支援注音／拼音 IME；咒語、密碼鎖、relay 網址、房號皆適用。房號輸入專用大字體＋數字鍵盤（inputmode=numeric），貼上整段邀請自動抽房號。
- 場景縮放：雙指 pinch（1–2.5x）＋拖曳平移，桌機滾輪縮放，另有 ＋／－／1x 按鈕；熱點座標跟隨縮放。
- 字體大小設定：選單小／中／大／特大，存 `user://settings.cfg`。

## 雙人連線
- 玩法：選單→「雙人連線」。房主按「建立房間」自動產生 **6 位數字房號**（顯示分組如 `123 456`）並複製邀請；「分享邀請」走手機分享選單（LINE 等）傳連結＋房號，隊友點 `?room=123456` 連結房號自動填好、選單自動打開，按「加入房間」即可；手動輸入也是全寬大字體框＋數字鍵盤，貼上整段邀請／連結會自動抽出房號。房主＝見咒者、隊友＝唸咒者，連線中視角固定（單機才可切換）。
- 房號格式：2026-12-30 起新房號為 6 位純數字（手機好打、好唸；10⁶ 組，碰撞只影響同時在線的房間、重試即可）。relay 接受 `[A-Za-z0-9_-]{1,32}` 任意房名，**不需改 relay**；舊版英數房號（如 `ABC123`）貼上邀請或桌面輸入仍可加入（手機數字鍵盤打不了字母，請用貼上）。加入時房號空白／位數不對會擋下，不會誤建新房。
- 狀態同步：房主權威（host-authoritative）。加入／重連時房主送完整快照（場景包、旗標、道具、理智、已唸咒語、鬼魂逼近倒數）；隊友的調查、唸咒、禁忌詞都以 intent 送房主判定後廣播，兩邊畫面一致。
- 斷線重連：異常斷線自動重連（2/4/8/15/30 秒退避），斷線期間的操作排隊、重連後送出；角色與進度保留。房主離線時隊友自動接手主持。房間上限 2 人，第三人會被拒絕（room full）。
- 中繼伺服器（relay）：**公開 relay 已部署**（2026-12-30，Cloudflare Worker `wss://voice-escape-relay.slashman413.workers.dev`，Durable Objects SQLite 免費額度），已內建於 `autoload/NetworkManager.gd` 的 `DEFAULT_RELAY_URL`，玩家零設定一鍵建房／加入、只要交換 6 位數字房號。想自架見 `relay-server/README.md`；遊戲內填自架網址會記住並優先使用。
- 語音唸咒：Web Speech API（Chrome/Edge，zh-TW，右上「開啟語音唸咒」；不支援的瀏覽器可打字模擬）。
- 對講機語音訊息：雙人連線且隊友在房時，右下出現大按鈕「按住說話」——按住錄音、放開送出，**最多 10 秒**（到時自動送出），隊友自動播放。MediaRecorder 錄製（opus/webm，Safari 為 mp4/AAC，24kbps 單聲道），10 秒約 30KB，base64 分 16K 字元 chunk 經現有 relay 轉發（`cmd:"voice_msg"`，不經房主判定、不儲存，relay 不需改版）；接收端驗證大小／時長／mime 上限，播放佇列最多 3 則。錄音或播放期間唸咒辨識自動暫停、結束自動恢復，避免自己的話或隊友的聲音觸發咒語／禁忌詞。需允許麥克風權限；itch 內嵌畫面被擋時改全螢幕或外部瀏覽器。桌面版不支援錄音。
- 驗證：`tests/mp_test.tscn` 雙 Godot headless client 對本機 relay 全流程（建房／加入／快照／語音咒文／禁忌／重連／佇列／host 遷移）＋ relay 協定測試，2026-12-30 全 PASS。公開 relay 已以雙 WebSocket client 實測 7/7 PASS（建房／加入／轉發／room full／host 遷移，2026-12-30）。瀏覽器實機（itch iframe + wss + 麥克風權限）尚未實測，檢查清單見 `docs/e2e-checklist.md`；語音辨識重啟已加退避與權限被拒引導，避免 iframe 擋麥克風時卡死。

## 開發與部署
- Godot 4.3，Web 匯出（`export_presets.cfg`：thread support OFF、自訂暗黑 HTML shell、COOP/COEP 關閉；`vram_texture_compression/for_mobile` 必須保持 `false`，設 `true` 無頭匯出會失敗）。
- CI 自動部署：push 到 `main` 觸發 `.github/workflows/deploy-itch.yml`，快取 Godot 4.3＋匯出模板＋butler，匯出後 butler 推到 itch.io `slashman413/voice-escape-v2:html5`。concurrency 排隊（`cancel-in-progress: false`，避免 butler 上傳中被取消留下 processing 中的半成品）。CI 含 pck 體積警戒（>20MB 警告、>30MB 失敗；6 包時約 15.7MB），新增劇本包前先評估拆包／按需下載。
- 內建中文字型 `assets/fonts/DroidSansFallbackFull.ttf`，網頁版中文不變方框。

## 版本沿革
- v3.0：三包各擴充為 6 房間、完整故事線、8 文件、隱藏房間與隱藏結局、程序合成恐怖音效與 jump scare。
- v4.0 大擴充：六包各 16 房／16 文件、雙角色各 15 謎題與 3 咒語、鬼魂逼近＋退散自救、分層提示、新增學校／捷運／溫泉旅館三包。
- v3.1.1 起：無框微光熱點、劇情演出、分層 BGM 與混音修正、手機原生輸入／雙指縮放／字體設定、寫實鬼臉與隨機突襲、CI 快取自動部署。
