# Cross-Platform Turn-Based RPG — Godot 4 M2b 2.5D 視聽垂直切片 (v0.2.5)

本專案為 PC（Windows）與手機（Android）跨平台 5v5 回合制 RPG 的 **M2b 完整垂直切片**，在 M1（核心戰鬥/存檔）與 M2（召喚獸洗煉/打書/合寵）的基礎上，全面升級為 **2.5D 國風場景 + 可行走遮罩 + `CharacterRig` 10 態幀動畫狀態機 + 斜 45 度 5v5 戰鬥演出 + 飄字物件池 + 跨平台音效管線**。

## M2b 新增核心模組

- **2.5D 場景與可行走遮罩**：`assets/art/maps/map_changan_outskirts_bg.png` + `_mask.png` 與 `map_battle_arena_bg.png`，搭配 `AssetLoader.is_world_point_walkable()` 實作軸向分離平滑滑牆避障（荷塘、涼亭、石柱皆有真實碰撞與 `Y-Sort` 遮擋）。
- **`CharacterRig` 幀動畫狀態機 (`src/presentation/components/character_rig.gd`)**：統一 **Bottom-Center（腳底中心）錨點**，支援 `Idle / Move / BattleIdle / DashForward / Attack / Cast / Hit / Defend / Die / Victory` 10 態與 `on_hit_point` / `on_action_complete` 關鍵幀事件，隨 1x/2x/3x 倍速縮放。
- **斜 45 度 5v5 戰鬥演出與 `FloatingTextPool`**：物理技能自動突進斬擊並於 `on_hit_point` 觸發受擊、鏡頭微震、音效與 24 槽預分配飄字物件池（零執行期 GC 分配）。
- **跨平台音效管線 (`src/adapters/audio_player.gd`)**：1 軌無縫循環 BGM（優先載入 `.ogg`，自動降級 `.wav`）+ 8 軌 SFX 物件池；本機音量與靜音設定獨立儲存於 `user://settings.cfg`，與遊戲存檔 `save_01.dat` 完全分離。
- **換圖不改代碼規範**：日後只需依全小寫 `snake_case` 覆蓋 `assets/art/maps/`、`assets/art/characters/char_<id>_<state>.png`、`assets/art/pets/pet_<id>_<state>.png` 或放入 `.ogg` 音樂至 `assets/audio/bgm/` 即可直接替換為正式美術與音樂。
- **三階段 CI 無頭測試**：GitHub Actions 依序執行 `run_m1_tests.gd` -> `run_m2_tests.gd` -> `run_m2b_tests.gd` 全綠後自動打包 Windows `.exe` 與 Android `.apk`（`version/code=3`）。

## 4 步取得 Windows `.exe` 與 Android `.apk`

1. 解壓 `turn_based_rpg_m2b_godot4.zip`，將 `turn_based_rpg_m2b/` 內的**全部檔案（含 `.github/workflows/build.yml` 與 `.gitignore`）**覆蓋推送到倉庫 `main` 分支。
2. 進入 GitHub 倉庫 **Actions** 分頁，等待 `Headless Core Verification`（M1 + M2 + M2b 測試全綠）-> `Windows (.exe)` 與 `Android Debug (.apk)` 建置完成。
3. 至該次執行頁面底部的 **Artifacts** 下載 `windows-exe` 與 `android-apk`；推送 `v0.2.5` 標籤時會自動發布至 **Releases**。
