extends RefCounted
## Compétences « GROWING » (hood_weed) : colonne ajoutée à l'arbre des compétences du planificateur
## (PERKS), à côté de WEAPONS. Même principe que les armes : on débloque avec l'argent de la
## banque familiale, dans l'ordre de la colonne, et le jardinier ne vend une graine que débloquée.
## Les compétences achetées sont rangées avec celles du jeu (Heists._perks) : sauvegardées et
## envoyées aux autres joueurs par le jeu lui-même.

const COLUMN := {
	"id": &"growing",
	"name": "GROWING",
	"kind": &"unlock",
	"perks": [
		{"id": &"grow_amnesia", "name": "Amnesia Seeds", "item": &"canabis_seed", "default": true,
			"blurb": "Basic strain. Always sold by the gardener."},
		{"id": &"grow_mac1", "name": "Mac 1 Seeds", "item": &"canabis_seed_mac1", "price": 10000,
			"blurb": "The gardener sells Mac 1 seeds. Slower to grow, stronger effects."},
		{"id": &"grow_purple", "name": "Purple Cream Seeds", "item": &"canabis_seed_purple", "price": 20000,
			"blurb": "The gardener sells Purple Cream seeds. The slowest and the strongest."},
	],
}

static func perks() -> Array:
	return COLUMN["perks"]

static func perk(id: StringName) -> Dictionary:
	for row: Dictionary in perks():
		if StringName(row["id"]) == id:
			return row
	return {}

static func has(id: StringName) -> bool:
	return not perk(id).is_empty()

static func is_default(id: StringName) -> bool:
	return bool(perk(id).get("default", false))

static func price(id: StringName) -> int:
	return 0 if is_default(id) else int(perk(id).get("price", 0))

static func label(id: StringName) -> String:
	return String(perk(id).get("name", "this perk"))

static func previous(id: StringName) -> StringName:
	var prev := &""
	for row: Dictionary in perks():
		if StringName(row["id"]) == id:
			return prev
		prev = StringName(row["id"])
	return &""

static func _heists() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(^"Heists") if tree != null else null

## Débloquée ? (celles par défaut le sont toujours)
static func owned(id: StringName) -> bool:
	if is_default(id):
		return true
	var h := _heists()
	if h == null:
		return false
	var got: Variant = h.get(&"_perks")
	return got is Dictionary and bool((got as Dictionary).get(String(id), false))

## Compétence qui débloque cet objet (&"" si l'objet n'en dépend pas).
static func perk_for_item(item_id: StringName) -> StringName:
	for row: Dictionary in perks():
		if StringName(row.get("item", &"")) == item_id:
			return StringName(row["id"])
	return &""

## Le jardinier refuse de vendre cet objet tant que sa compétence n'est pas débloquée.
static func item_locked(item_id: StringName) -> bool:
	var id := perk_for_item(item_id)
	return id != &"" and not owned(id)

## Raison pour laquelle on ne peut pas débloquer (« » si c'est possible).
static func blocker(id: StringName) -> String:
	if not has(id):
		return "Unknown perk."
	if owned(id):
		return "Already unlocked."
	var prev := previous(id)
	if prev != &"" and not owned(prev):
		return "Unlock %s first." % label(prev)
	var cost := price(id)
	if cost > 0 and GameState != null and int(GameState.bank_balance()) < cost:
		return "Need %s in the family bank." % GameState.format_money(cost)
	return ""
