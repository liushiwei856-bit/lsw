# Cross-Platform Turn-Based RPG — Godot 4 M4 Beta (v0.4.0)

本專案為 PC（Windows）與手機（Android）跨平台 5v5 2.5D 回合制 RPG 的 **M4 Beta 拋光完整版（v0.4.0）**，整合三層解耦核心引擎、召喚獸養成（洗煉／打書／合寵）、主角 5 屬性加點與 6 部位裝備打造、三張 2.5D 國風地圖與主線／日常任務、多難度 Boss 關卡、2.5D 技能粒子特效與 Hit-Stop、行動條順序預覽及戰鬥道具系統。

## M4 Beta 新增拋光項目

- **2.5D 技能特效粒子池 (`src/presentation/components/vfx_pool.gd`)**：18 槽預分配物件池（零執行期 GC），支援 `slash / crit / magic / heal / seal / item / buff` 七種視覺特效。
- **Hit-Stop 打擊停頓與轉場淡入淡出**：`CharacterRig.apply_hit_stop()` 於物理與暴擊命中瞬間凍結演出並搭配舞台微震（隨 1x/2x/3x 倍速縮放且確保不卡死）；進出戰鬥具備平滑轉場遮罩。
- **行動條／出手順序預覽**：戰鬥頂部即時顯示本回合 10 名單位的確定性出手順序、陣營標記（`[我]` / `[敵]` / `[王]`）、速度值與當前行動高亮。
- **戰鬥中道具系統（金創藥／歸元丹）**：戰鬥指令列新增「道具」選擇器，恢復 `max(350, 30% HP)` 或 `max(180, 35% MP)`，**不受封印阻擋**作為戰術反制手段，戰後精準扣減存檔庫存並原子存檔。
- **200 場全難度壓測與六階段 CI**：GitHub Actions 依序跑完 `run_m1` -> `run_m2` -> `run_m2b` -> `run_m3` -> `run_m3b` -> `run_m4`（含 4 關卡 × 50 場 = 200 場壓測），並支援**自動偵測 GitHub Secrets 切換 Android Release 正式簽名或 Debug 測試包**。
- **發版驗收文件**：詳見根目錄 `RELEASE_CHECKLIST.md`。

## 雲端打包與發版步驟（v0.4.0）

1. 解壓 `turn_based_rpg_m4_godot4.zip`，將 `turn_based_rpg_m4/` 內的**全部檔案（含 `.github/workflows/build.yml` 與 `.gitignore`）**覆蓋推送至 GitHub 倉庫 `main` 分支。
2. 進入 **Actions** 分頁，等待 6 套無頭測試（含 200 場壓測）與 Windows `.exe` / Android `.apk`（`version/code=6`）全綠完成。
3. 至頁面底部 **Artifacts** 下載安裝檔，或推送 `v0.4.0` 標籤自動發布至 **Releases**。
