extends "res://scripts/npc/weed_client_npc.gd"
## Client au rendez-vous, version hood_weed : nom, apparence et variété viennent des clients
## du mod (WeedDeals étendu, hw_deals.gd). On lui remet des bags de sa variété ; on peut lui
## offrir un joint (fidélité +1, et un joint d'une autre variété lui fait changer de variété).
## Le premier client donne son conseil (recruter avec un joint) après la première livraison.

const Strains := preload("res://mods/hood_weed/strains.gd")
const Eco := preload("res://mods/hood_weed/eco.gd")
const T := preload("res://mods/hood_weed/eco_text.gd")
const Bulk := preload("res://mods/hood_weed/bulk.gd")
const Storage := preload("res://mods/hood_weed/storage.gd")

const OPT_GIFT := "hw_gift_"          # + variété du joint
const OPT_TIP_OK := &"hw_tip_ok"
const OPT_BULK_GIVE := &"hw_bulk_give"
const OPT_BETRAY_LET := &"hw_betray_let"
const OPT_BETRAY_FIGHT := &"hw_betray_fight"
const OPT_TASTE := "hw_taste_"        # + variété du bocal
const TIP_HOLD := 40.0                # le premier client attend au plus 40 s qu'on ait lu son conseil

var _hw_waiting := false              # pair distant : fiche du client pas encore reçue
var _hw_hold := false                 # premier client : reste le temps du conseil

func _hw_deals() -> Node:
	var d := get_node_or_null(^"/root/WeedDeals")
	return d if d != null and d.has_method(&"hw_client") else null

func _hw_row() -> Dictionary:
	var d := _hw_deals()
	if d == null or client_id == &"":
		return {}
	return d.call(&"hw_client", client_id)

func _hw_ours() -> bool:
	return String(client_id).begins_with("hw_c_")

## Gros client (v2) : fiche dans WeedDeals (hw_bulk).
func _hw_is_bulk() -> bool:
	return String(client_id).begins_with("hw_b_")

func _hw_brow() -> Dictionary:
	var d := _hw_deals()
	if d == null or not _hw_is_bulk():
		return {}
	return d.call(&"hw_bulk", client_id)

func _hw_bdeal() -> Dictionary:
	var d := _hw_deals()
	if d == null:
		return {}
	var deal: Dictionary = d.call(&"hw_bulk_deal")
	return deal if String(deal.get("client", "")) == String(client_id) else {}

func _hw_strain() -> StringName:
	var d := _hw_deals()
	return StringName(d.call(&"hw_deal_strain")) if d != null else Strains.DEFAULT

func _hw_lines() -> Array:
	var d := _hw_deals()
	return d.call(&"hw_deal_lines") if d != null else []

## Texte selon la commande : texts = [jar, un bag, plusieurs bags, deux variétés].
func _hw_order_text(texts: Array, extra: Dictionary = {}) -> String:
	return Eco.order_text(_hw_lines(), texts, extra)

# ---------- apparence et nom ----------

func _apply_archetype() -> void:
	var row := _hw_brow() if _hw_is_bulk() else _hw_row()
	if String(row.get("model", "")) != "":
		model_override = String(row["model"])
	super._apply_archetype()

func _apply_client() -> void:
	if _hw_is_bulk():
		_hw_apply_bulk()
		return
	if not _hw_ours():
		super._apply_client()
		return
	var row := _hw_row()
	if row.is_empty():
		_hw_wait_sync()
		return
	display_name = Eco.first_name(row)
	storage_label = "%s's pockets" % display_name
	if name_tag != null:
		name_tag.text = display_name
	if interactable != null:
		interactable.display_name = display_name
		interactable.refresh_visuals()
	_refresh_living_interactable()
	var origin := StringName(row.get("origin", ""))
	if origin != &"" and character != null:
		var tint: Color = DialogueBank.archetype(origin).get("tint", Color.WHITE)
		if tint != Color.WHITE:
			character.apply_tint(Color.WHITE.lerp(tint, 0.42))

## Gros client : pas de racket au pistolet.
func can_be_robbed() -> bool:
	if _hw_is_bulk():
		return false
	return super.can_be_robbed()

func speaker_is_name() -> bool:
	return _hw_ours() or _hw_is_bulk() or super.speaker_is_name()

## Gros client : nom complet et costard.
func _hw_apply_bulk() -> void:
	var row := _hw_brow()
	if row.is_empty():
		_hw_wait_sync()
		return
	display_name = Bulk.full_name(row)
	storage_label = "%s's pockets" % display_name
	if name_tag != null:
		name_tag.text = display_name
	if interactable != null:
		interactable.display_name = display_name
		interactable.refresh_visuals()
	_refresh_living_interactable()
	if character != null and not has_meta(&"hw_look") and character.is_customizable():
		set_meta(&"hw_look", true)
		var rng := RandomNumberGenerator.new()
		rng.seed = String(row.get("id", "")).hash()
		character.set_look(CharacterLook.random(rng))
	var suit := String(row.get("outfit", ""))
	if suit != "" and character != null and worn_string != suit:
		worn_string = suit
		character.set_worn_pieces(ClothingCatalog.worn_pieces(suit))

## Pair distant : le PNJ peut arriver avant la liste des clients ; on attend la synchro.
func _hw_wait_sync() -> void:
	var d := get_node_or_null(^"/root/WeedDeals")
	if _hw_waiting or d == null or not d.has_signal(&"deals_changed"):
		return
	_hw_waiting = true
	d.connect(&"deals_changed", _hw_on_sync)

func _hw_on_sync() -> void:
	var row := _hw_brow() if _hw_is_bulk() else _hw_row()
	if row.is_empty():
		return
	var d := get_node_or_null(^"/root/WeedDeals")
	if d != null and d.is_connected(&"deals_changed", _hw_on_sync):
		d.disconnect(&"deals_changed", _hw_on_sync)
	_hw_waiting = false
	var look := String(row.get("model", ""))
	if look != "" and character != null and character.model_path() != look:
		model_override = look
		character.set_model_path(look)
	_apply_client()

# ---------- départ (le premier client reste le temps de son conseil) ----------

func begin_leave() -> void:
	if _hw_hold:
		return
	super.begin_leave()

func _hw_release() -> void:
	if not _hw_hold:
		return
	_hw_hold = false
	begin_leave()

# ---------- dialogue ----------

func _open_line() -> String:
	if _hw_is_bulk():
		var deal := _hw_bdeal()
		if deal.is_empty() or String(deal.get("state", "")) != "wait" or _leaving:
			return "Keep walking."
		return Bulk.T_OPEN.format({"what": Bulk.what_text(deal.get("want", {})).capitalize(),
			"money": GameState.format_money(int(deal.get("total", 0)))})
	if not _hw_ours():
		return super._open_line()
	if _hw_hold:
		return T.STARTER_TIP
	if WeedDeals == null or not WeedDeals.has_deal() or _leaving or WeedDeals.deal_client() != client_id:
		return "Wrong person. Keep walking."
	return _hw_order_text([T.OPEN_JAR, T.OPEN_ONE, T.OPEN_MANY, T.OPEN_MIX],
		{"money": GameState.format_money(WeedDeals.deal_total())})

func _deal_options(player: Player) -> Array:
	if _hw_is_bulk():
		return _hw_bulk_options(player)
	if not _hw_ours():
		return super._deal_options(player)
	if _hw_hold:
		return [{"id": OPT_TIP_OK, "label": "Got it"}]
	var rows: Array = []
	var d := _hw_deals()
	if d != null and WeedDeals.has_deal() and not _leaving and WeedDeals.deal_client() == client_id \
			and player != null and player.inventory != null:
		if Eco.has_order(player.inventory, _hw_lines()):
			rows.append({
				"id": OPT_HAND_OVER,
				"label": _hw_order_text([T.HAND_JAR, T.HAND_ONE, T.HAND_MANY, T.HAND_MIX],
					{"money": GameState.format_money(WeedDeals.deal_total())}),
				"mark": true,
			})
		if not bool(d.call(&"hw_deal_gifted")):
			for js: StringName in Eco.JOINTS:
				if player.inventory.count_of(Eco.JOINTS[js]) > 0:
					rows.append({"id": StringName(OPT_GIFT + String(js)),
						"label": T.OFFER_JOINT.format({"strain": Strains.label(js)})})
	rows.append({"id": &"leave", "label": "Leave"})
	return rows

func _handle_option(option_id: StringName, peer: int) -> void:
	var sid := String(option_id)
	if _hw_is_bulk() and (option_id == OPT_BULK_GIVE or option_id == OPT_BETRAY_LET \
			or option_id == OPT_BETRAY_FIGHT or sid.begins_with(OPT_TASTE)):
		_hw_bulk_option(option_id, peer)
		return
	if not _hw_ours() or (option_id != OPT_HAND_OVER and option_id != OPT_TIP_OK and not sid.begins_with(OPT_GIFT)):
		super._handle_option(option_id, peer)
		if option_id == &"leave" and _hw_hold:
			_hw_release()
		return
	if not NetUtil.is_server(self):
		return
	var player := NetUtil.player_for_peer(peer)
	var d := _hw_deals()
	if player == null or d == null:
		return
	if option_id == OPT_TIP_OK:
		_close_talk()
		_hw_release()
		return
	if sid.begins_with(OPT_GIFT):
		var line := String(d.call(&"hw_gift", player, StringName(sid.trim_prefix(OPT_GIFT))))
		_present_to(peer, line if line != "" else "You've got nothing on you.", _deal_options(player))
		return
	# remise des bags
	var row := _hw_row()
	var first := bool(row.get("starter", false)) and not bool(row.get("tip", false))
	_hw_hold = first
	if WeedDeals.server_complete(player):
		if first and bool(d.call(&"hw_take_tip", client_id)):
			get_tree().create_timer(TIP_HOLD).timeout.connect(_hw_release)
			_present_to(peer, T.STARTER_TIP, [{"id": OPT_TIP_OK, "label": "Got it"}])
		else:
			_hw_release()
			say_line("Pleasure. Don't text me for a while.")
		return
	_hw_hold = false
	_present_to(peer, _hw_order_text([T.SHORT_JAR, T.SHORT_ONE, T.SHORT_MANY, T.SHORT_MIX]), _deal_options(player))

# ---------- gros client (v2) ----------

func _hw_bulk_options(player: Player) -> Array:
	var rows: Array = []
	var deal := _hw_bdeal()
	var row := _hw_brow()
	if not deal.is_empty() and String(deal.get("state", "")) == "betray":
		# trahison annoncée : laisser filer, ou se battre (option en rouge, mod_main._tint_fight_option)
		return [{"id": OPT_BETRAY_LET, "label": Bulk.T_OPT_LET},
			{"id": OPT_BETRAY_FIGHT, "label": Bulk.T_OPT_FIGHT}]
	if not deal.is_empty() and String(deal.get("state", "")) == "wait" and not _leaving \
			and player != null and player.inventory != null:
		var w: Dictionary = deal.get("want", {})
		var opt_text := Bulk.T_OPT_GIVE if String(w.get("k", "")) == "largebag" else Bulk.T_OPT_VAN
		rows.append({"id": OPT_BULK_GIVE, "label": opt_text.format(
			{"money": GameState.format_money(int(deal.get("total", 0)))}), "mark": true})
		if not bool(deal.get("tasted", false)):
			var known := Bulk.strains_of(row)
			for st: StringName in Strains.LIST:
				if known.has(st):
					continue
				if player.inventory.count_of(Storage.id_of(&"jar", st, Storage.cap(&"jar"))) > 0:
					rows.append({"id": StringName(OPT_TASTE + String(st)),
						"label": Bulk.T_OPT_TASTE.format({"strain": Strains.label(st)})})
	rows.append({"id": &"leave", "label": "Leave"})
	return rows

func _hw_bulk_option(option_id: StringName, peer: int) -> void:
	if not NetUtil.is_server(self):
		return
	var player := NetUtil.player_for_peer(peer)
	var d := _hw_deals()
	if player == null or d == null:
		return
	var sid := String(option_id)
	if sid.begins_with(OPT_TASTE):
		var line := String(d.call(&"hw_bulk_taste", player, StringName(sid.trim_prefix(OPT_TASTE))))
		_present_to(peer, line if line != "" else "You've got nothing for me.", _deal_options(player))
		return
	if option_id == OPT_BETRAY_LET or option_id == OPT_BETRAY_FIGHT:
		var fight := option_id == OPT_BETRAY_FIGHT
		_close_talk()   # avant : en combat ce PNJ est remplacé par un client armé
		var said := String(d.call(&"hw_bulk_betray", player, self, fight))
		if said != "" and not is_queued_for_deletion():
			say_line(said)
		return
	var reply := String(d.call(&"hw_bulk_give", player, self))
	if reply == "":
		return
	if reply == Bulk.T_THANKS:
		_close_talk()
		say_line(reply)
		return
	_present_to(peer, reply, _deal_options(player))
