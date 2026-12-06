extends "res://scripts/autoload/weed_deals.gd"
## WeedDeals étendu par hood_weed (économie v1). On garde la mécanique du jeu (un rendez-vous
## à la fois, point de rencontre, PNJ client, sauvegarde dans la maison, synchro réseau,
## événements de la quête « Pack It Up ») mais les clients sont ceux du mod :
## - premier client ajouté quand « Pack It Up » arrive au bag ;
## - les autres se recrutent dans la rue avec un joint (hw_passerby.gd) ;
## - chaque client veut une variété, a son prix de base et une fidélité (eco.gd) ;
## - 1 ou 2 commandes par jour de jeu, contact grisé ensuite.
## Les 6 clients du jeu (WeedClients) ne sont plus proposés.
## Fonctions ajoutées (hw_*) : appelées avec call(), le global WeedDeals est typé script du jeu.

const Eco := preload("res://mods/hood_weed/eco.gd")
const Strains := preload("res://mods/hood_weed/strains.gd")
const T := preload("res://mods/hood_weed/eco_text.gd")

const STARTER_EVERY := 2.0
const STARTER_AFTER := [&"pack_take", &"pack_text", &"pack_sell", &"side_packaging"]

var _hw_clients: Array = []
var _hw_next := 1
var _hw_starter_done := false
var _hw_tick := 0.0

# ---------- clients ----------

func _hw_find(id: Variant) -> Dictionary:
	var key := String(id)
	if not key.begins_with("hw_c_"):
		return {}
	for c: Dictionary in _hw_clients:
		if String(c.get("id", "")) == key:
			return c
	return {}

func _hw_day() -> int:
	return GameState.day if GameState != null else 1

## Copie de la fiche d'un client du mod ({} si ce n'en est pas un).
func hw_client(id: StringName) -> Dictionary:
	return _hw_find(id).duplicate()

func hw_is_client(id: StringName) -> bool:
	return not _hw_find(id).is_empty()

func hw_count() -> int:
	return _hw_clients.size()

## Recrutement possible : le premier client est là et le carnet n'est pas plein.
func hw_can_recruit() -> bool:
	return not _hw_clients.is_empty() and _hw_clients.size() < Eco.MAX_CLIENTS

func hw_deal_strain() -> StringName:
	var c := _hw_find(deal_client())
	return StringName(_deal.get("strain", Eco.strain_of(c) if not c.is_empty() else Strains.DEFAULT))

func hw_deal_name() -> String:
	var c := _hw_find(deal_client())
	return Eco.first_name(c) if not c.is_empty() else ""

## Commande voulue aujourd'hui par ce client ({lines, n}, voir Eco.want).
func hw_want(id: StringName) -> Dictionary:
	var c := _hw_find(id)
	return Eco.want(c, _hw_day()) if not c.is_empty() else {"lines": [], "n": 0}

## Lignes de la commande en cours ([{s, k, n}]).
func hw_deal_lines() -> Array:
	var raw: Variant = _deal.get("lines", [])
	if raw is Array and not (raw as Array).is_empty():
		return raw
	return [{"s": String(hw_deal_strain()), "k": String(_deal.get("kind", "bag")), "n": deal_jars()}]

func deal_total() -> int:
	if has_deal() and _deal.has("total"):
		return int(_deal["total"])
	return super.deal_total()

func hw_deal_gifted() -> bool:
	return bool(_deal.get("gift", false))

# ---------- surcharges du jeu ----------

func unlocked() -> bool:
	return not _hw_clients.is_empty()

func price_of(client_id: StringName) -> int:
	var c := _hw_find(client_id)
	return Eco.price(c) if not c.is_empty() else super.price_of(client_id)

func jar_cap(client_id: StringName) -> int:
	var c := _hw_find(client_id)
	return int(Eco.want(c, _hw_day())["n"]) if not c.is_empty() else super.jar_cap(client_id)

## La quantité n'est plus choisie par le joueur : c'est celle que le client veut.
func clamp_jars(client_id: StringName, jars: int) -> int:
	var c := _hw_find(client_id)
	return int(Eco.want(c, _hw_day())["n"]) if not c.is_empty() else super.clamp_jars(client_id, jars)

func client_rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var day := _hw_day()
	for c: Dictionary in _hw_clients:
		var w := Eco.want(c, day)
		out.append({
			"id": StringName(c["id"]),
			"name": Eco.full_name(c),
			"handle": "",
			"blurb": "",
			"strain": Eco.strain_of(c),
			"price": Eco.price(c),
			"cap": int(w["n"]),
			"loy": Eco.loyalty(c),
			"left": Eco.orders_left(c, day),
			"per_day": Eco.per_day(c),
		})
	return out

func reset() -> void:
	_hw_clients.clear()
	_hw_next = 1
	_hw_starter_done = false
	super.reset()

func server_schedule(client_id: StringName, player: Player = null, jars: int = 1) -> bool:
	var c := _hw_find(client_id)
	if c.is_empty() or not NetUtil.is_server(self) or has_deal():
		return false
	if player == null:
		player = _sender_player()
	if player == null or player.inventory == null:
		return false
	var day := _hw_day()
	if Eco.orders_left(c, day) <= 0:
		_hw_toast(player.peer_id, T.NO_ORDER.format({"who": Eco.first_name(c)}), false)
		return false
	var w := Eco.want(c, day)
	var lines: Array = w["lines"]
	jars = int(w["n"])
	if not Eco.has_order(player.inventory, lines):
		return false
	var spot := _pick_spot()
	if spot == null:
		_toast_all("No safe corner free right now.", false)
		return false
	_deal = {
		"client": String(client_id),
		"price": Eco.price(c),
		"total": Eco.order_total(c, lines),
		"lines": lines.duplicate(true),
		"jars": jars,
		"kind": String((lines[0] as Dictionary).get("k", "bag")),
		"world": spot.global_position,
		"yaw": spot.global_rotation.y,
		"ends_at": GameState.clock() + DEAL_HOURS / 24.0,
		"strain": String((lines[0] as Dictionary).get("s", "amnesia")),
	}
	Eco.note_order(c, day)
	_spawn_client()
	_toast_all("%s will wait %d hours. Don't be seen." % [Eco.first_name(c), int(DEAL_HOURS)], true)
	_notify()
	_push_state()
	return true

func server_complete(player: Player) -> bool:
	if not NetUtil.is_server(self) or not has_deal() or player == null:
		return false
	var c := _hw_find(deal_client())
	if c.is_empty():
		return super.server_complete(player)
	var jars := deal_jars()
	var lines := hw_deal_lines()
	if player.inventory == null or not Eco.has_order(player.inventory, lines):
		return false
	for ln: Dictionary in lines:
		if not player.inventory.remove(Eco.line_item(ln), int(ln.get("n", 1))):
			return false
	var paid := deal_total()
	GameState.add_money(paid, player)
	for ln: Dictionary in lines:
		_sold += int(ln.get("n", 1)) * (Eco.JAR_BAGS if String(ln.get("k", "bag")) == "jar" else 1)
	var up := Eco.note_delivery(c)
	_clear_deal(true)
	if QuestLog != null:
		QuestLog.note_event(&"weed_deal_done", {"paid": paid, "jars": jars})
	if Gangs != null:
		Gangs.add_respect(Gangs.family_id(), DEAL_RESPECT)
	if up:
		_hw_toast(player.peer_id, T.LOYAL_UP.format({"who": Eco.first_name(c)}), true)
	return true

func _physics_process(delta: float) -> void:
	if not NetUtil.is_server(self) or Net == null or not Net.is_online():
		return
	_hw_tick -= delta
	if _hw_tick <= 0.0:
		_hw_tick = STARTER_EVERY
		_hw_check_starter()
	if not has_deal():
		return
	var c := _hw_find(deal_client())
	if c.is_empty():
		super._physics_process(delta)
		return
	if GameState.clock() < float(_deal.get("ends_at", 0.0)):
		_keep_left -= delta
		if _keep_left <= 0.0:
			_keep_left = KEEP_EVERY
			_keep_client()
		return
	# trop attendu : le client part, fidélité -1
	Eco.add_loyalty(c, -1)
	_clear_deal(true)
	_toast_all(T.LAPSED.format({"who": Eco.first_name(c)}), false)
	if QuestLog != null:
		QuestLog.note_event(&"weed_deal_lapsed")

func _spawn_client() -> bool:
	var c := _hw_find(deal_client())
	if c.is_empty():
		return super._spawn_client()
	_release_client(false)
	var world := WorldRuntime.current
	if not has_deal() or world == null:
		return false
	var made := WorldRuntime.spawn_npc(&"weed_client", deal_position(), 0.0, CLIENT_SCENE,
		String(c.get("model", "")), NodePath(), 0.0,
		{"client": StringName(c["id"]), "yaw": float(_deal.get("yaw", 0.0))})
	_npc = made as Node3D
	if _npc == null and world.director != null and world.director.free_farthest_walker():
		_keep_left = 0.0
	return _npc != null

func _keep_client() -> void:
	var c := _hw_find(deal_client())
	if c.is_empty():
		super._keep_client()
		return
	var npc := client_npc()
	if npc == null:
		_spawn_client()
		return
	if not npc.is_dead():
		return
	_npc = null
	_clear_deal(false)
	_toast_all("%s got hurt. Deal's off." % Eco.first_name(c), false)
	if QuestLog != null:
		QuestLog.note_event(&"weed_deal_lapsed")

# ---------- premier client, recrutement, joint offert ----------

## Premier client : quand « Pack It Up » arrive au bag (ou si on a déjà vendu).
func _hw_check_starter() -> void:
	if _hw_starter_done:
		return
	var go := _sold > 0
	if not go and QuestLog != null:
		for id: StringName in STARTER_AFTER:
			if QuestLog.is_done(id):
				go = true
				break
	if not go:
		return
	_hw_starter_done = true
	if _hw_clients.is_empty():
		var c := Eco.new_client(_hw_next, CharacterVisual.random_model_path(), &"", Strains.DEFAULT, true)
		_hw_next += 1
		_hw_clients.append(c)
		_toast_all(T.NEW_CONTACT.format({"who": Eco.full_name(c)}), true)
	_notify()
	_push_state()

## Passant convaincu (hw_passerby.gd) : nouveau client qui veut la variété du joint offert.
func hw_add_client(player: Player, model: String, origin: StringName, strain: StringName) -> bool:
	if not NetUtil.is_server(self) or _hw_clients.size() >= Eco.MAX_CLIENTS:
		return false
	var c := Eco.new_client(_hw_next, model, origin, strain, false)
	_hw_next += 1
	_hw_clients.append(c)
	if player != null:
		_hw_toast(player.peer_id, T.NEW_BUYER.format({"who": Eco.full_name(c),
			"strain": Strains.label(Eco.strain_of(c))}), true)
	_notify()
	_push_state()
	return true

## Joint offert au rendez-vous : fidélité +1 (une fois par rendez-vous) ; un joint d'une autre
## variété fait passer le client à cette variété pour ses prochaines commandes.
## Renvoie la réplique du client ("" = pas de joint).
func hw_gift(player: Player, strain: StringName) -> String:
	if not NetUtil.is_server(self) or not has_deal() or player == null or player.inventory == null:
		return ""
	var c := _hw_find(deal_client())
	if c.is_empty():
		return ""
	if hw_deal_gifted():
		return T.GIFT_ENOUGH
	var joint := Eco.joint_of(strain)
	if joint == &"" or player.inventory.count_of(joint) <= 0 or not player.inventory.remove(joint, 1):
		return ""
	_deal["gift"] = true
	Eco.add_loyalty(c, 1)
	var line := T.GIFT_SAME
	if Strains.has(strain) and Eco.add_strain(c, strain):
		line = T.GIFT_NEW.format({"strain": Strains.label(strain)})
	_notify()
	_push_state()
	return line

## Premier client : son conseil (recruter avec un joint) n'est donné qu'une fois.
func hw_take_tip(client_id: StringName) -> bool:
	var c := _hw_find(client_id)
	if c.is_empty() or not bool(c.get("starter", false)) or bool(c.get("tip", false)):
		return false
	c["tip"] = true
	_notify()
	_push_state()
	return true

func _hw_toast(peer: int, text: String, good: bool) -> void:
	if peer <= 1 or multiplayer.multiplayer_peer == null:
		UIManager.toast(text, UIManager.ToastKind.GOOD if good else UIManager.ToastKind.WARN, 3.2)
	else:
		_rpc_toast.rpc_id(peer, text, good)

# ---------- sauvegarde et synchro ----------

func _serialize() -> Dictionary:
	var out := super._serialize()
	out["hw"] = {
		"v": 1,
		"next": _hw_next,
		"starter_done": _hw_starter_done,
		"clients": _hw_clients.duplicate(true),
	}
	return out

func _load_state(data: Dictionary) -> void:
	_hw_clients.clear()
	_hw_next = 1
	_hw_starter_done = false
	var hw: Variant = data.get("hw", {})
	if typeof(hw) == TYPE_DICTIONARY:
		var h: Dictionary = hw
		_hw_next = maxi(1, int(h.get("next", 1)))
		_hw_starter_done = bool(h.get("starter_done", false))
		var raw: Variant = h.get("clients", [])
		if raw is Array:
			for r: Variant in raw:
				var c := Eco.sanitize(r)
				if not c.is_empty() and _hw_find(c["id"]).is_empty():
					_hw_clients.append(c)
					_hw_next = maxi(_hw_next, String(c["id"]).trim_prefix("hw_c_").to_int() + 1)
	super._load_state(data)
	# rendez-vous avec un client du jeu (sauvegarde d'avant le mod) : annulé
	if not _deal.is_empty() and _hw_find(deal_client()).is_empty():
		_deal.clear()
		_notify()
