extends RefCounted

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var initial_seed: int = 1


func _init(seed_value: int = 1) -> void:
	reseed(seed_value)


func reseed(seed_value: int) -> void:
	initial_seed = seed_value
	_rng.seed = seed_value


func randf_unit() -> float:
	return _rng.randf()


func randf_between(min_val: float, max_val: float) -> float:
	return _rng.randf_range(min_val, max_val)


func randi_between(min_val: int, max_val: int) -> int:
	if max_val <= min_val:
		return min_val
	return _rng.randi_range(min_val, max_val)


func pick_weighted_index(weights: Array) -> int:
	var total: int = 0
	for w in weights:
		total += maxi(0, int(w))
	if total <= 0:
		return 0
	var roll: int = _rng.randi_range(1, total)
	var acc: int = 0
	for i in range(weights.size()):
		acc += maxi(0, int(weights[i]))
		if roll <= acc:
			return i
	return weights.size() - 1
