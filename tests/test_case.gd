class_name TestCase
extends RefCounted
## Base minimale des tests headless (sans dépendance externe type GUT).

var failures: PackedStringArray = []
var _current := ""


func check(cond: bool, msg: String = "") -> void:
	if not cond:
		failures.append("%s: %s" % [_current, msg if msg != "" else "assertion fausse"])


func eq(a: Variant, b: Variant, msg: String = "") -> void:
	if not (typeof(a) == typeof(b) and a == b):
		failures.append("%s: attendu %s, obtenu %s %s" % [_current, var_to_str(b), var_to_str(a), msg])


func near(a: float, b: float, tol: float = 1e-6, msg: String = "") -> void:
	if absf(a - b) > tol:
		failures.append("%s: %f ≠ %f (tol %s) %s" % [_current, a, b, tol, msg])


# --- utilitaires partagés -----------------------------------------------------

static var _data: GameData

static func game_data() -> GameData:
	if _data == null:
		_data = GameData.load_from_dir("res://data")
	return _data


## Raccourci vers balance.json.
static func bal(path: String) -> float:
	return float(game_data().bal(path))


static func new_world(seed_value: int = 42) -> SimWorld:
	return SimWorld.create(game_data(), str(game_data().bal("building")), seed_value)


## Exécute jusqu'à ce que `pred.call(w)` soit vrai ; renvoie le nombre de ticks ou -1.
static func run_until(w: SimWorld, pred: Callable, max_ticks: int) -> int:
	for i in max_ticks + 1:
		if pred.call(w):
			return i
		w.step()
	return -1
