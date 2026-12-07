extends "res://scripts/ProductProduce/Canabis/canabis_dry_rack.gd"
## Séchoir étendu par hood_weed : chaque emplacement retient la variété de la tête suspendue
## et rend le séché de cette variété. Variétés ajoutées à l'état (sauvegarde + réseau).
## Les fonctions du script du jeu sont appelées via call() (l'analyseur ne les voit pas toutes).

const Strains := preload("res://mods/hood_weed/strains.gd")
const Models := preload("res://mods/hood_weed/models.gd")

var _hw_strains: Array = []        # variété par emplacement
var _hw_pending: StringName = &"amnesia"   # variété du prochain _fill()

func _ready() -> void:
	super._ready()
	if Strains.DEBUG:
		print("[hood_weed] séchoir étendu prêt : ", name)

func _strain_at(i: int) -> StringName:
	_hw_size()
	return _hw_strains[i] if i >= 0 and i < _hw_strains.size() else Strains.DEFAULT

func _hw_size() -> void:
	while _hw_strains.size() < _slots.size():
		_hw_strains.append(Strains.DEFAULT)
	while _hw_strains.size() > _slots.size():
		_hw_strains.pop_back()

# ---------- état ----------

func to_save_state() -> Dictionary:
	var d := super.to_save_state()
	_hw_size()
	var out: Array = []
	for s: StringName in _hw_strains:
		out.append(String(s))
	d["strains"] = out
	return d

func apply_save_state(data: Variant) -> void:
	if typeof(data) == TYPE_DICTIONARY:
		var rows: Array = (data as Dictionary).get("strains", [])
		_hw_strains.clear()
		for r: Variant in rows:
			var s := StringName(str(r))
			_hw_strains.append(s if Strains.has(s) else Strains.DEFAULT)
		_hw_size()
	super.apply_save_state(data)

# ---------- remplissage ----------

func _fill(index: int) -> void:
	super._fill(index)
	_hw_size()
	if index >= 0 and index < _hw_strains.size():
		_hw_strains[index] = _hw_pending
	_hw_pending = Strains.DEFAULT

func _is_grown_pickup(node: Node) -> bool:
	var pickup := node as ItemPickup
	return pickup != null and is_instance_valid(pickup) and Strains.by_grown(pickup.item_id) != &""

func _try_attach_pickup(body: Node) -> void:
	if not _is_grown_pickup(body):
		return
	var index := _hw_first_empty()
	if index < 0:
		return
	var pickup := body as ItemPickup
	if pickup.has_meta(&"carrier_peer") and int(pickup.get_meta(&"carrier_peer")) != 0:
		return
	_hw_pending = Strains.by_grown(pickup.item_id)
	pickup.queue_free()
	_fill(index)
	_last_clock = _hw_clock()
	call(&"_broadcast", "place")

func _grown_count(player: Player) -> int:
	var n := 0
	for k: StringName in Strains.LIST:
		n += player.inventory.count_of(Strains.grown_of(k))
	return n

func server_hang(player: Player) -> int:
	if player == null or not _hw_server():
		return 0
	var held_body: Variant = player.carry.holding if player.carry != null else null
	var held := player.carry != null and _is_grown_pickup(held_body) and not bool((held_body as Node).call(&"is_hand_proxy"))
	var has_any := player.inventory != null and _grown_count(player) > 0
	if not has_any and not held:
		_hw_tell(player, "Nothing to dry yet.")
		return 0
	if _hw_first_empty() < 0:
		_hw_tell(player, "The rack is full.")
		return 0
	var hung := 0
	if held:
		var body: Variant = player.carry.call(&"take_holding")
		var s := Strains.by_grown((body as ItemPickup).item_id) if is_instance_valid(body) else Strains.DEFAULT
		if is_instance_valid(body):
			(body as Node).queue_free()
		_hw_pending = s
		_fill(_hw_first_empty())
		hung += 1
	# d'abord la variété tenue en main, puis les autres
	var order: Array = []
	var sel := Strains.by_grown(player.inventory.selected_item_id())
	if sel != &"":
		order.append(sel)
	for k: StringName in Strains.LIST:
		if not order.has(k):
			order.append(k)
	for k: StringName in order:
		var gid := Strains.grown_of(k)
		while _hw_first_empty() >= 0 and player.inventory.count_of(gid) > 0:
			if not player.inventory.remove(gid, 1):
				break
			_hw_pending = k
			_fill(_hw_first_empty())
			hung += 1
	if hung > 0:
		_last_clock = _hw_clock()
		call(&"_broadcast", "place")
	if _grown_count(player) > 0:
		_hw_tell(player, "The rack is full.")
	return hung

# ---------- récolte du séché ----------

func server_collect(player: Player, index: int) -> void:
	if player == null or index < 0 or index >= _slots.size():
		return
	var s := _strain_at(index)
	if s == Strains.DEFAULT:
		super.server_collect(player, index)
		return
	var slot: Dictionary = _slots[index]
	if not bool(slot.get("filled", false)) or not bool(slot.get("ready", false)):
		return
	var dry := Strains.dry_of(s)
	# comme le jeu (0.14.35) : ce qui ne rentre pas dans les poches reste sur le séchoir ('left')
	var amount := int(slot.get("left", 0))
	if amount <= 0:
		amount = Strains.dry_amount(s, randi_range(CanabisIds.DRY_YIELD_MIN, CanabisIds.DRY_YIELD_MAX))
	if player.inventory == null or (player.inventory.has_method(&"space_for") and int(player.inventory.call(&"space_for", dry, amount)) <= 0):
		_hw_tell(player, "Pockets full.")
		return
	var leftover := player.inventory.add(dry, amount)
	if leftover >= amount:
		_hw_tell(player, "Pockets full.")
		return
	if leftover > 0:
		slot["left"] = leftover
		_slots[index] = slot
		_hw_tell(player, "Pockets full.")
	else:
		_slots[index] = {"filled": false, "ready": false, "dry_time": 0.0}
		_hw_strains[index] = Strains.DEFAULT
	call(&"_broadcast", "collect")
	if QuestLog != null:
		QuestLog.note_event(&"dry_collected")

# ---------- visuel ----------

func _rebuild_visuals() -> void:
	super._rebuild_visuals()
	_hw_size()
	for i in _sockets.size():
		var socket := _sockets[i]
		var s := _strain_at(i)
		var vis := socket.get_node_or_null("Hung") as Node3D
		if vis != null and not vis.is_queued_for_deletion():
			var gm := Strains.grown_model(s)
			if Models.exists(gm):
				if vis.get_node_or_null("HW_Model") == null:
					var ref := Models.first_material(vis)
					for m: Node in vis.find_children("*", "MeshInstance3D", true, false):
						(m as MeshInstance3D).visible = false
					var model := Models.load_glb(gm)
					if model != null:
						model.name = "HW_Model"
						Models.restyle(model, ref)
						vis.add_child(model)
			else:
				for m: Node in vis.find_children("*", "MeshInstance3D", true, false):
					_tint_mesh(m as MeshInstance3D, Strains.tint_of(s))
		var area := socket.get_node_or_null("Interact") as Interactable
		if area != null and area.enabled and s != Strains.DEFAULT:
			var is_dry := i < _slots.size() and bool(_slots[i].get("ready", false))
			area.display_name = ("Dried %s" if is_dry else "Fresh %s") % Strains.label(s)
			area.call(&"refresh_visuals")

func _tint_mesh(m: MeshInstance3D, tint: Color) -> void:
	if m == null or m.mesh == null:
		return
	if m.has_meta(&"hw_tint") and Color(m.get_meta(&"hw_tint")) == tint:
		return
	for i in m.get_surface_override_material_count():
		if tint == Color(1, 1, 1):
			m.set_surface_override_material(i, null)
			continue
		var base := m.mesh.surface_get_material(i) as BaseMaterial3D
		if base == null:
			continue
		var dark := base.duplicate() as BaseMaterial3D
		dark.albedo_color = Color(base.albedo_color.r * tint.r, base.albedo_color.g * tint.g, base.albedo_color.b * tint.b, base.albedo_color.a)
		m.set_surface_override_material(i, dark)
	m.set_meta(&"hw_tint", tint)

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

func _hw_first_empty() -> int:
	for i in _slots.size():
		if not bool(_slots[i].get("filled", false)):
			return i
	return -1

func _hw_clock() -> float:
	return GameState.clock() if GameState != null else 0.0

func _hw_sender() -> Player:
	var peer := multiplayer.get_remote_sender_id()
	for n: Node in get_tree().get_nodes_in_group(&"player"):
		if int(n.get("peer_id")) == peer:
			return n as Player
	return null
