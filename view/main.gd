extends Node3D
## Vue de la tranche verticale : observe la simulation, ne la modifie que par commandes.
##
## Rendu volontairement « blockout » (boîtes + lumières) : il valide la lisibilité de la
## grille, des niveaux et du pseudopode avant la production des assets HD-2D (cf. 04-DA).

const DifferentiationSystem := preload("res://sim/systems/differentiation.gd")
const ObjectivesSystem := preload("res://sim/systems/objectives.gd")
const NetworkSystem := preload("res://sim/systems/network.gd")
const MutationsSystem := preload("res://sim/systems/mutations.gd")

const LEVEL_H := 0.6
const FLOOR_H := 3.0   # écart vertical entre étages (diorama en gradins)
const WALL_H := 1.8
const SPEEDS := [0, 1, 2, 4, 8]
const FOG_COLOR := Color("#0b0f17")

@export var building_id := ""        # vide : balance.json > building
@export var seed_value := 1

var data: GameData
var world: SimWorld
var speed_idx := 1
var _acc := 0.0

var _tile_mats: Dictionary = {}       # terrain -> material
var _fog_mat: StandardMaterial3D
var _tiles: Array = []                # idx -> MeshInstance3D
var _net_nodes: Dictionary = {}       # idx -> MeshInstance3D
var _front_nodes: Dictionary = {}     # idx -> MeshInstance3D
var _unit_nodes: Dictionary = {}      # idx -> MeshInstance3D
var _net_mat: StandardMaterial3D
var _buf_nodes: Dictionary = {}       # idx -> perle de ressource en transit
var _res_mats: Dictionary = {}
var _front_mat: StandardMaterial3D
var _strain_mats: Dictionary = {}

var _camera: Camera3D
var _cam_target := Vector3.ZERO
var _cam_dist := 20.0
var _pseudopod: MeshInstance3D
var _core_node: MeshInstance3D
var _hover_node: MeshInstance3D
var _hover_cell := Vector2i(-1, -1)

var _hud_status: Label
var _hud_objectives: Label
var _hud_hover: Label
var _hud_toast: Label
var _markers: Array = []              # repères de l'objectif en cours
var _marker_obj := ""
var _marker_mat: StandardMaterial3D
var _toast_time := 0.0
var _mut_box: VBoxContainer
var _popup: PopupMenu
var _popup_cell := Vector2i(-1, -1)
var _bot: SimBot                      # mode démo : -- --autoplay
var _shot_path := ""                  # capture : -- --screenshot=out.png --shot-frames=N
var _shot_frames := 0
var _last_growth := Vector3.ZERO      # dernière case colonisée (caméra du mode démo)
var _speed_override := 0.0            # -- --speed=32 (démo accélérée, captures vidéo)


func _ready() -> void:
	data = GameData.load_from_dir("res://data")
	if not data.is_valid():
		push_error("Données invalides :\n" + "\n".join(data.errors))
		get_tree().quit(1)
		return
	if building_id == "":
		building_id = str(data.bal("building"))
	world = SimWorld.create(data, building_id, seed_value)
	_build_environment()
	_build_board()
	_build_actors()
	_build_hud()
	_cam_target = _cell_pos(world.core)
	_last_growth = _cam_target
	_refresh_all()
	var args := OS.get_cmdline_user_args()
	if "--autoplay" in args:
		_bot = SimBot.new(world, load("res://tests/test_integration.gd").PLAN)
		speed_idx = SPEEDS.size() - 1
	for a in args:
		if a.begins_with("--screenshot="):
			_shot_path = a.trim_prefix("--screenshot=")
		elif a.begins_with("--speed="):
			_speed_override = float(a.trim_prefix("--speed="))
		elif a.begins_with("--shot-frames="):
			_shot_frames = int(a.trim_prefix("--shot-frames="))


# --- Boucle ----------------------------------------------------------------------

func _process(delta: float) -> void:
	_poll_pseudopod()
	_acc += delta * (_speed_override if _speed_override > 0.0 and speed_idx > 0 else SPEEDS[speed_idx])
	var steps := 0
	while _acc >= world.dt and steps < 256:
		if _bot != null and _bot.tick():
			pass
		else:
			world.step()
		_acc -= world.dt
		steps += 1
	for e in world.drain_events():
		_on_event(e)
	_refresh_dynamic(delta)
	_update_camera(delta)
	_update_hud(delta)
	if _shot_path != "":
		_shot_frames -= 1
		if _shot_frames <= 0:
			get_viewport().get_texture().get_image().save_png(_shot_path)
			get_tree().quit()


func _on_event(e: Dictionary) -> void:
	match e.type:
		"colonized":
			_last_growth = _cell_pos(e.cell)
		"revealed":
			_refresh_fog()
		"objective_done":
			_toast("Objectif atteint : %s (+%d)" % [data.text("obj." + e.id), e.points])
			_rebuild_mutations()
		"induced":
			_toast("Voie induite : " + data.text(data.pathways[e.pathway].name))
		"differentiated":
			_toast("Différenciation : " + data.text(data.strains[e.strain].name))
		"mutated":
			_rebuild_mutations()
		"retracted":
			_toast("Branche rétractée : +%.1f énergie" % e.refund)


# --- Entrées -----------------------------------------------------------------------

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		_hover_cell = _pick(ev.position)
	elif ev is InputEventMouseButton and ev.pressed:
		match ev.button_index:
			MOUSE_BUTTON_LEFT:
				var c := _pick(ev.position)
				if c.x >= 0:
					var kind := "retract" if ev.shift_pressed else "extend"
					_report(world.apply_command({"type": kind, "cell": [c.x, c.y]}))
			MOUSE_BUTTON_RIGHT:
				_open_pioneer_menu(_pick(ev.position), ev.position)
			MOUSE_BUTTON_WHEEL_UP:
				_cam_dist = maxf(_cam_dist - 1.0, 6.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				_cam_dist = minf(_cam_dist + 1.0, 30.0)
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.keycode:
			KEY_E:
				_report(world.apply_command({"type": "pseudopod", "dir": [0, 0]}))
			KEY_SPACE:
				speed_idx = 1 if speed_idx == 0 else 0
			KEY_KP_ADD, KEY_PLUS, KEY_EQUAL:
				speed_idx = mini(speed_idx + 1, SPEEDS.size() - 1)
			KEY_KP_SUBTRACT, KEY_MINUS:
				speed_idx = maxi(speed_idx - 1, 1)


func _poll_pseudopod() -> void:
	if speed_idx == 0:
		return
	var dir := Vector2i.ZERO
	# Touches physiques : ZQSD en AZERTY = WASD en QWERTY.
	if Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir = Vector2i(0, -1)
	elif Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir = Vector2i(0, 1)
	elif Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir = Vector2i(-1, 0)
	elif Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir = Vector2i(1, 0)
	if dir != Vector2i.ZERO and world.pseudopod_cooldown == 0:
		var r := world.apply_command({"type": "pseudopod", "dir": [dir.x, dir.y]})
		if not r.ok and r.reason != "cooldown":
			_report(r)


func _open_pioneer_menu(c: Vector2i, at: Vector2) -> void:
	if c.x < 0:
		return
	var opts := DifferentiationSystem.options(world, c)
	if opts.is_empty():
		_report(SimWorld.fail("no_substrate"))
		return
	_popup.clear()
	_popup_cell = c
	for i in opts.size():
		var s: String = opts[i]
		var label := "%s  (%d énergie)" % [data.text(data.strains[s].name), int(data.bal("pioneer.cost"))]
		if not world.strain_unlocked(s):
			label += "  — " + data.text("reason.locked")
		_popup.add_item(label, i)
		_popup.set_item_metadata(i, s)
		_popup.set_item_disabled(i, not world.strain_unlocked(s))
	_popup.position = Vector2i(at)
	_popup.popup()


func _on_popup_pressed(id: int) -> void:
	var s: String = _popup.get_item_metadata(_popup.get_item_index(id))
	_report(world.apply_command({"type": "pioneer", "cell": [_popup_cell.x, _popup_cell.y], "strain": s}))


func _report(res: Dictionary) -> void:
	if not res.ok:
		_toast(data.text("reason." + res.reason))


## Lancer de rayon analytique sur les plans de niveau (du plus haut au plus bas).
func _pick(screen: Vector2) -> Vector2i:
	var o := _camera.project_ray_origin(screen)
	var d := _camera.project_ray_normal(screen)
	if absf(d.y) < 1e-4:
		return Vector2i(-1, -1)
	for flr in range(3, -1, -1):
		for lvl in range(3, -1, -1):
			var t := (_top(lvl, flr) - o.y) / d.y
			if t <= 0.0:
				continue
			var p := o + d * t
			var c := Vector2i(roundi(p.x), roundi(p.z))
			if world.in_bounds(c) and world.floor_at(c) == flr and world.level_at(c) == lvl and world.is_passable(c):
				return c
	return Vector2i(-1, -1)


# --- Construction de la scène ----------------------------------------------------

func _top(lvl: int, flr: int = 0) -> float:
	return 0.1 + lvl * LEVEL_H + flr * FLOOR_H


func _cell_pos(c: Vector2i) -> Vector3:
	return Vector3(c.x, _top(world.level_at(c), world.floor_at(c)), c.y)


func _mat(color: Color, emission: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, alpha)
	m.roughness = 0.85
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#141a26")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#6aa8ff")
	env.ambient_light_energy = 0.25
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.1
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.02
	env.volumetric_fog_albedo = Color("#bfe9ff")
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# Rendu dégradé (web / GPU modestes) : pas de brouillard volumétrique ni de DOF ;
		# le glow y surexpose la scène.
		env.glow_enabled = false
		env.volumetric_fog_enabled = false
		env.ambient_light_energy = 0.15
	var we := WorldEnvironment.new()
	we.environment = env
	var attrs := CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = true
	attrs.dof_blur_far_distance = 22.0
	attrs.dof_blur_far_transition = 8.0
	we.camera_attributes = attrs
	add_child(we)

	var moon := DirectionalLight3D.new()
	moon.light_color = Color("#bfe9ff")
	moon.light_energy = 0.25
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-55, -30, 0)
	add_child(moon)

	# Néons froids au-dessus des paillasses : lumières motivées, peu nombreuses.
	for p in [Vector3(5.5, 4.0, 3.5), Vector3(13.5, 4.0, 8.5), Vector3(16.0, 4.5, 3.0)]:
		var neon := OmniLight3D.new()
		neon.position = p
		neon.light_color = Color("#bfe9ff")
		neon.light_energy = 0.7
		neon.omni_range = 7.0
		neon.light_volumetric_fog_energy = 1.5
		add_child(neon)

	_camera = Camera3D.new()
	_camera.fov = 30.0
	add_child(_camera)


func _build_board() -> void:
	for id in data.terrains:
		_tile_mats[id] = _mat(Color(data.terrains[id].color))
	_fog_mat = _mat(FOG_COLOR)
	_tiles.resize(world.width * world.height)
	for y in world.height:
		for x in world.width:
			var c := Vector2i(x, y)
			if data.terrains[world.terrain[world.idx(c)]].get("hidden", false):
				continue
			var mi := MeshInstance3D.new()
			var box := BoxMesh.new()
			var base := world.floor_at(c) * FLOOR_H
			var h := WALL_H if not world.is_passable(c) else _top(world.level_at(c)) 
			box.size = Vector3(0.98, h, 0.98)
			mi.mesh = box
			mi.position = Vector3(x, base + h * 0.5, y)
			add_child(mi)
			_tiles[world.idx(c)] = mi
	# Gaines : un conduit visible entre les deux bouches.
	var done := {}
	for i in world.links:
		for other in world.links[i]:
			var key := "%d-%d" % [mini(i, world.idx(other)), maxi(i, world.idx(other))]
			if done.has(key):
				continue
			done[key] = true
			_add_duct(Vector2i(i % world.width, i / world.width), other)
	for r in world.rooms:
		var rd: Dictionary = data.rooms[r.id]
		if rd.has("light"):
			var lamp := OmniLight3D.new()
			lamp.light_color = Color(rd.light.color)
			lamp.light_energy = float(rd.light.energy)
			lamp.omni_range = float(rd.light.range)
			lamp.light_volumetric_fog_energy = 1.5
			lamp.position = Vector3(r.offset.x + r.size.x * 0.5, r.floor * FLOOR_H + 4.0, r.offset.y + r.size.y * 0.5)
			add_child(lamp)
		for prop in data.rooms[r.id].get("props", []):
			_add_prop(prop, r)


func _add_duct(a: Vector2i, b: Vector2i) -> void:
	var pa := _cell_pos(a)
	var pb := _cell_pos(b)
	# Conduit en tôle au-dessus des murs : montée, deux tronçons horizontaux à angle droit, descente.
	var h := maxf(pa.y, pb.y) + WALL_H
	var pts := [pa, Vector3(pa.x, h, pa.z), Vector3(pa.x, h, pb.z), Vector3(pb.x, h, pb.z), pb]
	var mat := _mat(Color("#5b6470"))
	for k in pts.size() - 1:
		var p0: Vector3 = pts[k]
		var p1: Vector3 = pts[k + 1]
		var length := p0.distance_to(p1)
		if length < 0.01:
			continue
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.45, 0.45, length + 0.45)
		mi.mesh = bm
		mi.material_override = mat
		add_child(mi)
		mi.position = (p0 + p1) * 0.5
		mi.look_at(p1, Vector3.UP if absf((p1 - p0).normalized().y) < 0.99 else Vector3.RIGHT)


func _add_prop(prop: Dictionary, room: Dictionary) -> void:
	var c: Vector2i = room.offset + Vector2i(int(prop.cell[0]), int(prop.cell[1]))
	var mi := MeshInstance3D.new()
	match prop.kind:
		"petri":
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.9
			cyl.bottom_radius = 0.9
			cyl.height = 0.08
			mi.mesh = cyl
			mi.material_override = _mat(Color("#fff3d6"), 0.0, 0.25)
			mi.position = _cell_pos(c) + Vector3(0.5, 0.04, 0.5)
		_:
			var b := BoxMesh.new()
			b.size = Vector3(0.7, 0.05, 0.5)
			mi.mesh = b
			mi.material_override = _mat(Color("#efe6d2"))
			mi.position = _cell_pos(c) + Vector3(0, 0.03, 0)
			mi.rotation_degrees.y = 12.0
	add_child(mi)


func _build_actors() -> void:
	_net_mat = _mat(Color("#ffb35a"), 0.8)
	_front_mat = _mat(Color("#fff3d6"), 0.6, 0.45)
	for s in data.strains:
		_strain_mats[s] = _mat(Color(data.strains[s].visual.color), 1.5)
	for r in data.resources:
		_res_mats[r] = _mat(Color(data.resources[r].color), 2.5)

	_core_node = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.42
	sm.height = 0.5
	_core_node.mesh = sm
	_core_node.material_override = _mat(Color("#f6a4a0"), 2.0)
	_core_node.position = _cell_pos(world.core) + Vector3(0, 0.2, 0)
	var core_light := OmniLight3D.new()
	core_light.light_color = Color("#ffb35a")
	core_light.light_energy = 1.2
	core_light.omni_range = 4.0
	_core_node.add_child(core_light)
	add_child(_core_node)

	_pseudopod = MeshInstance3D.new()
	var ps := SphereMesh.new()
	ps.radius = 0.22
	ps.height = 0.44
	_pseudopod.mesh = ps
	_pseudopod.material_override = _mat(Color("#a8ff6a"), 3.0)
	var pl := OmniLight3D.new()
	pl.light_color = Color("#a8ff6a")
	pl.light_energy = 0.9
	pl.omni_range = 3.0
	_pseudopod.add_child(pl)
	add_child(_pseudopod)

	_hover_node = MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(1.0, 0.02, 1.0)
	_hover_node.mesh = hb
	_hover_node.material_override = _mat(Color("#38f0c0"), 1.0, 0.35)
	add_child(_hover_node)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud_status = _label(layer, Vector2(16, 12), 18)
	_hud_objectives = _label(layer, Vector2(16, 150), 15)
	_hud_objectives.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud_objectives.size.x = 560
	_hud_hover = _label(layer, Vector2(16, 0), 15)
	_hud_hover.anchor_top = 1.0
	_hud_hover.anchor_bottom = 1.0
	_hud_hover.offset_top = -64
	var help := _label(layer, Vector2(16, 0), 13)
	help.anchor_top = 1.0
	help.anchor_bottom = 1.0
	help.offset_top = -28
	help.text = data.text("ui.help")
	_hud_toast = _label(layer, Vector2(0, 16), 20)
	_hud_toast.anchor_left = 0.5
	_hud_toast.anchor_right = 0.5
	_hud_toast.offset_left = -300
	_hud_toast.offset_right = 300
	_hud_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -300
	panel.offset_right = -16
	panel.offset_top = 16
	layer.add_child(panel)
	_mut_box = VBoxContainer.new()
	panel.add_child(_mut_box)
	_rebuild_mutations()

	_popup = PopupMenu.new()
	_popup.id_pressed.connect(_on_popup_pressed)
	layer.add_child(_popup)


func _label(parent: Node, pos: Vector2, size: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_shadow_color", Color.BLACK)
	parent.add_child(l)
	return l


func _rebuild_mutations() -> void:
	for ch in _mut_box.get_children():
		ch.queue_free()
	var title := Label.new()
	title.text = "%s — %s : %d" % [data.text("ui.mutations"), data.text("ui.points"), world.mutation_points]
	_mut_box.add_child(title)
	var branches := []
	for id in data.mutations:
		var br: String = data.mutations[id].get("branch", "")
		if not br in branches:
			branches.append(br)
	for br in branches:
		var head := Label.new()
		head.text = data.text("mut.branch." + br)
		head.add_theme_font_size_override("font_size", 13)
		head.add_theme_color_override("font_color", Color("#9c9c9c"))
		_mut_box.add_child(head)
		for id in data.mutations:
			var m: Dictionary = data.mutations[id]
			if m.get("branch", "") != br:
				continue
			var st := MutationsSystem.status(world, id)
			var why := _mutation_status_text(st)
			var b := Button.new()
			b.text = "%s (%d)" % [data.text(m.name), m.cost]
			b.disabled = st.state != "available"
			b.tooltip_text = "%s\n%s" % [data.text("mut.%s.desc" % id), why]
			b.pressed.connect(func(): _report(world.apply_command({"type": "mutate", "id": id})))
			_mut_box.add_child(b)
			# Raison visible sans survol : prérequis manquant, coût, ou effet si disponible.
			var line := Label.new()
			line.text = why if st.state != "available" else data.text("mut.%s.desc" % id)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.custom_minimum_size.x = 260
			line.add_theme_font_size_override("font_size", 11)
			var col := {"owned": "#7fd6a0", "requires": "#f2a600", "points": "#9c9c9c", "available": "#cfd6dc"}
			line.add_theme_color_override("font_color", Color(col[st.state]))
			_mut_box.add_child(line)


func _mutation_status_text(st: Dictionary) -> String:
	match st.state:
		"owned":
			return data.text("ui.mut.owned")
		"requires":
			var names := PackedStringArray()
			for r in st.missing:
				names.append(data.text(data.mutations[r].name))
			return data.text("ui.mut.requires") % ", ".join(names)
		"points":
			return data.text("ui.mut.cost") % [st.cost, st.points]
	return data.text("ui.mut.available")


# --- Rafraîchissement -------------------------------------------------------------

func _refresh_all() -> void:
	_refresh_fog()


func _refresh_fog() -> void:
	for i in _tiles.size():
		var mi: MeshInstance3D = _tiles[i]
		if mi != null:
			mi.material_override = _tile_mats[world.terrain[i]] if world.revealed[i] == 1 else _fog_mat


func _refresh_dynamic(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	# Réseau colonisé : un nœud par case + un cordon vers son parent (largeur ∝ épaisseur,
	# émission ∝ flux : les cordons qui transportent « s'allument »).
	for i in world.network.size():
		if world.network[i] == 1 and not _net_nodes.has(i):
			_net_nodes[i] = _make_cord(i)
			if _front_nodes.has(i):
				_front_nodes[i].queue_free()
				_front_nodes.erase(i)
	for i in _net_nodes.keys():
		if world.network[i] == 0:
			_net_nodes[i].queue_free()
			_net_nodes.erase(i)
			continue
		_update_cord(i, t)
	# Ressources en transit (une perle par case, couleur de la ressource dominante)
	for i in _buf_nodes.keys():
		if not world.buffers.has(i):
			_buf_nodes[i].queue_free()
			_buf_nodes.erase(i)
	for i in world.buffers:
		var b: Dictionary = world.buffers[i]
		var best := ""
		var amt := 0.0
		var tot := 0.0
		for r in b:
			tot += b[r]
			if b[r] > amt:
				amt = b[r]
				best = r
		if not _buf_nodes.has(i):
			var mi := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.12
			sm.height = 0.24
			mi.mesh = sm
			add_child(mi)
			_buf_nodes[i] = mi
		var bn: MeshInstance3D = _buf_nodes[i]
		bn.material_override = _res_mats[best]
		var c := Vector2i(i % world.width, i / world.width)
		bn.position = _cell_pos(c) + Vector3(0, 0.22 + 0.04 * sin(t * 4.0 + i), 0)
		bn.scale = Vector3.ONE * clampf(0.6 + 0.4 * tot, 0.6, 1.8)
	# Front de croissance (échelle = part payée)
	var live := {}
	for f in world.front:
		var i := world.idx(f.cell)
		live[i] = true
		if not _front_nodes.has(i):
			var mi := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(0.9, 0.08, 0.9)
			mi.mesh = b
			mi.material_override = _front_mat
			mi.position = _cell_pos(f.cell) + Vector3(0, 0.04, 0)
			add_child(mi)
			_front_nodes[i] = mi
		var k := clampf(f.paid / f.cost, 0.05, 1.0)
		_front_nodes[i].scale = Vector3(k, 1.0, k)
	for i in _front_nodes.keys():
		if not live.has(i) and world.network[i] == 0:
			_front_nodes[i].queue_free()
			_front_nodes.erase(i)
	# Unités différenciées
	for i in world.units:
		var u: Dictionary = world.units[i]
		if not _unit_nodes.has(i):
			var mi := MeshInstance3D.new()
			var s := SphereMesh.new()
			s.radius = 0.3
			s.height = 0.45
			mi.mesh = s
			mi.material_override = _strain_mats[u.strain]
			var uc := Vector2i(i % world.width, i / world.width)
			var off := Vector3(0.25, 0.25, 0.25) if uc == world.core else Vector3(0, 0.25, 0)
			mi.position = _cell_pos(uc) + off
			add_child(mi)
			_unit_nodes[i] = mi
		var sc: float = clampf(u.progress, 0.2, 1.0) if u.state == "differentiating" else 1.0 + 0.06 * sin(t * 2.0 + i)
		_unit_nodes[i].scale = Vector3.ONE * sc
	# Noyau qui pulse, pseudopode interpolé
	_core_node.scale = Vector3.ONE * (1.0 + 0.05 * sin(t * 1.3))
	var ptarget := _cell_pos(world.pseudopod) + Vector3(0, 0.3, 0)
	_pseudopod.position = _pseudopod.position.lerp(ptarget, minf(1.0, delta * 14.0))
	# Survol
	_refresh_markers(t)
	_hover_node.visible = _hover_cell.x >= 0
	if _hover_node.visible:
		_hover_node.position = _cell_pos(_hover_cell) + Vector3(0, 0.02, 0)


func _make_cord(i: int) -> Node3D:
	var root := Node3D.new()
	var c := Vector2i(i % world.width, i / world.width)
	root.position = _cell_pos(c)
	var mat := _net_mat.duplicate() as StandardMaterial3D
	var blob := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.22
	bm.bottom_radius = 0.28
	bm.height = 0.1
	blob.mesh = bm
	blob.material_override = mat
	blob.position.y = 0.05
	root.add_child(blob)
	var seg := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(1, 0.08, 1)
	seg.mesh = sb
	seg.material_override = mat
	seg.name = "Seg"
	root.add_child(seg)
	root.set_meta("mat", mat)
	add_child(root)
	return root


func _update_cord(i: int, t: float) -> void:
	var root: Node3D = _net_nodes[i]
	var seg: MeshInstance3D = root.get_node("Seg")
	var p: int = world.parent[i] if i < world.parent.size() else -1
	var d: float = world.thickness[i]
	var mat: StandardMaterial3D = root.get_meta("mat")
	var flux := float(world.last_flux.get(i, 0.0))
	mat.emission_energy_multiplier = 0.4 + 2.5 * clampf(flux, 0.0, 1.0) * (0.6 + 0.4 * sin(t * 6.0 - i * 0.7))
	if p < 0 or world.links.get(i, []).has(Vector2i(p % world.width, p / world.width)):
		seg.visible = false  # racine, ou passage par une gaine (le conduit est déjà dessiné)
		return
	seg.visible = true
	var pc := Vector2i(p % world.width, p / world.width)
	var a := Vector3(0, 0.05, 0)
	var b := _cell_pos(pc) - root.position + Vector3(0, 0.05, 0)
	var mid := (a + b) * 0.5
	var len := a.distance_to(b)
	var w := 0.1 + 0.12 * d
	seg.position = mid
	seg.scale = Vector3(w, 1.0 + 0.4 * d, len)
	if len > 0.001:
		seg.look_at(root.position + b, Vector3.UP if absf((b - a).normalized().y) < 0.99 else Vector3.RIGHT)


## Anneaux lumineux sur les cases cibles (révélées) de l'objectif en cours.
func _refresh_markers(t: float) -> void:
	var o := ObjectivesSystem.current(world)
	var oid: String = o.get("id", "")
	if oid != _marker_obj:
		for m in _markers:
			m.queue_free()
		_markers = []
		_marker_obj = oid
	if _marker_mat == null:
		_marker_mat = _mat(Color("#38f0c0"), 2.0, 0.8)
	if oid == "":
		return
	var cells := ObjectivesSystem.target_cells(world, o)
	if cells.size() > 24:
		cells = []  # cible diffuse (ex. « le sol ») : l'indice texte suffit
	if _markers.size() != cells.size():
		for m in _markers:
			m.queue_free()
		_markers = []
		for c in cells:
			var mi := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.3
			tm.outer_radius = 0.4
			mi.mesh = tm
			mi.material_override = _marker_mat
			mi.position = _cell_pos(c) + Vector3(0, 0.08, 0)
			mi.set_meta("cell", c)
			add_child(mi)
			_markers.append(mi)
	_marker_mat.emission_energy_multiplier = 1.2 + 1.0 * sin(t * 3.0)
	for m in _markers:
		var c: Vector2i = m.get_meta("cell")
		m.visible = not world.is_network(c)  # visible même dans l'inexploré : c'est un guide


func _update_camera(delta: float) -> void:
	var focus := _pseudopod.position
	if _bot != null:
		focus = _cell_pos(world.front[0].cell) if not world.front.is_empty() else _last_growth
	_cam_target = _cam_target.lerp(focus, minf(1.0, delta * 3.0))
	var offset := Vector3(0, 0.75, 0.66).normalized() * _cam_dist
	_camera.position = _cam_target + offset
	_camera.look_at(_cam_target)


func _update_hud(delta: float) -> void:
	var lines := PackedStringArray()
	lines.append("%s : %d / %d" % [data.text("ui.energy"), int(world.energy), int(world.energy_cap())])
	var st := PackedStringArray()
	for r in data.resources:
		st.append("%s %.1f/%d" % [data.text(data.resources[r].name), world.stocks[r], int(data.bal("storage.cap").get(r, 0))])
	lines.append("%s : %s" % [data.text("ui.stocks"), "  ·  ".join(st)])
	var sp := data.text("ui.paused") if speed_idx == 0 else "×%d" % (int(_speed_override) if _speed_override > 0.0 else SPEEDS[speed_idx])
	lines.append("%s : %s   ·   t = %ds" % [data.text("ui.speed"), sp, int(world.tick * world.dt)])
	_hud_status.text = "\n".join(lines)

	var ol := PackedStringArray([data.text("ui.objectives")])
	var hinted := false
	for o in data.objectives:
		var done := world.objectives_done.has(o.id)
		ol.append(("[x] " if done else "[  ] ") + data.text("obj." + o.id))
		if not done and not hinted and not o.get("hints", []).is_empty():
			hinted = true
			var cells := ObjectivesSystem.target_cells(world, o)
			if not cells.is_empty():
				var any_seen := false
				for c in cells:
					any_seen = any_seen or world.is_revealed(c)
				var where := data.text(data.rooms[world.room_id_at(cells[0])].name)
				ol.append("     " + (data.text("ui.target") if any_seen else data.text("ui.target_hidden")) % where)
			ol.append("     " + data.text(o.hints[0]))
	_hud_objectives.text = "\n".join(ol)

	if _hover_cell.x >= 0:
		var c := _hover_cell
		var info := "%s · niveau %d" % [data.text(world.terrain_def(c).name), world.level_at(c)]
		var sub = world.terrain_def(c).get("substrate")
		if sub != null and world.is_revealed(c):
			var forms := PackedStringArray()
			for s_id in DifferentiationSystem.options(world, c):
				forms.append(data.text(data.strains[s_id].name) + ("" if world.strain_unlocked(s_id) else " [verrouillée]"))
			info += " · " + data.text("ui.substrate") % [data.text("sub." + str(sub)), " / ".join(forms)]
		if not world.is_revealed(c):
			info = data.text("reason.not_revealed")
		elif world.is_network(c) and Input.is_key_pressed(KEY_SHIFT):
			var pv := NetworkSystem.retract_preview(world, c)
			info += " · " + ("rétracter %d case(s), +%.1f énergie" % [pv.cells.size(), pv.refund] if pv.ok else data.text("reason." + pv.reason))
		elif not world.is_network(c):
			var parent := NetworkSystem.best_parent(world, c)
			if parent.x >= 0:
				info += " · coût %.1f" % NetworkSystem.cost(world, c, parent)
		_hud_hover.text = info
	else:
		_hud_hover.text = ""

	_toast_time -= delta
	_hud_toast.modulate.a = clampf(_toast_time, 0.0, 1.0)


func _toast(msg: String) -> void:
	_hud_toast.text = msg
	_toast_time = 2.5
