extends "res://scripts/ui/hud_buffs.gd"
## Barre d'effets : les effets du mod (joints, bangs) sont dessinés avec la couleur de leur variété,
## puis le jeu dessine ses propres effets à la suite (décalés).

const Strains := preload("res://mods/hood_weed/strains.gd")

var _hw_game_only := false

func _ready() -> void:
	super()
	set_process(true)
	print("[hood_weed] barre d'effets étendue")

func _buffs() -> Dictionary:
	var all: Dictionary = super()
	if not _hw_game_only:
		return all
	var game := {}
	for k in all:
		if not (all[k] as Dictionary).has("hw"):
			game[k] = all[k]
	return game

## Couleur de la variété citée dans le nom de l'effet (« Mac 1 Joint » -> orange).
static func hw_color(label: String) -> Color:
	var s := Strains.in_text(label)
	return Strains.color_of(s if s != &"" else Strains.DEFAULT)

func _draw() -> void:
	var x := 0.0
	var size_px := 11
	var all := _buffs()
	if _font != null:
		for kind in all:
			var row: Dictionary = all[kind]
			if not row.has("hw"):
				continue
			var color := hw_color(String(kind))
			var text := "%s %ds" % [String(kind).to_upper(), ceili(float(row["left"]))]
			var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x + PAD_X * 2.0
			var box := Rect2(x, 0.0, w, CHIP_H)
			draw_rect(box, Color(0.0, 0.0, 0.0, 0.55))
			var left := clampf(float(row["left"]) / maxf(float(row["seconds"]), 0.01), 0.0, 1.0)
			draw_rect(Rect2(x, CHIP_H - 3.0, w * left, 3.0), color)
			draw_rect(box, Color(color, 0.7), false, 1.0)
			draw_string(_font, Vector2(x + PAD_X, CHIP_H - 5.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)
			x += w + CHIP_GAP
	draw_set_transform(Vector2(x, 0.0))
	_hw_game_only = true
	super()
	_hw_game_only = false
	draw_set_transform(Vector2.ZERO)
