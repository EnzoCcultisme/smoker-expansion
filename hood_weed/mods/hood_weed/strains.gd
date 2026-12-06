extends RefCounted
## Table des variétés de weed (hood_weed). Pour en ajouter une : une ligne ici
## + ses objets (graine, tête) dans mod_main.NEW_ITEMS.

## Journal détaillé (chaque pot, séchoir, modèle chargé...) : utile pour déboguer, bruyant sinon.
const DEBUG := false

const BASE_HOURS := 5.0   # heures de jeu par stade pour l'Amnesia (valeur du jeu)
const DEFAULT := &"amnesia"

const LIST := {
	&"amnesia": {
		"label": "Amnesia",
		"color": Color(0.62, 1.0, 0.45),       # couleur de la variété dans l'interface (vert clair)
		"seed": &"canabis_seed",
		"grown": &"canabis_grown",
		"dry": &"canabis_dry",
		"bag": &"canabis_jar_full",            # bocal du jeu = « Amnesia Bag (5g) »
		"slowdown": 1.0,
		"tint": Color(1, 1, 1),
		"icon_tint": Color(1, 1, 1),
	},
	&"mac1": {
		"label": "Mac 1",
		"color": Color(1.0, 0.6, 0.18),        # orange
		"seed": &"canabis_seed_mac1",
		"grown": &"canabis_grown_mac1",
		"dry": &"canabis_dry_mac1",
		"bag": &"canabis_bag_mac1",
		"slowdown": 1.6,                       # 8 h/stade (enzo, 2026-12-05 ; avant 10 h)
		"legacy_hours": [10.0, 20.0],          # anciennes durées (sauvegardes sans variété)
		"tint": Color(0.2, 0.26, 0.25),       # repli si un modèle d'enzo manque : modèle du jeu assombri
		"icon_tint": Color(0.42, 0.5, 0.48),  # repli si une icône manque
		# modèles d'enzo (HOOD/mods/hood_weed/models) ; absents = modèles du jeu teintés
		"stage_models": ["Mac1_Stage01.glb", "Mac1_Stage02.glb", "Mac1_Stage03.glb", "Mac1_Stage04.glb"],
		"grown_model": "Mac1_Grown.glb",
		"dry_model": "Mac1_Dry.glb",
	},
	&"purple": {
		"label": "Purple Cream",
		"color": Color(0.74, 0.45, 1.0),       # violet
		"seed": &"canabis_seed_purple",
		"grown": &"canabis_grown_purple",
		"dry": &"canabis_dry_purple",
		"bag": &"canabis_bag_purple",
		"slowdown": 2.4,                       # 12 h/stade
		"dry_yield": 0.7,                      # 30 % de têtes en moins au séchage
		"tint": Color(0.42, 0.26, 0.48),      # repli si un modèle d'enzo manque : violet sombre
		"icon_tint": Color(0.72, 0.5, 0.82),
		"stage_models": ["Purple_Stage01.glb", "Purple_Stage02.glb", "Purple_Stage03.glb", "Purple_Stage04.glb"],
		"grown_model": "Purple_Grown.glb",
		"dry_model": "Purple_Dry.glb",
	},
}

## Têtes séchées obtenues (x rendement de la variété, au moins 1).
static func dry_amount(id: StringName, base: int) -> int:
	return maxi(1, roundi(base * float(row(id).get("dry_yield", 1.0))))

static func legacy_hours(id: StringName) -> Array:
	return row(id).get("legacy_hours", [])

static func has(id: StringName) -> bool:
	return LIST.has(id)

static func row(id: StringName) -> Dictionary:
	return LIST.get(id, LIST[DEFAULT])

static func label(id: StringName) -> String:
	return String(row(id)["label"])

static func seed_of(id: StringName) -> StringName:
	return row(id)["seed"]

static func grown_of(id: StringName) -> StringName:
	return row(id)["grown"]

static func dry_of(id: StringName) -> StringName:
	return row(id)["dry"]

## Variété dont c'est la tête fraîche (&"" sinon).
static func by_grown(item_id: StringName) -> StringName:
	for k: StringName in LIST:
		if LIST[k]["grown"] == item_id:
			return k
	return &""

static func hours_of(id: StringName) -> float:
	return BASE_HOURS * float(row(id)["slowdown"])

## Couleur de la variété dans l'interface (barre d'effets, noms visés).
static func color_of(id: StringName) -> Color:
	return row(id).get("color", Color.WHITE)

## Variété dont le nom apparaît dans ce texte (&"" sinon).
static func in_text(text: String) -> StringName:
	var l := text.to_lower()
	for k: StringName in LIST:
		if l.contains(label(k).to_lower()):
			return k
	return &""

static func tint_of(id: StringName) -> Color:
	return row(id)["tint"]

static func icon_tint_of(id: StringName) -> Color:
	return row(id).get("icon_tint", tint_of(id))

static func stage_models(id: StringName) -> Array:
	return row(id).get("stage_models", [])

static func grown_model(id: StringName) -> String:
	return String(row(id).get("grown_model", ""))

## Variété dont c'est la graine (&"" si ce n'est pas une graine connue).
static func by_seed(item_id: StringName) -> StringName:
	for k: StringName in LIST:
		if LIST[k]["seed"] == item_id:
			return k
	return &""

static func bag_of(id: StringName) -> StringName:
	return row(id)["bag"]

## Variété dont c'est la tête séchée (&"" sinon).
static func by_dry(item_id: StringName) -> StringName:
	for k: StringName in LIST:
		if LIST[k]["dry"] == item_id:
			return k
	return &""

## Variété dont c'est le bag de 5 g (&"" sinon).
static func by_bag(item_id: StringName) -> StringName:
	for k: StringName in LIST:
		if LIST[k]["bag"] == item_id:
			return k
	return &""
