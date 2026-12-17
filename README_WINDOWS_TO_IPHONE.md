# 萬神紀元：刃與咒

這是《萬神紀元：刃與咒》的獨立 Godot 4.3 GDScript 手機專案。遊戲資料與美術資源隨專案提供，角色存檔留在各裝置。世界頻道與其他冒險者由遊戲模擬。

## 在 Windows 開啟

1. 前往 [Godot 4.3 正式發布頁](https://github.com/godotengine/godot-builds/releases/tag/4.3-stable)，下載 Windows 64 位元標準版。
2. 在 Godot 專案管理器按「匯入」，選取本目錄的 `project.godot`。首次開啟時等候資料與圖集匯入。
3. 按 **F5** 進入萬神英靈殿。選擇角色槽、職業與名稱後按「踏入萬神紀元」。世界內可用滑鼠模擬一指操作，也可用 **WASD／方向鍵**移動、**J** 普攻、**1–9** 施法與 **Space** 閃避。
4. iPhone 橫向遊玩時，左手拖曳搖桿，右手使用弧形快捷列。點擊或按住可通行地面會沿路前進。點怪物會鎖定、接近並攻擊。右上角「選單」可開啟背包、技能、英靈、世界、圖鑑、交談與覺醒。

## 推送到 GitHub 並下載 IPA

1. 在 GitHub 建立新儲存庫。把本目錄的內容放在該儲存庫**根目錄**，包含隱藏的 `.github`。首次提交不要加入 `.godot/`、`build/` 或已生成的 IPA。
2. 從 Windows PowerShell 進入本目錄，將範例的儲存庫網址換成你建立的網址。

   ```powershell
   git init -b main
   git add .
   git commit -m "Add Pantheon mobile project"
   git remote add origin https://github.com/YOUR-ACCOUNT/YOUR-REPO.git
   git push -u origin main
   ```

3. 推送 `main` 會自動觸發 **Build unsigned iOS IPA**。也可在 GitHub 的 **Actions → Build unsigned iOS IPA → Run workflow** 手動執行。
4. 建置成功後，開啟該次執行，從 **Artifacts** 下載 `BladesAndHexes-iOS-unsigned`。解開 GitHub 提供的 ZIP，取得 `BladesAndHexes.ipa` 與 `BladesAndHexes.ipa.sha256`。可在 PowerShell 執行 `Get-FileHash .\BladesAndHexes.ipa -Algorithm SHA256` 核對下載結果。
5. 流程使用 GitHub 的 `macos-latest` 標準執行器與官方 Godot 4.3 匯出範本。編譯階段不需要 Apple 憑證、付款或 Apple 帳號密碼。公開儲存庫的標準執行器免費，私人儲存庫受各方案的分鐘數與儲存額度限制。公開儲存庫會公開遊戲原始檔和資產。需要保留私有時可使用私人儲存庫並檢查剩餘額度。[GitHub Actions 計費說明](https://docs.github.com/en/billing/concepts/product-billing/github-actions)

## 用自己的 Apple 帳號安裝到 iPhone

產物是 **arm64、iOS 16 以上、尚未簽名的 IPA**。下載後須先簽名才能安裝。這個流程適合個人實機測試。分享 IPA 時，每位測試者要用自己的 Apple 帳號和裝置重新簽名。免費 Personal Team 有裝置、App 數量與簽名期限限制，一般需在 7 天內重新簽名。正式公開發行或 TestFlight 請使用 Apple 提供的開發者發行流程。[Apple 開發者帳號與免費測試限制](https://developer.apple.com/help/account/basics/about-your-developer-account)

1. 只從 [Sideloadly 官方網站](https://sideloadly.io/) 下載 Windows 版本。依其 Windows 說明安裝需要的 Apple 裝置驅動或相關元件，再用 USB 接上 iPhone、解鎖，並在手機上選擇信任此電腦。
2. 開啟 Sideloadly，選擇自己連接的 iPhone，把 `BladesAndHexes.ipa` 拖入。使用 **Apple ID Sideload**，在本機軟體內輸入自己的 Apple 帳號，按 **Start**，依畫面完成雙重驗證。不要把帳號密碼或驗證碼填入 GitHub Secrets。
3. iPhone 要求時，從「設定 → 一般 → VPN 與裝置管理」信任自己的開發者描述檔。iOS 提示啟用開發者模式時，進入「設定 → 隱私權與安全性 → 開發者模式」，重新啟動並在手機上確認。[Apple 開發者模式說明](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
4. 回到主畫面開啟遊戲。之後用同一個簽名身分與識別碼更新，可避免因改用不同 App 安裝識別而開到新的存檔容器。免費簽名到期時可重新使用 Sideloadly，或依官方說明設定自動續簽。

## 資料來源與維護

- `data/game_database.json` 由現有 `tonaris-os/blades-and-hexes` 的 Git 檢出萃取，原始程式及可執行規則的索引保留在資料庫中。包含 **12 職業、159 個主動／輔助技能、88 個職業被動、24 個狀態、200 張探索地圖、2,207 個怪物與首領物種**。古代英雄由原始 `map-ancient-heroes.js` 資料綁定載入，共 200 名。
- 需要更新資料時，可用 Node.js 24 與 Git 執行 `node --expose-internals tools/extract-legacy.mjs "C:/path/to/blades-and-hexes"`。工具讀取該檢出的已追蹤程式碼、驗證物種與職業索引，再更新資料檔。只對你信任且自己維護的遊戲檢出執行，因為萃取器會執行其遊戲模組。
- 匯出預設的 `AAAAAAAAAA` 是 Godot 4.3 產生 Xcode 專案用的佔位值。CI 在編譯時關閉程式碼簽名並清空 Team ID，Bundle ID 維持 `com.tonaris.bladesandhexes`。[Godot 4.3 iOS 匯出說明](https://docs.godotengine.org/en/4.3/tutorials/export/exporting_for_ios.html)
- 石板與苔地素材是為本專案製作的兩格地表圖集。遊戲透過多層地表、海水反光、低密度薄霧和接地陰影呈現環境，並設有 FPS 指示器。實際幀率會隨 iPhone 型號、場景及同屏戰鬥密度變動。
