extends RefCounted
## Contenants de weed (hood_weed) : jar 15 g et large bag 50 g, posables.
## Le contenu est écrit dans l'identifiant de l'objet (hw_jar_amnesia_13) : il survit
## ainsi à tout (sauvegarde, sol, coffre, ramassage, réseau) sans donnée en plus.
## 1 g = 1 tête séchée. Le bag de 5 g est le bocal du jeu (canabis_jar_full) renommé.

const Strains := preload("res://mods/hood_weed/strains.gd")
const Models := preload("res://mods/hood_weed/models.gd")

## MODE TEST (demande d'enzo, 2026-12-04) : le jardinier vend les têtes séchées à 1 $.
## À remettre à false avant de diffuser le mod.
const TEST_SELL_DRY := false

const BAG_GRAMS := 5
const EMPTY_BAG := &"canabis_jar_empty"    # bocal vide du jeu = « Empty Bag »

const KINDS := {
	&"jar": {
		"label": "Jar", "cap": 15,
		"size": Vector3(0.25, 0.36, 0.25),     # encombrement posé (m), d'après les modèles d'enzo
		"model": "Jar",                        # Jar_<état>[_Mac1].glb dans HOOD/mods/hood_weed/models
		"states": [[0, "Empty"], [1, "Low"], [6, "Mid"], [11, "Full"]],   # [à partir de x g, état]
	},
	&"largebag": {
		"label": "Large Bag", "cap": 50,
		"size": Vector3(0.72, 0.52, 0.76),
		"model": "LargeBag",
		"states": [[0, "Empty"], [1, "Low"], [17, "Mid"], [34, "Full"]],
	},
	# Bangs (modèles d'enzo, un seul modèle par bang) : taffe = hit g, effets pendant seconds
	&"bang": {
		"label": "Bang", "cap": 6, "bang": true, "hit": 1, "seconds": 240.0, "price": 3000,   # pawn shop
		"size": Vector3(0.2, 0.38, 0.2),
		"model": "Bang1", "single": true,
	},
	&"bang2": {
		"label": "Bubble Bang", "cap": 6, "bang": true, "hit": 1, "seconds": 240.0, "price": 3000,
		"size": Vector3(0.19, 0.38, 0.19),
		"model": "Bang2", "single": true,
	},
	&"bigbang": {
		"label": "Large Bang", "cap": 10, "bang": true, "hit": 2, "seconds": 480.0, "price": 7000,
		"size": Vector3(0.27, 0.42, 0.27),
		"model": "BigBang", "single": true,
	},
}

## Bang : E court = ouvrir, E maintenu = une taffe (hit g). Effets pendant « seconds » du bang.
const BANG_HOLD := 0.9          # durée d'appui pour tirer une taffe (s)
const BANG_ANIM := 3.2          # le joueur prend le bang : montée, taffe, redescente (s)

## Ce qu'un clic gauche sait déposer dans un contenant posé (bag vide, bag plein, têtes séchées).
static func accepts_in_hand(id: StringName) -> bool:
	return id == EMPTY_BAG or Strains.by_bag(id) != &"" or Strains.by_dry(id) != &""

static func is_bang(kind: StringName) -> bool:
	return bool(KINDS.get(kind, {}).get("bang", false))

## Effets par variété (résistance, vitesse) ; la durée vient du bang.
## Effets rééquilibrés (enzo, 2026-12-05) : référence = ancien bang Mac 1 (résistance 15 %,
## +8 % vitesse, effet visuel 0,8) = 100 %. Amnesia 40 %, Mac 1 80 %, Purple Cream 110 % (+ saut).
const BANG := {
	&"amnesia": {"resist": 0.06, "speed": 0.0, "jump": 0.0, "high": 0.32, "high_seconds": 10.0},
	&"mac1": {"resist": 0.12, "speed": 0.064, "jump": 0.0, "high": 0.64, "high_seconds": 12.0},
	&"purple": {"resist": 0.165, "speed": 0.088, "jump": 0.1, "high": 0.88, "high_seconds": 14.0},
}

static func cap(kind: StringName) -> int:
	return int(KINDS[kind]["cap"])

static func id_of(kind: StringName, strain: StringName, grams: int) -> StringName:
	if grams <= 0 or strain == &"":
		return StringName("hw_%s_empty" % kind)
	return StringName("hw_%s_%s_%d" % [kind, strain, grams])

## {kind, strain, grams} ou {} si ce n'est pas un de nos contenants.
static func parse(item_id: StringName) -> Dictionary:
	var s := String(item_id)
	if not s.begins_with("hw_"):
		return {}
	var parts := s.substr(3).split("_")
	if parts.size() < 2 or not KINDS.has(StringName(parts[0])):
		return {}
	var kind := StringName(parts[0])
	if parts[1] == "empty":
		return {"kind": kind, "strain": &"", "grams": 0}
	if parts.size() < 3 or not Strains.has(StringName(parts[1])):
		return {}
	return {"kind": kind, "strain": StringName(parts[1]), "grams": clampi(int(parts[2]), 0, cap(kind))}

static func name_of(kind: StringName, strain: StringName, grams: int) -> String:
	var label := String(KINDS[kind]["label"])
	if grams <= 0 or strain == &"":
		return "Empty " + label
	if is_bang(kind):
		return "%s (%s %dg)" % [label, Strains.label(strain), grams]
	return "%s of %s (%dg)" % [label, Strains.label(strain), grams]

## Tous les identifiants à créer : vide + chaque variété de 1 à la capacité.
static func all_ids() -> Array:
	var out: Array = []
	for kind: StringName in KINDS:
		out.append(id_of(kind, &"", 0))
		for strain: StringName in Strains.LIST:
			for g in range(1, cap(kind) + 1):
				out.append(id_of(kind, strain, g))
	return out

## Suffixe des modèles d'une variété (Amnesia = modèle de base).
const MODEL_SUFFIX := {&"mac1": "_Mac1", &"purple": "_Purple"}

static func state_of(kind: StringName, grams: int) -> String:
	var out := "Empty"
	for row: Array in KINDS[kind]["states"]:
		if grams >= int(row[0]):
			out = String(row[1])
	return out

## Nom du modèle (sans .glb) pour ce contenant ; « Bag » pour les bags de 5 g.
static func model_base(kind: StringName, strain: StringName, grams: int) -> String:
	if bool(KINDS.get(kind, {}).get("single", false)):
		return String(KINDS[kind]["model"])
	var state := state_of(kind, grams) if kind != &"bag" else ("Full" if grams > 0 else "Empty")
	var base := ("Bag" if kind == &"bag" else String(KINDS[kind]["model"])) + "_" + state
	if state != "Empty":
		base += String(MODEL_SUFFIX.get(strain, ""))
	return base

## Fichier .glb existant pour cet état ("" si aucun) ; la version de base sert de repli.
static func model_file(kind: StringName, strain: StringName, grams: int) -> String:
	var base := model_base(kind, strain, grams)
	if Models.exists(base + ".glb"):
		return base + ".glb"
	var plain := base.trim_suffix(String(MODEL_SUFFIX.get(strain, "@")))
	if Models.exists(plain + ".glb"):
		return plain + ".glb"
	return ""

## Icône rendue depuis le modèle (icons/storage/<modèle>.ctex), null si absente.
## Mise en cache : beaucoup d'identifiants (1 à 50 g) partagent la même icône.
static var _icons: Dictionary = {}

static func icon_for(kind: StringName, strain: StringName, grams: int) -> Texture2D:
	var base := model_base(kind, strain, grams)
	var key := "%s|%s" % [base, strain if grams > 0 else &""]
	if not _icons.has(key):
		_icons[key] = _make_icon(base, strain, grams)
	return _icons[key]

static func _make_icon(base: String, strain: StringName, grams: int) -> Texture2D:
	var img := _load_ctex("res://mods/hood_weed/icons/storage/%s.ctex" % base.to_lower())
	if img == null:
		# pas d'icône pour cette variété : celle de base (Amnesia), teintée comme la variété
		var plain := base.trim_suffix(String(MODEL_SUFFIX.get(strain, "@")))
		img = _load_ctex("res://mods/hood_weed/icons/storage/%s.ctex" % plain.to_lower())
		if img == null:
			return null
		if plain != base and grams > 0:
			var t := Strains.icon_tint_of(strain)
			img.convert(Image.FORMAT_RGBA8)
			for y in img.get_height():
				for x in img.get_width():
					var c := img.get_pixel(x, y)
					img.set_pixel(x, y, Color(c.r * t.r, c.g * t.g, c.b * t.b, c.a))
	return ImageTexture.create_from_image(img)

static func _load_ctex(path: String) -> Image:
	var bytes := FileAccess.get_file_as_bytes(path)
	var img := Image.new()
	if bytes.size() <= 56 or img.load_webp_from_buffer(bytes.slice(56)) != OK:
		return null
	return img
