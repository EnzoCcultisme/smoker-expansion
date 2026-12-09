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
const Bulk := preload("res://mods/hood_weed/bulk.gd")
const SportsBag := preload("res://mods/hood_weed/sportsbag.gd")
const Storage := preload("res://mods/hood_weed/storage.gd")

const STARTER_EVERY := 2.0
const STARTER_AFTER := [&"pack_take", &"pack_text", &"pack_sell", &"side_packaging"]

var _hw_clients: Array = []
var _hw_next := 1
var _hw_starter_done := false
var _hw_tick := 0.0
# gros clients (v2, voir bulk.gd)
var _hw_done := 0            # commandes livrées aux clients normaux (un appel toutes les 30)
var _hw_calls := 0           # appels déjà passés (ou sautés : déjà 3 gros clients)
var _hw_bulk: Array = []     # gros clients
var _hw_bnext := 1
var _hw_bdeal: Dictionary = {}   # rendez-vous en cours (un à la fois)
var _hw_scene: Dictionary = {}   # serveur : {"van", "guards", "client"} du rendez-vous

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
	for b: Dictionary in _hw_bulk:
		out.append({
			"id": StringName(b["id"]),
			"name": Bulk.full_name(b),
			"handle": "",
			"blurb": "",
			"bulk": true,
			"left": 1 if Bulk.order_ready(b, day) and _hw_bdeal.is_empty() else 0,
		})
	return out

func reset() -> void:
	_hw_clients.clear()
	_hw_next = 1
	_hw_starter_done = false
	_hw_bulk_clear_scene(true)
	_hw_done = 0
	_hw_calls = 0
	_hw_bulk.clear()
	_hw_bnext = 1
	_hw_bdeal.clear()
	super.reset()

func server_schedule(client_id: StringName, player: Player = null, jars: int = 1) -> bool:
	if String(client_id).begins_with("hw_b_"):
		return _hw_bulk_schedule(client_id, player if player != null else _sender_player())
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
	# (v2, demande d'enzo : plus besoin d'avoir la commande sur soi pour l'accepter)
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
	_hw_done += 1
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
	_hw_watch_t -= delta
	if _hw_watch_t <= 0.0:
		_hw_watch_t = 0.25
		_hw_bulk_watch()
	if _hw_tick <= 0.0:
		_hw_tick = STARTER_EVERY
		_hw_check_starter()
		_hw_bulk_tick()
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
		"done": _hw_done,
		"calls": _hw_calls,
		"bnext": _hw_bnext,
		"bulk": _hw_bulk.duplicate(true),
		"bdeal": _hw_bdeal.duplicate(true),
	}
	return out

func _load_state(data: Dictionary) -> void:
	_hw_clients.clear()
	_hw_next = 1
	_hw_starter_done = false
	_hw_bulk_clear_scene(true)   # chargement d'une partie (serveur) : la scène sera refaite
	_hw_bulk.clear()
	_hw_bdeal.clear()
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
		_hw_done = maxi(0, int(h.get("done", 0)))
		_hw_calls = maxi(0, int(h.get("calls", 0)))
		_hw_bnext = maxi(1, int(h.get("bnext", 1)))
		_hw_bulk.clear()
		var braw: Variant = h.get("bulk", [])
		if braw is Array:
			for r: Variant in braw:
				var b := Bulk.sanitize(r)
				if not b.is_empty() and _hw_bfind(b["id"]).is_empty() and _hw_bulk.size() < Bulk.MAX_CLIENTS:
					_hw_bulk.append(b)
					_hw_bnext = maxi(_hw_bnext, String(b["id"]).trim_prefix("hw_b_").to_int() + 1)
		var bd: Variant = h.get("bdeal", {})
		_hw_bdeal = (bd as Dictionary).duplicate(true) if typeof(bd) == TYPE_DICTIONARY else {}
		if not _hw_bdeal.is_empty() and _hw_bfind(_hw_bdeal.get("client", "")).is_empty():
			_hw_bdeal.clear()
	super._load_state(data)
	# rendez-vous avec un client du jeu (sauvegarde d'avant le mod) : annulé
	if not _deal.is_empty() and _hw_find(deal_client()).is_empty():
		_deal.clear()
		_notify()

# =====================================================================
# GROS CLIENTS (v2) : appels, commandes, rendez-vous armés (règles : bulk.gd)
# =====================================================================

const CLIENT_SCENE_HW := "res://scenes/npc/weed_client_npc.tscn"

func _hw_bfind(id: Variant) -> Dictionary:
	var key := String(id)
	if not key.begins_with("hw_b_"):
		return {}
	for b: Dictionary in _hw_bulk:
		if String(b.get("id", "")) == key:
			return b
	return {}

## Copie de la fiche d'un gros client ({} sinon).
func hw_bulk(id: StringName) -> Dictionary:
	return _hw_bfind(id).duplicate(true)

## Copie du rendez-vous en cours ({} si aucun).
func hw_bulk_deal() -> Dictionary:
	return _hw_bdeal.duplicate(true)

## Commande que ce gros client passerait aujourd'hui ({s, k, n, g}) et son prix.
func hw_bulk_want(id: StringName) -> Dictionary:
	var b := _hw_bfind(id)
	if b.is_empty():
		return {}
	var w := Bulk.want(b, _hw_day())
	w["total"] = Bulk.total(b, w)
	return w

func hw_bulk_ready(id: StringName) -> bool:
	var b := _hw_bfind(id)
	return not b.is_empty() and _hw_bdeal.is_empty() and Bulk.order_ready(b, _hw_day())

func _hw_bpush() -> void:
	_notify()
	_push_state()

func _hw_bdeal_pos() -> Vector3:
	var i := int(_hw_bdeal.get("park", -1))
	if i < 0 or i >= Bulk.PARKINGS.size():
		return Vector3.ZERO
	return Bulk.PARKINGS[i]["pos"]

## Le jeu n'affiche qu'un repère pour les rendez-vous : celui du client normal d'abord.
func waypoint() -> Dictionary:
	if has_deal() or _hw_bdeal.is_empty() or String(_hw_bdeal.get("state", "")) != "wait":
		return super.waypoint()
	var at := _hw_bdeal_pos()
	if at == Vector3.ZERO:
		return {}
	var b := _hw_bfind(_hw_bdeal.get("client", ""))
	var left := maxf(0.0, (float(_hw_bdeal.get("ends_at", 0.0)) - GameState.clock()) * 24.0)
	return {
		"id": &"hw_bulk_deal",
		"label": "%s  ·  %dh" % [Bulk.first_name(b), ceili(left)],
		"world": WorldWaypointLayer.anchor_person(at),
		"color": QuestLog.WAYPOINT_YELLOW,
	}

func hw_bulk_hours_left() -> float:
	if _hw_bdeal.is_empty():
		return 0.0
	return maxf(0.0, (float(_hw_bdeal.get("ends_at", 0.0)) - GameState.clock()) * 24.0)

# ---------- appels et commandes ----------

var _hw_watch_t := 0.0

## Rendez-vous en cours : agresser un garde ou le client, ou toucher au van = tout le monde
## devient hostile, fidélité -2 ; client tué = contact perdu.
func _hw_bulk_watch() -> void:
	if _hw_bdeal.is_empty() or _hw_scene.is_empty():
		return
	var van: Variant = _hw_scene.get("van")
	var client: Variant = _hw_scene.get("client")
	var b := _hw_bfind(_hw_bdeal.get("client", ""))
	# client mort (à n'importe quel moment) : contact perdu
	if _hw_alive(client) and (client as Npc).is_dead():
		if (client as Node).has_meta(&"hw_dead_seen"):
			return
		(client as Node).set_meta(&"hw_dead_seen", true)
		if not b.is_empty():
			_hw_bulk.erase(b)
			_toast_all(Bulk.T_KILLED, false)
			print("[hood_weed] gros client : client tué, contact perdu")
		if not bool(_hw_bdeal.get("fight", false)):
			_hw_bdeal["fight"] = true
			_hw_guards_attack(_hw_nearest_player((client as Node3D).global_position, 80.0))
		if String(_hw_bdeal.get("state", "")) != "after":
			_hw_bdeal["state"] = "after"
			_hw_bdeal["after_t"] = 0.0
		_hw_bpush()
		return
	if bool(_hw_bdeal.get("fight", false)):
		return
	var culprit: Player = null
	var why := ""
	var people: Array = _hw_scene.get("guards", []).duplicate()
	people.append(client)
	for n: Variant in people:
		if not _hw_alive(n):
			continue
		var npc := n as Npc
		if npc == null or npc.health >= npc.max_health - 0.1:
			continue
		var peer := int(npc.get(&"last_hit_peer"))
		if peer != 0:
			culprit = _hw_player_of(peer)
		elif StringName(npc.get(&"_last_source")) == &"vehicle":
			culprit = _hw_nearest_player(npc.global_position, 30.0)
		else:
			continue
		why = "agression"
		break
	if why == "" and _hw_alive(van) and _hw_scene.has("van_at"):
		var v := van as Node3D
		var occ: Variant = v.get(&"net_occupants")
		if occ is PackedInt32Array and (occ as PackedInt32Array).size() > 0:
			culprit = _hw_player_of((occ as PackedInt32Array)[0])
			why = "van volé"
		elif v.global_position.distance_to(_hw_scene["van_at"]) > 5.0:
			culprit = _hw_nearest_player(v.global_position, 40.0)
			why = "van déplacé"
	if why == "":
		return
	if culprit == null and _hw_alive(van):
		culprit = _hw_nearest_player((van as Node3D).global_position, 80.0)
	_hw_bulk_hostile(culprit, b, why)

func _hw_player_of(peer: int) -> Player:
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p != null and p.peer_id == peer:
			return p
	return null

## Le joueur s'en prend au rendez-vous : affaire annulée, client armé, gardes et client tirent.
func _hw_bulk_hostile(player: Player, b: Dictionary, why: String) -> void:
	print("[hood_weed] gros client : ", why, " → tout le monde hostile")
	var state := String(_hw_bdeal.get("state", ""))
	_hw_bdeal["fight"] = true
	_hw_bdeal["state"] = "after"
	_hw_bdeal["after_t"] = 0.0
	if not b.is_empty():
		if state == "betray":
			_hw_bulk.erase(b)   # il voulait déjà nous voler : contact perdu
		else:
			Bulk.add_loyalty(b, -2)
			b["next"] = Bulk.next_order_day(_hw_day())   # sinon plus jamais de commande
			b["told"] = false
		_toast_all(Bulk.T_HOSTILE.format({"who": Bulk.first_name(b)}), false)
	var client: Variant = _hw_scene.get("client")
	if _hw_alive(client) and not (client as Node).has_meta(&"hw_hostile"):
		var hurt := (client as Npc).health / maxf(1.0, (client as Npc).max_health)
		var armed: Variant = _hw_arm_client(client as Npc, b, player, 0, &"", 0)
		_hw_scene["client"] = armed
		if armed is Npc and armed != client:
			(armed as Npc).health = (armed as Npc).max_health * hurt
	_hw_bpush()
	if player != null:
		# le PNJ remplaçant vient d'apparaître : on lui laisse une image pour s'installer
		get_tree().create_timer(0.1).timeout.connect(_hw_open_fire.bind(player))

func _hw_bulk_tick() -> void:
	var day := _hw_day()
	# mode test : plus aucun gros client (trahison…) → un nouveau appelle tout de suite
	if Bulk.TEST and _hw_bulk.is_empty() and _hw_bdeal.is_empty():
		var tb := Bulk.new_client(_hw_bnext, day)
		_hw_bnext += 1
		_hw_bulk.append(tb)
		_hw_ring(Bulk.T_CALLER_UNKNOWN, Bulk.T_CALL_WORDS.format({"who": Bulk.full_name(tb)}),
			Bulk.T_CALL.format({"who": Bulk.full_name(tb)}))
		_hw_bpush()
	# un appel toutes les 30 commandes livrées (sauté si déjà 3 gros clients)
	if _hw_done >= Bulk.call_every() * (_hw_calls + 1):
		_hw_calls += 1
		if _hw_bulk.size() < Bulk.MAX_CLIENTS:
			var b := Bulk.new_client(_hw_bnext, day)
			_hw_bnext += 1
			_hw_bulk.append(b)
			_hw_ring(Bulk.T_CALLER_UNKNOWN,
				Bulk.T_CALL_WORDS.format({"who": Bulk.full_name(b)}),
				Bulk.T_CALL.format({"who": Bulk.full_name(b)}))
		_hw_bpush()
	# commande prête : il appelle une fois
	for b: Dictionary in _hw_bulk:
		if not bool(b.get("told", false)) and _hw_bdeal.is_empty() and Bulk.order_ready(b, day):
			b["told"] = true
			var what := Bulk.what_text(Bulk.want(b, day))
			_hw_ring(Bulk.full_name(b),
				Bulk.T_ORDER_WORDS.format({"who": Bulk.first_name(b), "what": what}),
				Bulk.T_ORDER.format({"who": Bulk.first_name(b), "what": what}))
			_hw_bpush()
	if _hw_bdeal.is_empty():
		return
	var state := String(_hw_bdeal.get("state", ""))
	if state == "wait" or state == "betray":
		if GameState.clock() >= float(_hw_bdeal.get("ends_at", 0.0)):
			_hw_bulk_lapse()
			return
		_hw_bulk_keep_scene()
		if state == "wait":
			_hw_bulk_check_van()
	elif state == "after":
		# échange fait : tout disparaît quand plus personne n'est près (ou au bout de 10 min)
		var at := _hw_bdeal_pos()
		var t := float(_hw_bdeal.get("after_t", 0.0)) + STARTER_EVERY
		_hw_bdeal["after_t"] = t
		if _hw_nearest_player(at, Bulk.LEAVE_FAR) == null or t > 600.0:
			_hw_bulk_clear_scene(false)
			_hw_bdeal.clear()
			_hw_bpush()

## Appel d'un gros client, chez tous les joueurs : le téléphone sonne et le texte
## s'écrit à l'écran quand on décroche (appel du jeu). Repli = notification.
func _hw_ring(caller: String, words: String, fallback: String) -> void:
	_rpc_hw_ring_local(caller, words, fallback)
	if multiplayer.multiplayer_peer != null and NetUtil.is_server(self):
		_rpc_hw_ring.rpc(caller, words, fallback)

@rpc("authority", "call_remote", "reliable")
func _rpc_hw_ring(caller: String, words: String, fallback: String) -> void:
	_rpc_hw_ring_local(caller, words, fallback)

func _rpc_hw_ring_local(caller: String, words: String, fallback: String) -> void:
	var phone := _hw_phone()
	if phone != null and phone.has_method(&"hw_incoming") and bool(phone.call(&"hw_incoming", caller, words)):
		return
	Sfx.play_ui(&"phone_ring", -8.0)
	UIManager.toast(fallback, UIManager.ToastKind.GOOD, 5.0)

func _hw_phone() -> Node:
	var phone := get_node_or_null(^"/root/Boot/UILayer/UIRoot/PhoneWindow")
	if phone == null:
		phone = get_tree().root.find_child("PhoneWindow", true, false)
	return phone

## Accepter la commande (téléphone) : rendez-vous sur un parking libre.
func _hw_bulk_schedule(id: StringName, player: Player) -> bool:
	var b := _hw_bfind(id)
	if b.is_empty() or not NetUtil.is_server(self) or not _hw_bdeal.is_empty():
		return false
	var day := _hw_day()
	if not Bulk.order_ready(b, day):
		if player != null:
			_hw_toast(player.peer_id, Bulk.T_NOTHING.format({"who": Bulk.first_name(b)}), false)
		return false
	var w := Bulk.want(b, day)
	_hw_bdeal = {
		"client": String(id),
		"want": w,
		"total": Bulk.total(b, w),
		"park": randi() % Bulk.PARKINGS.size(),
		"ends_at": GameState.clock() + Bulk.WAIT_HOURS / 24.0,
		"state": "wait",
		"refused": false,
		"tasted": false,
	}
	b["next"] = 1 << 30   # pas d'autre commande avant la fin de celle-ci
	b["told"] = false
	_toast_all(Bulk.T_MEET.format({"who": Bulk.first_name(b), "h": int(Bulk.WAIT_HOURS)}), true)
	_hw_bpush()
	return true

## Personne au rendez-vous : fidélité -1, prochaine commande dans 3 à 5 jours.
func _hw_bulk_lapse() -> void:
	var b := _hw_bfind(_hw_bdeal.get("client", ""))
	if not b.is_empty():
		Bulk.add_loyalty(b, -1)
		b["next"] = Bulk.next_order_day(_hw_day())
		_toast_all(Bulk.T_LAPSED.format({"who": Bulk.first_name(b)}), false)
	_hw_bulk_clear_scene(false)
	_hw_bdeal.clear()
	_hw_bpush()

# ---------- scène du rendez-vous (serveur) ----------

func _hw_nearest_player(at: Vector3, within: float) -> Player:
	var best: Player = null
	var best_d := within
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p == null or p.is_dead():
			continue
		var d := p.global_position.distance_to(at)
		if d < best_d:
			best_d = d
			best = p
	return best

func _hw_alive(n: Variant) -> bool:
	return n != null and is_instance_valid(n) and not (n as Node).is_queued_for_deletion()

func _hw_bulk_keep_scene() -> void:
	var at := _hw_bdeal_pos()
	if at == Vector3.ZERO or WorldRuntime.current == null:
		return
	var van: Variant = _hw_scene.get("van")
	if not _hw_alive(van):
		if _hw_nearest_player(at, Bulk.SPAWN_NEAR) == null:
			return
		_hw_scene.clear()
		var park: Dictionary = Bulk.PARKINGS[int(_hw_bdeal["park"])]
		var yaw := float(park["yaw"])
		var state := {
			"paint": Bulk.VAN_PAINT if ResourceLoader.exists(Bulk.VAN_PAINT) else "",
			"mods": Bulk.VAN_MODS.duplicate(),
			"pos": [at.x, at.y + 0.3, at.z],
			"yaw": yaw,
			"trunk_l": 1.0,
			"trunk_r": 1.0,
			"unlocked": false,
		}
		var made := WorldRuntime.spawn_saved_vehicle(Bulk.VAN_SCENE, at + Vector3.UP * 0.3, yaw, -1, state)
		if made == null:
			return
		made.set_meta(&"quest_no_save", true)
		made.set_meta(&"hw_bulk_van", true)
		_hw_scene["van"] = made
		return   # les personnages au prochain passage (le van est alors posé et orienté)
	var van3 := van as Node3D
	var client: Variant = _hw_scene.get("client")
	if not _hw_scene.has("guards"):
		_hw_scene["van_at"] = van3.global_position
		_hw_bulk_spawn_people(van3)
		return
	if _hw_alive(client) and (client as Npc).is_dead():
		return   # géré par _hw_bulk_watch (contact perdu, gardes hostiles)
	if not _hw_alive(client):
		_hw_scene["client"] = _hw_spawn_client(van3)
	_hw_prune_clients(van3)

## Garde-fou : un seul client au rendez-vous. Tout autre PNJ « gros client » près du van
## (doublon, ancien rendez-vous) est retiré.
func _hw_prune_clients(van: Node3D) -> void:
	var keep: Variant = _hw_scene.get("client")
	for node: Node in get_tree().get_nodes_in_group(Npc.GROUP):
		# seuls les clients weed ont client_id : les autres PNJ (passants, vendeurs, autres mods) renvoient null
		if node == keep or not (node is Node3D) or node.is_queued_for_deletion() or node.has_meta(&"hw_hostile"):
			continue
		var cid: Variant = node.get(&"client_id")
		var ours := node.has_meta(&"hw_bulk_client") or ((cid is String or cid is StringName) and String(cid).begins_with("hw_b_"))
		if not ours:
			continue
		if (node as Node3D).global_position.distance_to(van.global_position) < 25.0:
			print("[hood_weed] gros client : doublon retiré (", node.name, ")")
			node.queue_free()

## Arrière du van : là où se tiennent le client et les gardes.
func _hw_rear(van: Node3D) -> Dictionary:
	var fwd := Vector3.FORWARD
	if van.has_method(&"_world_forward"):
		fwd = van.call(&"_world_forward")
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP).normalized()
	var back := -fwd
	return {"at": van.global_position + back * 3.4, "back": back, "side": side,
		"yaw": atan2(-back.x, -back.z)}

func _hw_ground(p: Vector3) -> Vector3:
	return NpcNav.closest_point(p) if NpcNav.is_ready() else p

func _hw_spawn_client(van: Node3D) -> Node:
	var b := _hw_bfind(_hw_bdeal.get("client", ""))
	if b.is_empty():
		return null
	var r := _hw_rear(van)
	var at: Vector3 = _hw_ground(r["at"] + r["back"] * 0.6)
	print("[hood_weed] gros client : client placé au van")
	var npc := WorldRuntime.spawn_npc(&"weed_client", at, 0.0, CLIENT_SCENE_HW, String(b.get("model", "")),
		NodePath(), 0.0, {"client": StringName(b["id"]), "yaw": float(r["yaw"])})
	if npc != null:
		npc.set_meta(&"hw_bulk_client", true)
		npc.set(&"pinned", true)
	return npc

func _hw_bulk_spawn_people(van: Node3D) -> void:
	var r := _hw_rear(van)
	var guards: Array = []
	var side: Vector3 = r["side"]
	var back: Vector3 = r["back"]
	var fwd: Vector3 = -back
	# deux près des portes, un sur le flanc du van, un en retrait qui surveille : jamais en carré
	var flip := 1.0 if randf() < 0.5 else -1.0
	var spots: Array = [
		r["at"] + side * flip * randf_range(1.4, 2.0) + back * randf_range(-0.2, 0.6),
		r["at"] - side * flip * randf_range(1.5, 2.3) + back * randf_range(0.4, 1.3),
		r["at"] + side * flip * randf_range(1.7, 2.2) + fwd * randf_range(2.0, 3.5),
		r["at"] - side * flip * randf_range(0.5, 2.5) + back * randf_range(3.0, 4.5),
	]
	var worn_pool: Array = Bulk.GUARD_WORN.duplicate()
	worn_pool.shuffle()
	for i in mini(Bulk.GUARDS, spots.size()):
		var spot: Vector3 = spots[i]
		# regarde vers l'extérieur du rendez-vous, avec un peu d'écart
		var out: Vector3 = spot - (r["at"] as Vector3)
		out.y = 0.0
		var yaw := float(r["yaw"])
		if out.length_squared() > 0.01:
			yaw = atan2(-out.x, -out.z)
		yaw += randf_range(-0.45, 0.45)
		var g := WorldRuntime.spawn_npc(&"mafia", _hw_ground(spot), 0.5, "", Bulk.GUARD_MODEL, NodePath(), 0.0,
			{"yaw": yaw})
		if g == null:
			continue
		g.set_meta(&"hw_bulk_guard", true)
		# leurs propres répliques (sinon dialogue « mafia » du jeu, avec les textes des Kastel)
		g.set(&"talk_owner", self)
		g.set(&"ambient_chance_per_second", 0.0)
		g.set(&"hold_fire", true)
		g.set(&"pinned", true)
		var worn: String = worn_pool[i % worn_pool.size()]
		_hw_dress(g, worn)
		guards.append(g)
		if multiplayer.multiplayer_peer != null:
			get_tree().create_timer(1.0).timeout.connect(_hw_dress_remote.bind(g, worn))
	_hw_scene["guards"] = guards
	_hw_scene["client"] = _hw_spawn_client(van)

## Tenue de mercenaire (le jeu n'en met pas aux PNJ « mafia » sans gang).
func _hw_dress(n: Node, worn: String, random_look: bool = true) -> void:
	if not _hw_alive(n):
		return
	n.set(&"worn_string", worn)
	var ch: Variant = n.get(&"character")
	if ch == null or not is_instance_valid(ch):
		return
	if random_look and n.has_method(&"apply_random_look"):
		n.call(&"apply_random_look", "random")
	(ch as Node).call(&"set_worn_pieces", ClothingCatalog.worn_pieces(worn))
	# pistolet tenu bas, comme les gardes du marché noir (pas en joue) ; ils dégainent en combat
	n.set(&"guard_armed", true)
	# toujours le pistolet (le jeu tire au sort un couteau pour ~45 % des « mafia »)
	n.set(&"melee_chance", 0.0)
	n.set(&"net_melee", false)
	(ch as Node).call(&"set_held_item", &"pistol")
	(ch as Node).call(&"set_weapon_overlay", false)

func _hw_dress_remote(n: Node, worn: String) -> void:
	if _hw_alive(n) and multiplayer.multiplayer_peer != null and NetUtil.is_server(self):
		_rpc_hw_dress.rpc(get_tree().root.get_path_to(n), worn)

@rpc("authority", "call_remote", "reliable")
func _rpc_hw_dress(path: NodePath, worn: String) -> void:
	_hw_dress(get_tree().root.get_node_or_null(path), worn)

func _hw_guards_attack(player: Player) -> void:
	for g: Variant in _hw_scene.get("guards", []):
		if not _hw_alive(g):
			continue
		g.set(&"hold_fire", false)
		g.set(&"pinned", false)
		if player != null and (g as Node).has_method(&"join_chase"):
			(g as Node).call_deferred(&"join_chase", player)

## Garde du rendez-vous : pas de dialogue, juste une réplique (talk_owner du PNJ).
func npc_talk_opened(npc: Node, _player: Node) -> bool:
	if not npc.has_meta(&"hw_bulk_guard") and not npc.has_meta(&"hw_hostile"):
		return false
	if npc is Npc and not (npc as Npc).is_dead():
		var lines: Array = Bulk.T_GUARD_LINES if npc.has_meta(&"hw_bulk_guard") else [Bulk.T_BETRAY]
		(npc as Npc).say_line(lines[randi() % lines.size()])
	return true

## Fin de rendez-vous : le van disparaît ; gardes et client aussi, sauf s'ils se battent.
func _hw_bulk_clear_scene(all: bool) -> void:
	var van: Variant = _hw_scene.get("van")
	if _hw_alive(van) and (all or not bool(_hw_bdeal.get("fight", false))):
		(van as Node).queue_free()
	for g: Variant in _hw_scene.get("guards", []):
		if _hw_alive(g) and (all or not bool(g.get(&"_aggro"))):
			(g as Node).queue_free()
	var c: Variant = _hw_scene.get("client")
	if _hw_alive(c) and (all or not (c as Node).has_meta(&"hw_hostile")):
		(c as Node).queue_free()
	_hw_scene.clear()

# ---------- échange ----------

## Sacs de sport posés dans le van du client : livrés dès que la commande y est.
func _hw_bulk_check_van() -> void:
	var w: Dictionary = _hw_bdeal.get("want", {})
	if String(w.get("k", "")) != "sportsbag":
		return
	var van: Variant = _hw_scene.get("van")
	var client: Variant = _hw_scene.get("client")
	if not _hw_alive(van) or not _hw_alive(client):
		return
	var found := _hw_van_bags(w)
	var good: Array = found["good"]
	var bad: ItemPickup = found["bad"]
	if bad != null and bad.has_meta(&"hw_refused"):
		bad = null
	var player := _hw_nearest_player((van as Node3D).global_position, 25.0)
	if bad != null:
		bad.set_meta(&"hw_refused", true)
		_hw_bulk_refuse(client as Npc, player)
		return
	# le paiement se fait en parlant au client (hw_bulk_give) ; ici on le fait juste réagir
	if good.size() >= int(w.get("n", 1)) and not bool(_hw_bdeal.get("loaded", false)):
		_hw_bdeal["loaded"] = true
		(client as Npc).say_line(Bulk.T_LOADED)

## Sacs de sport posés dans le van du rendez-vous : {"good": [pleins de la bonne variété], "bad": autre}.
func _hw_van_bags(w: Dictionary) -> Dictionary:
	var out := {"good": [], "bad": null}
	var van: Variant = _hw_scene.get("van")
	if not _hw_alive(van):
		return out
	var want_id := Bulk.full_item(w)
	for node: Node in get_tree().get_nodes_in_group(&"pickup"):
		var pk := node as ItemPickup
		if pk == null or pk.is_queued_for_deletion() or not SportsBag.is_bag(pk.item_id):
			continue
		if not pk.has_meta(&"cargo_hold"):
			continue
		var hold: Variant = pk.get_meta(&"cargo_hold")
		if not _hw_alive(hold) or not (van as Node).is_ancestor_of(hold):
			continue
		if pk.item_id == want_id:
			(out["good"] as Array).append(pk)
		else:
			out["bad"] = pk
	return out

## Pas plein (ou pas la bonne variété) : refus, pas payé, fidélité -1 (une fois par rendez-vous).
func _hw_bulk_refuse(client: Npc, player: Player) -> void:
	var b := _hw_bfind(_hw_bdeal.get("client", ""))
	if client != null:
		client.say_line(Bulk.T_REFUSE)
	if player != null:
		_hw_toast(player.peer_id, Bulk.T_REFUSE, false)
	if not bool(_hw_bdeal.get("refused", false)) and not b.is_empty():
		_hw_bdeal["refused"] = true
		Bulk.add_loyalty(b, -1)
		_hw_bpush()

## Remise du large bag (dialogue du client). Renvoie la réplique du client.
func hw_bulk_give(player: Player, client: Npc) -> String:
	if not NetUtil.is_server(self) or player == null or player.inventory == null \
			or String(_hw_bdeal.get("state", "")) != "wait":
		return ""
	var w: Dictionary = _hw_bdeal.get("want", {})
	var n := int(w.get("n", 1))
	if String(w.get("k", "")) != "largebag":
		# sacs de sport : ils doivent être dans le van, on paie en parlant au client
		var found := _hw_van_bags(w)
		if found["bad"] != null:
			return Bulk.T_REFUSE
		if (found["good"] as Array).size() < n:
			return Bulk.T_IN_VAN
	elif player.inventory.count_of(Bulk.full_item(w)) < n:
		# un large bag de la variété mais pas plein : refus
		var s := StringName(String(w.get("s", "amnesia")))
		for g in range(1, Storage.cap(&"largebag")):
			if player.inventory.count_of(Storage.id_of(&"largebag", s, g)) > 0:
				_hw_bulk_refuse(null, null)
				return Bulk.T_REFUSE
		return Bulk.T_SHORT.format({"what": Bulk.what_text(w)})
	var b := _hw_bfind(_hw_bdeal.get("client", ""))
	if b.is_empty():
		return ""
	# mode test (enzo) : 1re commande normale, 2e trahison, à tour de rôle ; pas de police
	var test_event := -1
	if Bulk.TEST:
		# compté par client : chaque nouveau gros client recommence par une commande normale
		test_event = int(b.get("tn", 0)) % 2
		b["tn"] = int(b.get("tn", 0)) + 1
	_hw_bdeal["police"] = (randi() % 100 < Bulk.POLICE) if test_event < 0 else false
	var betray := (randi() % 100 < Bulk.betray_chance(b)) if test_event < 0 else test_event == 1
	# jamais de trahison au premier rendez-vous avec un gros client
	if int(b.get("n", 0)) == 0 and test_event < 0:
		betray = false
	print("[hood_weed] gros client : échange, événement = ", "trahison" if betray else ("police" if _hw_bdeal["police"] else "normal"))
	if betray:
		# le client annonce qu'il ne paiera pas : le joueur choisit (laisser filer / se battre)
		_hw_bdeal["state"] = "betray"
		_hw_bpush()
		return Bulk.T_BETRAY_ASK
	if not _hw_take_goods(player, w):
		return ""
	return _hw_bulk_exchange(player, client)

## Retire la marchandise : large bags de l'inventaire, ou sacs de sport du van.
func _hw_take_goods(player: Player, w: Dictionary) -> bool:
	var n := int(w.get("n", 1))
	if String(w.get("k", "")) == "largebag":
		return player.inventory.count_of(Bulk.full_item(w)) >= n and player.inventory.remove(Bulk.full_item(w), n)
	var good: Array = _hw_van_bags(w)["good"]
	if good.size() < n:
		return false
	for i in n:
		var pk: ItemPickup = good[i]
		var hold: Variant = pk.get_meta(&"cargo_hold")
		if _hw_alive(hold) and (hold as Node).has_method(&"release"):
			(hold as Node).call(&"release", pk)
		pk.queue_free()
	return true

## Échange payé : argent, fidélité, et peut-être la police.
func _hw_bulk_exchange(player: Player, _client: Npc) -> String:
	var b := _hw_bfind(_hw_bdeal.get("client", ""))
	_hw_bdeal["state"] = "after"
	_hw_bdeal["after_t"] = 0.0
	if b.is_empty():
		_hw_bpush()
		return ""
	var who := Bulk.first_name(b)
	var paid := int(_hw_bdeal.get("total", 0))
	GameState.add_money(paid, player)
	var up := Bulk.note_delivery(b)
	b["next"] = Bulk.next_order_day(_hw_day())
	b["told"] = false
	if Gangs != null:
		Gangs.add_respect(Gangs.family_id(), DEAL_RESPECT * 2)
	_hw_toast(player.peer_id, Bulk.T_PAID.format({"who": who, "money": GameState.format_money(paid)}), true)
	if up:
		_hw_toast(player.peer_id, T.LOYAL_UP.format({"who": who}), true)
	if bool(_hw_bdeal.get("police", false)):
		_hw_bulk_police(player)
	_hw_bpush()
	return Bulk.T_THANKS

## Réponse du joueur à la trahison. Laisser filer : il part avec la marchandise, sans payer.
## Se battre : le client sort un pistolet (la marchandise reste à reprendre sur lui / dans le van).
## Dans les deux cas le contact est perdu.
func hw_bulk_betray(player: Player, client: Npc, fight: bool) -> String:
	if not NetUtil.is_server(self) or player == null or String(_hw_bdeal.get("state", "")) != "betray":
		return ""
	var b := _hw_bfind(_hw_bdeal.get("client", ""))
	var w: Dictionary = _hw_bdeal.get("want", {})
	var who := Bulk.first_name(b) if not b.is_empty() else "He"
	_hw_bdeal["state"] = "after"
	_hw_bdeal["after_t"] = 0.0
	if not b.is_empty():
		_hw_bulk.erase(b)
	if not fight:
		_hw_take_goods(player, w)
		_toast_all(Bulk.T_BETRAY_GONE.format({"who": who}), false)
		_hw_bpush()
		return Bulk.T_BETRAY_LET_LINE
	# combat : le large bag reste dans l'inventaire du joueur (perdu s'il meurt) ; les sacs de sport
	# restent dans le van ; le client a 2 000 à 4 000 $ sur lui. Feu ouvert après un court délai.
	_hw_bdeal["fight"] = true
	var cash := randi_range(Bulk.TRAITOR_CASH.x, Bulk.TRAITOR_CASH.y)
	_hw_scene["client"] = _hw_arm_client(client, b, player, cash, &"", 0)
	get_tree().create_timer(Bulk.FIGHT_DELAY).timeout.connect(_hw_open_fire.bind(player))
	_toast_all(Bulk.T_BETRAY_TOAST.format({"who": who}), false)
	_hw_bpush()
	return ""

## Remplace le client (PNJ client, qui ne sait pas se battre) par un PNJ armé identique,
## qui se met à couvert et tire. Ses poches gardent l'argent et la marchandise.
func _hw_arm_client(client: Npc, b: Dictionary, player: Player, cash: int, loot: StringName, n: int) -> Node:
	if client == null or not _hw_alive(client):
		return null
	var at := client.global_position
	var yaw := client.global_rotation.y
	var model := String(b.get("model", ""))
	var suit := String(b.get("outfit", ""))
	var g := WorldRuntime.spawn_npc(&"mafia", at, 0.5, "", model, NodePath(), 0.0, {"yaw": yaw})
	if g == null:
		return client
	client.queue_free()
	g.set_meta(&"hw_bulk_client", true)
	g.set_meta(&"hw_hostile", true)
	g.set(&"talk_owner", self)
	g.set(&"ambient_chance_per_second", 0.0)
	if not b.is_empty():
		g.set(&"display_name", Bulk.full_name(b))
		g.set(&"storage_label", "%s's pockets" % Bulk.full_name(b))
	_hw_dress(g, suit, false)
	var ch: Variant = g.get(&"character")
	if ch != null and (ch as Node).call(&"is_customizable"):
		var rng := RandomNumberGenerator.new()
		rng.seed = String(b.get("id", "")).hash()
		(ch as Node).call(&"set_look", CharacterLook.random(rng))
	if multiplayer.multiplayer_peer != null:
		get_tree().create_timer(1.0).timeout.connect(_hw_dress_remote.bind(g, suit))
	if g.has_method(&"_ensure_pockets"):
		g.call(&"_ensure_pockets")
	var inv: Variant = g.get(&"inventory")
	if inv != null:
		if cash > 0:
			inv.add(GameState.CASH_ID, cash)
		if loot != &"" and n > 0:
			inv.add(loot, n)
	# se met en retrait : préfère le couvert
	g.set(&"tactic_cover", 0.9)
	g.set(&"tactic_hold", 0.2)
	var combat: Variant = g.get(&"combat")
	if combat != null:
		combat.set(&"cover_weight", 0.9)
		combat.set(&"hold_weight", 0.2)
	return g

## Fin du délai de la trahison : le client armé et les gardes attaquent.
func _hw_open_fire(player: Player) -> void:
	if player == null or not is_instance_valid(player):
		return
	var c: Variant = _hw_scene.get("client")
	if _hw_alive(c) and (c as Node).has_meta(&"hw_hostile") and (c as Node).has_method(&"join_chase"):
		(c as Node).call(&"join_chase", player)
	_hw_guards_attack(player)

## Police en nombre, juste après l'échange : le joueur est recherché, des flics arrivent autour.
func _hw_bulk_police(player: Player) -> void:
	var at := _hw_bdeal_pos()
	for dir: Node in get_tree().get_nodes_in_group(PoliceChaseDirector.GROUP):
		var chase := dir as PoliceChaseDirector
		if chase != null:
			chase.mark_crime(player, true)
	for i in Bulk.COPS:
		var a := TAU * float(i) / float(Bulk.COPS) + randf_range(-0.3, 0.3)
		var spot := _hw_ground(at + Vector3(cos(a), 0.0, sin(a)) * randf_range(30.0, 45.0))
		var cop := WorldRuntime.spawn_npc(&"base_cop", spot, 2.0)
		if cop != null and cop.has_method(&"join_chase"):
			cop.call_deferred(&"join_chase", player)
	_toast_all(Bulk.T_POLICE, false)

## Bocal plein d'une autre variété offert au rendez-vous : 50 % qu'il l'adopte (une fois).
func hw_bulk_taste(player: Player, strain: StringName) -> String:
	if not NetUtil.is_server(self) or player == null or player.inventory == null \
			or String(_hw_bdeal.get("state", "")) != "wait" or bool(_hw_bdeal.get("tasted", false)):
		return ""
	var b := _hw_bfind(_hw_bdeal.get("client", ""))
	var jar := Storage.id_of(&"jar", strain, Storage.cap(&"jar"))
	if b.is_empty() or Bulk.strains_of(b).has(strain) or player.inventory.count_of(jar) <= 0:
		return ""
	if not player.inventory.remove(jar, 1):
		return ""
	_hw_bdeal["tasted"] = true
	var line := Bulk.T_TASTE_NO
	if randi() % 100 < Bulk.ADOPT and Bulk.add_strain(b, strain):
		line = Bulk.T_TASTE_YES.format({"strain": Strains.label(strain)})
	_hw_bpush()
	return line

# ---------- sac de sport : remplir / vider en le visant (clic gauche) ----------

func _input(event: InputEvent) -> void:
	# clic gauche = verser dans le sac de sport ; clic droit = reprendre du sac dans ce qu'on tient
	var take := event.is_action_pressed(&"alt_use_item")
	if not (take or event.is_action_pressed(&"use_item")) or event.is_echo():
		return
	var p := UIManager.local_player as Player
	if p == null or p.inventory == null or not UIManager.gameplay_has_focus():
		return
	var hand := p.inventory.selected_item_id()
	if not (SportsBag.accepts_take(hand) if take else SportsBag.accepts_in_hand(hand)):
		return
	var bag := _hw_focused_bag(p)
	if bag == null:
		return
	get_viewport().set_input_as_handled()
	if NetUtil.is_server(self):
		hw_server_bag_put(p, bag, take)
	elif multiplayer.multiplayer_peer != null:
		_rpc_bag_put.rpc_id(NetUtil.SERVER_ID, bag.get_path(), take)

func _hw_focused_bag(p: Player) -> ItemPickup:
	var inter: Variant = p.get(&"interaction")
	if inter != null:
		var n: Variant = inter.get(&"focused")
		while n != null and is_instance_valid(n):
			if n is ItemPickup:
				if SportsBag.is_bag((n as ItemPickup).item_id):
					return n
				break
			n = (n as Node).get_parent()
	# objet posable en main (jar, large bag) : le jeu coupe la visée des objets → on cherche
	# nous-mêmes le sac le plus proche dans l'axe de la caméra
	var from := p.aim_origin()
	var dir := p.aim_direction().normalized()
	var best: ItemPickup = null
	var best_d := INF
	for node: Node in get_tree().get_nodes_in_group(ItemPickup.GROUP):
		var bag := node as ItemPickup
		if bag == null or not SportsBag.is_bag(bag.item_id) or bag.net_carried_by != 0:
			continue
		var to := bag.global_position + Vector3.UP * 0.2 - from
		var along := to.dot(dir)
		if along < 0.2 or along > 3.5:
			continue
		var off := (to - dir * along).length()
		if off > 0.55 or off >= best_d:
			continue
		best = bag
		best_d = off
	return best

@rpc("any_peer", "call_remote", "reliable")
func _rpc_bag_put(path: NodePath, take: bool = false) -> void:
	var bag := get_node_or_null(path) as ItemPickup
	var p := _sender_player()
	if bag != null and p != null:
		hw_server_bag_put(p, bag, take)

func hw_server_bag_put(player: Player, bag: ItemPickup, take: bool = false) -> void:
	if not NetUtil.is_server(self) or player == null or player.inventory == null or bag == null \
			or bag.is_queued_for_deletion() or not SportsBag.is_bag(bag.item_id):
		return
	if player.global_position.distance_to(bag.global_position) > 4.0 or bag.net_carried_by != 0:
		return
	var inv := player.inventory
	var idx := inv.selected_index
	var id := inv.slot_id(idx)
	var have := SportsBag.parse(bag.item_id)
	if have.is_empty():
		return
	var plan := SportsBag.plan_take(id, have["strain"], int(have["grams"])) if take \
		else SportsBag.plan_put(id, inv.slot_count_at(idx), have["strain"], int(have["grams"]))
	if plan.is_empty():
		return
	if plan.has("error"):
		_hw_toast(player.peer_id, String(plan["error"]), false)
		return
	if inv.take_from_slot(idx, int(plan["take"])) != int(plan["take"]):
		return
	var give := StringName(plan.get("give", &""))
	if give != &"":
		WorldRuntime.give_or_drop(player, give, 1)
	bag.server_become(SportsBag.id_of(plan["strain"], int(plan["grams"])))
	Sfx.play_at(&"craft_done", bag, -10.0)
