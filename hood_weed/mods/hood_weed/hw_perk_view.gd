extends "res://scripts/ui/perk_tree_view.gd"
## Arbre des compétences du planificateur (PERKS) étendu par hood_weed : colonne GROWING en plus.
## Les compétences du jeu passent par le code du jeu ; les nôtres par grow.gd et mod_main.

const Grow := preload("res://mods/hood_weed/grow.gd")

var _hw_cols: Array[Dictionary] = []
var _hw_forward: Array[Callable] = []   # gestionnaires du jeu pour un clic sur une compétence

func _ready() -> void:
	super()
	hw_hook.call_deferred()

## Le clic sur une compétence passe d'abord par nous : les nôtres sont gérées ici, les autres
## sont renvoyées au planificateur du jeu.
func hw_hook() -> void:
	for c: Dictionary in perk_pressed.get_connections():
		var cb: Callable = c["callable"]
		if cb.get_object() == self:
			continue
		perk_pressed.disconnect(cb)
		_hw_forward.append(cb)
	if not perk_pressed.is_connected(_hw_on_pressed):
		perk_pressed.connect(_hw_on_pressed)
	_fitted = false
	queue_redraw()

func _hw_on_pressed(id: StringName) -> void:
	if not Grow.has(id):
		for cb: Callable in _hw_forward:
			if cb.is_valid():
				cb.call(id)
		return
	if Grow.owned(id):
		return
	var why := Grow.blocker(id)
	if why != "":
		UIManager.toast(why, UIManager.ToastKind.WARN, 2.4)
		return
	# même fenêtre de confirmation que les compétences du jeu (celle du planificateur)
	var planner: Object = _hw_forward[0].get_object() if not _hw_forward.is_empty() else null
	if planner != null and planner.has_method(&"_show_confirm") and planner.get(&"_confirm_body") != null:
		planner.set(&"_perk_pending", &"")
		planner.set(&"_confirm_action", _hw_buy.bind(id))
		(planner.get(&"_confirm_ok") as Button).text = "UNLOCK"
		(planner.get(&"_confirm_title") as Label).text = "UNLOCK PERK"
		(planner.get(&"_confirm_body") as Label).text = "Unlock %s for %s?\n%s" % [Grow.label(id),
			GameState.format_money(Grow.price(id)), String(Grow.perk(id).get("blurb", ""))]
		planner.call(&"_show_confirm")
	else:
		_hw_buy(id)

func _hw_buy(id: StringName) -> void:
	var main := get_tree().get_first_node_in_group(&"hood_weed_main")
	if main != null:
		main.call(&"request_grow_unlock", id)

# ---------- colonne en plus ----------

func _columns() -> Array[Dictionary]:
	if _hw_cols.is_empty():
		_hw_cols.append_array(super())
		_hw_cols.append(Grow.COLUMN)
	return _hw_cols

func _owned(id: StringName) -> bool:
	return Grow.owned(id) if Grow.has(id) else super(id)

func _price(id: StringName) -> int:
	return Grow.price(id) if Grow.has(id) else super(id)

func _previous(id: StringName) -> StringName:
	return Grow.previous(id) if Grow.has(id) else super(id)

func _is_soon(id: StringName) -> bool:
	return false if Grow.has(id) else super(id)

func _is_default(id: StringName) -> bool:
	return Grow.is_default(id) if Grow.has(id) else super(id)

func _tooltip_for(id: StringName) -> String:
	if not Grow.has(id):
		return super(id)
	var out := "%s\n%s" % [Grow.label(id), String(Grow.perk(id).get("blurb", ""))]
	var why := Grow.blocker(id)
	if why != "" and not Grow.owned(id):
		out += "\n\n" + why
	return out

func _effect_line(row: Dictionary, kind: StringName) -> String:
	if not Grow.has(StringName(row.get("id", &""))):
		return super(row, kind)
	return "Always available" if bool(row.get("default", false)) else "Gardener sells them"
