extends Node
## HOOD Joints : plateau de roulage, joints par variété (Amnesia, Mac 1, Purple Cream), effet « défoncé ».
## Avec hood_weed, les effets passent par ses effets nommés (barre des buffs) ; sans lui,
## repli sur les buffs regen / speed du jeu.
## Clic avec un joint en main : le perso l'allume (anim cigarette du jeu), puis le
## joint passe à la bouche et y reste JOINT_SECONDS, quoi qu'on fasse (arme, objet,
## porter un meuble...). L'effet complet (régénération + tête qui tourne) part d'un coup.
## Serveur : valide, retire le joint de l'inventaire, prévient tout le monde.
## Chaque client : affiche le joint à la bouche (vue FPS et corps vu par les autres).

const TAG := "[hood_joints] "
const ModelSlot := preload("res://mods/hood_joints/model_slot.gd")

## Un type de joint = une entrée ici + un ItemData + une recette.
## Effets rééquilibrés (enzo, 2026-12-05) : référence = ancien joint Mac 1 (regen 3,5 PV/s,
## +15 % vitesse, tête qui tourne 1,35) = 100 %. Amnesia 40 %, Mac 1 80 %, Purple Cream 110 %.
const JOINTS := {
	&"joint_classic": {           # Amnesia (id gardé pour les sauvegardes)
		"label": "Amnesia Joint", "strain": &"amnesia",
		"seconds": 30.0,          # durée du joint à la bouche
		"regen_power": 1.4,       # PV par seconde pendant toute la durée
		"speed_power": 0.0,       # bonus de vitesse (0.15 = +15 %)
		"jump_power": 0.0,        # bonus de saut (0.2 = +20 % de vitesse de saut)
		"high_strength": 0.54,    # intensité de l'effet visuel (tremblement + filtre)
		"high_fade": 10.0,        # la tête tourne encore ce temps après la fin du joint
		"paper": Color(0.95, 0.93, 0.86),
		"tint": Color(1, 1, 1),       # teinte du modèle (1 = couleurs d'origine)
		"glb": "Amnesia_joint.glb",   # HOOD/mods/hood_joints/models/ (modèle d'enzo)
		"glb_length": 0.113,          # longueur du modèle en mètres
		"length_scale": 1.15,         # en main : longueur du joint / longueur de la cigarette du jeu
	},
	&"joint_mac1": {
		"label": "Mac 1 Joint", "strain": &"mac1",
		"seconds": 30.0,
		"regen_power": 2.8,
		"speed_power": 0.12,
		"jump_power": 0.0,
		"high_strength": 1.08,
		"high_fade": 14.0,
		"paper": Color(0.5, 0.48, 0.44),
		"tint": Color(1, 1, 1),       # modèle d'enzo avec sa propre texture : pas de teinte
		"glb": "Mac1_joint.glb",
		"glb_length": 0.113,
		"length_scale": 1.15,
	},
	&"joint_purple": {
		"label": "Purple Cream Joint", "strain": &"purple",
		"seconds": 30.0,
		"regen_power": 3.85,
		"speed_power": 0.165,
		"jump_power": 0.2,
		"high_strength": 1.485,
		"high_fade": 16.0,
		"paper": Color(0.6, 0.5, 0.62),
		"tint": Color(1, 1, 1),       # modèle d'enzo avec sa propre texture
		"glb": "Purple_joint.glb", "glb_fallback": "Mac1_joint.glb",
		"glb_length": 0.113,
		"length_scale": 1.15,
	},
}

## Vue à la 3e personne : caméra externe, en véhicule ou sur un skate.
func _third_person_view(p) -> bool:
	if p.has_method(&"is_third_person") and bool(p.call(&"is_third_person")):
		return true
	if p.has_method(&"is_in_vehicle") and bool(p.call(&"is_in_vehicle")):
		return true
	var sk: Variant = p.get("skate")
	return sk != null and is_instance_valid(sk) and (sk as Node).has_method(&"is_riding") and bool((sk as Node).call(&"is_riding"))

## Rotation de la caméra sans notre balancement. Le jeu (et d'autres mods) remettent parfois la
## rotation à une valeur fixe (zéro en entrant/sortant d'un véhicule, glissade…) : sur un axe
## qui a changé depuis notre dernière écriture, notre décalage a déjà disparu, il ne faut
## surtout pas le retirer une 2e fois (sinon la vue reste penchée après l'effet).
func _sway_base(cam: Camera3D) -> Vector3:
	var r := cam.rotation
	var base := r
	for i in 3:
		if absf(r[i] - _sway_last[i]) < 0.00001:
			base[i] = r[i] - _sway_applied[i]
	return base

## Couleurs de l'effet visuel par variété (l'écran dérive lentement entre ces trois teintes).
const PALETTES := {
	&"amnesia": [Color(0.86, 1.12, 0.84), Color(0.96, 1.16, 0.78), Color(0.8, 1.06, 0.92)],     # verts
	&"mac1": [Color(0.9, 1.12, 0.84), Color(1.16, 0.96, 0.72), Color(1.12, 1.04, 0.78)],        # vert / orange
	&"purple": [Color(0.9, 1.12, 0.86), Color(1.1, 0.84, 1.18), Color(1.02, 0.9, 1.16)],        # vert / violet
}

const LIGHT_SECONDS := 2.3        # durée de l'allumage (anim en main) avant de passer à la bouche
## Placement du joint à la bouche (vue FPS), relatif au repère « Mouth » de la caméra :
const FP_MOUTH_OFFSET := Vector3(0.025, -0.035, -0.02)
const FP_MOUTH_ROT_DEG := Vector3(-18.0, 12.0, 0.0)   # tangage (bas), lacet (vers la gauche)
## Placement sur le corps (vue des autres), relatif au repère « Mouth » de la tête :
const TP_MOUTH_OFFSET := Vector3(0.02, -0.01, 0.0)
const TP_MOUTH_ROT_DEG := Vector3(12.0, -10.0, 0.0)
const SWAY_RAD := Vector3(0.30, 0.42, 0.22)   # tangage, lacet, roulis max (rad) : « vagues » lentes et amples
const FP_SWAY_LAG := 0.4   # part du balancement caméra que le joint FPS ne suit pas (0 = collé à l'écran)
const AIM_HIDE := 0.15   # au-delà de ce taux de visée, le joint FPS est caché (il traverserait l'arme)

# --- serveur ---
var _lighting: Dictionary = {}      # peer_id -> joint id en cours d'allumage
var _mouth_until: Dictionary = {}   # peer_id -> heure de fin (serveur)
var _mouth_id: Dictionary = {}      # peer_id -> type de joint à la bouche (serveur)

# --- tous les clients ---
var _mouth: Dictionary = {}         # peer_id -> {left, nodes: Array}

# --- client local ---
var _high_left := 0.0
var _high_strength := 0.0
var _high_fade := 10.0
var _time := 0.0
var _sway_applied := Vector3.ZERO
var _sway_last := Vector3.ZERO   # rotation de la caméra laissée par nous à l'image précédente
var _sway_camera: Camera3D
var _overlay_layer: CanvasLayer
var _overlay_mat: ShaderMaterial
var _hidden_pack: Array = []
var _forced_stick: Node3D

## Recettes du mod à ajouter aux établis qui ont une liste blanche (ex. établi de l'appart).
const BENCH_RECIPES: PackedStringArray = ["rolling_tray"]

func _ready() -> void:
	print(TAG, "chargé, ", JOINTS.size(), " type(s) de joint")
	_build_overlay()
	_apply_icons()
	# ItemDB rechargé (après le démarrage) : les objets sont recréés, on remet nos icônes
	var db := get_node_or_null(^"/root/ItemDB")
	if db != null and db.has_signal(&"database_loaded"):
		db.connect(&"database_loaded", _apply_icons)
	process_priority = 100   # après les bras FPS du jeu, pour avoir le dernier mot sur le visuel
	get_tree().node_added.connect(_on_node_added)
	multiplayer.peer_connected.connect(func(peer: int) -> void:
		if _is_server():
			get_tree().create_timer(8.0).timeout.connect(_sync_peer.bind(peer)))
	for n: Node in get_tree().get_nodes_in_group(&"crafting_station"):
		_patch_bench(n)

## Icônes 32x32 rendues depuis les modèles d'enzo (.ctex = WebP sans perte).
## Posées à l'exécution : si une icône manque, l'objet garde l'icône du jeu.
const ICONS := { &"joint_classic": "amnesia_joint.ctex", &"joint_mac1": "mac1_joint.ctex", &"joint_purple": "purple_joint.ctex", &"rolling_tray": "rolling_tray.ctex" }

func _apply_icons() -> void:
	var db := get_node_or_null(^"/root/ItemDB")
	if db == null:
		return
	for id: StringName in ICONS:
		var tint: Color = (JOINTS.get(id, {}) as Dictionary).get("tint", Color(1, 1, 1))
		var tex := _load_icon("res://mods/hood_joints/icons/" + String(ICONS[id]), tint)
		var item: Variant = db.call("get_item", id)
		if tex != null and item != null:
			item.set("icon", tex)
		else:
			print(TAG, "icône non chargée : ", id)

func _load_joint_glb(spec: Dictionary) -> Node3D:
	var m := ModelSlot.load_glb(String(spec.get("glb", "")))
	if m == null and spec.has("glb_fallback"):
		m = ModelSlot.load_glb(String(spec["glb_fallback"]))
	return m

func _load_icon(path: String, tint := Color(1, 1, 1)) -> Texture2D:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() <= 56:
		return null
	var img := Image.new()
	if img.load_webp_from_buffer(bytes.slice(56)) != OK:
		return null
	if tint != Color(1, 1, 1):
		img.convert(Image.FORMAT_RGBA8)
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(c.r * tint.r, c.g * tint.g, c.b * tint.b, c.a))
	return ImageTexture.create_from_image(img)

## Assombrit/teinte les matériaux d'un modèle (copie des matériaux, l'original reste intact).
## La braise (Ember) garde sa couleur.
func _tint_model(root: Node, tint: Color) -> void:
	if root == null or tint == Color(1, 1, 1):
		return
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or String(mi.name).contains("Ember") or String(mi.get_parent().name).contains("Ember"):
			continue
		for i in mi.mesh.get_surface_count():
			var base := (mi.get_surface_override_material(i) if mi.get_surface_override_material(i) != null else mi.mesh.surface_get_material(i)) as BaseMaterial3D
			if base == null:
				continue
			var m := base.duplicate() as BaseMaterial3D
			m.albedo_color = Color(base.albedo_color.r * tint.r, base.albedo_color.g * tint.g, base.albedo_color.b * tint.b, base.albedo_color.a)
			mi.set_surface_override_material(i, m)

## Fumée au bout du joint à la bouche : les particules héritent de la vitesse du joueur,
## sinon en courant elles restent sur place derrière lui et on n'en voit qu'une.
func _tune_smoke(joint: Node) -> void:
	if not is_instance_valid(joint):
		return
	var fx := joint.find_child("TipSmoke", true, false) as GPUParticles3D
	if fx == null or fx.process_material == null:
		return
	var pm := fx.process_material.duplicate() as ParticleProcessMaterial
	if pm == null:
		return
	if "inherit_velocity_ratio" in pm:
		pm.set("inherit_velocity_ratio", 0.9)
	fx.process_material = pm
	fx.amount = 26
	volume_smoke(fx, 1.0)
	fx.restart()

## Fumée avec du volume (demande d'enzo) : tailles très variées, et chaque bouffée grossit
## nettement en s'éloignant pendant qu'elle s'efface. Sert aux joints et aux cigarettes.
static func volume_smoke(fx: GPUParticles3D, k: float) -> void:
	if fx == null or fx.has_meta(&"hj_volume"):
		return
	fx.set_meta(&"hj_volume", true)
	var pm := fx.process_material as ParticleProcessMaterial
	if pm != null:
		pm = pm.duplicate() as ParticleProcessMaterial
		pm.scale_min = 0.35 * k
		pm.scale_max = 1.9 * k
		var sc := Curve.new()
		sc.max_value = 5.0
		sc.add_point(Vector2(0.0, 0.35))
		sc.add_point(Vector2(0.3, 1.3))
		sc.add_point(Vector2(0.7, 2.8))
		sc.add_point(Vector2(1.0, 4.0))
		var st := CurveTexture.new()
		st.curve = sc
		pm.scale_curve = st
		fx.process_material = pm
	var q := fx.draw_pass_1 as QuadMesh
	if q != null:
		q = q.duplicate() as QuadMesh
		q.size *= 1.25
		fx.draw_pass_1 = q
	fx.visibility_aabb = fx.visibility_aabb.grow(0.6)

## Plateau de roulage : fenêtre de craft épurée (pas de texte « l'objet fabriqué
## apparaît ici », juste le bouton pour prendre).
var _craft_wins: Array = []   # une fenêtre de craft par établi/plateau dans le jeu

func _tick_craft_window() -> void:
	# la fenêtre peut exister avant le mod (autoload du jeu) : on la demande à UIManager
	var ui := get_node_or_null(^"/root/UIManager")
	if ui != null and ui.has_method("find_window"):
		var w: Variant = ui.call("find_window", &"crafting")
		if w != null and is_instance_valid(w) and not _craft_wins.has(w):
			_craft_wins.append(w)
	for i in range(_craft_wins.size() - 1, -1, -1):
		var w: Variant = _craft_wins[i]
		if not is_instance_valid(w):
			_craft_wins.remove_at(i)
			continue
		_tidy_craft_window(w as Node)

func _tidy_craft_window(win: Node) -> void:
	if not (win as CanvasItem).is_visible_in_tree():
		return
	var tray := win.get("output_tray") as Control
	if tray == null:
		return
	var station: Variant = win.get("_station")
	var ours := station != null and is_instance_valid(station) \
		and StringName(station.get("station_id")) == &"rolling_tray"
	_tidy_second_input(win, ours)
	if ours:
		# plateau : la zone « objet fabriqué / PRENDRE » n'apparaît que quand il y a à prendre
		tray.visible = bool(station.call("has_pending_output"))
		tray.set_meta(&"hj_tray_hidden", true)
	elif tray.has_meta(&"hj_tray_hidden"):
		tray.remove_meta(&"hj_tray_hidden")
		tray.visible = not (win.has_method("_is_tabletop") and bool(win.call("_is_tabletop")))

## Plateau : recette à un seul ingrédient → pas de « + » ni de case vide.
func _tidy_second_input(win: Node, ours: bool) -> void:
	var icon_b := win.get("input_b_icon") as Control
	var icon_a := win.get("input_a_icon") as Control
	if icon_b == null or icon_a == null:
		return
	# la « case » du 2e ingrédient = l'ancêtre de l'icône B qui ne contient pas l'icône A
	var chip: Control = icon_b
	while chip.get_parent() is Control and not (chip.get_parent() as Node).is_ancestor_of(icon_a):
		chip = chip.get_parent() as Control
	var row := chip.get_parent() as Node
	var plus: Control = null
	if row != null:
		for c: Node in row.get_children():
			if c is Label and (c as Label).text.strip_edges() == "+":
				plus = c as Control
				break
	var recipe: Variant = win.get("_selected")
	var single := recipe != null and StringName(recipe.get("input_b_id")) == &""
	var drop := ours and single
	for n: Control in [chip, plus]:
		if n == null:
			continue
		if drop:
			n.visible = false
			n.set_meta(&"hj_b_hidden", true)
		elif n.has_meta(&"hj_b_hidden"):
			n.remove_meta(&"hj_b_hidden")
			n.visible = true

func _on_node_added(n: Node) -> void:
	if n is GPUParticles3D and (n.name == &"TipSmoke" or n.name == &"MouthSmoke"):
		volume_smoke.call_deferred(n, 1.2 if n.name == &"MouthSmoke" else 1.0)
	if n.get_script() != null and (n.get_script() as Script).resource_path == "res://scripts/ui/crafting_window.gd":
		_craft_wins.append(n)
	if n is StaticBody3D and "allowed_recipe_ids" in n:
		_patch_bench.call_deferred(n)

func _patch_bench(n: Node) -> void:
	if not is_instance_valid(n) or not ("allowed_recipe_ids" in n):
		return
	if StringName(n.get("station_id")) != &"crafting_table":
		return
	var allowed: PackedStringArray = n.get("allowed_recipe_ids")
	if allowed.is_empty():
		return  # pas de liste blanche : l'établi montre déjà toutes les recettes
	var changed := false
	for id: String in BENCH_RECIPES:
		if not allowed.has(id):
			allowed.append(id)
			changed = true
	if changed:
		n.set("allowed_recipe_ids", allowed)
		print(TAG, "recette du plateau ajoutée à l'établi ", n.name)

func _physics_process(_delta: float) -> void:
	if _is_server():
		_server_tick()

func _process(delta: float) -> void:
	_time += delta
	var p = _local_player()
	_tick_high(p, delta)
	_tick_joint_visual(p)
	_tick_mouth(delta)
	_tick_craft_window()   # chaque image : le jeu peut réafficher la zone « prendre » à tout moment

# ===================== SERVEUR =====================

func _is_server() -> bool:
	return multiplayer.multiplayer_peer == null or multiplayer.is_server()

func _networked() -> bool:
	return multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)

func _server_tick() -> void:
	var now := Time.get_ticks_msec() * 0.001
	for pid: int in _mouth_until.keys():
		if now >= float(_mouth_until[pid]):
			_mouth_until.erase(pid)
			_mouth_id.erase(pid)

func _server_start(pid: int) -> void:
	var p = _player_by_peer(pid)
	if p == null or _lighting.has(pid):
		return
	if _mouth_until.has(pid):
		_tell(p, "You already have a joint in your mouth.")
		return
	var id := _selected(p)
	if not JOINTS.has(id) or bool(p.net_smoking) or p.is_dead() or p.is_in_vehicle():
		return
	if p.has_method("is_weapon_holstered") and bool(p.is_weapon_holstered()):
		return
	var inv: Variant = p.get("inventory")
	if inv == null or int(inv.count_of(id)) <= 0:
		return
	_lighting[pid] = id
	p.call("_begin_smoke")   # anim d'allumage du jeu (une bouffée), son compris
	get_tree().create_timer(LIGHT_SECONDS).timeout.connect(_server_to_mouth.bind(pid))

func _server_to_mouth(pid: int) -> void:
	var id: Variant = _lighting.get(pid)
	_lighting.erase(pid)
	var p = _player_by_peer(pid)
	if id == null or p == null:
		return
	if bool(p.net_smoking):
		p.net_smoking = false   # la main lâche le joint : il passe à la bouche
	var inv: Variant = p.get("inventory")
	if inv == null or not bool(inv.remove(id, 1)):
		return
	var spec: Dictionary = JOINTS[id]
	_mouth_until[pid] = Time.get_ticks_msec() * 0.001 + float(spec["seconds"])
	_mouth_id[pid] = id
	# Mains vides : sinon le joint suivant de la pile revient en main pendant
	# que celui-ci est à la bouche (effet « joint dupliqué »). On range la pile
	# comme la touche « ranger » du jeu ; resélectionner l'emplacement la ressort.
	if StringName(inv.call("selected_item_id")) == id and p.has_method("_server_set_holster"):
		p.call("_server_set_holster", true)
	if _networked():
		_rpc_mouth.rpc(pid, id)
	else:
		_rpc_mouth(pid, id)

## Un joueur qui se connecte en cours de route voit les joints déjà à la bouche.
func _sync_peer(peer: int) -> void:
	var now := Time.get_ticks_msec() * 0.001
	for pid: int in _mouth_until.keys():
		_rpc_mouth_left.rpc_id(peer, pid, _mouth_id.get(pid, &"joint_classic"), float(_mouth_until[pid]) - now)

func _tell(p, text: String) -> void:
	if bool(p.is_local):
		var ui := get_node_or_null(^"/root/UIManager")
		if ui != null:
			ui.call("toast", text)
	elif _networked():
		_rpc_toast.rpc_id(int(p.peer_id), text)

@rpc("authority", "call_remote", "reliable")
func _rpc_toast(text: String) -> void:
	var ui := get_node_or_null(^"/root/UIManager")
	if ui != null:
		ui.call("toast", text)

func _selected(p) -> StringName:
	var inv: Variant = p.get("inventory")
	if inv == null:
		return &""
	return inv.selected_item_id()

@rpc("any_peer", "call_remote", "reliable")
func _rpc_request() -> void:
	if _is_server():
		_server_start(multiplayer.get_remote_sender_id())

## Clic avec un joint en main : géré par le mod (avant le jeu).
func _input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"use_item") or event.is_echo():
		return
	var p = _local_player()
	if p == null or not JOINTS.has(_selected(p)):
		return
	var ui := get_node_or_null(^"/root/UIManager")
	if ui != null and ui.has_method("gameplay_has_focus") and not bool(ui.call("gameplay_has_focus")):
		return
	get_viewport().set_input_as_handled()
	if _is_server():
		_server_start(int(p.peer_id))
	else:
		_rpc_request.rpc_id(1)

@rpc("authority", "call_local", "reliable")
func _rpc_mouth(pid: int, id: StringName) -> void:
	var spec: Dictionary = JOINTS.get(id, {})
	if spec.is_empty():
		return
	_start_mouth(pid, id, float(spec["seconds"]), true)

@rpc("authority", "call_remote", "reliable")
func _rpc_mouth_left(pid: int, id: StringName, left: float) -> void:
	if left > 0.5:
		_start_mouth(pid, id, left, false)

func _start_mouth(pid: int, id: StringName, seconds: float, fresh: bool) -> void:
	var spec: Dictionary = JOINTS[id]
	var p = _player_by_peer(pid)
	if p == null:
		return
	_clear_mouth(pid)
	_mouth[pid] = {"left": seconds, "nodes": [], "spec": spec, "settle": 4.0 if fresh else 0.0}
	if fresh:
		var buffs: Variant = p.get("buffs")
		if buffs != null and buffs.has_method("hw_add"):
			# effet nommé (« MAC 1 JOINT » dans la barre des buffs), géré par hood_weed
			buffs.call("hw_add", String(spec["label"]), {"regen": float(spec["regen_power"]),
				"speed": float(spec["speed_power"]), "jump": float(spec.get("jump_power", 0.0))}, seconds)
		else:
			_apply_regen(p, spec)
			_apply_speed(p, spec)
		if bool(p.is_local):
			_high_strength = float(spec["high_strength"])
			_high_fade = float(spec["high_fade"])
			_high_left = seconds + _high_fade
			set_high_palette(spec.get("strain", &"amnesia"))

## Le buff « regen » du jeu (celui de la bouteille d'eau), plus fort et sur toute la durée.
func _apply_regen(p, spec: Dictionary) -> void:
	var buffs: Variant = p.get("buffs")
	if buffs == null:
		return
	var active: Dictionary = buffs.get("_active")
	var cur: Dictionary = active.get(&"regen", {})
	var secs := float(spec["seconds"])
	active[&"regen"] = {
		"power": maxf(float(spec["regen_power"]), float(cur.get("power", 0.0))),
		"left": maxf(secs, float(cur.get("left", 0.0))),
		"seconds": maxf(secs, float(cur.get("seconds", 0.0))),
	}
	buffs.set_process(true)

## Bonus de vitesse (buff « speed » du jeu, celui du café), pendant la durée du joint.
func _apply_speed(p, spec: Dictionary) -> void:
	var power := float(spec.get("speed_power", 0.0))
	var buffs: Variant = p.get("buffs")
	if power <= 0.0 or buffs == null:
		return
	var active: Dictionary = buffs.get("_active")
	var cur: Dictionary = active.get(&"speed", {})
	var secs := float(spec["seconds"])
	active[&"speed"] = {
		"power": maxf(power, float(cur.get("power", 0.0))),
		"left": maxf(secs, float(cur.get("left", 0.0))),
		"seconds": maxf(secs, float(cur.get("seconds", 0.0))),
	}
	buffs.set_process(true)

func _player_by_peer(pid: int) -> Node:
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		if int(node.get("peer_id")) == pid:
			return node
	return null

# ===================== JOINT À LA BOUCHE (tous les clients) =====================

func _tick_mouth(delta: float) -> void:
	for pid: int in _mouth.keys():
		var m: Dictionary = _mouth[pid]
		m["left"] = float(m["left"]) - delta
		var p = _player_by_peer(pid)
		if float(m["left"]) <= 0.0 or p == null or bool(p.is_dead()):
			_clear_mouth(pid)
			continue
		if bool(p.is_local):
			_settle_hands(p, m, delta)
		# (ré)attache les modèles si besoin (respawn, changement de corps...)
		var nodes: Array = m["nodes"]
		var alive := nodes.filter(func(n): return is_instance_valid(n))
		if alive.size() != nodes.size() or nodes.is_empty():
			for n: Variant in alive:
				(n as Node).queue_free()
			m["nodes"] = _attach_mouth_models(p, m["spec"])
		# vue FPS : on cache le joint quand on vise (il traverserait l'arme)
		if bool(p.is_local):
			var hand: Variant = p.get("hand")
			var aim := float(hand.call("aim_blend")) if hand != null and is_instance_valid(hand) and hand.has_method("aim_blend") else 0.0
			# 3e personne (voiture, skate, vue externe) : seul le joint du corps reste visible
			var show_fp := aim < AIM_HIDE and not _third_person_view(p)
			for n: Variant in m["nodes"]:
				if is_instance_valid(n) and (n as Node).has_meta(&"hj_fp"):
					(n as Node3D).visible = show_fp
		# la braise baisse doucement jusqu'à la fin
		var burn := clampf(float(m["left"]) / float(m["spec"]["seconds"]), 0.0, 1.0)
		for n: Variant in m["nodes"]:
			if not is_instance_valid(n):
				continue
			var j := (n as Node).get_node_or_null(^"Joint")
			if j != null and j.has_method("set_ember_glow"):
				j.call("set_ember_glow", 0.8 + 0.5 * absf(sin(_time * 0.8)) * burn)

## Mains vides une fois le joint à la bouche, même avec d'autres joints dans la pile.
## Le jeu remet l'objet en main à la fin de l'animation de la cigarette : on range
## donc la pile (comme la touche « ranger ») pendant les premières secondes, puis on
## s'assure que la main affiche bien « rien » tant que la pile est rangée.
func _settle_hands(p, m: Dictionary, delta: float) -> void:
	var hand: Variant = p.get("hand")
	if hand == null or not is_instance_valid(hand):
		return
	var busy := bool(hand.call("is_consuming")) or bool(p.get("net_smoking"))
	var joint_selected := JOINTS.has(_selected(p))
	if float(m["settle"]) > 0.0:
		m["settle"] = float(m["settle"]) - delta
		if joint_selected and not busy and not bool(p.call("is_weapon_holstered")) and bool(p.call("can_holster")):
			p.call("request_toggle_holster")
			return
	if not joint_selected or busy or not bool(p.call("is_weapon_holstered")):
		return
	var arms: Node = hand.get_parent().get_node_or_null(^"ArmsView") if hand.get_parent() != null else null
	m["fix_cd"] = float(m.get("fix_cd", 0.0)) - delta
	if float(m["fix_cd"]) > 0.0:
		return
	if arms != null and arms.has_method("holds_cig_pack") and bool(arms.call("holds_cig_pack")):
		m["fix_cd"] = 0.5
		p.call("_apply_local_hand_item", &"")

func _clear_mouth(pid: int) -> void:
	var m: Variant = _mouth.get(pid)
	_mouth.erase(pid)
	if m == null:
		return
	for n: Variant in m["nodes"]:
		if is_instance_valid(n):
			(n as Node).queue_free()

func _attach_mouth_models(p, spec: Dictionary) -> Array:
	var out: Array = []
	# corps (vu par les autres, et par soi-même en vue 3e personne)
	var ch: Variant = p.get("character")
	if ch != null and is_instance_valid(ch):
		if ch.get("mouth_anchor") == null and (ch as Node).has_method("_ensure_smoke_anchors"):
			ch.call("_ensure_smoke_anchors")
		var anchor: Variant = ch.get("mouth_anchor")
		if anchor is Node3D:
			var tp := _make_mouth_joint(spec, TP_MOUTH_OFFSET, TP_MOUTH_ROT_DEG, not bool(p.is_local), false)
			if tp != null:
				_copy_layers(tp, ch as Node)
				(anchor as Node3D).add_child(tp)
				out.append(tp)
	# vue FPS du joueur local
	if bool(p.is_local):
		var mouth: Variant = p.get("mouth")
		if mouth is Node3D:
			var fp := _make_mouth_joint(spec, FP_MOUTH_OFFSET, FP_MOUTH_ROT_DEG, true, true)
			if fp != null:
				var hand: Variant = p.get("hand")
				var arms: Node = hand.get_parent().get_node_or_null(^"ArmsView") if hand != null and hand.get_parent() != null else null
				if arms != null:
					_copy_layers(fp, arms)
				fp.set_meta(&"hj_fp", true)
				# accroché à la caméra (pas à la tête) : il suit les vagues du joint
				# au lieu de balayer l'écran ; FP_SWAY_LAG en laisse passer un peu
				var cam: Variant = p.get("camera")
				if cam is Camera3D and (cam as Node).get_parent() is Node3D:
					var c := cam as Camera3D
					var rest := (c.get_parent() as Node3D).global_transform   # caméra FPS : position et rotation de repos nulles
					fp.transform = rest.affine_inverse() * (mouth as Node3D).global_transform * fp.transform
					fp.set_meta(&"hj_base", fp.transform)
					c.add_child(fp)
				else:
					(mouth as Node3D).add_child(fp)
				out.append(fp)
	return out

## Joint autonome : modèle joint.glb + script Cigarette du jeu (fumée au bout, braise).
## Son axe +Z part de la bouche vers le bout qui brûle ; on le tourne vers l'avant (-Z).
func _make_mouth_joint(spec: Dictionary, offset: Vector3, rot_deg: Vector3, smoke: bool, forward_is_minus_z: bool) -> Node3D:
	var holder := Node3D.new()
	holder.name = "HoodJointMouth"
	var model := _load_joint_glb(spec)
	var joint: Node3D = null
	if model != null:
		joint = model.find_child("Joint", true, false) as Node3D
		if joint == null:
			joint = model
	if joint == null:
		holder.free()
		return null
	if joint != model:
		joint.get_parent().remove_child(joint)
		joint.owner = null   # sinon avertissement « owner inconsistent » à l'ajout
		model.queue_free()
	_tint_model(joint, spec.get("tint", Color(1, 1, 1)))
	joint.set_script(load("res://scripts/items/cigarette.gd"))
	joint.name = "Joint"
	# caméra : l'avant est -Z ; os de la tête : l'avant est +Z (repère Mouth à z = 0,14)
	var facing := Basis(Vector3.UP, PI) if forward_is_minus_z else Basis.IDENTITY
	var tilt := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	holder.transform = Transform3D(tilt * facing, offset)
	holder.add_child(joint)
	if joint.has_method("set_tip_emitting"):
		if smoke:
			joint.call_deferred("set_tip_emitting", true)
			_tune_smoke.call_deferred(joint)
		else:   # pas de fumée en double devant la caméra du joueur local
			var ember := joint.find_child("Ember", true, false) as Node3D
			if ember != null:
				ember.set_deferred("visible", true)
	for gi: Node in joint.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return holder

## Reprend les calques de rendu d'un mesh de référence (bras FPS ou corps), pour que le
## joint FPS ne soit vu que par la caméra FPS, et celui du corps comme le corps.
func _copy_layers(target: Node3D, ref: Node) -> void:
	var layers := 0
	for gi: Node in ref.find_children("*", "GeometryInstance3D", true, false):
		if (gi as GeometryInstance3D).visible and not gi.has_meta(&"hj_model_part"):
			layers = (gi as GeometryInstance3D).layers
			break
	if layers == 0:
		return
	for gi: Node in target.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).layers = layers

# ===================== CLIENT LOCAL =====================

func _local_player() -> Node:
	var ui := get_node_or_null(^"/root/UIManager")
	if ui == null:
		return null
	var p: Variant = ui.get("local_player")
	return p if p != null and is_instance_valid(p) else null

func _tick_high(p, delta: float) -> void:
	if p == null or p.is_dead():
		_high_left = 0.0
	if _high_left > 0.0:
		_high_left = maxf(0.0, _high_left - delta)
	# fondu de sortie après la fin du joint
	var k := _high_strength * clampf(_high_left / maxf(_high_fade, 0.1), 0.0, 1.0)
	# balancement lent : la visée suit la caméra, donc ça gêne vraiment le tir
	var cam: Camera3D = p.get("camera") if p != null else null
	if _sway_camera != null and _sway_camera != cam and is_instance_valid(_sway_camera):
		_sway_camera.rotation = _sway_base(_sway_camera)
		_sway_applied = Vector3.ZERO
	_sway_camera = cam
	if cam != null and (k > 0.0 or _sway_applied != Vector3.ZERO):
		# houle : deux sinus lents par axe, et une amplitude qui monte et redescend
		var t := _time * 1.6
		var swell := 0.8 + 0.2 * sin(t * 0.23)
		var off := Vector3(
			(sin(t * 0.47) + 0.45 * sin(t * 0.83 + 1.1)) / 1.45 * SWAY_RAD.x,
			(sin(t * 0.36 + 1.3) + 0.5 * sin(t * 0.71 + 0.2)) / 1.5 * SWAY_RAD.y,
			(sin(t * 0.29 + 0.4) + 0.4 * sin(t * 0.63 + 2.0)) / 1.4 * SWAY_RAD.z) * k * swell
		cam.rotation = _sway_base(cam) + off
		_sway_applied = off
		_sway_last = cam.rotation
		# joint FPS (accroché à la caméra) : on rend une petite part du balancement
		var m: Variant = _mouth.get(int(p.peer_id)) if p != null else null
		if m != null:
			var lag := Basis.from_euler(-off * FP_SWAY_LAG)
			for n: Variant in m["nodes"]:
				if is_instance_valid(n) and (n as Node).has_meta(&"hj_base"):
					(n as Node3D).transform = Transform3D(lag, Vector3.ZERO) * Transform3D((n as Node).get_meta(&"hj_base"))
	# filtre d'écran
	if _overlay_mat != null:
		_overlay_mat.set_shader_parameter("strength", k)
		_overlay_mat.set_shader_parameter("t", _time)
		_overlay_layer.visible = k > 0.001

## Couleurs de l'effet visuel (appelé aussi par hood_weed pour les bangs).
func set_high_palette(strain: StringName) -> void:
	if _overlay_mat == null:
		return
	var pal: Array = PALETTES.get(strain, PALETTES[&"amnesia"])
	for i in 3:
		var c: Color = pal[i]
		_overlay_mat.set_shader_parameter(["col_a", "col_b", "col_c"][i], Vector3(c.r, c.g, c.b))

func _build_overlay() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.name = "HighOverlay"
	_overlay_layer.layer = 1
	_overlay_layer.visible = false
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float strength = 0.0;
uniform float t = 0.0;
uniform vec3 col_a = vec3(0.92, 1.10, 0.88);
uniform vec3 col_b = vec3(1.08, 0.88, 1.12);
uniform vec3 col_c = vec3(1.12, 1.0, 0.82);
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float pulse = 0.65 + 0.35 * sin(t * 0.9);
	float wob = sin(t * 0.8 + uv.y * 6.0) * 0.004 * strength;
	vec2 off = c * 0.014 * strength * pulse + vec2(wob, 0.0);
	vec3 col = vec3(texture(screen_tex, uv + off).r, texture(screen_tex, uv).g, texture(screen_tex, uv - off).b);
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(l), col, 1.0 + 0.75 * strength);
	// teinte qui dérive lentement entre les trois couleurs de la variété
	vec3 tint = col_a;
	tint = mix(tint, col_b, 0.5 + 0.5 * sin(t * 0.31));
	tint = mix(tint, col_c, 0.35 + 0.35 * sin(t * 0.17 + 2.0));
	col *= mix(vec3(1.0), tint, 0.85 * strength);
	float v = smoothstep(0.95, 0.25, length(c));
	col *= mix(1.0, v, 0.6 * strength);
	COLOR = vec4(col, 1.0);
}
"""
	_overlay_mat = ShaderMaterial.new()
	_overlay_mat.shader = sh
	rect.material = _overlay_mat
	_overlay_layer.add_child(rect)
	add_child(_overlay_layer)

## Visuel : le jeu affiche une cigarette quand on fume. Si un joint est en main,
## on cache le paquet (vue FPS) et on remplace la cigarette par joint.glb
## (vue FPS + vue des autres joueurs). Sans joint.glb : cigarette blanchie et épaissie.
func _tick_joint_visual(p) -> void:
	var want: Dictionary = {}
	var arms: Node = null
	if p != null:
		want = JOINTS.get(_selected(p), {})
		var hand: Variant = p.get("hand")
		if hand != null and hand.get_parent() != null:
			arms = hand.get_parent().get_node_or_null(^"ArmsView")
	var stick: Node3D = null
	var pack: Node3D = null
	if arms != null and arms.has_method("cig_stick"):
		stick = arms.call("cig_stick")
		pack = arms.call("cig_pack")
	if not want.is_empty():
		if pack != null and _hidden_pack.is_empty():
			for gi: Node in pack.find_children("*", "GeometryInstance3D", true, false):
				if (gi as GeometryInstance3D).visible:
					(gi as GeometryInstance3D).visible = false
					_hidden_pack.append(gi)
	else:
		for gi: Variant in _hidden_pack:
			if is_instance_valid(gi):
				(gi as GeometryInstance3D).visible = true
		_hidden_pack.clear()
	_set_joint_look(stick, want)
	# Pas de paquet à ouvrir avec un joint : on le garde en main pendant toute
	# l'animation (le jeu ne montre la cigarette qu'entre les images 13 et 97).
	if stick != null and is_instance_valid(stick):
		var holding := not want.is_empty() and bool(arms.call("holds_cig_pack"))
		# Joint déjà à la bouche : pas de deuxième joint en main.
		if holding and p != null and _mouth.has(int(p.peer_id)) and not bool(arms.get("_cig_lit")):
			stick.visible = false
			holding = false
			_forced_stick = stick
		if holding:
			stick.visible = true
			_forced_stick = stick
		elif _forced_stick == stick:
			stick.visible = bool(arms.get("_cig_lit"))
			_forced_stick = null
	# vue 3e personne (soi-même et les autres joueurs)
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var ch: Variant = node.get("character")
		if ch == null or not is_instance_valid(ch):
			continue
		var cig: Variant = ch.get("_cigarette")
		if cig == null or not is_instance_valid(cig):
			continue
		var held: StringName = node.get("held_item_id") if node.get("held_item_id") != null else &""
		if bool(node.get("is_local")):
			held = _selected(node)
		_set_joint_look(cig, JOINTS.get(held, {}))

func _set_joint_look(cig: Node3D, spec: Dictionary) -> void:
	if cig == null or not is_instance_valid(cig):
		return
	var styled: bool = cig.has_meta(&"hj_on")
	if spec.is_empty():
		if styled:
			_restore_look(cig)
		return
	if styled and cig.get_meta(&"hj_on") == _look_key(spec):
		return
	if styled:
		_restore_look(cig)
	_apply_look(cig, spec)

func _apply_look(cig: Node3D, spec: Dictionary) -> void:
	var meshes: Array = []
	for n: Node in cig.find_children("*", "MeshInstance3D", true, false):
		if not n.has_meta(&"hj_model_part"):
			meshes.append(n)
	cig.set_meta(&"hj_on", _look_key(spec))
	var model := _load_joint_glb(spec)
	if model != null and not meshes.is_empty():
		# axe long de la cigarette, orienté vers le bout qui brûle (nœud Tip)
		var inv := cig.global_transform.affine_inverse()
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in meshes:
			var b := (inv * mi.global_transform) * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		var axis := box.get_longest_axis_index()
		var dir := Vector3.ZERO
		dir[axis] = 1.0
		var length := box.size[axis]
		var center := box.get_center()
		var tip: Variant = cig.get("tip")
		if tip is Node3D and (tip as Node3D).is_inside_tree():
			if ((inv * (tip as Node3D).global_position) - center).dot(dir) < 0.0:
				dir = -dir
		var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
		var x := up.cross(dir).normalized()
		var y := dir.cross(x)
		var k := length * float(spec.get("length_scale", 1.15)) / float(spec.get("glb_length", 0.09))
		model.transform = Transform3D(Basis(x * k, y * k, dir * k), center - dir * length * 0.5)
		model.name = "JointModel"
		_tint_model(model, spec.get("tint", Color(1, 1, 1)))
		for part: Node in model.find_children("*", "GeometryInstance3D", true, false):
			part.set_meta(&"hj_model_part", true)
			(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cig.add_child(model)
		cig.set_meta(&"hj_model", model)
		for mi: MeshInstance3D in meshes:
			if mi.visible:
				mi.visible = false
				mi.set_meta(&"hj_hidden", true)
		return
	# repli sans modèle : cigarette blanchie et épaissie
	var paper := StandardMaterial3D.new()
	paper.albedo_color = spec.get("paper", Color.WHITE)
	paper.roughness = 0.9
	for mi: MeshInstance3D in meshes:
		if not String(mi.name).contains("Ember"):
			mi.material_override = paper
	cig.set_meta(&"hj_scale", cig.scale)
	cig.scale = cig.scale * Vector3(1.35, 1.35, 1.15)

func _look_key(spec: Dictionary) -> String:
	return "%s|%s" % [spec.get("glb", ""), spec.get("tint", Color(1, 1, 1))]

func _restore_look(cig: Node3D) -> void:
	var model: Variant = cig.get_meta(&"hj_model", null)
	if model != null and is_instance_valid(model):
		(model as Node).queue_free()
	for n: Node in cig.find_children("*", "MeshInstance3D", true, false):
		if n.has_meta(&"hj_hidden"):
			(n as MeshInstance3D).visible = true
			n.remove_meta(&"hj_hidden")
		if not n.has_meta(&"hj_model_part"):
			(n as MeshInstance3D).material_override = null
	if cig.has_meta(&"hj_scale"):
		cig.scale = cig.get_meta(&"hj_scale")
		cig.remove_meta(&"hj_scale")
	cig.remove_meta(&"hj_model")
	cig.remove_meta(&"hj_on")

