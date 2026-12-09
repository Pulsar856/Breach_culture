extends Node3D
## Décor pixel art d'une salle : sprites (assets/pixel/sprites) posés sur la grille en quads
## tournés vers la caméra (plongée 3/4), 1 pixel de sprite = 1 pixel du rendu bas-résolution.
##
## Purement visuel : les sprites ne bloquent rien et le picking reste analytique (main.gd).
## Placement : view/render/decor_<salle>.json (pied avant-gauche du sprite sur une case).

const SPRITES := "res://assets/pixel/sprites/"
const MANIFEST := "res://assets/pixel/manifest.json"
const LAYOUT_PPU := 16.0   # décalages dx/dy des JSON de placement : pixels à 16 px par case
const NIGHT_TINT := Color(1.0, 0.97, 1.0)

var _manifest: Dictionary = {}
var _mats: Dictionary = {}


## surface_y(cell_local) -> hauteur du dessus de la case (sol, paillasse...) en unités de monde.
func build(room_offset: Vector2i, base_y: float, layout_path: String, ppu: float, pitch_deg: float,
		surface_y: Callable) -> void:
	_manifest = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(layout_path))
	var basis := Basis(Vector3.RIGHT, deg_to_rad(-pitch_deg))
	var o := Vector3(room_offset.x, base_y, room_offset.y)
	if layout.has("backdrop"):
		# Toile de fond : posée derrière la rangée 0 (mur du fond), bord gauche à la case 0.
		_place(layout.backdrop, o + Vector3(-0.5, 0.1, -0.5), basis, ppu, false)
	for p in layout.props:
		var c := Vector2i(int(p.c[0]), int(p.c[1]))
		var y: float = base_y + (0.1 if p.get("floor", false) else surface_y.call(c))
		var anchor := o + Vector3(c.x - 0.5 + float(p.get("dx", 0)) / LAYOUT_PPU, 0.0, c.y + 0.5)
		anchor.y = y - float(p.get("dy", 0)) / LAYOUT_PPU
		_place(p.s, anchor, basis, ppu, true)


func _place(name: String, anchor: Vector3, basis: Basis, ppu: float, shadow: bool) -> void:
	if not _manifest.has(name):
		push_warning("Sprite inconnu : " + name)
		return
	var m: Dictionary = _manifest[name]
	var w: float = m.w / ppu
	var h: float = m.h / ppu
	var quad := QuadMesh.new()
	quad.size = Vector2(w, h)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = _material(name, m.emit)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Pied du sprite (ax, ay) -> point d'ancrage ; le quad est centré, d'où le décalage local.
	var local := Vector3(-w * 0.5 + m.ax / ppu, h * 0.5 - m.ay / ppu, 0.0)
	mi.transform = Transform3D(basis, anchor - basis * local)
	add_child(mi)
	if shadow:
		# Ombre de contact : ovale sombre au sol, sous le pied du sprite.
		var sh := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(w * 0.9, 0.35)
		sh.mesh = pm
		sh.material_override = _shadow_mat()
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sh.position = anchor + Vector3(w * 0.5 - m.ax / ppu, 0.012, -0.12)
		add_child(sh)


func _material(name: String, emit: bool) -> StandardMaterial3D:
	if _mats.has(name):
		return _mats[name]
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(SPRITES + name + ".png")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Sprites non éclairés : leurs ombres et reflets sont dessinés (pixel art), une lumière 3D
	# par-dessus les délave. Teinte de nuit commune, lumière propre via la texture d'émission.
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = NIGHT_TINT
	if emit:
		mat.emission_enabled = true
		mat.emission = Color.WHITE
		mat.emission_texture = load(SPRITES + name + "_emit.png")
		mat.emission_energy_multiplier = 2.2
	_mats[name] = mat
	return mat


func _shadow_mat() -> StandardMaterial3D:
	if not _mats.has("_shadow"):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.02, 0.0, 0.06, 0.45)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mats["_shadow"] = mat
	return _mats["_shadow"]
