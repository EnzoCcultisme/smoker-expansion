extends "res://scripts/npc/npc.gd"
## Passant (archétypes wanderer / neighbour) étendu par hood_weed : on peut lui offrir un joint
## pour trouver un client (économie v1, plan d'enzo). Le joint est donné dans tous les cas :
## 25 % devient client (il veut la variété du joint), 25 % appelle la police (niveau 2),
## 50 % refuse. Celui qui refuse ou appelle la police ne devient pas client.
## Possible une seule fois par passant, après l'arrivée du premier client.

const Eco := preload("res://mods/hood_weed/eco.gd")
const Strains := preload("res://mods/hood_weed/strains.gd")
const T := preload("res://mods/hood_weed/eco_text.gd")

const OPT_OFFER := "hw_offer_"   # + variété du joint

var _hw_offered := false

func _hw_deals() -> Node:
	var d := get_node_or_null(^"/root/WeedDeals")
	return d if d != null and d.has_method(&"hw_add_client") else null

func _with_street_deals(player: Player, options: Array) -> Array:
	var out: Array = super._with_street_deals(player, options)
	if player == null or player.inventory == null or _hw_offered or is_dead() or talk_owner != null:
		return out
	if _calling_peer != 0 or _panic_left > 0.0 or not STREET_WEED_BUYERS.has(archetype):
		return out
	var d := _hw_deals()
	if d == null or not bool(d.call(&"hw_can_recruit")):
		return out
	var rows: Array = []
	for s: StringName in Eco.JOINTS:
		if player.inventory.count_of(Eco.JOINTS[s]) > 0:
			rows.append({"id": StringName(OPT_OFFER + String(s)),
				"label": T.OFFER_JOINT.format({"strain": Strains.label(s)})})
	rows.append_array(out)
	return rows

func _handle_option(option_id: StringName, peer: int) -> void:
	var sid := String(option_id)
	if not sid.begins_with(OPT_OFFER):
		super._handle_option(option_id, peer)
		return
	if not NetUtil.is_server(self):
		return
	var player := NetUtil.player_for_peer(peer)
	if player == null:
		return
	_hw_offer(player, StringName(sid.trim_prefix(OPT_OFFER)))

func _hw_offer(player: Player, strain: StringName) -> void:
	var joint := Eco.joint_of(strain)
	var d := _hw_deals()
	if _hw_offered or joint == &"" or d == null or is_dead():
		_close_talk()
		return
	if player.inventory == null or player.inventory.count_of(joint) <= 0:
		_present_to(player.peer_id, "You've got nothing on you.", QuestLog.merged_options(archetype))
		return
	if not player.inventory.remove(joint, 1):
		_close_talk()
		return
	_hw_offered = true
	var roll := randi_range(1, 100)
	if roll <= Eco.RECRUIT_POLICE:
		_close_talk()
		_start_police_call(player, T.COPS[randi() % T.COPS.size()], true)
		return
	var line: String = T.NO[randi() % T.NO.size()]
	if roll <= Eco.RECRUIT_POLICE + Eco.RECRUIT_CLIENT:
		var model := character.model_path() if character != null else ""
		if bool(d.call(&"hw_add_client", player, model, archetype, strain)):
			line = T.YES[randi() % T.YES.size()]
	_close_talk()
	if ped_event != null:
		ped_leave_event()
	if character != null:
		character.stop_talk()
	say_line(line)
	_enter_idle()
	if nav.route != null or ped_brain != null:
		_state = 1
