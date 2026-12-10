extends Node3D
## Vue de la tranche verticale : observe la simulation, ne la modifie que par commandes.
##
## Look dev HD-2D (cf. 04-DA) : géométrie blockout, mais matériaux, lumières et organisme
## procéduraux (view/render/). Rien n'est importé ; aucune règle n'est lue ailleurs que dans sim/.

const DifferentiationSystem := preload("res://sim/systems/differentiation.gd")
const ObjectivesSystem := preload("res://sim/systems/objectives.gd")
const NetworkSystem := preload("res://sim/systems/network.gd")
const MutationsSystem := preload("res://sim/systems/mutations.gd")
const SURFACE_SHADER := preload("res://view/render/lab_surface.gdshader")
const ORGANISM_SHADER := preload("res://view/render/organism.gdshader")
const OUTLINE_SHADER := preload("res://view/render/organism_outline.gdshader")
const HOVER_SHADER := preload("res://view/render/hover_ring.gdshader")
const PRESENT_SHADER := preload("res://view/render/pixel_present.gdshader")
const PALETTE_TEX := preload("res://assets/pixel/palette.png")
const LabDressing := preload("res://view/render/lab_dressing.gd")
const PixelDecor := preload("res://view/render/pixel_decor.gd")
## Terrain -> [motif du shader de surface, auto-éclairement, couleur forcée ou ""].
## Les substrats luisent faiblement : ils restent lisibles dans la pénombre.
const TERRAIN_LOOK := {
	# terrain: [motif, auto-éclairement, couleur forcée, texture dessus, texture côtés, variantes]
	"floor": [0, 0.0, "#4a5260", "floor_panels", "", 4], "cold_floor": [0, 0.0, "#4a5260", "cold_floor", "", 1],
	"bench": [1, 0.0, "#76808c", "bench_top", "bench_front", 1],
	"shelf": [2, 0.0, "", "floor_grate", "bench_front", 1], "cold_shelf": [2, 0.0, "", "floor_grate", "bench_front", 1],
	"agar": [3, 0.06, "", "agar", "bench_front", 1], "cold_agar": [3, 0.06, "", "agar", "bench_front", 1],
	"paper": [4, 0.10, "", "paper", "bench_front", 1], "starch": [4, 0.10, "", "starch", "bench_front", 1],
	"condensation": [5, 0.25, "", "condensation", "", 1], "frost": [5, 0.2, "", "frost", "", 1],
	"wall": [6, 0.0, "#3a4352", "wall", "wall", 1], "duct": [7, 0.0, "", "hazard", "", 1],
}
const REVEAL_FADE_S := 0.5
const CORD_TINT := Color("#ff4fb8")   # rose magenta des cordons (palette de la maquette)

const LEVEL_H := 0.9    # relief exagéré : une paillasse se lit en vue plongeante
const PPU := 32.0       # pixels (bas-résolution) par unité de monde = par case
const CAM_PITCH := 45.0 # vue plongeante 3/4
const ZOOMS := [1, 2, 3]      # facteurs d'agrandissement entiers (pixel art net) ; 1 = vue d'ensemble
const FLOOR_H := 3.0   # écart vertical entre étages (diorama en gradins)
const WALL_H := 1.8
const SPEEDS := [0, 1, 2, 4, 8]

@export var building_id := ""        # vide : balance.json > building
@export var seed_value := 1

var data: GameData
var world: SimWorld
var speed_idx := 1
var _acc := 0.0

var _tile_mats: Dictionary = {}       # terrain -> ShaderMaterial (motif procédural)
var _tile_slot: Dictionary = {}       # idx -> [MultiMesh, n° d'instance] (une MultiMesh par terrain × hauteur)
var _reveal: PackedFloat32Array       # idx -> fondu d'apparition 0..1
var _revealing: Dictionary = {}       # idx -> true tant que le fondu court
var _edges: PackedInt32Array          # idx -> bords soulignés (masque 4 bits)
var _outline_mat: ShaderMaterial      # contour sombre commun à toutes les membranes
var _cord_mat: ShaderMaterial         # membrane des cordons (flux/phase par instance)
var _front_mat: ShaderMaterial
var _strain_mats: Dictionary = {}     # forme -> membrane teintée
var _blob_mesh: SphereMesh
var _seg_mesh: CylinderMesh
var _cam_attrs: CameraAttributesPractical
var _compat := false
var _net_mm: Array = []               # [MultiMesh des nœuds, MultiMesh des segments] du réseau
var _front_nodes: Dictionary = {}     # idx -> MeshInstance3D
var _unit_nodes: Dictionary = {}      # idx -> MeshInstance3D
var _buf_nodes: Dictionary = {}       # idx -> perle de ressource en transit
var _res_mats: Dictionary = {}

var _camera: Camera3D
var _cam_target := Vector3.ZERO
var _zoom_idx := 1                    # ZOOMS[_zoom_idx] : un pixel de rendu = N pixels écran
var _sub: SubViewport                 # rendu 3D bas-résolution (monde partagé avec la racine)
var _present: TextureRect             # affichage agrandi + palette
var _pseudopod: MeshInstance3D
var _core_node: Node3D
var _hover_node: MeshInstance3D
var _hover_cell := Vector2i(-1, -1)
var _zoom_at := Vector2i(-1, -1)

var _hud_status: Label
var _hud_objectives: Label
var _hud_hover: Label
var _hud_toast: Label
var _markers: Array = []              # repères de l'objectif en cours
var _marker_obj := ""
var _marker_mat: ShaderMaterial
var _toast_time := 0.0
var _mut_box: VBoxContainer
var _popup: PopupMenu
var _popup_cell := Vector2i(-1, -1)
var _bot: SimBot                      # mode démo : -- --autoplay
var _shot_path := ""                  # capture : -- --screenshot=out.png --shot-frames=N
var _shot_frames := 0
var _last_growth := Vector3.ZERO      # dernière case colonisée (caméra du mode démo)
var _speed_override := 0.0            # -- --speed=32 (démo accélérée, captures vidéo)
var _cam_focus_override := Vector3.INF  # -- --cam-focus=x,z (cadrage fixe des captures)
var _perf := {}                       # -- --perf : moyennes de rendu imprimées à la sortie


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
		elif a == "--perf":
			_perf = {"n": 0, "wall": 0.0, "cpu": 0.0, "gpu": 0.0, "draws": 0.0, "objs": 0.0, "prims": 0.0, "last": 0}
			RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		elif a.begins_with("--hover="):   # captures : simule le survol d'une case
			var hv := a.trim_prefix("--hover=").split_floats(",")
			_hover_cell = Vector2i(int(hv[0]), int(hv[1]))
		elif a == "--no-palette":       # diagnostic : présentation sans réduction de palette
			(_present.material as ShaderMaterial).set_shader_parameter("mix_original", 1.0)
		elif a.begins_with("--zoom-at="):   # captures : change de palier de zoom à l'image F (F:indice)
			var za := a.trim_prefix("--zoom-at=").split(":")
			_zoom_at = Vector2i(int(za[0]), int(za[1]))
		elif a.begins_with("--zoom="):   # facteur entier 3..6 (captures)
			_set_zoom(ZOOMS.find(int(a.trim_prefix("--zoom="))))   # 1, 2 ou 3
		elif a.begins_with("--cam-focus="):
			var xz := a.trim_prefix("--cam-focus=").split_floats(",")
			_cam_focus_override = Vector3(xz[0], 0.7, xz[1])
			_cam_target = _cam_focus_override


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
	if not _perf.is_empty():
		_sample_perf()
	if _zoom_at.x >= 0 and Engine.get_process_frames() >= _zoom_at.x:
		_set_zoom(_zoom_at.y)
		_zoom_at = Vector2i(-1, -1)
	if _shot_path != "":
		_shot_frames -= 1
		if _shot_frames <= 0:
			get_viewport().get_texture().get_image().save_png(_shot_path)
			_print_perf()
			if OS.get_cmdline_user_args().has("--pick-check"):
				_pick_check()
			get_tree().quit()


## Diagnostic : la case projetée à l'écran (centre du dessus) doit être retrouvée par _pick.
func _pick_check() -> void:
	var ok := 0
	var n := 0
	for x in range(0, 24):
		for y in range(0, 14):
			var c := Vector2i(x, y)
			if not (world.in_bounds(c) and world.is_passable(c)):
				continue
			var sp := _camera.unproject_position(_cell_pos(c)) * float(ZOOMS[_zoom_idx])
			if sp.x < 0 or sp.y < 0 or sp.x > get_viewport().get_visible_rect().size.x or sp.y > get_viewport().get_visible_rect().size.y:
				continue
			n += 1
			var got := _pick(sp)
			if got == c:
				ok += 1
			else:
				print("  miss %s -> %s (niv %d/%d)" % [c, got, world.level_at(c), world.level_at(got) if got.x >= 0 else -1])
	print("PICK %d/%d" % [ok, n])


func _sample_perf() -> void:
	var now := Time.get_ticks_usec()
	var vp := get_viewport().get_viewport_rid()
	if _perf.last > 0 and Engine.get_process_frames() > 30:   # après chauffe (shaders compilés)
		_perf.n += 1
		_perf.wall += (now - _perf.last) / 1000.0
		_perf.cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		_perf.gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		_perf.draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		_perf.objs += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
		_perf.prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	_perf.last = now


func _print_perf() -> void:
	if _perf.is_empty() or _perf.n == 0:
		return
	var n := float(_perf.n)
	print("PERF frames=%d wall_ms=%.1f render_cpu_ms=%.2f render_gpu_ms=%.2f draws=%.0f objects=%.0f prims=%.0f" % [
		_perf.n, _perf.wall / n, _perf.cpu / n, _perf.gpu / n, _perf.draws / n, _perf.objs / n, _perf.prims / n])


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
				_set_zoom(_zoom_idx + 1)
			MOUSE_BUTTON_WHEEL_DOWN:
				_set_zoom(_zoom_idx - 1)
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
	screen /= float(ZOOMS[_zoom_idx])   # coordonnées écran -> pixels du rendu bas-résolution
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
	_compat = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#06080d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# Pixel art : les textures sont déjà à leurs couleurs de palette. Mappage linéaire et ambiance
	# violette assez forte pour qu'elles restent lisibles ; les lumières ajoutent les accents.
	env.ambient_light_color = Color("#8c7ad8")
	env.ambient_light_energy = 0.26
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	if not _compat:
		# Pas de brouillard volumétrique : son tampon 3D se réinitialise à chaque palier de zoom
		# (éclair d'une image). Les rayons de lumière sont des cônes additifs, comme en web.
		env.ssao_enabled = true             # ancre les paillasses et les cordons au sol
		env.ssao_radius = 0.9
		env.ssao_intensity = 1.6
	else:
		# Rendu dégradé (web / GPU modestes) : ni brouillard volumétrique, ni SSAO, ni DOF ;
		# les cônes de lumière additifs (lab_dressing) prennent le relais.
		env.glow_intensity = 0.4
		env.ambient_light_energy = 0.35
		env.tonemap_exposure = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	# Pas de flou de profondeur : en pixel art, il « bave ». La profondeur passe par la lumière.
	_cam_attrs = CameraAttributesPractical.new()
	we.camera_attributes = _cam_attrs
	add_child(we)

	# Clair de lune bleuté par les fenêtres : seule lumière d'ensemble, faible.
	var moon := DirectionalLight3D.new()
	moon.light_color = Color("#7f9fd6")
	moon.light_energy = 0.3
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-55, -30, 0)
	add_child(moon)

	# Rendu pixel art : la caméra vit dans un SubViewport bas-résolution qui partage le monde 3D
	# de la scène ; l'image est agrandie d'un facteur entier (sans lissage) et ramenée à la palette.
	_sub = SubViewport.new()
	_sub.world_3d = get_world_3d()
	_sub.msaa_3d = Viewport.MSAA_DISABLED
	_sub.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_sub)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.near = 0.5
	_camera.far = 200.0
	_sub.add_child(_camera)
	var layer := CanvasLayer.new()
	layer.layer = 0
	_present = TextureRect.new()
	_present.texture = _sub.get_texture()
	_present.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_present.stretch_mode = TextureRect.STRETCH_SCALE
	_present.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := ShaderMaterial.new()
	pm.shader = PRESENT_SHADER
	pm.set_shader_parameter("palette_tex", PALETTE_TEX)
	pm.set_shader_parameter("palette_size", PALETTE_TEX.get_width())
	_present.material = pm
	layer.add_child(_present)
	add_child(layer)
	get_viewport().size_changed.connect(_resize_lowres)
	_set_zoom(_zoom_idx)


## Taille du rendu bas-résolution = taille de la fenêtre / facteur de zoom entier.
func _resize_lowres() -> void:
	var win := get_viewport().get_visible_rect().size
	var k := float(ZOOMS[_zoom_idx])
	var lr := Vector2i(ceili(win.x / k), ceili(win.y / k))
	_sub.size = lr
	_present.size = Vector2(lr) * k
	_present.position = Vector2.ZERO
	(_present.material as ShaderMaterial).set_shader_parameter("low_res", Vector2(lr))
	_camera.size = lr.y / PPU       # 1 unité de monde = PPU pixels bas-résolution


func _set_zoom(i: int) -> void:
	if i < 0 or i >= ZOOMS.size() or _sub == null:
		return
	_zoom_idx = i
	_resize_lowres()
	# Flou de bascule en vue d'ensemble seulement : de près, tout reste net.
	(_present.material as ShaderMaterial).set_shader_parameter("tilt_blur", 1.0 if ZOOMS[i] == 1 else 0.0)


func _build_board() -> void:
	for id in data.terrains:
		var look: Array = TERRAIN_LOOK.get(id, [8, 0.0, ""])
		var sm := ShaderMaterial.new()
		sm.shader = SURFACE_SHADER
		sm.set_shader_parameter("pattern", look[0])
		sm.set_shader_parameter("glow", look[1])
		sm.set_shader_parameter("base_color", Color(look[2]) if look[2] != "" else Color(data.terrains[id].color))
		if look.size() > 3:   # textures pixel art (assets/pixel/tiles)
			if look[3] != "":
				sm.set_shader_parameter("top_tex", load("res://assets/pixel/tiles/%s.png" % look[3]))
				sm.set_shader_parameter("use_top_tex", true)
				sm.set_shader_parameter("top_variants", float(look[5]))
			if look[4] != "":
				sm.set_shader_parameter("side_tex", load("res://assets/pixel/tiles/%s.png" % look[4]))
				sm.set_shader_parameter("use_side_tex", true)
		_tile_mats[id] = sm
	_reveal.resize(world.width * world.height)
	_edges.resize(world.width * world.height)
	# Regroupement par (terrain, hauteur) : une MultiMesh, donc un appel de rendu, par groupe.
	var groups := {}
	for y in world.height:
		for x in world.width:
			var c := Vector2i(x, y)
			var i := world.idx(c)
			if data.terrains[world.terrain[i]].get("hidden", false):
				continue
			var h := WALL_H if not world.is_passable(c) else _top(world.level_at(c))
			if not world.is_passable(c) and _in_dressed_room(c):
				h = _top(0)   # salle habillée : murs arasés (coupe de maquette), le décor fait le mur
			var key := "%s|%.2f|%d" % [world.terrain[i], h, world.floor_at(c)]
			if not groups.has(key):
				groups[key] = {"terrain": world.terrain[i], "h": h, "base": world.floor_at(c) * FLOOR_H, "cells": []}
			groups[key].cells.append(i)
			_reveal[i] = float(world.revealed[i])
			_edges[i] = _edge_mask(c)
	for key in groups:
		var g: Dictionary = groups[key]
		var box := BoxMesh.new()
		box.size = Vector3(1.0, g.h, 1.0)   # jointif : les joints sont dessinés par le shader
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = box
		mm.instance_count = g.cells.size()
		for k in g.cells.size():
			var i: int = g.cells[k]
			mm.set_instance_transform(k, Transform3D(Basis(), Vector3(i % world.width, g.base + g.h * 0.5, i / world.width)))
			mm.set_instance_custom_data(k, Color(_reveal[i], _edges[i], 0.0, 0.0))
			_tile_slot[i] = [mm, k]
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _tile_mats[g.terrain]
		add_child(mmi)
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
		if rd.has("light") and not _has_decor(r.id):   # salle habillée : lab_dressing fait la lumière
			var lamp := OmniLight3D.new()
			lamp.light_color = Color(rd.light.color)
			lamp.light_energy = float(rd.light.energy)
			lamp.omni_range = float(rd.light.range)
			lamp.light_volumetric_fog_energy = 1.5
			lamp.position = Vector3(r.offset.x + r.size.x * 0.5, r.floor * FLOOR_H + 4.0, r.offset.y + r.size.y * 0.5)
			add_child(lamp)
		for prop in data.rooms[r.id].get("props", []):
			_add_prop(prop, r)
		if _has_decor(r.id):
			var dressing := LabDressing.new()
			add_child(dressing)
			dressing.build(r.id, r.offset, r.floor * FLOOR_H, _compat)
			var decor := PixelDecor.new()
			add_child(decor)
			var off: Vector2i = r.offset
			decor.build(off, r.floor * FLOOR_H, "res://view/render/decor_%s.json" % r.id, PPU, CAM_PITCH,
				func(lc: Vector2i) -> float: return _top(world.level_at(off + lc), r.floor) - r.floor * FLOOR_H)


func _in_dressed_room(c: Vector2i) -> bool:
	for r in world.rooms:
		if _has_decor(r.id) and Rect2i(r.offset, r.size).has_point(c) and world.floor_at(c) == r.floor:
			return true
	return false


## Salle habillée en pixel art : un fichier de placement view/render/decor_<salle>.json existe.
func _has_decor(room_id: String) -> bool:
	return FileAccess.file_exists("res://view/render/decor_%s.json" % room_id)


## Bords à souligner : voisin de terrain ou de niveau différent (chant des paillasses).
func _edge_mask(c: Vector2i) -> int:
	var m := 0
	var dirs := [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
	for k in 4:
		var n: Vector2i = c + dirs[k]
		if not world.in_bounds(n) or world.terrain[world.idx(n)] != world.terrain[world.idx(c)] \
				or world.level_at(n) != world.level_at(c):
			m |= 1 << k
	return m


func _add_duct(a: Vector2i, b: Vector2i) -> void:
	var pa := _cell_pos(a)
	var pb := _cell_pos(b)
	# Conduit en tôle au-dessus des murs : montée, deux tronçons horizontaux à angle droit, descente.
	var h := maxf(pa.y, pb.y) + WALL_H
	var pts := [pa, Vector3(pa.x, h, pa.z), Vector3(pa.x, h, pb.z), Vector3(pb.x, h, pb.z), pb]
	var mat: Material = _prop_metal()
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
	var root := Node3D.new()
	root.position = _cell_pos(c)
	match prop.kind:
		"petri":
			# Boîte de Petri : fond de verre presque invisible, bord lumineux (lecture de l'arène).
			root.position += Vector3(0.5, 0.0, 0.5)
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color(0.85, 0.95, 1.0, 0.10)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.roughness = 0.05
			glass.metallic_specular = 1.0
			var rim := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.9
			tm.outer_radius = 0.96
			rim.mesh = tm
			rim.scale = Vector3(1, 1.6, 1)
			rim.position.y = 0.05
			var rim_mat := glass.duplicate() as StandardMaterial3D
			rim_mat.albedo_color = Color(0.85, 0.95, 1.0, 0.45)
			rim_mat.emission_enabled = true
			rim_mat.emission = Color("#bfe9ff")
			rim_mat.emission_energy_multiplier = 0.35
			rim.material_override = rim_mat
			root.add_child(rim)
		"notebook":
			# Cahier de manip fermé, couverture bleu nuit, tranche claire (récit environnemental).
			var cover := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(0.62, 0.05, 0.46)
			cover.mesh = b
			cover.material_override = _mat(Color("#24365c"))
			cover.position.y = 0.03
			cover.rotation_degrees.y = 12.0
			var label := MeshInstance3D.new()
			var lb := BoxMesh.new()
			lb.size = Vector3(0.3, 0.01, 0.12)
			label.mesh = lb
			label.material_override = _mat(Color("#efe6d2"))
			label.position = Vector3(0.05, 0.03, -0.08)
			cover.add_child(label)
			root.add_child(cover)
		"vent":
			# Bouche de ventilation : grille de lames en tôle, au ras du sol.
			for k in 5:
				var slat := MeshInstance3D.new()
				var sb := BoxMesh.new()
				sb.size = Vector3(0.8, 0.04, 0.08)
				slat.mesh = sb
				slat.material_override = _prop_metal()
				slat.position = Vector3(0, 0.03, -0.32 + k * 0.16)
				slat.rotation_degrees.x = 25.0
				root.add_child(slat)
		_:
			var mi := MeshInstance3D.new()
			var bx := BoxMesh.new()
			bx.size = Vector3(0.7, 0.05, 0.5)
			mi.mesh = bx
			mi.material_override = _mat(Color("#efe6d2"))
			mi.position.y = 0.03
			root.add_child(mi)
	add_child(root)


## Tôle (gaine, grille) : motif « tôle » du shader de surface, hors MultiMesh.
func _prop_metal() -> ShaderMaterial:
	if not _tile_mats.has("_prop_metal"):
		var m := ShaderMaterial.new()
		m.shader = SURFACE_SHADER
		m.set_shader_parameter("pattern", 7)
		m.set_shader_parameter("base_color", Color("#5b6470"))
		m.set_shader_parameter("use_custom", false)
		_tile_mats["_prop_metal"] = m
	return _tile_mats["_prop_metal"]


func _org_material(params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = ORGANISM_SHADER
	for k in params:
		m.set_shader_parameter(k, params[k])
	if _outline_mat == null:
		_outline_mat = ShaderMaterial.new()
		_outline_mat.shader = OUTLINE_SHADER
	m.next_pass = _outline_mat
	return m


func _org_instance(mesh: Mesh, mat: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # membrane translucide
	return mi


func _build_actors() -> void:
	_cord_mat = _org_material({"glow": 0.7, "tint": CORD_TINT, "tint_amount": 0.7, "use_custom": true})
	_front_mat = _org_material({"glow": 0.6, "tint": Color("#ffc2dc"), "tint_amount": 0.5, "opacity": 0.75})
	for st in data.strains:
		_strain_mats[st] = _org_material({"glow": 0.35, "tint": Color(data.strains[st].visual.color),
			"tint_amount": 0.6, "throb": 0.05})
	_blob_mesh = SphereMesh.new()
	_blob_mesh.radius = 0.5
	_blob_mesh.height = 1.0
	_blob_mesh.radial_segments = 16
	_blob_mesh.rings = 8
	_seg_mesh = CylinderMesh.new()
	_seg_mesh.top_radius = 0.5
	_seg_mesh.bottom_radius = 0.5
	_seg_mesh.height = 1.0
	_seg_mesh.radial_segments = 10
	_seg_mesh.rings = 4
	_seg_mesh.cap_top = false
	_seg_mesh.cap_bottom = false
	for r in data.resources:
		_res_mats[r] = _mat(Color(data.resources[r].color), 2.5)
	# Réseau : deux MultiMesh (nœuds, segments) dimensionnées pour la grille entière ;
	# seules les `visible_instance_count` premières instances sont dessinées.
	for mesh in [_blob_mesh, _seg_mesh]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = world.width * world.height
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _cord_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_net_mm.append(mm)

	# Noyau : membrane translucide qui respire, nucléole émissif visible au travers.
	_core_node = Node3D.new()
	_core_node.position = _cell_pos(world.core) + Vector3(0, 0.2, 0)
	var membrane := _org_instance(_blob_mesh, _org_material({"throb": 0.06, "glow": 0.22, "flux_default": 0.5}))
	membrane.scale = Vector3(0.95, 0.6, 0.95)
	_core_node.add_child(membrane)
	var nucleus := MeshInstance3D.new()
	var nm := SphereMesh.new()
	nm.radius = 0.16
	nm.height = 0.26
	nucleus.mesh = nm
	nucleus.material_override = _mat(Color("#ffd6ec"), 1.1)
	nucleus.position.y = 0.02
	_core_node.add_child(nucleus)
	var core_light := OmniLight3D.new()
	core_light.light_color = Color("#ff4fb8")   # halo magenta : l'organisme colore son substrat
	core_light.light_energy = 1.2
	core_light.omni_range = 4.5
	core_light.light_volumetric_fog_energy = 1.5
	core_light.position.y = 0.35
	_core_node.add_child(core_light)
	add_child(_core_node)

	# Pseudopode : sonde bioluminescente (vert), seule source froide-vive de l'organisme.
	_pseudopod = _org_instance(_blob_mesh, _org_material({"tint": Color("#a8ff6a"), "tint_amount": 0.85,
		"glow": 1.6, "throb": 0.08}))
	_pseudopod.scale = Vector3(0.4, 0.34, 0.4)
	var pl := OmniLight3D.new()
	pl.light_color = Color("#a8ff6a")
	pl.light_energy = 0.9
	pl.omni_range = 3.0
	_pseudopod.add_child(pl)
	add_child(_pseudopod)

	_hover_node = MeshInstance3D.new()
	var hp := PlaneMesh.new()
	hp.size = Vector2(1.0, 1.0)
	_hover_node.mesh = hp
	var hm := ShaderMaterial.new()
	hm.shader = HOVER_SHADER
	_hover_node.material_override = hm
	_hover_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	# Les cases nouvellement révélées apparaissent en fondu (cf. _refresh_dynamic).
	for i in _tile_slot:
		if world.revealed[i] == 1 and _reveal[i] < 1.0:
			_revealing[i] = true


func _refresh_dynamic(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for i in _revealing.keys():
		_reveal[i] = minf(1.0, _reveal[i] + delta / REVEAL_FADE_S)
		var slot: Array = _tile_slot[i]
		slot[0].set_instance_custom_data(slot[1], Color(_reveal[i], _edges[i], 0.0, 0.0))
		if _reveal[i] >= 1.0:
			_revealing.erase(i)
	# Réseau colonisé : un nœud par case + un cordon vers son parent (largeur ∝ épaisseur,
	# émission ∝ flux : les cordons qui transportent « s'allument »).
	_update_network()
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
		bn.position = _cell_pos(c) + Vector3(0, 0.2 + 0.03 * sin(t * 4.0 + i), 0)
		bn.scale = Vector3.ONE * clampf(0.5 + 0.35 * tot, 0.5, 1.5)
	# Front de croissance (échelle = part payée)
	var live := {}
	for f in world.front:
		var i := world.idx(f.cell)
		live[i] = true
		if not _front_nodes.has(i):
			# Front : voile de membrane qui s'étale à mesure que la case est payée.
			var mi := _org_instance(_blob_mesh, _front_mat)
			mi.position = _cell_pos(f.cell) + Vector3(0, 0.02, 0)
			add_child(mi)
			_front_nodes[i] = mi
		var k := clampf(f.paid / f.cost, 0.05, 1.0)
		_front_nodes[i].scale = Vector3(0.95 * k, 0.07, 0.95 * k)
	for i in _front_nodes.keys():
		if not live.has(i) and world.network[i] == 0:
			_front_nodes[i].queue_free()
			_front_nodes.erase(i)
	# Unités différenciées
	for i in world.units:
		var u: Dictionary = world.units[i]
		if not _unit_nodes.has(i):
			# Forme différenciée : même membrane, teinte et rythme propres (strains.json > visual).
			var mi := _org_instance(_blob_mesh, _strain_mats[u.strain])
			var uc := Vector2i(i % world.width, i / world.width)
			var off := Vector3(0.25, 0.25, 0.25) if uc == world.core else Vector3(0, 0.25, 0)
			mi.position = _cell_pos(uc) + off
			add_child(mi)
			_unit_nodes[i] = mi
		var sc: float = clampf(u.progress, 0.2, 1.0) if u.state == "differentiating" else 1.0
		_unit_nodes[i].scale = Vector3(0.6, 0.5, 0.6) * sc
	# Pseudopode interpolé (le noyau respire dans son shader)
	var ptarget := _cell_pos(world.pseudopod) + Vector3(0, 0.3, 0)
	_pseudopod.position = _pseudopod.position.lerp(ptarget, minf(1.0, delta * 14.0))
	# Survol
	_refresh_markers(t)
	_hover_node.visible = _hover_cell.x >= 0
	if _hover_node.visible:
		_hover_node.position = _cell_pos(_hover_cell) + Vector3(0, 0.015, 0)


## Réseau : un nœud par case (goutte aplatie) + un segment vers le parent. Tout est réécrit à
## chaque image dans deux MultiMesh ; flux, phase et type de pièce vont dans INSTANCE_CUSTOM.
func _update_network() -> void:
	var blobs: MultiMesh = _net_mm[0]
	var segs: MultiMesh = _net_mm[1]
	var nb := 0
	var ns := 0
	for i in world.network.size():
		if world.network[i] != 1:
			continue
		if _front_nodes.has(i):   # la case vient d'être colonisée : le front devient cordon
			_front_nodes[i].queue_free()
			_front_nodes.erase(i)
		var c := Vector2i(i % world.width, i / world.width)
		var pos := _cell_pos(c)
		var d: float = world.thickness[i]
		var flux := clampf(float(world.last_flux.get(i, 0.0)), 0.0, 1.0)
		var ph := float(i) * 0.37
		var w := 0.1 + 0.08 * d                   # largeur du cordon (2 à 3 px en pixel art)
		var hgt := 0.55 * w                       # cordon aplati : il rampe sur la surface
		blobs.set_instance_transform(nb, Transform3D(Basis.from_scale(Vector3(w * 0.98, hgt * 1.05, w * 0.98)),
			pos + Vector3(0, hgt * 0.5, 0)))
		blobs.set_instance_custom_data(nb, Color(flux * 0.5, ph, 0.0, 0.0))
		nb += 1
		var p: int = world.parent[i] if i < world.parent.size() else -1
		if p < 0 or world.links.get(i, []).has(Vector2i(p % world.width, p / world.width)):
			continue  # racine, ou passage par une gaine (le conduit est déjà dessiné)
		var dir := _cell_pos(Vector2i(p % world.width, p / world.width)) - pos
		if dir.length() < 0.001:
			continue
		var side := dir.cross(Vector3.UP)
		side = side.normalized() if side.length() > 0.001 else Vector3.RIGHT
		var up := side.cross(dir).normalized()
		segs.set_instance_transform(ns, Transform3D(Basis(side * w, dir, up * hgt), pos + dir * 0.5 + Vector3(0, hgt * 0.5, 0)))
		segs.set_instance_custom_data(ns, Color(flux, ph, 1.0, 0.0))
		ns += 1
	blobs.visible_instance_count = nb
	segs.visible_instance_count = ns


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
		_marker_mat = ShaderMaterial.new()
		_marker_mat.shader = HOVER_SHADER
		_marker_mat.set_shader_parameter("color", Color("#ff4fb8"))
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
			# Repère d'objectif : coins de case nets (pixel art), même famille que la case visée.
			var mi := MeshInstance3D.new()
			var pm := PlaneMesh.new()
			pm.size = Vector2(1.0, 1.0)
			mi.mesh = pm
			mi.material_override = _marker_mat
			mi.position = _cell_pos(c) + Vector3(0, 0.02, 0)
			mi.set_meta("cell", c)
			add_child(mi)
			_markers.append(mi)
	for m in _markers:
		var c: Vector2i = m.get_meta("cell")
		m.visible = not world.is_network(c)  # visible même dans l'inexploré : c'est un guide


func _update_camera(delta: float) -> void:
	var focus := _pseudopod.position
	if _cam_focus_override != Vector3.INF:
		focus = _cam_focus_override
	elif _bot != null:
		focus = _cell_pos(world.front[0].cell) if not world.front.is_empty() else _last_growth
	_cam_target = _cam_target.lerp(focus, minf(1.0, delta * 3.0))
	# Caméra orthographique en plongée 3/4. Sa position est calée sur la grille des pixels
	# bas-résolution (dans le plan de l'écran) : pas de scintillement quand elle suit.
	var basis := Basis.from_euler(Vector3(deg_to_rad(-CAM_PITCH), 0, 0))
	var local := basis.inverse() * _cam_target
	local.x = roundf(local.x * PPU) / PPU
	local.y = roundf(local.y * PPU) / PPU
	_camera.transform = Transform3D(basis, basis * local + basis.z * 24.0)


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
