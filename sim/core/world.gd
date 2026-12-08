class_name SimWorld
extends RefCounted
## État complet d'une partie + boucle à pas fixe. Aucune dépendance au rendu.
##
## Contrat :
##  - l'état n'évolue que par step() et apply_command() ;
##  - même graine + même journal de commandes => même state_hash() ;
##  - la vue lit l'état et consomme les événements (drain_events()), elle n'écrit jamais.

const NetworkSystem := preload("res://sim/systems/network.gd")
const DifferentiationSystem := preload("res://sim/systems/differentiation.gd")
const MetabolismSystem := preload("res://sim/systems/metabolism.gd")
const ExplorationSystem := preload("res://sim/systems/exploration.gd")
const ObjectivesSystem := preload("res://sim/systems/objectives.gd")
const MutationsSystem := preload("res://sim/systems/mutations.gd")

const SAVE_VERSION := 1
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var data: GameData
var rng: SimRng
var seed_value: int
var room_id: String
var tick: int = 0
var dt: float

# Grille (index = y * width + x)
var width: int
var height: int
var terrain: PackedStringArray
var level: PackedInt32Array
var revealed: PackedByteArray
var network: PackedByteArray

# Organisme
var core: Vector2i
var energy: float
var front: Array = []          # [{cell: Vector2i, paid: float, cost: float}] dans l'ordre de commande
var units: Dictionary = {}     # idx -> {strain, state: "differentiating"|"active", progress}
var stocks: Dictionary = {}    # resource -> float
var seen: Dictionary = {}      # resource -> true (exposition, pour l'induction)
var induced: Dictionary = {}   # pathway -> progress [0,1]
var pseudopod: Vector2i
var pseudopod_cooldown: int = 0

# Progression
var mutation_points: int = 0
var mutations: Dictionary = {}     # id -> true
var unlocked_strains: Dictionary = {}
var stat_mult: Dictionary = {}     # "network.throughput_per_s" -> facteur
var range_shift: Dictionary = {}   # axe -> décalage
var objectives_done: Dictionary = {}

var _events: Array = []
var command_log: Array = []        # [[tick, cmd], ...] pour le replay


static func create(game_data: GameData, room: String, seed_in: int) -> SimWorld:
	assert(game_data.is_valid(), "données invalides : %s" % "\n".join(game_data.errors))
	var w := SimWorld.new()
	w.data = game_data
	w.seed_value = seed_in
	w.rng = SimRng.new(seed_in)
	w.room_id = room
	w.dt = 1.0 / float(game_data.bal("tick_rate"))
	w._build_room(game_data.rooms[room])
	w.energy = float(game_data.bal("energy.start"))
	for r in game_data.resources:
		w.stocks[r] = 0.0
	return w


func _build_room(room: Dictionary) -> void:
	var tiles: Array = room.tiles
	var levels: Array = room.levels
	height = tiles.size()
	width = tiles[0].length()
	var n := width * height
	terrain.resize(n)
	level.resize(n)
	revealed.resize(n)
	network.resize(n)
	revealed.fill(0)
	network.fill(0)
	for y in height:
		for x in width:
			var i := y * width + x
			terrain[i] = room.legend[tiles[y][x]]
			level[i] = int(levels[y][x])
	core = Vector2i(int(room.core[0]), int(room.core[1]))
	pseudopod = core
	network[idx(core)] = 1
	reveal(core, int(data.bal("network.initial_reveal_radius")))


# --- Boucle --------------------------------------------------------------------

func step() -> void:
	tick += 1
	if pseudopod_cooldown > 0:
		pseudopod_cooldown -= 1
	NetworkSystem.step(self, dt)
	DifferentiationSystem.step(self, dt)
	MetabolismSystem.step(self, dt)
	if tick % int(data.bal("objectives.check_interval_ticks")) == 0:
		ObjectivesSystem.step(self)


func run(ticks: int) -> void:
	for i in ticks:
		step()


## Applique une commande joueur sérialisable. Renvoie {ok: bool, reason: String}.
func apply_command(cmd: Dictionary) -> Dictionary:
	var res: Dictionary
	match cmd.get("type", ""):
		"extend":
			res = NetworkSystem.extend(self, _cell(cmd))
		"pioneer":
			res = DifferentiationSystem.place(self, _cell(cmd), str(cmd.get("strain", "")))
		"pseudopod":
			res = ExplorationSystem.move(self, Vector2i(int(cmd.dir[0]), int(cmd.dir[1])))
		"mutate":
			res = MutationsSystem.apply(self, str(cmd.get("id", "")))
		_:
			res = fail("unknown")
	if res.ok:
		command_log.append([tick, cmd.duplicate(true)])
	return res


func _cell(cmd: Dictionary) -> Vector2i:
	return Vector2i(int(cmd.cell[0]), int(cmd.cell[1]))


static func ok() -> Dictionary:
	return {"ok": true, "reason": ""}


static func fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


# --- Événements ----------------------------------------------------------------

func emit(type: String, payload: Dictionary = {}) -> void:
	var e := payload.duplicate()
	e["type"] = type
	e["tick"] = tick
	_events.append(e)


func drain_events() -> Array:
	var out := _events
	_events = []
	return out


# --- Requêtes ------------------------------------------------------------------

func idx(c: Vector2i) -> int:
	return c.y * width + c.x


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


func terrain_def(c: Vector2i) -> Dictionary:
	return data.terrains[terrain[idx(c)]]


func is_passable(c: Vector2i) -> bool:
	return in_bounds(c) and bool(terrain_def(c).passable)


func is_network(c: Vector2i) -> bool:
	return in_bounds(c) and network[idx(c)] == 1


func is_revealed(c: Vector2i) -> bool:
	return in_bounds(c) and revealed[idx(c)] == 1


func level_at(c: Vector2i) -> int:
	return level[idx(c)]


func reveal(center: Vector2i, radius: int) -> void:
	var newly := 0
	for y in range(center.y - radius, center.y + radius + 1):
		for x in range(center.x - radius, center.x + radius + 1):
			var c := Vector2i(x, y)
			if in_bounds(c) and absi(x - center.x) + absi(y - center.y) <= radius and revealed[idx(c)] == 0:
				revealed[idx(c)] = 1
				newly += 1
	if newly > 0:
		emit("revealed", {"center": center, "radius": radius})


## Statistique d'équilibrage modulée par les mutations.
func stat(path: String) -> float:
	return float(data.bal(path)) * float(stat_mult.get(path, 1.0))


func energy_cap() -> float:
	var cap := float(data.bal("energy.cap"))
	for u in units.values():
		if u.state == "active":
			for t in data.strains[u.strain].get("traits", []):
				if t.id == "energy_cap":
					cap += float(t.amount)
	return cap


func network_size() -> int:
	return network.count(1)


func network_cells() -> Array:
	var out := []
	for i in network.size():
		if network[i] == 1:
			out.append(Vector2i(i % width, i / width))
	return out


func strain_unlocked(strain_id: String) -> bool:
	var s: Dictionary = data.strains[strain_id]
	return not s.has("requires") or unlocked_strains.has(strain_id)


## Facteur de milieu pour une souche sur une case : 1 si toutes les plages sont respectées,
## sinon off_range_factor (« rien ne tue, tout ralentit »).
func env_factor(strain_id: String, c: Vector2i) -> float:
	var env: Dictionary = terrain_def(c).env
	var ranges: Dictionary = data.strains[strain_id].get("env", {})
	for axis in ranges:
		var shift := int(range_shift.get(axis, 0))
		var lo := int(ranges[axis][0]) + shift
		var hi := int(ranges[axis][1]) + shift
		var v := int(env.get(axis, 0))
		if v < lo or v > hi:
			return float(data.bal("environment.off_range_factor"))
	return 1.0


# --- Sauvegarde / empreinte ------------------------------------------------------

func to_dict() -> Dictionary:
	var unit_list := []
	var keys := units.keys()
	keys.sort()
	for k in keys:
		var u: Dictionary = units[k]
		unit_list.append([k, u.strain, u.state, u.progress])
	var front_list := []
	for f in front:
		front_list.append([f.cell.x, f.cell.y, f.paid, f.cost])
	return {
		"v": SAVE_VERSION,
		"seed": seed_value,
		"room": room_id,
		"tick": tick,
		"rng": rng.state,
		"energy": energy,
		"network": Marshalls.raw_to_base64(network),
		"revealed": Marshalls.raw_to_base64(revealed),
		"front": front_list,
		"units": unit_list,
		"stocks": stocks.duplicate(),
		"seen": seen.keys(),
		"induced": induced.duplicate(),
		"pseudopod": [pseudopod.x, pseudopod.y],
		"pseudopod_cooldown": pseudopod_cooldown,
		"mutation_points": mutation_points,
		"mutations": mutations.keys(),
		"objectives_done": objectives_done.keys(),
	}


static func from_dict(game_data: GameData, d: Dictionary) -> SimWorld:
	assert(int(d.v) == SAVE_VERSION, "migration de sauvegarde non implémentée")
	var w := SimWorld.create(game_data, str(d.room), int(d.seed))
	w.drain_events()
	w.tick = int(d.tick)
	w.rng.state = int(d.rng)
	w.energy = float(d.energy)
	w.network = Marshalls.base64_to_raw(d.network)
	w.revealed = Marshalls.base64_to_raw(d.revealed)
	w.front = []
	for f in d.front:
		w.front.append({"cell": Vector2i(int(f[0]), int(f[1])), "paid": float(f[2]), "cost": float(f[3])})
	for u in d.units:
		w.units[int(u[0])] = {"strain": str(u[1]), "state": str(u[2]), "progress": float(u[3])}
	for r in d.stocks:
		w.stocks[r] = float(d.stocks[r])
	for r in d.seen:
		w.seen[r] = true
	for p in d.induced:
		w.induced[p] = float(d.induced[p])
	w.pseudopod = Vector2i(int(d.pseudopod[0]), int(d.pseudopod[1]))
	w.pseudopod_cooldown = int(d.pseudopod_cooldown)
	for m in d.mutations:
		MutationsSystem.apply_effects(w, str(m))
	w.mutation_points = int(d.mutation_points)
	for o in d.objectives_done:
		w.objectives_done[o] = true
	return w


## Empreinte de l'état (tests de non-régression et de déterminisme).
func state_hash() -> String:
	return JSON.stringify(to_dict(), "", true, true).sha256_text()
