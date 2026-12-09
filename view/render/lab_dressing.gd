extends Node3D
## Habillage lumineux et décor de la salle de départ (look dev HD-2D, cf. docs/design/04).
##
## Purement visuel : ne lit que la géométrie de la salle, ne touche ni la simulation ni les
## données. Tout est procédural (aucun asset importé). Les positions sont en cases locales à
## la salle ; `origin` et `base_y` la placent dans le bâtiment.

const SHAFT_SHADER := preload("res://view/render/light_shaft.gdshader")
const NEON := Color("#bfe9ff")
const LED_GREEN := Color("#38f0c0")
const SCREEN := Color("#6aa8ff")
const INCUBATOR := Color("#ffb35a")
const ALARM := Color("#ff5a4a")

var origin := Vector3.ZERO
var compat := false               # rendu Compatibility (web) : pas de brouillard volumétrique
var _breath: Array = []
var _flicker: Array = []          # [{light, mat, base, seed}]
var _blink: Array = []            # [{mat, period, phase}]


func build(room_offset: Vector2i, base_y: float, is_compat: bool) -> void:
	origin = Vector3(room_offset.x, base_y, room_offset.y)
	compat = is_compat
	# Néons suspendus au-dessus des deux paillasses et de l'étagère (z faible = fond de la salle).
	_neon(Vector3(5.5, 4.6, 3.5), 3.4, true, false, Color("#9fd8ff"))
	_neon(Vector3(13.5, 4.6, 8.5), 2.6, true, false, Color("#b9a8ff"))
	_neon(Vector3(15.5, 4.9, 3.0), 1.8, false, true, Color("#7ff6ff"))   # celui-ci grésille
	# Flaques de lumière colorée au sol (écrans, LED, reflets) : ce qui rend la nuit chatoyante.
	_pool(Vector3(3.0, 3.2, 9.5), Color("#6c3fb0"), 6.0, 40.0)     # violet, coin bas gauche
	_pool(Vector3(9.5, 3.2, 6.0), Color("#1e8fb8"), 5.0, 34.0)     # bleu, allée centrale
	_pool(Vector3(20.0, 3.2, 9.0), Color("#c2459a"), 5.0, 34.0)    # magenta, près de l'étagère
	_pool(Vector3(12.5, 3.2, 2.5), Color("#e8913e"), 3.0, 30.0)    # ambre, devant l'incubateur
	# Les appareils eux-mêmes sont des sprites pixel art (pixel_decor.gd) ; ici, leurs lumières.
	_glow(Vector3(11.0, 2.6, 0.2), Color("#2fd46a"), 0.9, 4.0)      # sortie de secours
	_glow(Vector3(10.0, 1.2, 1.0), INCUBATOR, 1.8, 5.0)             # incubateur
	_glow(Vector3(4.5, 1.6, 1.0), Color("#3ff0ff"), 1.4, 4.5)       # hotte 1
	_glow(Vector3(19.5, 1.6, 1.0), Color("#3ff0ff"), 1.4, 4.5)      # hotte 2
	_glow(Vector3(16.6, 1.6, 8.0), INCUBATOR, 1.2, 3.5)             # lampe de bureau
	_glow(Vector3(1.5, 0.8, 1.2), Color("#ff4fb8"), 0.9, 3.5)       # bandeau LED magenta


func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for f in _flicker:
		# Grésillement : surtout stable, avec de courtes chutes pseudo-aléatoires.
		var k := 1.0
		var s := sin(t * 7.3 + f.seed) * sin(t * 2.1 + f.seed * 3.0) + sin(t * 31.0) * 0.15
		if s > 0.82:
			k = 0.25
		elif s > 0.7:
			k = 0.7
		f.light.light_energy = f.base * k
		f.mat.emission_energy_multiplier = 6.0 * k
	for g in _breath:   # respiration lente des lumières d'appareils : l'ensemble scintille doucement
		g.light.light_energy = g.base * (1.0 + 0.18 * sin(t * g.speed + g.phase) + 0.05 * sin(t * 5.3 + g.phase * 2.0))
	for b in _blink:
		var on := fmod(t + b.phase, b.period) < 0.12
		b.mat.emission_energy_multiplier = 5.0 if on else 0.6


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color.darkened(0.6)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _metal(color: Color, rough := 0.45) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.6
	m.roughness = rough
	return m


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = origin + pos
	add_child(mi)
	return mi


func _neon(pos: Vector3, length: float, shadows: bool, flicker: bool, color: Color = NEON) -> void:
	# La réglette est hors champ (plafond) : seuls le cône et la flaque de lumière se voient.
	var tube_mat := _emissive(color, 6.0)
	var spot := SpotLight3D.new()
	spot.light_color = color
	spot.light_energy = 3.2
	spot.spot_range = 7.5
	spot.spot_angle = 48.0
	spot.spot_attenuation = 0.9
	spot.light_volumetric_fog_energy = 10.0
	spot.shadow_enabled = shadows and not compat
	spot.position = origin + pos + Vector3(0, -0.05, 0)
	spot.rotation_degrees = Vector3(-90, 0, 0)
	add_child(spot)
	# Cône additif : rayon visible même sans brouillard volumétrique (web).
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.18
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 24
	cm.cap_top = false
	cm.cap_bottom = false
	cone.mesh = cm
	var sm := ShaderMaterial.new()
	sm.shader = SHAFT_SHADER
	sm.set_shader_parameter("intensity", 0.05)
	cone.visible = true
	cone.material_override = sm
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var h := pos.y - 0.6
	cone.scale = Vector3(length * 0.55, h, 1.3)
	cone.position = origin + Vector3(pos.x, pos.y - 0.05 - h * 0.5, pos.z)
	add_child(cone)
	if flicker:
		_flicker.append({"light": spot, "mat": tube_mat, "base": spot.light_energy, "seed": pos.x})


func _glow(pos: Vector3, color: Color, energy: float, rng: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.position = origin + pos
	add_child(l)
	_breath.append({"light": l, "base": energy, "phase": pos.x * 1.7 + pos.z, "speed": 0.6 + fmod(pos.x, 0.5)})


## Projecteur coloré vers le sol, sans ombre : une flaque de couleur qui respire lentement.
func _pool(pos: Vector3, color: Color, energy: float, angle: float) -> void:
	var spot := SpotLight3D.new()
	spot.light_color = color
	spot.light_energy = energy
	spot.spot_range = 6.0
	spot.spot_angle = angle
	spot.spot_attenuation = 1.4
	spot.position = origin + pos
	spot.rotation_degrees = Vector3(-90, 0, 0)
	add_child(spot)
	_breath.append({"light": spot, "base": energy, "phase": pos.x + pos.z * 2.3, "speed": 0.35})


func _exit_sign(pos: Vector3) -> void:
	_box(Vector3(0.9, 0.34, 0.08), pos, _emissive(Color("#2fd46a"), 2.2))
	_box(Vector3(0.3, 0.14, 0.09), pos + Vector3(-0.2, 0, 0.005), _emissive(Color("#eafff0"), 2.5))
	var l := OmniLight3D.new()
	l.light_color = Color("#2fd46a")
	l.light_energy = 0.9
	l.omni_range = 4.0
	l.light_volumetric_fog_energy = 1.0
	l.position = origin + pos + Vector3(0, 0, 0.4)
	add_child(l)


func _incubator(pos: Vector3) -> void:
	_box(Vector3(2.2, 2.6, 1.3), pos + Vector3(0, 1.3, 0), _metal(Color("#cfd6dc"), 0.6))
	_box(Vector3(1.5, 1.1, 0.05), pos + Vector3(0, 1.55, 0.66), _emissive(INCUBATOR, 2.6))
	for k in 3:   # étagères visibles derrière la vitre
		_box(Vector3(1.45, 0.03, 0.06), pos + Vector3(0, 1.15 + k * 0.38, 0.68), _metal(Color("#5b6470")))
	_box(Vector3(0.3, 0.12, 0.05), pos + Vector3(0.75, 2.35, 0.66), _emissive(ALARM, 2.0))
	var l := OmniLight3D.new()
	l.light_color = INCUBATOR
	l.light_energy = 1.6
	l.omni_range = 5.0
	l.light_volumetric_fog_energy = 2.0
	l.position = origin + pos + Vector3(0, 1.6, 1.0)
	add_child(l)


func _analyzer(pos: Vector3) -> void:
	_box(Vector3(1.6, 1.9, 0.9), pos + Vector3(0, 0.95, 0), _metal(Color("#3d4654"), 0.5))
	var screen := _emissive(SCREEN, 2.4)
	_box(Vector3(1.0, 0.6, 0.05), pos + Vector3(0, 2.15, 0.2), screen)
	_box(Vector3(0.5, 0.05, 0.06), pos + Vector3(-0.15, 2.25, 0.23), _emissive(Color("#eaf4ff"), 3.0)) # courbe
	var led := _emissive(LED_GREEN, 1.0)
	_box(Vector3(0.06, 0.06, 0.06), pos + Vector3(0.6, 1.6, 0.46), led)
	_blink.append({"mat": led, "period": 1.7, "phase": 0.3})
	var l := OmniLight3D.new()
	l.light_color = SCREEN
	l.light_energy = 1.0
	l.omni_range = 4.0
	l.light_volumetric_fog_energy = 1.2
	l.position = origin + pos + Vector3(0, 2.0, 0.8)
	add_child(l)


func _fridge(pos: Vector3) -> void:
	# Réfrigérateur contre le mur est : silhouette haute, voyant de température.
	_box(Vector3(1.0, 2.4, 1.6), pos + Vector3(0.5, 1.2, 0), _metal(Color("#aab4be"), 0.55))
	_box(Vector3(0.05, 0.1, 0.3), pos + Vector3(-0.02, 1.9, 0.3), _emissive(SCREEN, 2.0))


func _led(pos: Vector3, color: Color, phase: float) -> void:
	var m := _emissive(color, 1.0)
	_box(Vector3(0.07, 0.07, 0.03), pos, m)
	_blink.append({"mat": m, "period": 2.6, "phase": phase})
