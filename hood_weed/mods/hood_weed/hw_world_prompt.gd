extends "res://scripts/ui/world_prompt.gd"
## Bulle « objet visé » étendue par hood_weed : le nom d'une variété (Amnesia, Mac 1, Purple Cream)
## s'affiche dans sa couleur, ex. « Bang (Amnesia 5g) ». Le reste du texte ne change pas.

const Strains := preload("res://mods/hood_weed/strains.gd")

func _build_row() -> void:
	super()
	var out: Array[Dictionary] = []
	for part: Dictionary in _pieces:
		var segs: Array = _hw_split(String(part.get("text", ""))) if not part.has("key") else []
		if segs.size() <= 1:
			out.append(part)
			continue
		# un morceau de texte -> plusieurs étiquettes collées (sans l'écart de la rangée)
		var old := part["node"] as Control
		var box := HBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override(&"separation", 0)
		_row.add_child(box)
		_row.move_child(box, old.get_index())
		_row.remove_child(old)
		old.queue_free()
		for seg: Array in segs:
			var label := _make_label(15, seg[1], false)
			label.visible = false
			box.add_child(label)
			out.append({"text": seg[0], "node": label})
	_pieces = out

## [[texte, couleur], ...] : les noms de variété en couleur, le reste en blanc.
func _hw_split(text: String) -> Array:
	var out: Array = []
	var rest := text
	while rest != "":
		var at := -1
		var found := &""
		for k: StringName in Strains.LIST:
			var i := rest.findn(Strains.label(k))
			if i >= 0 and (at < 0 or i < at):
				at = i
				found = k
		if at < 0:
			out.append([rest, TEXT_COLOR])
			break
		if at > 0:
			out.append([rest.substr(0, at), TEXT_COLOR])
		var n := Strains.label(found).length()
		out.append([rest.substr(at, n), Strains.color_of(found)])
		rest = rest.substr(at + n)
	return out
