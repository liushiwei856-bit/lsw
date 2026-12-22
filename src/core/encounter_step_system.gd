extends RefCounted

# 純邏輯層野外暗雷遇敵與攝妖香系統（零引擎場景節點依賴）
# 累計移動距離換算步數，支援攝妖香免疫低等暗雷與確定性 SeededRng 驗證

const PIXELS_PER_STEP := 48.0
const SAFE_STEPS_MIN := 14
const STEP_TRIGGER_CHANCE := 0.085
const REPEL_INCENSE_STEPS := 300


static func use_repel_incense(save_data: Dictionary) -> Dictionary:
	var inv: Dictionary = save_data.get("inventory", {})
	var cnt: int = int(inv.get("item_repel_incense", 0))
	if cnt < 1:
		return {"ok": false, "error": "背包中沒有攝妖香。"}
	inv["item_repel_incense"] = cnt - 1
	save_data["inventory"] = inv
	var p: Dictionary = save_data.get("player", {})
	p["repel_steps"] = int(p.get("repel_steps", 0)) + REPEL_INCENSE_STEPS
	save_data["player"] = p
	return {"ok": true, "error": "", "repel_steps": int(p["repel_steps"]), "remaining_items": cnt - 1}


static func evaluate_step(step_state: Dictionary, dist_pixels: float, map_cfg: Dictionary, save_data: Dictionary, rng) -> Dictionary:
	if not bool(map_cfg.get("random_encounter_enabled", false)):
		return {"triggered": false, "repelled": false, "encounter_id": ""}

	var accum: float = float(step_state.get("pixel_accum", 0.0)) + maxf(0.0, dist_pixels)
	var steps_gained: int = int(floor(accum / PIXELS_PER_STEP))
	step_state["pixel_accum"] = accum - float(steps_gained) * PIXELS_PER_STEP
	if steps_gained <= 0:
		return {"triggered": false, "repelled": false, "encounter_id": ""}

	var p: Dictionary = save_data.get("player", {})
	var repel_left: int = maxi(0, int(p.get("repel_steps", 0)))
	var player_lv: int = int(p.get("level", 30))
	var map_lv: int = int(map_cfg.get("random_encounter_level", 30))

	if repel_left > 0:
		repel_left = maxi(0, repel_left - steps_gained)
		p["repel_steps"] = repel_left
		save_data["player"] = p
		if player_lv >= map_lv:
			return {"triggered": false, "repelled": true, "encounter_id": ""}

	var since_last: int = int(step_state.get("steps_since_last", 0)) + steps_gained
	step_state["steps_since_last"] = since_last
	if since_last < SAFE_STEPS_MIN:
		return {"triggered": false, "repelled": false, "encounter_id": ""}

	if rng.randf_unit() < STEP_TRIGGER_CHANCE:
		step_state["steps_since_last"] = 0
		return {
			"triggered": true,
			"repelled": false,
			"encounter_id": str(map_cfg.get("random_encounter_id", "enc_wild_patrol"))
		}
	return {"triggered": false, "repelled": false, "encounter_id": ""}
