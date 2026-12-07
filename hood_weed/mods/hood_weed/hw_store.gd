extends "res://scripts/props/storage_container.gd"
## Jar / Large Bag posé (hood_weed) : petit meuble-stockage qui n'accepte que des têtes
## séchées d'une seule variété, jusqu'à sa capacité (1 tête = 1 g).
## - Le contenu est recopié dans l'identifiant du meuble (prop_item_id = hw_jar_amnesia_13) :
##   le ramasser ou le détruire rend exactement « Jar of Amnesia (13g) », le sauvegarder aussi.
## - Déposer un « Empty Bag » dedans le remplit de 5 g (rendu dans l'inventaire) ;
##   déposer un bag plein le vide dedans (on récupère le bag vide).

const Storage := preload("res://mods/hood_weed/storage.gd")
const Strains := preload("res://mods/hood_weed/strains.gd")
const Models := preload("res://mods/hood_weed/models.gd")
const TAG := "[hood_weed] "

@export var kind: StringName = &"jar"

var strain: StringName = &""
var grams := 0

func _ready() -> void:
	var start := StringName(get_meta(&"prop_item_id", &""))
	var per := maxi(1, ItemDB.max_stack(&"canabis_dry"))
	slot_count = maxi(1, ceili(float(Storage.cap(kind)) / float(per)))
	refund_item_id = start if start != &"" else Storage.id_of(kind, &"", 0)
	storage_label = Storage.name_of(kind, &"", 0)
	super._ready()
	if interactable != null:
		interactable.max_distance = 2.4
	if Storage.is_bang(kind):
		_hw_setup_bang()
	elif not has_meta(&"build_ghost"):
		# quête « Pack It Up » : compte comme la table d'emballage (mod_main._tick_pack_quest, repères)
		add_to_group(&"hw_container")
		add_to_group(&"canabis_packaging")
	if inventory == null:
		return
	if not inventory.changed.is_connected(_hw_changed):
		inventory.changed.connect(_hw_changed)
	# le contenu vient de l'identifiant (posé depuis l'inventaire ou rechargé)
	if _hw_server() and not has_meta(&"build_ghost"):
		var p := Storage.parse(start)
		inventory.clear()
		if not p.is_empty() and int(p["grams"]) > 0:
			inventory.add(Strains.dry_of(p["strain"]), int(p["grams"]))
	_hw_changed()

# Sauvegarde : celle du jeu (cases), utile aussi pour envoyer le contenu aux autres joueurs.
# L'identifiant fait foi : à l'apparition, le serveur reremplit le contenu depuis lui (_ready).

## Détruit : on rend le contenant avec son contenu (identifiant), donc on ne vide rien par terre.
func spill_contents() -> void:
	pass

func _hw_changed() -> void:
	var s := &""
	var g := 0
	for i in inventory.slots.size():
		var id := inventory.slot_id(i)
		if id == &"":
			continue
		var k := Strains.by_dry(id)
		if k != &"":
			s = k
			g += inventory.slot_count_at(i)
	strain = s
	grams = g
	var label := Storage.name_of(kind, strain, grams)
	if interactable != null:
		interactable.display_name = label
	storage_label = label
	_hw_show_model()
	var mdl := get_node_or_null(^"Model")
	if mdl != null:
		Models.set_fill(mdl, grams > 0)
	if _hw_server():
		var id := Storage.id_of(kind, strain, grams)
		refund_item_id = id
		set_meta(&"prop_item_id", id)
		SaveGame.mark_dirty(self)

# ---------- modèle selon le remplissage (modèles d'enzo) ----------

var _hw_model_file := ""

func _hw_show_model() -> void:
	var file := Storage.model_file(kind, strain, grams)
	if file == "" or file == _hw_model_file:
		return
	var packed := Models.grounded(file)
	if packed == null:
		return
	var old := get_node_or_null(^"Model")
	if old != null:
		remove_child(old)
		old.queue_free()
	var m := packed.instantiate()
	m.name = "Model"
	add_child(m)
	_hw_model_file = file
	m.visible = not _hw_taken

# ---------- ce qui entre ----------

func _server_exchange(peer: int, from_container: bool, from_index: int, to_container: bool, to_index: int) -> void:
	if not from_container and to_container:
		_hw_put(peer, from_index)
		return
	super._server_exchange(peer, from_container, from_index, to_container, to_index)

func _server_move(peer: int, from_container: bool, index: int) -> void:
	if not from_container:
		_hw_put(peer, index)
		return
	super._server_move(peer, from_container, index)

func _hw_put(peer: int, index: int, take: bool = false) -> void:
	var player := _hw_player(peer)
	if player == null or player.inventory == null:
		return
	if player.global_position.distance_to(global_position) > 4.5:
		_hw_reject(peer, "Too far.")
		return
	var inv: Inventory = player.inventory
	var id := inv.slot_id(index)
	var count := inv.slot_count_at(index)
	if id == &"" or count <= 0:
		return
	var room := Storage.cap(kind) - grams
	# jar / large bag en main : transvasement (clic gauche = verser ici, clic droit = reprendre)
	var held := Storage.parse(id)
	if not held.is_empty() and (held["kind"] == &"jar" or held["kind"] == &"largebag"):
		_hw_pour(player, peer, index, held, take)
		return
	if take and id != Storage.EMPTY_BAG:
		return
	if id == Storage.EMPTY_BAG:
		# remplir un bag de 5 g avec le contenu
		if grams < Storage.BAG_GRAMS:
			_hw_reject(peer, "Needs %dg to fill a bag." % Storage.BAG_GRAMS)
			return
		var s := strain
		if inv.take_from_slot(index, 1) != 1:
			return
		inventory.remove(Strains.dry_of(s), Storage.BAG_GRAMS)
		_hw_give(player, Strains.bag_of(s), 1)
		Sfx.play_at(&"craft_done", self, -10.0)
		return
	var bag_strain := Strains.by_bag(id)
	if bag_strain != &"":
		# vider un bag plein dedans
		if strain != &"" and strain != bag_strain:
			_hw_reject(peer, "This holds %s only." % Strains.label(strain))
			return
		if room < Storage.BAG_GRAMS:
			_hw_reject(peer, "Not enough room for a bag.")
			return
		if inv.take_from_slot(index, 1) != 1:
			return
		inventory.add(Strains.dry_of(bag_strain), Storage.BAG_GRAMS)
		_hw_give(player, Storage.EMPTY_BAG, 1)
		return
	var dry_strain := Strains.by_dry(id)
	if dry_strain == &"":
		_hw_reject(peer, "Only dried buds and bags go in here.")
		return
	if strain != &"" and strain != dry_strain:
		_hw_reject(peer, "This holds %s only." % Strains.label(strain))
		return
	if room <= 0:
		_hw_reject(peer, "It's full.")
		return
	var n := inv.take_from_slot(index, mini(count, room))
	if n <= 0:
		return
	var left := inventory.add(id, n)
	if left > 0:
		_hw_give(player, id, left)

# ---------- clic gauche avec l'objet en main (bag vide, bag plein, têtes séchées) ----------

func request_hand_put(player: Node, take: bool = false) -> void:
	if _hw_server():
		_hw_put(int(player.get(&"peer_id")), int(player.inventory.selected_index), take)
	else:
		rpc_hand_put.rpc_id(1, take)

@rpc("any_peer", "call_remote", "reliable")
func rpc_hand_put(take: bool = false) -> void:
	if not _hw_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var p := _hw_player(peer)
	if p != null and p.inventory != null:
		_hw_put(peer, int(p.inventory.selected_index), take)

func _hw_pour(player: Node, peer: int, index: int, held: Dictionary, take: bool) -> void:
	var inv: Inventory = player.inventory
	var hk: StringName = held["kind"]
	var hs: StringName = held["strain"]
	var hg := int(held["grams"])
	var amount := 0
	var s := &""
	if take:
		if grams <= 0:
			_hw_reject(peer, "It's empty.")
			return
		if hg > 0 and hs != strain:
			_hw_reject(peer, "That holds %s only." % Strains.label(hs))
			return
		amount = mini(Storage.cap(hk) - hg, grams)
		if amount <= 0:
			_hw_reject(peer, "It's already full.")
			return
		s = strain
	else:
		if hg <= 0:
			return
		if strain != &"" and grams > 0 and hs != strain:
			_hw_reject(peer, "This holds %s only." % Strains.label(strain))
			return
		amount = mini(hg, Storage.cap(kind) - grams)
		if amount <= 0:
			_hw_reject(peer, "It's full.")
			return
		s = hs
	if inv.take_from_slot(index, 1) != 1:
		return
	if take:
		inventory.remove(Strains.dry_of(s), amount)
		_hw_give(player, Storage.id_of(hk, s, hg + amount), 1)
	else:
		inventory.add(Strains.dry_of(s), amount)
		_hw_give(player, Storage.id_of(hk, s, hg - amount), 1)
	Sfx.play_at(&"craft_done", self, -10.0)

func _hw_give(player: Node, id: StringName, n: int) -> void:
	var left: int = player.inventory.add(id, n)
	if left > 0:
		WorldRuntime.spawn_pickup(id, left, player.global_position + Vector3.UP, Vector3.ZERO)

# ---------- aides (pas d'appel aux fonctions internes du jeu) ----------

func _hw_server() -> bool:
	return multiplayer.multiplayer_peer == null or multiplayer.is_server()

func _hw_player(peer: int) -> Node:
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		if int(node.get(&"peer_id")) == peer or (peer <= 1 and bool(node.get(&"is_local"))):
			return node
	return UIManager.local_player if peer <= 1 else null

func _hw_reject(peer: int, text: String) -> void:
	var me := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 1
	if peer <= 1 or peer == me:
		UIManager.toast(text, UIManager.ToastKind.ERROR)
	else:
		_hw_rpc_reject.rpc_id(peer, text)

@rpc("authority", "call_remote", "reliable")
func _hw_rpc_reject(text: String) -> void:
	UIManager.toast(text, UIManager.ToastKind.ERROR)

# ---------- bang : E court = ouvrir, E maintenu = une taffe ----------
# L'Interactable a un temps d'appui (anneau de progression du jeu) : au bout, le jeu
# appelle server_interact -> _on_interacted, ici remplacé par la taffe. Un appui relâché
# avant la fin ouvre le bang comme un coffre (détecté côté joueur local).

var _hw_taken := false        # le bang est dans les mains de quelqu'un (modèle posé caché)
var _hw_press := -1.0         # durée de l'appui E en cours sur ce bang (-1 = aucun)
var _hw_busy_until := 0.0     # serveur : fin de la taffe en cours

func _hw_setup_bang() -> void:
	interactable.hold_time = Storage.BANG_HOLD
	interactable.opens_window = &""
	interactable.prompt_provider = _hw_bang_prompt
	set_process(true)

func _hw_bang_prompt(_player: Node) -> String:
	var label := interactable.display_name
	if grams <= 0:
		return "Open " + label
	return "Open %s  ·  Hold E: take a hit" % label

func _process(delta: float) -> void:
	if not Storage.is_bang(kind) or interactable == null:
		return
	if _hw_press < 0.0:
		if interactable.is_focused() and Input.is_action_just_pressed(&"interact") and UIManager.gameplay_has_focus():
			_hw_press = 0.0
		return
	if Input.is_action_pressed(&"interact"):
		_hw_press += delta
		return
	# relâché : appui court sur ce bang = ouvrir
	if _hw_press < interactable.hold_time and interactable.is_focused() and UIManager.gameplay_has_focus():
		open_for_local_player()
	_hw_press = -1.0

func _on_interacted(player: Node) -> void:
	if not Storage.is_bang(kind):
		super._on_interacted(player)
		return
	if not _hw_server():
		return
	var peer := int(player.get(&"peer_id"))
	var now := Time.get_ticks_msec() / 1000.0
	if now < _hw_busy_until or _hw_taken:
		_hw_reject(peer, "Someone is using it.")
		return
	var hit := int(Storage.KINDS[kind].get("hit", 1))
	if grams <= 0 or strain == &"":
		_hw_reject(peer, "The bang is empty.")
		return
	if grams < hit:
		_hw_reject(peer, "Needs %dg for a hit." % hit)
		return
	var s := strain
	inventory.remove(Strains.dry_of(s), hit)
	_hw_busy_until = now + Storage.BANG_ANIM
	if multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		_hw_rpc_hit.rpc(peer, s)
	else:
		_hw_rpc_hit(peer, s)

@rpc("authority", "call_local", "reliable")
func _hw_rpc_hit(peer: int, s: StringName) -> void:
	var main := get_tree().get_first_node_in_group(&"hood_weed_main")
	if main != null:
		main.call(&"bang_hit", self, peer, s)

## Pris en main / reposé (appelé par mod_main pendant l'animation, sur chaque machine).
func hw_set_taken(on: bool) -> void:
	_hw_taken = on
	var m := get_node_or_null(^"Model") as Node3D
	if m != null:
		m.visible = not on
