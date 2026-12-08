class_name SimRng
extends RefCounted
## Générateur pseudo-aléatoire déterministe (xorshift32).
##
## Toutes les opérations restent dans [0, 2^32) : aucun dépassement d'entier 64 bits,
## donc résultat identique sur toute plateforme et reproductible en Python (tools/simlib.py).
## Seul générateur autorisé dans sim/ : il est passé explicitement, jamais global.

const MASK := 0xFFFFFFFF
const DEFAULT_STATE := 0x9E3779B9

var state: int


func _init(seed_value: int = 1) -> void:
	state = seed_value & MASK
	if state == 0:
		state = DEFAULT_STATE


func next_u32() -> int:
	var x := state
	x ^= (x << 13) & MASK
	x ^= x >> 17
	x ^= (x << 5) & MASK
	state = x & MASK
	return state


## Flottant dans [0, 1).
func randf() -> float:
	return float(next_u32()) / 4294967296.0


## Entier dans [0, n).
func randi_range_excl(n: int) -> int:
	assert(n > 0)
	return next_u32() % n
