# Google Flow (Veo 3.1 Frames) 高階手繪動作升級指南

本資料夾已預先備妥 4 位核心單位的 `1024x1024` 純綠幕（`#00FF00`）關鍵幀（位於 `tools/flow_keyframes/`），且 `export_presets.cfg` 已排除 `tools/*`，不會增加 `.exe` 與 `.apk` 包體。

## 3 步升級真手繪級幀動畫

1. 打開 **Google Flow**，切換至 **Video -> Frames (Veo 3.1 Fast)**。
2. 將下方對應的綠幕關鍵幀拖入 `+ Add start frame`（循環待機動作請同時拖入 `+ Add end frame`），貼上對應提示詞生成 4 秒短片並下載 MP4。
3. 在專案根目錄執行（需安裝 `pip install pillow opencv-python numpy`）：
   ```bash
   python tools/process_assets.py flow2strip <下載的影片.mp4> <目標精靈條路徑>
   ```

## 精選動作提示詞對照表

| 綠幕素材 | 目標覆蓋路徑 | Google Flow 提示詞（直接複製） |
| :--- | :--- | :--- |
| `hero_blade_green.png` | `assets/art/characters/char_hero_blade_attack.png` | `Static locked camera, solid bright green chroma key background #00FF00, the crimson-robed Chinese swordsman performs one crisp diagonal forward sword slash with golden sword aura trail and billowing robe, feet grounded, crisp 2D Guoman anime game sprite animation, no camera movement, no text.` |
| `hero_mage_green.png` | `assets/art/characters/char_hero_mage_cast.png` | `Static locked camera, solid bright green chroma key background #00FF00, the azure Dragon Prince mage raises his dragon staff as the glowing cyan water orb flares with swirling lightning-water runes, flowing sleeves, crisp 2D Guoman anime game sprite animation, no camera movement, no text.` |
| `boss_nether_lord_green.png` | `assets/art/characters/char_boss_nether_lord_cast.png` | `Static locked camera, solid bright green chroma key background #00FF00, the Nether Demon Lord raises his fiery clawed hand as his golden-crimson flame halo surges brightly with dark embers, ominous stance, crisp 2D Guoman anime game sprite animation, no camera movement, no text.` |
| `pet_flame_beast_green.png` | `assets/art/pets/pet_flame_beast_attack.png` | `Static locked camera, solid bright green chroma key background #00FF00, the crimson flame spirit beast lunges forward with a fierce fiery claw swipe and flaring golden flame tail, crisp 2D Guoman anime game sprite animation, no camera movement, no text.` |
