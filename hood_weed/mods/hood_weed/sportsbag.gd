extends RefCounted
## Sac de sport (hood_weed v2) : 100 g d'une seule variété. Comme le sac de billets du jeu,
## il se porte à deux mains et ne va pas dans l'inventaire (objet « carry_only » du jeu) ;
## il se pose dans un coffre ou un van, et se livre en le déposant dans le van d'un gros client.
## Le contenu est écrit dans l'identifiant (hw_sportsbag_amnesia_73), comme les jars :
## il survit au sol, au coffre, à la sauvegarde et au réseau sans donnée en plus.
## Vendu vide par le jardinier (il apparaît par terre devant le joueur).
##
## Remplissage (clic gauche en visant le sac posé, voir hw_deals.gd) : têtes séchées, bag de
## 5 g plein, jar ou large bag de la même variété. Un « Empty Bag » en main reprend 5 g.
##
## Modèles : SportsBag_Stage01..05 (.glb, suffixe _Mac1 / _Purple
## possible) dans le dossier des modèles du mod ; en attendant, le sac de billets du jeu.

const Strains := preload("res://mods/hood_weed/strains.gd")
const Storage := preload("res://mods/hood_weed/storage.gd")
const Models := preload("res://mods/hood_weed/models.gd")

const CAP := 100
const PRICE := 700               # prix du sac vide chez le jardinier (enzo, 2026-12-07)
const EMPTY := &"hw_sportsbag_empty"
const BASE_ITEM := &"money_bag"  # objet du jeu copié (modèle et comportement du sac de billets)
const MODEL_SUFFIX := {&"mac1": "_Mac1", &"purple": "_Purple"}

static func id_of(strain: StringName, grams: int) -> StringName:
	if grams <= 0 or strain == &"":
		return EMPTY
	return StringName("hw_sportsbag_%s_%d" % [strain, clampi(grams, 1, CAP)])

static func is_bag(item_id: StringName) -> bool:
	return String(item_id).begins_with("hw_sportsbag_")

## {strain, grams} ou {} si ce n'est pas un sac de sport.
static func parse(item_id: StringName) -> Dictionary:
	var s := String(item_id)
	if not s.begins_with("hw_sportsbag_"):
		return {}
	var rest := s.trim_prefix("hw_sportsbag_")
	if rest == "empty":
		return {"strain": &"", "grams": 0}
	var cut := rest.rfind("_")
	if cut <= 0:
		return {}
	var strain := StringName(rest.substr(0, cut))
	if not Strains.has(strain):
		return {}
	return {"strain": strain, "grams": clampi(rest.substr(cut + 1).to_int(), 0, CAP)}

static func name_of(strain: StringName, grams: int) -> String:
	if grams <= 0 or strain == &"":
		return "Empty Sports Bag"
	return "Sports Bag of %s (%dg)" % [Strains.label(strain), grams]

static func all_ids() -> Array:
	var out: Array = [EMPTY]
	for s: StringName in Strains.LIST:
		for g in range(1, CAP + 1):
			out.append(id_of(s, g))
	return out

## Stade du modèle d'enzo : 1 vide, 2-4 de plus en plus rempli, 5 plein (fermé).
static func stage_of(grams: int) -> int:
	if grams <= 0:
		return 1
	if grams >= CAP:
		return 5
	return 2 + mini(2, (grams * 3) / CAP)

static func state_of(grams: int) -> String:
	return "Stage%02d" % stage_of(grams)

## Modèle d'enzo pour cet état ("" = absent : on garde le sac de billets).
static func model_file(strain: StringName, grams: int) -> String:
	var base := "SportsBag_" + state_of(grams)
	if grams > 0 and Models.exists(base + String(MODEL_SUFFIX.get(strain, "")) + ".glb"):
		return base + String(MODEL_SUFFIX.get(strain, "")) + ".glb"
	if Models.exists(base + ".glb"):
		return base + ".glb"
	return ""

## Icône rendue depuis le modèle (null = on garde celle du sac de billets).
static func icon_of(strain: StringName, grams: int) -> Texture2D:
	var file := model_file(strain, grams)
	if file == "":
		return null
	var path := "res://mods/hood_weed/icons/storage/%s.ctex" % file.get_basename().to_lower()
	var img: Image = Storage._load_ctex(path)
	return ImageTexture.create_from_image(img) if img != null else null

## Crée les objets dans ItemDB (copies du sac de billets). Renvoie le nombre créé.
static func register(items: Dictionary, by_category: Dictionary) -> int:
	var base := ItemDB.get_item(BASE_ITEM)
	if base == null:
		push_error("[hood_weed] sac de sport : objet de base introuvable (money_bag)")
		return 0
	var n := 0
	for id: StringName in all_ids():
		var p := parse(id)
		var s: StringName = p["strain"]
		var g: int = p["grams"]
		var it := base.duplicate() as ItemData
		it.id = id
		it.display_name = name_of(s, g)
		it.description = "Holds up to %dg of dried buds, one strain only. Too big for your pockets: carry it, load it in a trunk. Aim at it and left-click with buds, a bag, a jar or a large bag to pour it in; right-click with an empty bag, jar or large bag to fill it from the sports bag." % CAP
		it.carry_only = true
		it.max_stack = 1
		it.buy_price = PRICE if g == 0 else 0
		it.sell_value = 0
		it.illegal = g > 0
		var file := model_file(s, g)
		if file != "":
			var packed := Models.grounded(file)
			if packed != null:
				it.world_scene = packed
				it.hand_scene = packed
			var icon := icon_of(s, g)
			if icon != null:
				it.icon = icon
		items[String(id)] = it
		var cat: Array = by_category.get(it.category, [])
		if not cat.has(it):
			cat.append(it)
			by_category[it.category] = cat
		n += 1
	return n

# ---------- remplissage ----------

## Ce que le sac accepte en main : têtes séchées, bag plein, jar / large bag non vides, bag vide (reprendre).
static func accepts_in_hand(id: StringName) -> bool:
	if id == Storage.EMPTY_BAG or Strains.by_dry(id) != &"" or Strains.by_bag(id) != &"":
		return true
	var p := Storage.parse(id)
	return not p.is_empty() and (p["kind"] == &"jar" or p["kind"] == &"largebag") and int(p["grams"]) > 0

## Clic droit (reprendre) : Empty Bag, ou jar / large bag vide ou pas plein.
static func accepts_take(id: StringName) -> bool:
	if id == Storage.EMPTY_BAG:
		return true
	var p := Storage.parse(id)
	return not p.is_empty() and (p["kind"] == &"jar" or p["kind"] == &"largebag")

## Reprendre du sac de sport dans le contenant en main (on remplit le contenant au maximum).
static func plan_take(hand_id: StringName, strain: StringName, grams: int) -> Dictionary:
	if grams <= 0:
		return {"error": "The sports bag is empty."}
	if hand_id == Storage.EMPTY_BAG:
		if grams < Storage.BAG_GRAMS:
			return {"error": "Needs %dg to fill a bag." % Storage.BAG_GRAMS}
		return {"take": 1, "give": Strains.bag_of(strain), "grams": grams - Storage.BAG_GRAMS, "strain": strain}
	var p := Storage.parse(hand_id)
	if p.is_empty():
		return {}
	var held := int(p["grams"])
	if held > 0 and p["strain"] != strain:
		return {"error": "That holds %s only." % Strains.label(p["strain"])}
	var amount := mini(Storage.cap(p["kind"]) - held, grams)
	if amount <= 0:
		return {"error": "It's already full."}
	return {"take": 1, "give": Storage.id_of(p["kind"], strain, held + amount),
		"grams": grams - amount, "strain": strain}

## Calcule un transfert entre la main et le sac. Renvoie {} si impossible, sinon
## {"take": n à retirer de la main, "give": objet rendu (ou &""), "grams": nouveau poids,
##  "strain": variété du sac, "error": texte} (error seul = refus expliqué).
static func plan_put(hand_id: StringName, hand_count: int, strain: StringName, grams: int) -> Dictionary:
	var room := CAP - grams
	if hand_id == Storage.EMPTY_BAG:
		if grams < Storage.BAG_GRAMS:
			return {"error": "Needs %dg to fill a bag." % Storage.BAG_GRAMS}
		return {"take": 1, "give": Strains.bag_of(strain), "grams": grams - Storage.BAG_GRAMS, "strain": strain}
	var s := Strains.by_dry(hand_id)
	var amount := 0
	var give := &""
	if s != &"":
		amount = mini(hand_count, room)
	else:
		s = Strains.by_bag(hand_id)
		if s != &"":
			amount = Storage.BAG_GRAMS
			give = Storage.EMPTY_BAG
			if room < amount:
				return {"error": "Not enough room for a bag."}
		else:
			var p := Storage.parse(hand_id)
			if p.is_empty():
				return {}
			s = p["strain"]
			amount = mini(int(p["grams"]), room)
			give = Storage.id_of(p["kind"], s, int(p["grams"]) - amount)
	if strain != &"" and grams > 0 and s != strain:
		return {"error": "This bag holds %s only." % Strains.label(strain)}
	if room <= 0 or amount <= 0:
		return {"error": "The bag is full."}
	var take := amount if Strains.by_dry(hand_id) != &"" else 1
	return {"take": take, "give": give, "grams": grams + amount, "strain": s}
