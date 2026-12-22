# Cross-Platform Turn-Based RPG — Godot 4 M4 Beta HD 國漫美術版 (v0.10.0)

本專案為 PC（Windows）與手機（Android）跨平台 5v5 2.5D 回合制 RPG 的 **M4 Beta 拋光完整版（v0.10.0）**，整合三層解耦核心引擎、召喚獸養成（洗煉／打書／合寵）、主角 5 屬性加點與 6 部位裝備打造、三張 2.5D 國風地圖與主線／日常任務、多難度 Boss 關卡、2.5D 技能粒子特效與 Hit-Stop、行動條順序預覽及戰鬥道具系統。

## M4 Beta 新增拋光項目

- **2.5D 技能特效粒子池 (`src/presentation/components/vfx_pool.gd`)**：18 槽預分配物件池（零執行期 GC），支援 `slash / crit / magic / heal / seal / item / buff` 七種視覺特效。
- **Hit-Stop 打擊停頓與轉場淡入淡出**：`CharacterRig.apply_hit_stop()` 於物理與暴擊命中瞬間凍結演出並搭配舞台微震（隨 1x/2x/3x 倍速縮放且確保不卡死）；進出戰鬥具備平滑轉場遮罩。
- **行動條／出手順序預覽**：戰鬥頂部即時顯示本回合 10 名單位的確定性出手順序、陣營標記（`[我]` / `[敵]` / `[王]`）、速度值與當前行動高亮。
- **戰鬥中道具系統（金創藥／歸元丹）**：戰鬥指令列新增「道具」選擇器，恢復 `max(350, 30% HP)` 或 `max(180, 35% MP)`，**不受封印阻擋**作為戰術反制手段，戰後精準扣減存檔庫存並原子存檔。
- **200 場全難度壓測與六階段 CI**：GitHub Actions 依序跑完 `run_m1` -> `run_m2` -> `run_m2b` -> `run_m3` -> `run_m3b` -> `run_m4`（含 4 關卡 × 50 場 = 200 場壓測），並支援**自動偵測 GitHub Secrets 切換 Android Release 正式簽名或 Debug 測試包**。
- **發版驗收文件**：詳見根目錄 `RELEASE_CHECKLIST.md`。

## 雲端打包與發版步驟（v0.10.0）

1. 解壓 `turn_based_rpg_m10a_godot4.zip`，將 `turn_based_rpg_m10a/` 內的**全部檔案（含 `.github/workflows/build.yml` 與 `.gitignore`）**覆蓋推送至 GitHub 倉庫 `main` 分支。
2. 進入 **Actions** 分頁，等待 14 套無頭測試（含 200 場壓測）與 Windows `.exe` / Android `.apk`（`version/code=15`）全綠完成。
3. 至頁面底部 **Artifacts** 下載安裝檔，或推送 `v0.10.0` 標籤自動發布至 **Releases**。

## HD 國漫美術升級與 Google Flow 工作流 (v0.10.0)

- 全專案 4 張 2.5D 場景底圖（`1920x1080`）與 20 名角色／召喚獸／NPC／敵軍／Boss（32 條 `1024x256` 4 幀橫向精靈條）已全面替換為統一國漫仙俠畫風，並完成 Bottom-Center 腳底錨點與全右向朝向校正。
- 專案內建 `tools/flow_keyframes/` 綠幕關鍵幀、`tools/google_flow_prompts.md` 與 `tools/process_assets.py`（已於 `export_presets.cfg` 排除，不佔用安裝包體積），可隨時透過 Google Flow (Veo 3.1) 進一步升級手繪級攻擊／施法幀動畫。

## M4b 國漫仙俠「鎏金墨玉」UI 主題皮膚 (v0.10.0)

- 新增 15 張古風 9-Slice UI 貼圖（`assets/art/ui/`）與統一主題建構器 `src/presentation/ui/xianxia_theme.gd`。
- 涵蓋墨玉鎏金雙邊框面板、按鈕四態（預設／懸停／按下／禁用）與三套語意變體（`PrimaryGoldButton`、`JadeActionButton`、`CrimsonDangerButton`）、古風卷軸對話彈窗（`ScrollModalPanel`）、行動條五色古風令牌（`TurnOrderBadge*`），以及 `CharacterRig` 鎏金外框高光血條／法力條。
- 新增 `tests/run_m4b_tests.gd` 納入 CI，全專案 14 套無頭測試全綠通過後自動打包 `.exe` 與 `.apk`。

## M5 玩法擴充：經典 5v5 陣法相剋與大雁塔無盡爬塔 (v0.10.0)

- **5v5 陣法相剋系統 (`assets/data/formations.json` & `src/core/formation_system.gd`)**：實作普通陣、天覆陣、鳥翔陣、龍飛陣、地載陣五套經典陣法與獨立 5 站位加成，採對稱閉環大克（天 > 地 > 龍 > 鳥 > 天，傷害 +10% / 被克 -10%）與小克普通陣（+/-5%）。
- **大雁塔多層／無盡試煉 (`assets/data/tower.json` & `src/core/tower_system.gd`)**：1~10 層命名鎮塔關卡、11+ 層無盡模式，每 5 層首領鎮守（15+ 層首領封印免疫），每層輪換敵方陣法考驗克制布陣，附首通里程碑領獎與每日一鍵掃蕩。
- **存檔遷移 (`schema_version = 6`)**：支援 `v1 -> v6` 全鏈路無損自動遷移，新增 `tests/run_m5_tests.gd` 納入 CI，全專案 14 套無頭測試全綠通過後自動打包 `.exe` 與 `.apk`。

## M6b 長線養成與經濟回收：寶石合成鑲嵌與門派修煉 (v0.10.0)

- **6 部位寶石合成與鑲嵌 (`assets/data/gems.json` & `src/core/gem_system.gd`)**：紅瑪瑙、舍利子、月亮石、黑寶石、光芒石 5 種寶石，1~7 級二合一 100% 合成；依裝備等級段限制最高鑲嵌級數（Lv30 限 3 級 / Lv50 限 5 級 / Lv70 限 7 級），支援自由卸下與防誤分解保護。
- **四項全隊門派修煉 (`assets/data/cultivation.json` & `src/core/cultivation_system.gd`)**：攻法／物防／法防／抗封修煉（上限 10 級，單項滿級消耗 19,750 銀兩，四項合計 79,000 銀兩），以獨立乘區與抗封數值直接套用於 5v5 實戰。
- **存檔遷移 (`schema_version = 7`) 與 9 階段 CI**：支援 `v1 -> v7` 全鏈路無損遷移，新增 `tests/run_m6b_tests.gd` 納入 CI，全專案 14 套無頭測試全綠後自動打包 `.exe` 與 `.apk`。

## M6a 戰鬥策略擴充：憤怒特技與 6 選 4 自由編隊 (v0.10.0)

- **戰鬥憤怒值（SP 0–150）與經典特技**：受擊按損失氣血比例回復憤怒（單次 6–45 SP）；腰帶藍字「憤怒護心」降低 20% 特技消耗；新增【破血狂攻】（80 SP 單體 2 連斬無虛弱）、【羅漢金鐘】（150 SP 全隊 3 回合法傷減半）、【晶清訣】（150 SP 全隊淨化異常並回血 15%）。
- **2 名新門派夥伴與 6 選 4 自由編隊 (`src/core/party_system.gd`)**：新增狂獅嶺【狂獅戰將】（鷹擊長空／狂獅怒吼）與幽冥府【幽冥判官】（六道輪迴破甲／屍腐毒陰群療），配備高清國漫 4 幀精靈條，可於角色介面自由切換出戰名單與 1 號位隊長。
- **存檔遷移 (`schema_version = 8`) 與 10 階段 CI**：支援 `v1 -> v8` 全鏈路無損遷移，新增 `tests/run_m6a_tests.gd` 納入 CI，全專案 14 套無頭測試全綠通過後自動打包 `.exe` 與 `.apk`。

## M8 終局玩法：多波次劇情副本、十二地煞星與永久稱號成就 (v0.10.0)

- **多波次連戰劇情副本 (`assets/data/dungeons.json` & `src/core/dungeon_system.gd`)**：新增【五莊觀·人參果劫】與【白骨洞·三打白骨精】3 波連戰副本，戰間保留氣血／法力／憤怒不自動回滿，考驗藥品與特技續航。
- **十二地煞星挑戰**：1 星（Lv.35）至 12 星（Lv.75）遞增星君挑戰，6 星起封印免疫，每星君附專屬陣法與一次性高階首通獎勵。
- **全圖鑑與稱號成就系統 (`assets/data/achievements.json` & `src/core/achievement_system.gd`)**：解鎖稱號即時提供永久全隊微幅加成（氣血、雙攻、雙防、速度、暴擊）並接入實戰結算。
- **存檔遷移 (`schema_version = 10`) 與 12 階段 CI**：支援 `v1 -> v10` 全鏈路無損遷移，全專案 14 套無頭測試全綠通過後自動打包 `.exe` 與 `.apk`。

## M9 夢幻三界擴充：10 張經典 2.5D 大地圖與 12 種經典召喚獸 (v0.10.0)

- **10 張連通 2.5D 高清地圖**：新增建鄴城（Lv.10）、傲來國（Lv.25）、花果山（Lv.45）、天宮（Lv.65）四張《夢幻西遊》經典場景，對應 4 座秘寶寶箱與 3 大區域首領（傲來海盜、齊天妖王幻影、二郎神楊戩幻影）。
- **12 種經典召喚獸陣容**：新增海毛蟲、芙蓉仙子、吸血鬼、大力金剛（力劈華山）、持國巡守（須彌仙音）、超級泡泡（洞察先機）6 隻高清 4 幀精靈條與專屬綁定神技。
- **13 階段 CI 無頭測試**：新增 `tests/run_m9_tests.gd` 納入 GitHub Actions，全部 14 套無頭測試全綠通過後自動打包 Windows `.exe` 與 Android `.apk`（`version/code = 14`）。

## M10a 超大無縫滾動地圖引擎、Tab 小地圖 A* 尋路與野外暗雷 (v0.10.0)

- **4 倍面積分塊地圖 (`3840×2160`)**：長安城與江南野外升級為 `2×2` 分塊拼接（單塊嚴格 `1920×1080 <= 2048` 保護手機顯存），搭配 `Camera2D` 平滑跟隨與即時座標顯示 `[X, Y]`。
- **經典 `Tab` 小地圖與純邏輯 8 方向 A* 尋路 (`src/core/pathfinding_system.gd`)**：按 `Tab` 或點按鈕開啟小地圖，點擊任意位置即自動計算繞障路徑跨屏奔跑。
- **野外暗雷遇敵與攝妖香 (`src/core/encounter_step_system.gd`)**：野外移動累計步數觸發暗雷，點燃「攝妖香」可在 300 步內免疫低等暗雷。
- **存檔遷移 (`schema_version = 11`) 與 14 階段 CI**：支援 `v1 -> v11` 無損遷移，全部 14 套無頭測試全綠通過後自動打包 `.exe` 與 `.apk`（`version/code = 15`）。
