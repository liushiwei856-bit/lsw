# M4b Xianxia UI Edition (v0.4.6) 正式發版檢查清單

本清單作為 PC（Windows `.exe`）與手機（Android `.apk`）每次發版與上架前的強制驗收關卡。

## 1. 自動化無頭測試與數值穩定性（CI 必全綠）

- [ ] `tests/run_m1_tests.gd`：外鍵檢查、同速決勝、固定 Seed 確定性、反擊遞歸上限、存檔原子備份恢復與 100 場隨機對戰通過。
- [ ] `tests/run_m2_tests.gd`：召喚獸洗煉 10 抽保底、打書綁定技 100% 免疫、雙寵合寵上限與 2,000 次蒙地卡羅回歸通過。
- [ ] `tests/run_m2b_tests.gd`：全小寫 `snake_case` 資產、PNG `<= 2048x2048`、2.5D 遮罩碰撞、`CharacterRig` 10 態與 `FloatingTextPool` / `AudioPlayer` 通過。
- [ ] `tests/run_m3_tests.gd`：4 門派 5 屬性加點、Lv10/50/100 階段縮放與極端防崩壞、6 部位裝備 10 抽保底與 2,000 次打造蒙地卡羅通過。
- [ ] `tests/run_m3b_tests.gd`：10 份 JSON 外鍵、3 張 2.5D 地圖連通遮罩、主線鎖鏈與日常跨日重置、多難度 Boss 控制遞減與噩夢封印免疫通過。
- [ ] `tests/run_m4b_tests.gd`：15 張 9-Slice 鎏金墨玉 UI 貼圖、按鈕四態與語意變體、卷軸彈窗、行動條令牌、鎏金血條與 CanvasLayer 主題繼承通過。
- [ ] `tests/run_m4_tests.gd`：行動條排序預覽、戰鬥中金創藥／歸元丹結算（含封印狀態反制）、`VfxPool` 固定容量回收、Hit-Stop 凍結恢復與 **200 場全難度無頭壓測** 零例外、零死鎖通過。

## 2. 跨平台 UI、安全區與實機手感

- [ ] **解析度適配**：於 PC `16:9`（1920x1080）、平板 `4:3` 與全面屏手機 `21:9`（含挖孔／動態島／底部手勢條）確認所有 HUD 按鈕皆位於 `SafeAreaContainer` 內，無遮擋裁切。
- [ ] **觸控與鍵鼠雙模式**：手機端所有主要戰鬥／探索／養成按鈕高度 `>= 96 px`（`48 dp` 基準）、間距 `>= 16 px`；不依賴滑鼠 Hover 作為唯一資訊入口。
- [ ] **場景轉場與打擊手感**：進出戰鬥與切圖具備平滑淡入淡出轉場；物理／暴擊觸發 `VfxPool` 粒子、Hit-Stop 停頓與微震，在 1x / 2x / 3x 倍速下均不卡死。

## 3. 存檔遷移與設定分離

- [ ] 驗證舊版 `v1`、`v2`、`v3`、`v4` 存檔無報錯遷移至 `schema_version = 5`。
- [ ] 驗證戰鬥中使用金創藥／歸元丹後，不論勝利、失利或逃跑皆正確扣除 `save_01.dat` 庫存並完成原子寫入。
- [ ] 確認本機音量／靜音設定獨立儲存於 `user://settings.cfg`，與遊戲存檔分離。

## 4. 行動端效能與記憶體紅線

- [ ] 飄字（`FloatingTextPool` 24 槽）、粒子特效（`VfxPool` 18 槽）與音效（`AudioPlayer` 8 軌 SFX）皆採用預分配物件池，無戰鬥中每幀 GC 分配。
- [ ] `assets/` 內所有圖片均 `<= 2048x2048` 且無大寫檔名或中文路徑，相容 Linux CI Runner 與中低階 Android 裝置。

## 5. GitHub Actions 正式版簽名與發版程序

- [ ] `export_presets.cfg` 已遞增 Android `version/code`（目前為 `8`）與 `version/name`（`0.4.6`），避免手機覆蓋安裝失敗。
- [ ] 確認 `.gitignore` 嚴格排除 `*.keystore`、`*.jks`、`.env` 與 `build/`，倉庫中零明文憑證。
- [ ] 若要產出正式簽名 Release APK，於 GitHub 倉庫 **Settings -> Secrets and variables -> Actions** 填入：
  - `ANDROID_KEYSTORE_BASE64`（本地執行 `base64 release.keystore -w 0` 產生）
  - `ANDROID_KEY_ALIAS`
  - `ANDROID_KEY_PASSWORD`
  - （無填寫時 workflow 會自動退回產出測試用 Debug APK，便於隨時側載驗證）
- [ ] 推送 `v0.4.6` 標籤觸發自動建立 **GitHub Release**，並實機抽測下載之 `.exe` 與 `.apk` 開機進城、打怪、養成與重開讀檔全流程。
