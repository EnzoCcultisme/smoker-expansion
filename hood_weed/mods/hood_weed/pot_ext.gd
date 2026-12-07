extends "res://scripts/ProductProduce/Canabis/canabis_pot.gd"
## Pot de cannabis étendu par hood_weed : il retient la variété plantée.
## Le mod remplace le script des pots du jeu par celui-ci (même code + ajouts).
## La variété est ajoutée à l'état du pot : sauvegardée et envoyée aux autres joueurs
## par le jeu lui-même (to_save_state / apply_save_state).

const Strains := preload("res://mods/hood_weed/strains.gd")
const Models := preload("res://mods/hood_weed/models.gd")

var strain: StringName = &"amnesia"

func _ready() -> void:
	super._ready()
	set_meta(&"hw_ext", true)
	set_process(true)
	set_physics_process(true)
	if Strains.DEBUG:
		print("[hood_weed] pot étendu prêt : ", name, " variété=", strain, " h/stade=", hours_per_stage)

# ---------- état (sauvegarde + réseau) ----------

func to_save_state() -> Dictionary:
	var d := super.to_save_state()
	d["strain"] = String(strain)
	return d

func apply_save_state(data: Variant) -> void:
	var known := false
	if typeof(data) == TYPE_DICTIONARY and (data as Dictionary).has("strain"):
		var s := StringName(str((data as Dictionary)["strain"]))
		strain = s if Strains.has(s) else Strains.DEFAULT
		known = true
	super.apply_save_state(data)
	# sauvegarde sans variété (mod absent ou en erreur) : on la retrouve à sa durée par stade
	if not known and has_seed:
		strain = Strains.DEFAULT
		for k: StringName in Strains.LIST:
			if is_equal_approx(hours_per_stage, Strains.hours_of(k)):
				strain = k
		for k: StringName in Strains.LIST:
			for h: Variant in Strains.legacy_hours(k):
				if is_equal_approx(hours_per_stage, float(h)):
					strain = k
	# la durée suit toujours la table des variétés (réglages changés après plantation)
	if has_seed:
		hours_per_stage = Strains.hours_of(strain)
	_apply_tint()

# ---------- affichage ----------

func readout_title() -> String:
	if has_seed:
		return "CANNABIS POT · %s" % Strains.label(strain).to_upper()
	return super.readout_title()

func _refresh_visuals() -> void:
	super._refresh_visuals()
	_apply_tint()

var _hw_last_log := ""
var _hw_shown: Node3D = null
var _hw_models: Dictionary = {}   # fichier glb -> nœud instancié sous PlantPoint

## Modèles propres à la variété (enzo) si présents, sinon modèles du jeu teintés.
func _apply_tint() -> void:
	var files := Strains.stage_models(strain)
	var custom := not files.is_empty() and Models.exists(String(files[mini(maxi(stage - 1, 0), files.size() - 1)]))
	var shown: Node3D = null
	if custom and has_seed and stage >= 1 and stage <= files.size() and _plant_point != null:
		var f := String(files[stage - 1])
		if not _hw_models.has(f):
			var m := Models.load_glb(f)
			if m != null:
				m.name = "HW_" + f.get_basename()
				var ref := Models.first_material(_stage_nodes[0] if not _stage_nodes.is_empty() else null)
				Models.restyle(m, ref)
				if Strains.DEBUG and ref is BaseMaterial3D:
					print("[hood_weed] pot ", name, " : ", f, " créé, couleur de référence ", (ref as BaseMaterial3D).albedo_color)
				for gi: Node in m.find_children("*", "GeometryInstance3D", true, false):
					(gi as GeometryInstance3D).layers = _hw_layers()
				_plant_point.add_child(m)
				_hw_models[f] = m
		shown = _hw_models.get(f)
	for f: String in _hw_models:
		var node: Node3D = _hw_models[f]
		if is_instance_valid(node):
			node.visible = node == shown
	var key := "%s:%d:%s" % [strain, stage, shown.name if shown != null else "jeu"]
	if Strains.DEBUG and key != _hw_last_log and has_seed:
		_hw_last_log = key
		print("[hood_weed] pot ", name, " ", Strains.label(strain), " stade ", stage, " -> modèle ", shown.name if shown != null else "du jeu (teinté)")
	_hw_shown = shown
	if shown != null:
		_hw_hide_game_stages()
		return
	var tint := Strains.tint_of(strain)
	for node: Node3D in _stage_nodes:
		if node == null:
			continue
		for m: Node in node.find_children("*", "MeshInstance3D", true, false):
			_tint_mesh(m as MeshInstance3D, tint)

func _tint_mesh(m: MeshInstance3D, tint: Color) -> void:
	if m == null or m.mesh == null:
		return
	if m.has_meta(&"hw_tint") and Color(m.get_meta(&"hw_tint")) == tint:
		return
	if not m.has_meta(&"hw_orig"):
		var orig: Array = []
		for i in m.get_surface_override_material_count():
			orig.append(m.get_surface_override_material(i))
		m.set_meta(&"hw_orig", orig)
	var orig_list: Array = m.get_meta(&"hw_orig")
	for i in m.get_surface_override_material_count():
		if tint == Color(1, 1, 1):
			m.set_surface_override_material(i, orig_list[i] if i < orig_list.size() else null)
			continue
		var base := (orig_list[i] if i < orig_list.size() and orig_list[i] != null else m.mesh.surface_get_material(i)) as BaseMaterial3D
		if base == null:
			continue
		var dark := base.duplicate() as BaseMaterial3D
		dark.albedo_color = Color(base.albedo_color.r * tint.r, base.albedo_color.g * tint.g, base.albedo_color.b * tint.b, base.albedo_color.a)
		m.set_surface_override_material(i, dark)
	m.set_meta(&"hw_tint", tint)

var _hw_hid_logged := false
func _hw_hide_game_stages() -> void:
	for node: Node3D in _stage_nodes:
		if node != null and node.visible:
			node.visible = false
			if Strains.DEBUG and not _hw_hid_logged:
				_hw_hid_logged = true
				print("[hood_weed] pot ", name, " : le jeu a réaffiché son modèle, remis le nôtre")

var _hw_seen_strain: StringName = &""
var _hw_seen_seed := false
var _hw_seen_stage := -1
var _hw_wait := randf() * 0.2

## Le jeu réaffiche parfois ses propres stades après nous (pousse en cours de partie) :
## 5 fois par seconde, on compare 3 valeurs ; on ne refait l'affichage que si elles changent.
## Vérification faite dans _physics_process : le jeu l'active lui-même pour les pots,
## alors que _process pouvait rester coupé quand le script est remplacé après coup.
func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	_hw_wait -= delta
	if _hw_wait > 0.0:
		return
	_hw_wait = 0.2
	if strain != _hw_seen_strain or has_seed != _hw_seen_seed or stage != _hw_seen_stage:
		_hw_seen_strain = strain
		_hw_seen_seed = has_seed
		_hw_seen_stage = stage
		_apply_tint()
	if _hw_shown != null and is_instance_valid(_hw_shown):
		if not has_seed:
			_hw_shown.visible = false
			_hw_shown = null
			return
		_hw_shown.visible = true
		_hw_hide_game_stages()

func _hw_layers() -> int:
	for node: Node3D in _stage_nodes:
		if node == null:
			continue
		for gi: Node in node.find_children("*", "GeometryInstance3D", true, false):
			return (gi as GeometryInstance3D).layers
	return 1

# ---------- plantation ----------

## Graine normale (code du jeu) : c'est de l'Amnesia.
func server_add_seed(player: Player) -> void:
	var before := has_seed
	super.server_add_seed(player)
	if has_seed and not before and (strain != Strains.DEFAULT or hours_per_stage != Strains.hours_of(Strains.DEFAULT)):
		strain = Strains.DEFAULT
		hours_per_stage = Strains.hours_of(strain)
		call(&"_broadcast")

@rpc("any_peer", "call_remote", "reliable")
func rpc_add_strain_seed(s: StringName) -> void:
	if not _hw_server():
		return
	server_add_strain_seed(_hw_sender(), s)

func server_add_strain_seed(player: Player, s: StringName) -> void:
	if player == null or not Strains.has(s):
		return
	if not has_soil:
		_hw_tell(player, "Needs soil first.")
		return
	if has_seed:
		_hw_tell(player, "Already planted.")
		return
	var seed_id := Strains.seed_of(s)
	if not bool(call(&"_holding", player, seed_id)):
		return
	if not player.inventory.remove(seed_id, 1):
		return
	has_seed = true
	stage = 0
	stage_time = 0.0
	_last_clock = (GameState.clock() if GameState != null else 0.0)
	strain = s
	hours_per_stage = Strains.hours_of(s)
	print("[hood_weed] ", Strains.label(s), " plantée, ", hours_per_stage, " h/stade")
	call(&"_broadcast", "seed")

# ---------- objet de test : plante au stade 4 (mod_main.TEST_GROW) ----------

@rpc("any_peer", "call_remote", "reliable")
func rpc_test_grow() -> void:
	if not _hw_server():
		return
	server_test_grow(_hw_sender())

func server_test_grow(player: Player) -> void:
	if player == null or player.inventory == null:
		return
	if not has_seed:
		_hw_tell(player, "Plant a seed first.")
		return
	if stage >= CanabisIds.STAGE_MAX:
		_hw_tell(player, "Already fully grown.")
		return
	if not player.inventory.remove(&"hw_test_grow", 1):
		return
	stage = CanabisIds.STAGE_MAX
	stage_time = 0.0
	_last_clock = (GameState.clock() if GameState != null else 0.0)
	call(&"_broadcast", "grow")

# ---------- récolte ----------

func server_harvest(player: Player) -> void:
	if player == null or not can_harvest():
		return
	if strain == Strains.DEFAULT:
		super.server_harvest(player)
		return
	var grown := Strains.grown_of(strain)
	var plant := (_plant_point.global_position if _plant_point != null else global_position) + global_basis.y * 0.35
	# comme le jeu (0.14.35) : poches pleines = on ne récolte pas, la plante reste
	if player.inventory == null or (player.inventory.has_method(&"space_for") and int(player.inventory.call(&"space_for", grown, 1)) < 1):
		player.call(&"_toast_owner", "Pockets full.", UIManager.ToastKind.WARN)
		return
	if player.inventory.add(grown, 1, {}, true) > 0:
		player.call(&"_toast_owner", "Pockets full.", UIManager.ToastKind.WARN)
		return
	player.call(&"server_item_fly", grown, plant)
	QuestLog.note_event(&"weed_harvested")
	print("[hood_weed] récolte ", Strains.label(strain))
	has_seed = false
	stage = 0
	stage_time = 0.0
	water = 0.0
	_last_clock = (GameState.clock() if GameState != null else 0.0)
	strain = Strains.DEFAULT
	hours_per_stage = Strains.hours_of(strain)
	call(&"_broadcast", "harvest")

# ---------- aides du mod (certaines fonctions du script du jeu n'existent pas à l'exécution) ----------

func _hw_server() -> bool:
	return multiplayer.multiplayer_peer == null or multiplayer.is_server()

func _hw_tell(player: Node, text: String) -> void:
	if player == null:
		return
	if bool(player.get("is_local")):
		UIManager.toast(text, UIManager.ToastKind.WARN, 1.6)
	elif multiplayer.multiplayer_peer != null:
		_hw_rpc_toast.rpc_id(int(player.get("peer_id")), text)

@rpc("authority", "call_remote", "reliable")
func _hw_rpc_toast(text: String) -> void:
	UIManager.toast(text, UIManager.ToastKind.WARN, 1.6)

func _hw_sender() -> Player:
	var peer := multiplayer.get_remote_sender_id()
	for n: Node in get_tree().get_nodes_in_group(&"player"):
		if int(n.get("peer_id")) == peer:
			return n as Player
	return null
