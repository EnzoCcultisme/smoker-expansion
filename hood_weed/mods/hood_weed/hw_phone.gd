extends "res://scripts/ui/phone_window.gd"
## Téléphone étendu par hood_weed : appli Messages avec les clients du mod (WeedDeals étendu).
## Liste : noms, contact grisé quand il a assez commandé aujourd'hui. Fiche volontairement sobre
## (demande d'enzo) : nom, adresse, commande du jour et prix. Fidélité et variétés restent cachées.

const Strains := preload("res://mods/hood_weed/strains.gd")
const Eco := preload("res://mods/hood_weed/eco.gd")
const T := preload("res://mods/hood_weed/eco_text.gd")
const Bulk := preload("res://mods/hood_weed/bulk.gd")

const LOY_UP := Color(0.45, 0.9, 0.5)
const LOY_DOWN := Color(0.95, 0.5, 0.4)

func _hw() -> Node:
	var d := get_node_or_null(^"/root/WeedDeals")
	return d if d != null and d.has_method(&"hw_client") else null

func _hw_row(id: StringName) -> Dictionary:
	var d := _hw()
	if d == null or id == &"":
		return {}
	return d.call(&"hw_client", id)

## Gros client (v2) : fiche ({} si ce n'en est pas un).
func _hw_brow(id: StringName) -> Dictionary:
	var d := _hw()
	if d == null or not String(id).begins_with("hw_b_"):
		return {}
	return d.call(&"hw_bulk", id)

## Commande voulue aujourd'hui par le client affiché ({lines, n}).
func _hw_want() -> Dictionary:
	var d := _hw()
	if d == null or _hw_row(_messages_client).is_empty():
		return {"lines": [], "n": 0}
	return d.call(&"hw_want", _messages_client)

## (v2, demande d'enzo : on accepte une commande sans l'avoir sur soi.)
func _hw_has_order() -> bool:
	return UIManager.local_player != null

func _fill_messages() -> void:
	if _hw() == null:
		super._fill_messages()
		return
	if _messages_list == null:
		return
	_keep_pad_row(_messages_list)
	for child: Node in _messages_list.get_children():
		_messages_list.remove_child(child)
		child.queue_free()
	_messages_status.text = _messages_status_text()
	if _messages_mode == &"calling":
		_messages_list.add_child(_make_calling_card())
		return
	if not WeedDeals.unlocked():
		return
	if WeedDeals.has_deal():
		var note := _mono_label("Follow the yellow mark.", 12, DIM)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_messages_list.add_child(note)
		return
	if _messages_mode == &"dossier" and (not _hw_row(_messages_client).is_empty() or not _hw_brow(_messages_client).is_empty()):
		_messages_list.add_child(_make_dossier(_messages_client))
		return
	_messages_mode = &"list"
	for row: Dictionary in WeedDeals.client_rows():
		_messages_list.add_child(_make_client_row(row))

func _messages_status_text() -> String:
	var d := _hw()
	if d == null:
		return super._messages_status_text()
	if _messages_mode == &"calling":
		return ""
	if not WeedDeals.unlocked():
		return "No contacts saved."
	if WeedDeals.has_deal():
		return Eco.order_text(d.call(&"hw_deal_lines"), [T.STATUS_JAR, T.STATUS_ONE, T.STATUS_MANY, T.STATUS_MIX],
			{"who": String(d.call(&"hw_deal_name")), "h": ceili(WeedDeals.hours_left())})
	var bd: Dictionary = d.call(&"hw_bulk_deal")
	if String(bd.get("state", "")) == "wait" and _messages_mode != &"dossier":
		var b := _hw_brow(StringName(String(bd.get("client", ""))))
		return Bulk.T_STATUS.format({"who": Bulk.first_name(b), "h": ceili(float(d.call(&"hw_bulk_hours_left")))})
	if _messages_mode == &"dossier":
		return "File."
	return "Pick a contact."

func _make_client_row(row: Dictionary) -> Control:
	var id := StringName(row.get("id", &""))
	if not _hw_brow(id).is_empty():
		return _hw_bulk_row(row)
	if _hw_row(id).is_empty():
		return super._make_client_row(row)
	var left := int(row.get("left", 0))
	var btn := _make_text_button(String(row.get("name", "")))
	btn.name = "Client_%s" % String(id)
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.custom_minimum_size = Vector2(0, 54)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_size_override("font_size", 18)
	btn.pressed.connect(_on_client_pressed.bind(id))
	if left <= 0:
		btn.modulate = Color(1, 1, 1, 0.45)
		var tag := _mono_label(T.ROW_TOMORROW, 11, DIM)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.anchor_left = 1.0
		tag.anchor_right = 1.0
		tag.anchor_top = 0.5
		tag.anchor_bottom = 0.5
		tag.offset_left = -14.0
		tag.offset_right = -14.0
		tag.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		tag.grow_vertical = Control.GROW_DIRECTION_BOTH
		btn.add_child(tag)
	return btn

func _hw_tint_name(btn: Button, col: Color) -> void:
	if not is_instance_valid(btn):
		return
	btn.add_theme_color_override("font_color", col)
	btn.add_theme_color_override("font_focus_color", col)

func _make_dossier(id: StringName) -> Control:
	if not _hw_brow(id).is_empty():
		return _hw_bulk_dossier(id)
	var c := _hw_row(id)
	if c.is_empty():
		return super._make_dossier(id)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_l := _mono_label(Eco.full_name(c).to_upper(), 16, FG)
	name_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(name_l)
	box.add_child(_hw_strain_icons(c))
	var rule := ColorRect.new()
	rule.color = OUTLINE
	rule.custom_minimum_size = Vector2(0, 1)
	box.add_child(rule)
	box.add_child(_hw_line("Address", String(c.get("addr", "")), FG))
	var left := Eco.orders_left(c, GameState.day)
	var want := _hw_want()
	# commande du moment, dans son propre encadré (séparée de la fiche)
	var order_box := VBoxContainer.new()
	order_box.add_theme_constant_override("separation", 4)
	if left > 0:
		var head := _mono_label(T.K_WANTS, 12, DIM)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		order_box.add_child(head)
		var wtext := Eco.order_text(want.get("lines", []), [T.WANT_JAR, T.WANT_ONE, T.WANT_MANY, T.WANT_MIX])
		var what := _mono_label(tr(wtext), 18, FG)
		what.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		what.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		order_box.add_child(what)
	_deal_price = _mono_label("", 22, FG)
	_deal_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	order_box.add_child(_deal_price)
	if left > 0:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _phone_box(BG, Color(OUTLINE, 0.7)))
		panel.add_child(_padded(order_box, 8, 8, 8, 8))
		box.add_child(_padded(panel, 0, 10, 0, 0))
	else:
		box.add_child(_padded(order_box, 0, 8, 0, 0))
	_deal_per = _mono_label("", 11, DIM)
	_deal_per.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_deal_per)
	_jar_count = null
	var empty_text := ""
	if left <= 0:
		empty_text = T.NO_ORDERS
	elif _hw_has_order():
		box.add_child(_make_deal_row())
		# quantité fixée par le client : pas de sélecteur
		for btn: Button in [_jar_minus, _jar_plus]:
			if is_instance_valid(btn):
				btn.visible = false
		if is_instance_valid(_jar_count) and _jar_count.get_parent() is Control:
			(_jar_count.get_parent() as Control).visible = false
	else:
		empty_text = _short_text(_local_jars())
	if empty_text != "":
		var empty := _mono_label(empty_text, 14, DIM)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(_padded(empty, 4, 8, 4, 4))
	if not _messages_error.is_empty():
		var err := _mono_label(_messages_error, 13, Color(0.92, 0.55, 0.42))
		err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(err)
	_refresh_jar_picker()
	return box

## Variétés que le client achète (1 à 3), écrites sous son nom, chacune dans sa couleur.
func _hw_strain_icons(c: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	for st: StringName in Eco.strains_of(c):
		var l := _mono_label(Strains.label(st).to_upper(), 13, Strains.color_of(st))
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row.add_child(l)
	return row

## Ligne de fiche (clé traduite, valeur colorée et non traduite).
func _hw_line(key: String, value: String, color: Color) -> Control:
	var row := _make_id_line(key, value)
	if row.get_child_count() >= 2:
		var v := row.get_child(1) as Label
		if v != null:
			v.add_theme_color_override("font_color", color)
			v.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	return row

func step_jars(step: int) -> bool:
	if not _hw_brow(_messages_client).is_empty():
		return false
	if _hw_row(_messages_client).is_empty():
		return super.step_jars(step)
	if _messages_mode != &"dossier":
		return false
	var next := WeedDeals.clamp_jars(_messages_client, _messages_jars + step)
	if next == _messages_jars:
		return false
	_messages_jars = next
	_messages_error = ""
	_refresh_jar_picker()
	return true

func _refresh_jar_picker() -> void:
	if not _hw_brow(_messages_client).is_empty():
		_hw_bulk_picker()
		return
	if _hw_row(_messages_client).is_empty():
		super._refresh_jar_picker()
		return
	var id := _messages_client
	_messages_jars = WeedDeals.clamp_jars(id, _messages_jars)
	var cap := WeedDeals.jar_cap(id)
	var row := _hw_row(id)
	var total := Eco.order_total(row, _hw_want().get("lines", [])) if Eco.orders_left(row, GameState.day) > 0 else 0
	if is_instance_valid(_deal_price):
		_deal_price.text = GameState.format_money(total) if total > 0 else ""
	if is_instance_valid(_deal_per):
		_deal_per.text = ""
	if not is_instance_valid(_jar_count):
		return
	_jar_count.text = str(_messages_jars)
	_jar_cap.text = "/%d" % cap
	_jar_minus.disabled = _messages_jars <= 1
	_jar_plus.disabled = _messages_jars >= cap
	for btn: Button in [_jar_minus, _jar_plus]:
		if btn.disabled:
			_apply_btn_look(btn, false)

func _make_calling_card() -> Control:
	var c := _hw_row(_messages_client)
	var bulk := _hw_brow(_messages_client)
	if not bulk.is_empty():
		c = {"first": Bulk.first_name(bulk)}
	elif c.is_empty():
		return super._make_calling_card()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 48)
	box.add_child(gap)
	var line := _mono_label("Calling %s" % Eco.first_name(c), 18, FG)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(line)
	var dots := _mono_label("·  ·  ·", 16, DIM)
	dots.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(dots)
	return box

## Unités de la commande du jour si on a tout sur soi, sinon 0.
func _local_jars() -> int:
	if not _hw_brow(_messages_client).is_empty():
		return 1
	var c := _hw_row(_messages_client)
	if c.is_empty():
		return super._local_jars()
	# (v2 : plus besoin d'avoir la commande sur soi)
	return int(_hw_want().get("n", 1))

func _short_text(have: int) -> String:
	if not _hw_brow(_messages_client).is_empty():
		return ""
	var c := _hw_row(_messages_client)
	if c.is_empty():
		return super._short_text(have)
	return T.MISSING.format({"who": Eco.first_name(c)})

## (Le jeu vide le client choisi avant de compter les bocaux : ici on compte d'abord.)
func _commit_call() -> void:
	var id := _messages_client
	var jars := _messages_jars
	var have := _local_jars()
	var short := _short_text(have)
	_call_left = 0.0
	_messages_mode = &"list"
	_messages_client = &""
	_messages_jars = 1
	if id == &"" or WeedDeals == null or WeedDeals.has_deal():
		return
	if have < jars and _hw_brow(id).is_empty() and _hw_row(id).is_empty():
		UIManager.toast(short, UIManager.ToastKind.WARN, 2.0)
		return
	WeedDeals.request_schedule(id, jars)

# ---------- gros clients (v2) ----------

func _hw_bulk_row(row: Dictionary) -> Control:
	var id := StringName(row.get("id", &""))
	var btn := _make_text_button(String(row.get("name", "")))
	btn.name = "Client_%s" % String(id)
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.custom_minimum_size = Vector2(0, 54)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_size_override("font_size", 18)
	# gros client : nom en doré
	_hw_tint_name(btn, Color(0.95, 0.78, 0.35))
	btn.pressed.connect(_on_client_pressed.bind(id))
	if int(row.get("left", 0)) <= 0:
		btn.modulate = Color(1, 1, 1, 0.45)
	btn.add_child(_hw_bulk_badge())
	return btn

## Petit badge doré « BULK QUANTITY » à droite de la ligne d'un gros client.
func _hw_bulk_badge() -> Control:
	var gold := Color(0.95, 0.78, 0.35)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(gold, 0.16)
	sb.border_color = gold
	sb.set_border_width_all(1)
	sb.content_margin_left = 5.0
	sb.content_margin_right = 5.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	panel.add_theme_stylebox_override("panel", sb)
	var tag := _mono_label(Bulk.T_BADGE, 10, gold)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	panel.add_child(tag)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -12.0
	panel.offset_right = -12.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	return panel

func _hw_bulk_dossier(id: StringName) -> Control:
	var b := _hw_brow(id)
	var d := _hw()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_l := _mono_label(Bulk.full_name(b).to_upper(), 16, Color(0.95, 0.78, 0.35))
	name_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(name_l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	for st: StringName in Bulk.strains_of(b):
		var l := _mono_label(Strains.label(st).to_upper(), 13, Strains.color_of(st))
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row.add_child(l)
	box.add_child(row)
	var rule := ColorRect.new()
	rule.color = OUTLINE
	rule.custom_minimum_size = Vector2(0, 1)
	box.add_child(rule)
	_jar_count = null
	_deal_price = null
	_deal_per = null
	var ready := d != null and bool(d.call(&"hw_bulk_ready", id))
	if not ready:
		var none := _mono_label(Bulk.T_NO_ORDER, 14, DIM)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(_padded(none, 4, 8, 4, 4))
		return box
	var w: Dictionary = d.call(&"hw_bulk_want", id)
	var order_box := VBoxContainer.new()
	order_box.add_theme_constant_override("separation", 4)
	var what := _mono_label(Bulk.T_WANTS.format({"what": Bulk.what_text(w)}), 16, FG)
	what.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	what.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	order_box.add_child(what)
	_deal_price = _mono_label(GameState.format_money(int(w.get("total", 0))), 22, FG)
	_deal_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	order_box.add_child(_deal_price)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _phone_box(BG, Color(OUTLINE, 0.7)))
	panel.add_child(_padded(order_box, 8, 8, 8, 8))
	box.add_child(_padded(panel, 0, 10, 0, 0))
	_deal_per = _mono_label("", 11, DIM)
	box.add_child(_deal_per)
	box.add_child(_make_deal_row())
	for btn: Button in [_jar_minus, _jar_plus]:
		if is_instance_valid(btn):
			btn.visible = false
	if is_instance_valid(_jar_count) and _jar_count.get_parent() is Control:
		(_jar_count.get_parent() as Control).visible = false
	_hw_bulk_picker()
	return box

func _hw_bulk_picker() -> void:
	_messages_jars = 1
	if is_instance_valid(_jar_count):
		_jar_count.text = "1"
		_jar_cap.text = "/1"
		_jar_minus.disabled = true
		_jar_plus.disabled = true


# ---------- appels des gros clients (vraie sonnerie du téléphone) ----------

const HW_RING := &"hw"
var _hw_call_words := ""

## Lance un appel entrant comme ceux du jeu. Faux si le téléphone sonne déjà
## (l'appelant affiche alors une notification).
func hw_incoming(caller: String, words: String) -> bool:
	if not _can_ring() or _ring_left > 0.0 or _incoming_name == null:
		return false
	_ring_story = &""
	_ring_shop = &""
	_ring_kind = HW_RING
	_hw_call_words = words
	var secs := 20.0
	if Turf != null:
		secs = float(Turf.RING_SECONDS)
	_start_ring(caller, secs)
	return true

func _on_answer() -> void:
	if _ring_kind != HW_RING or _ring_story != &"":
		super()
		return
	if _ring_left <= 0.0:
		return
	_ring_left = 0.0
	_ring_kind = &""
	_incoming_status.text = "Connected"
	_call_type.start(_hw_call_words)
	_incoming_body.text = ""
	_incoming_buttons.visible = false
	set_process(true)

func _on_hang_up() -> void:
	if _ring_kind == HW_RING:
		_ring_kind = &""
	super()

func _tick_ring(delta: float) -> void:
	if _ring_kind != HW_RING or _ring_story != &"":
		super(delta)
		return
	_ring_left -= delta
	_ring_beep -= delta
	if _ring_beep <= 0.0:
		_ring_beep = 1.6
		Sfx.play_ui(&"phone_ring", -8.0)
	if _ring_left > 0.0:
		return
	_ring_left = 0.0
	_ring_kind = &""
	UIManager.toast(Bulk.T_MISSED.format({"who": _incoming_name.text}),
		UIManager.ToastKind.INFO, 2.6)
	_end_ring()
