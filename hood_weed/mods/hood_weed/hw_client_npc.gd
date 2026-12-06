extends "res://scripts/npc/weed_client_npc.gd"
## Client au rendez-vous, version hood_weed : nom, apparence et variété viennent des clients
## du mod (WeedDeals étendu, hw_deals.gd). On lui remet des bags de sa variété ; on peut lui
## offrir un joint (fidélité +1, et un joint d'une autre variété lui fait changer de variété).
## Le premier client donne son conseil (recruter avec un joint) après la première livraison.

const Strains := preload("res://mods/hood_weed/strains.gd")
const Eco := preload("res://mods/hood_weed/eco.gd")
const T := preload("res://mods/hood_weed/eco_text.gd")

const OPT_GIFT := "hw_gift_"          # + variété du joint
const OPT_TIP_OK := &"hw_tip_ok"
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
	var row := _hw_row()
	if String(row.get("model", "")) != "":
		model_override = String(row["model"])
	super._apply_archetype()

func _apply_client() -> void:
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

func speaker_is_name() -> bool:
	return _hw_ours() or super.speaker_is_name()

## Pair distant : le PNJ peut arriver avant la liste des clients ; on attend la synchro.
func _hw_wait_sync() -> void:
	var d := get_node_or_null(^"/root/WeedDeals")
	if _hw_waiting or d == null or not d.has_signal(&"deals_changed"):
		return
	_hw_waiting = true
	d.connect(&"deals_changed", _hw_on_sync)

func _hw_on_sync() -> void:
	var row := _hw_row()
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
	if not _hw_ours():
		return super._open_line()
	if _hw_hold:
		return T.STARTER_TIP
	if WeedDeals == null or not WeedDeals.has_deal() or _leaving or WeedDeals.deal_client() != client_id:
		return "Wrong person. Keep walking."
	return _hw_order_text([T.OPEN_JAR, T.OPEN_ONE, T.OPEN_MANY, T.OPEN_MIX],
		{"money": GameState.format_money(WeedDeals.deal_total())})

func _deal_options(player: Player) -> Array:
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
