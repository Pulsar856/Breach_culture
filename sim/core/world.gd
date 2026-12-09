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
const TransportSystem := preload("res://sim/systems/transport.gd")

const SAVE_VERSION := 3
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var data: GameData
var rng: SimRng
var seed_value: int
var building_id: String
var rooms: Array = []              # [{id, offset: Vector2i, floor, size: Vector2i}]
var room_of: PackedInt32Array      # idx -> index de salle (-1 : vide)
var links: Dictionary = {}         # idx -> [Vector2i] (gaines)
var dist_map: PackedInt32Array     # distance de chemin au noyau (-1 : inatteignable)
var tick: int = 0
var dt: float

# Grille (index = y * width + x)
var width: int
var height: int
var terrain: PackedStringArray
var level: PackedInt32Array
var revealed: PackedByteArray
var network: PackedByteArray
var thickness: PackedFloat64Array   # épaisseur des cordons (cases du réseau)
var invested: PackedFloat64Array    # énergie investie par case (base du remboursement)
var buffers: Dictionary = {}        # idx -> {resource: quantité en transit}
var last_flux: Dictionary = {}      # idx -> flux du dernier cycle de transport (/s)
# Dérivés (recalculés) : arbre de routage vers le noyau
var parent: PackedInt32Array
var depth: PackedInt32Array
var route_order: Array = []
var tree_dirty := true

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


static func create(game_data: GameData, building: String, seed_in: int) -> SimWorld:
	assert(game_data.is_valid(), "données invalides : %s" % "\n".join(game_data.errors))
	var w := SimWorld.new()
	w.data = game_data
	w.seed_value = seed_in
	w.rng = SimRng.new(seed_in)
	w.building_id = building
	w.dt = 1.0 / float(game_data.bal("tick_rate"))
	w._build(game_data.buildings[building])
	w.energy = float(game_data.bal("energy.start"))
	for r in game_data.resources:
		w.stocks[r] = 0.0
	return w


## Assemble les salles du bâtiment dans une grille unique (coordonnées globales = décalage
## de la salle + coordonnées locales). Les cases hors salle sont du « vide » infranchissable.
## Les gaines sont des liens explicites entre deux cases, en plus du 4-voisinage.
func _build(b: Dictionary) -> void:
	width = 0
	height = 0
	for entry in b.rooms:
		var room: Dictionary = data.rooms[entry.room]
		width = maxi(width, int(entry.offset[0]) + room.tiles[0].length())
		height = maxi(height, int(entry.offset[1]) + room.tiles.size())
	var n := width * height
	terrain.resize(n)
	terrain.fill("void")
	level.resize(n)
	level.fill(0)
	room_of.resize(n)
	room_of.fill(-1)
	revealed.resize(n)
	revealed.fill(0)
	network.resize(n)
	network.fill(0)
	thickness.resize(n)
	thickness.fill(0.0)
	invested.resize(n)
	invested.fill(0.0)
	rooms = []
	for entry in b.rooms:
		var room: Dictionary = data.rooms[entry.room]
		var off := Vector2i(int(entry.offset[0]), int(entry.offset[1]))
		rooms.append({"id": entry.room, "offset": off, "floor": int(entry.get("floor", 0)),
			"size": Vector2i(room.tiles[0].length(), room.tiles.size())})
		for y in room.tiles.size():
			for x in room.tiles[0].length():
				var i: int = (y + off.y) * width + (x + off.x)
				terrain[i] = room.legend[room.tiles[y][x]]
				level[i] = int(room.levels[y][x])
				room_of[i] = rooms.size() - 1
	links = {}
	for l in b.get("links", []):
		var ca := room_cell(l.a.room, l.a.cell)
		var cb := room_cell(l.b.room, l.b.cell)
		links[idx(ca)] = links.get(idx(ca), []) + [cb]
		links[idx(cb)] = links.get(idx(cb), []) + [ca]
	var core_room: Dictionary = data.rooms[b.core_room]
	core = room_cell(b.core_room, core_room.core)
	_compute_distances()
	pseudopod = core
	colonize(core)
	reveal(core, int(data.bal("network.initial_reveal_radius")))


## Case globale d'une case locale de salle.
func room_cell(room_id: String, local: Array) -> Vector2i:
	for r in rooms:
		if r.id == room_id:
			return r.offset + Vector2i(int(local[0]), int(local[1]))
	push_error("salle inconnue : " + room_id)
	return Vector2i(-1, -1)


func room_id_at(c: Vector2i) -> String:
	var r := room_of[idx(c)]
	return rooms[r].id if r >= 0 else ""


func floor_at(c: Vector2i) -> int:
	var r := room_of[idx(c)]
	return rooms[r].floor if r >= 0 else 0


## Voisins : 4-voisinage + gaines. Ordre déterministe (DIRS puis liens).
func neighbors(c: Vector2i) -> Array:
	var out := []
	for d in DIRS:
		out.append(c + d)
	if in_bounds(c):
		for l in links.get(idx(c), []):
			out.append(l)
	return out


func is_link(a: Vector2i, b: Vector2i) -> bool:
	return in_bounds(a) and b in links.get(idx(a), [])


## Distance de chemin au noyau (BFS sur les cases franchissables, gaines comprises) :
## base du coût de transport, indépendante des murs entre salles.
func _compute_distances() -> void:
	dist_map.resize(width * height)
	dist_map.fill(-1)
	dist_map[idx(core)] = 0
	var q := [core]
	var head := 0
	while head < q.size():
		var c: Vector2i = q[head]
		head += 1
		for nb in neighbors(c):
			if is_passable(nb) and dist_map[idx(nb)] < 0:
				dist_map[idx(nb)] = dist_map[idx(c)] + 1
				q.append(nb)


# --- Boucle --------------------------------------------------------------------

func step() -> void:
	tick += 1
	if pseudopod_cooldown > 0:
		pseudopod_cooldown -= 1
	NetworkSystem.step(self, dt)
	DifferentiationSystem.step(self, dt)
	MetabolismSystem.step(self, dt)
	TransportSystem.step(self, dt)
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
		"retract":
			res = NetworkSystem.retract(self, _cell(cmd))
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


func colonize(c: Vector2i) -> void:
	network[idx(c)] = 1
	thickness[idx(c)] = float(data.bal("transport.thickness_init"))
	tree_dirty = true


## Révèle un losange autour de `center`, limité à sa salle ; une bouche de gaine
## révèle aussi les abords de l'autre extrémité.
func reveal(center: Vector2i, radius: int) -> void:
	var newly := 0
	var room := room_of[idx(center)]
	for y in range(center.y - radius, center.y + radius + 1):
		for x in range(center.x - radius, center.x + radius + 1):
			var c := Vector2i(x, y)
			if in_bounds(c) and room_of[idx(c)] == room and absi(x - center.x) + absi(y - center.y) <= radius and revealed[idx(c)] == 0:
				revealed[idx(c)] = 1
				newly += 1
	for other in links.get(idx(center), []):
		if revealed[idx(other)] == 0:
			revealed[idx(other)] = 1
			newly += 1
	if newly > 0:
		emit("revealed", {"center": center, "radius": radius})


## Statistique d'équilibrage modulée par les mutations.
func stat(path: String) -> float:
	return float(data.bal(path)) * float(stat_mult.get(path, 1.0))


func energy_cap() -> float:
	var cap := stat("energy.cap")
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
		unit_list.append([k, u.strain, u.state, fenc(u.progress)])
	var front_list := []
	for f in front:
		front_list.append([f.cell.x, f.cell.y, fenc(f.paid), fenc(f.cost)])
	return {
		"v": SAVE_VERSION,
		"seed": seed_value,
		"building": building_id,
		"tick": tick,
		"rng": rng.state,
		"energy": fenc(energy),
		"network": Marshalls.raw_to_base64(network),
		"revealed": Marshalls.raw_to_base64(revealed),
		"thickness": Marshalls.raw_to_base64(thickness.to_byte_array()),
		"invested": Marshalls.raw_to_base64(invested.to_byte_array()),
		"parent": Marshalls.raw_to_base64(parent.to_byte_array()),
		"buffers": _sorted_buffers(),
		"last_flux": _sorted_pairs(last_flux),
		"front": front_list,
		"units": unit_list,
		"stocks": _fdict(stocks),
		"seen": seen.keys(),
		"induced": _fdict(induced),
		"pseudopod": [pseudopod.x, pseudopod.y],
		"pseudopod_cooldown": pseudopod_cooldown,
		"mutation_points": mutation_points,
		"mutations": mutations.keys(),
		"objectives_done": objectives_done.keys(),
	}


func _sorted_buffers() -> Array:
	var out := []
	var keys := buffers.keys()
	keys.sort()
	for k in keys:
		out.append([k, _fdict(buffers[k])])
	return out


static func _sorted_pairs(d: Dictionary) -> Array:
	var out := []
	var keys := d.keys()
	keys.sort()
	for k in keys:
		out.append([k, fenc(d[k])])
	return out


static func _fdict(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[k] = fenc(d[k])
	return out


## Flottants sauvegardés bit à bit (hex IEEE 754) : le texte décimal du JSON
## perd parfois le dernier ulp et casse le déterminisme après rechargement.
static func fenc(x: float) -> String:
	return PackedFloat64Array([x]).to_byte_array().hex_encode()


static func fdec(v: Variant) -> float:
	return (str(v)).hex_decode().decode_double(0)


static func from_dict(game_data: GameData, d: Dictionary) -> SimWorld:
	assert(int(d.v) == SAVE_VERSION, "migration de sauvegarde non implémentée")
	var w := SimWorld.create(game_data, str(d.building), int(d.seed))
	w.drain_events()
	w.tick = int(d.tick)
	w.rng.state = int(d.rng)
	w.energy = fdec(d.energy)
	w.network = Marshalls.base64_to_raw(d.network)
	w.revealed = Marshalls.base64_to_raw(d.revealed)
	w.thickness = Marshalls.base64_to_raw(d.thickness).to_float64_array()
	w.invested = Marshalls.base64_to_raw(d.invested).to_float64_array()
	w.buffers = {}
	for b in d.buffers:
		var buf := {}
		for r in b[1]:
			buf[r] = fdec(b[1][r])
		w.buffers[int(b[0])] = buf
	w.last_flux = {}
	for f in d.last_flux:
		w.last_flux[int(f[0])] = fdec(f[1])
	TransportSystem.rebuild_tree(w)
	var saved_parent := Marshalls.base64_to_raw(d.parent).to_int32_array()
	if saved_parent.size() == w.parent.size():
		w.parent = saved_parent
	w.front = []
	for f in d.front:
		w.front.append({"cell": Vector2i(int(f[0]), int(f[1])), "paid": fdec(f[2]), "cost": fdec(f[3])})
	for u in d.units:
		w.units[int(u[0])] = {"strain": str(u[1]), "state": str(u[2]), "progress": fdec(u[3])}
	for r in d.stocks:
		w.stocks[r] = fdec(d.stocks[r])
	for r in d.seen:
		w.seen[r] = true
	for p in d.induced:
		w.induced[p] = fdec(d.induced[p])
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
