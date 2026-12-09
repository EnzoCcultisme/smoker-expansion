extends Node
## hood_weed — variétés de weed (Amnesia, Mac 1, Purple Cream), contenants, bangs.
## - renomme la weed du jeu en Amnesia, ajoute les objets des autres variétés (copies des objets du jeu) ;
## - étend certains scripts du jeu (pots, séchoir, jardinier, buffs, barre d'effets : voir EXTENSIONS) ;
## - clic avec une graine de variété sur un pot = planter (le jeu ne connaît que sa graine) ;
## - contenants posables (jar, large bag) et bangs : storage.gd + hw_store.gd.

const TAG := "[hood_weed] "
const Strains := preload("res://mods/hood_weed/strains.gd")
const Models := preload("res://mods/hood_weed/models.gd")

## Objets ajoutés : copie d'un objet du jeu, nom et prix adaptés, icône assombrie.
const NEW_ITEMS := {
	&"canabis_seed_mac1": {"from": &"canabis_seed", "strain": &"mac1", "price_mult": 3.0, "seed_tint": Color(1.3, 0.62, 0.35)},
	&"canabis_grown_mac1": {"from": &"canabis_grown", "strain": &"mac1", "price_mult": 3.0, "model": "Mac1_Grown.glb"},
	&"canabis_dry_mac1": {"from": &"canabis_dry", "strain": &"mac1", "price_mult": 3.0, "model": "Mac1_Dry.glb"},
	&"canabis_bag_mac1": {"from": &"canabis_jar_full", "strain": &"mac1", "price_mult": 3.0, "name": "Mac 1 Bag (5g)"},
	&"canabis_seed_purple": {"from": &"canabis_seed", "strain": &"purple", "price_mult": 6.0, "seed_tint": Color(0.72, 0.5, 0.82)},
	&"canabis_grown_purple": {"from": &"canabis_grown", "strain": &"purple", "price_mult": 6.0, "model": "Purple_Grown.glb"},
	&"canabis_dry_purple": {"from": &"canabis_dry", "strain": &"purple", "price_mult": 6.0, "model": "Purple_Dry.glb"},
	&"canabis_bag_purple": {"from": &"canabis_jar_full", "strain": &"purple", "price_mult": 6.0, "name": "Purple Cream Bag (5g)"},
}
## Noms imposés (le bocal du jeu devient le bag de 5 g).
const FIXED_NAMES := {
	&"canabis_jar_full": "Amnesia Bag (5g)",
	&"canabis_jar_empty": "Empty Bag",
}
const RENAMED := [&"canabis_seed", &"canabis_grown", &"canabis_dry"]   # deviennent « Amnesia … »

var _orig_names := {}
var _extended := 0

func _ready() -> void:
	add_to_group(&"hood_weed_main")
	_register_items()
	var db := get_node_or_null(^"/root/ItemDB")
	if db != null and db.has_signal(&"database_loaded"):
		db.connect(&"database_loaded", _register_items)
	get_tree().node_added.connect(_on_node_added)
	if DEV_EXPORT:
		_export_models.call_deferred()
	_extend_existing_hud.call_deferred()
	_extend_autoloads.call_deferred()
	_install_quest_text()
	_install_eco_text()
	if DEV_EXPORT:
		_export_extra.call_deferred()
	var already := get_tree().get_nodes_in_group(&"canabis_pot")
	print(TAG, "chargé. Pots déjà présents au démarrage : ", already.size())

# ===================== OBJETS =====================

func _strain_name(base: String, strain_label: String) -> String:
	for w: String in ["Cannabis", "cannabis", "Weed", "weed", "Canabis"]:
		if base.contains(w):
			return base.replace(w, strain_label)
	return "%s %s" % [strain_label, base]

func _register_items() -> void:
	var items: Dictionary = ItemDB.items
	for id: StringName in RENAMED:
		var it := ItemDB.get_item(id)
		if it == null:
			continue
		if not _orig_names.has(id):
			_orig_names[id] = it.display_name
		it.display_name = _strain_name(String(_orig_names[id]), "Amnesia")
	for id: StringName in NEW_ITEMS:
		var spec: Dictionary = NEW_ITEMS[id]
		var src := ItemDB.get_item(spec["from"])
		if src == null:
			push_error(TAG + "objet source introuvable : " + String(spec["from"]))
			continue
		var it := src.duplicate() as ItemData
		it.id = id
		var base_name := String(_orig_names.get(spec["from"], src.display_name))
		it.display_name = String(spec["name"]) if spec.has("name") else _strain_name(base_name, Strains.label(spec["strain"]))
		it.buy_price = int(round(src.buy_price * float(spec["price_mult"])))
		it.sell_value = int(round(src.sell_value * float(spec["price_mult"])))
		it.icon = _dark_icon(src.icon, spec.get("seed_tint", Strains.icon_tint_of(spec["strain"])))
		_apply_item_model(it, src, String(spec.get("model", "")))
		if spec.has("seed_tint"):
			_tint_item_model(it, src, spec["seed_tint"])
		items[String(id)] = it
		var cat: Array = ItemDB._by_category.get(it.category, [])
		if not cat.has(it):
			cat.append(it)
			ItemDB._by_category[it.category] = cat
	for id: StringName in OWN_MODELS:
		var own := ItemDB.get_item(id)
		if own == null:
			continue
		if not own.has_meta(&"hw_src"):
			own.set_meta(&"hw_src", own.duplicate())
		_apply_item_model(own, own.get_meta(&"hw_src"), String(OWN_MODELS[id]))
	for id: StringName in FIXED_NAMES:
		var fx := ItemDB.get_item(id)
		if fx != null:
			fx.display_name = FIXED_NAMES[id]
	_apply_icons()
	_register_storage()
	print(TAG, "objets : ", ItemDB.display_name(&"canabis_seed"), " / ", ItemDB.display_name(&"canabis_seed_mac1"),
		" (prix ", ItemDB.get_item(&"canabis_seed").buy_price, " -> ", ItemDB.get_item(&"canabis_seed_mac1").buy_price, ")")

var _item_scenes := {}

## Modèles d'enzo pour des objets du jeu existants (Amnesia).
const OWN_MODELS := {&"canabis_dry": "Amnesia_Dry.glb"}

## Modèle d'enzo pour l'objet au sol (et en main si le jeu utilise le même modèle).
func _apply_item_model(it: ItemData, src: ItemData, file: String) -> void:
	if file == "" or not Models.exists(file) or src.world_scene == null:
		return
	if not _item_scenes.has(file):
		var model := Models.load_glb(file)
		if model == null:
			return
		var ref_node := src.world_scene.instantiate()
		Models.restyle(model, Models.first_material(ref_node))
		Models.free_detached(ref_node)
		var packed := PackedScene.new()
		if packed.pack(model) != OK:
			Models.free_detached(model)
			return
		Models.free_detached(model)
		_item_scenes[file] = packed
	var same_hand := src.hand_scene != null and src.hand_scene.resource_path == src.world_scene.resource_path
	it.world_scene = _item_scenes[file]
	if same_hand:
		it.hand_scene = _item_scenes[file]
	if Strains.DEBUG:
		print(TAG, "modèle ", file, " -> ", it.id, (" (sol + main)" if same_hand else " (sol)"))

## Modèle du jeu recoloré (graines : même modèle, teinte de la variété), au sol et en main.
func _tint_item_model(it: ItemData, src: ItemData, tint: Color) -> void:
	var done := {}
	for prop: StringName in [&"world_scene", &"hand_scene"]:
		var scene := src.get(prop) as PackedScene
		if scene == null:
			continue
		if done.has(scene.resource_path):
			it.set(prop, done[scene.resource_path])
			continue
		var root := scene.instantiate()
		var n := _tint_meshes(root, tint)
		var packed := PackedScene.new()
		if packed.pack(root) == OK:
			it.set(prop, packed)
			done[scene.resource_path] = packed
		Models.free_detached(root)
		if Strains.DEBUG:
			print(TAG, "teinte ", it.id, " ", prop, " (", n, " surfaces)")

func _tint_meshes(node: Node, tint: Color) -> int:
	var n := 0
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as BaseMaterial3D
			if mat == null:
				continue
			var m := mat.duplicate() as BaseMaterial3D
			m.albedo_color = Color(m.albedo_color.r * tint.r, m.albedo_color.g * tint.g, m.albedo_color.b * tint.b, m.albedo_color.a)
			mi.set_surface_override_material(i, m)
			n += 1
	for c in node.get_children():
		n += _tint_meshes(c, tint)
	return n

## Icônes refaites à partir des modèles (rendus 3/4, 32x32, comme celles du jeu).
const ICONS := {
	&"canabis_grown": "amnesia_grown.ctex", &"canabis_dry": "amnesia_dry.ctex",
	&"canabis_grown_mac1": "mac1_grown.ctex", &"canabis_dry_mac1": "mac1_dry.ctex",
	&"canabis_grown_purple": "purple_grown.ctex", &"canabis_dry_purple": "purple_dry.ctex",
}

func _apply_icons() -> void:
	for id: StringName in ICONS:
		var it := ItemDB.get_item(id)
		if it == null:
			continue
		var bytes := FileAccess.get_file_as_bytes("res://mods/hood_weed/icons/" + String(ICONS[id]))
		var img := Image.new()
		if bytes.size() <= 56 or img.load_webp_from_buffer(bytes.slice(56)) != OK:
			push_warning(TAG + "icône illisible : " + String(ICONS[id]))
			continue
		it.icon = ImageTexture.create_from_image(img)

func _dark_icon(tex: Texture2D, tint: Color) -> Texture2D:
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null:
		return tex
	img = img.duplicate()
	if img.is_compressed():
		if img.decompress() != OK:
			return tex
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(c.r * tint.r, c.g * tint.g, c.b * tint.b, c.a))
	return ImageTexture.create_from_image(img)

# ===================== CONTENANTS (jar, large bag) =====================

const Storage := preload("res://mods/hood_weed/storage.gd")
const SportsBag := preload("res://mods/hood_weed/sportsbag.gd")
var _store_scenes := {}    # kind -> PackedScene du meuble posé
var _store_models := {}    # kind -> PackedScene du modèle seul (sol / main)

func _register_storage() -> void:
	var base := ItemDB.get_item(&"radio")
	var jar_full := ItemDB.get_item(&"canabis_jar_full")
	var jar_empty := ItemDB.get_item(&"canabis_jar_empty")
	if base == null or jar_full == null:
		push_error(TAG + "contenants : objet de base introuvable (radio / canabis_jar_full)")
		return
	var items: Dictionary = ItemDB.items
	var n := 0
	# prix de référence : bag vide du jeu (prix d'achat, sinon 2x sa valeur de revente)
	var bag_price := 10
	if jar_empty != null:
		bag_price = jar_empty.buy_price if jar_empty.buy_price > 0 else jar_empty.sell_value * 2
	for id: StringName in Storage.all_ids():
		var p := Storage.parse(id)
		var kind: StringName = p["kind"]
		var g: int = p["grams"]
		var s: StringName = p["strain"]
		var it := base.duplicate() as ItemData
		it.id = id
		it.display_name = Storage.name_of(kind, s, g)
		it.description = "Holds up to %dg of dried buds, one strain only. Place it, then drop buds in." % Storage.cap(kind)
		if Storage.is_bang(kind):
			var spec_k: Dictionary = Storage.KINDS[kind]
			it.description = "Holds %dg of one strain. Place it: tap E to load it, hold E to take a hit (%dg, effects for %d min)." % [Storage.cap(kind), int(spec_k["hit"]), roundi(float(spec_k["seconds"]) / 60.0)]
		it.category = ItemData.Category.PLACEABLE
		it.use_action = ItemData.UseAction.PLACE
		it.max_stack = 5
		it.buy_price = 0
		it.sell_value = 0
		it.illegal = g > 0
		it.quick_pickup = true
		it.place_anywhere = false
		it.placement_size = Storage.KINDS[kind]["size"]
		it.placement_grid = 0.05
		it.placeable_scene = _store_scene(kind)
		# jar : visible en main comme le bag (sinon le jeu n'affiche que la silhouette de pose) ;
		# large bag et bangs : silhouette seulement (choix d'enzo pour le large bag)
		it.held_while_placing = kind == &"jar"
		var file := Storage.model_file(kind, s, g)
		var model := (Models.grounded_empty(file) if g == 0 else Models.grounded(file)) if file != "" else _store_model(kind)
		if model != null:
			it.world_scene = model
			it.hand_scene = model
		var icon := Storage.icon_for(kind, s, g)
		it.icon = icon if icon != null else _store_icon(kind, s, g, jar_full, jar_empty)
		if id == &"hw_jar_empty":
			# vendu par le jardinier (le verre ne s'obtient pas encore) : 3x le prix d'un bag vide
			it.buy_price = maxi(10, bag_price * 3)
		if Storage.is_bang(kind) and g == 0:
			# vendus au pawn shop (prix d'enzo, 2026-12-06)
			it.buy_price = int(Storage.KINDS[kind].get("price", 0))
		items[String(id)] = it
		var cat: Array = ItemDB._by_category.get(it.category, [])
		if not cat.has(it):
			cat.append(it)
			ItemDB._by_category[it.category] = cat
		n += 1
	_apply_bag_models()
	_reskin_street_bag()
	# sac de sport 100 g (v2, gros clients) : copie du sac de billets, porté, pas d'inventaire
	var sb := SportsBag.register(items, ItemDB._by_category)
	_register_test_grow(items)
	if Storage.TEST_SELL_DRY:
		for id: StringName in [&"canabis_dry", &"canabis_dry_mac1", &"canabis_dry_purple"]:
			var d := ItemDB.get_item(id)
			if d != null:
				d.buy_price = 1
		print(TAG, "MODE TEST : têtes séchées vendues 1 $ chez le jardinier")
	print(TAG, "contenants : ", n, " objets (jar ", Storage.cap(&"jar"), "g, large bag ", Storage.cap(&"largebag"), "g), sacs de sport : ", sb)

## Objet de test (demande d'enzo, 2026-12-07) : clic gauche sur un pot planté = stade 4.
## Vendu 1 $ par le jardinier, seulement quand le mode test des gros clients est actif.
const Bulk := preload("res://mods/hood_weed/bulk.gd")
const TEST_GROW := &"hw_test_grow"

func _register_test_grow(items: Dictionary) -> void:
	if not Bulk.TEST:
		return
	var src := ItemDB.get_item(&"canabis_seed")
	if src == null:
		return
	var it := src.duplicate() as ItemData
	it.id = TEST_GROW
	it.display_name = "Grow Booster (TEST)"
	it.description = "Testing only. Left-click a planted pot: the plant jumps to its last stage."
	it.buy_price = 1
	it.sell_value = 0
	it.illegal = false
	items[String(TEST_GROW)] = it

## Bags de 5 g (bocaux du jeu renommés + Mac 1) : modèles et icônes d'enzo.
const BAG_ITEMS := {
	&"canabis_jar_empty": [&"amnesia", 0],
	&"canabis_jar_full": [&"amnesia", 5],
	&"canabis_bag_mac1": [&"mac1", 5],
	&"canabis_bag_purple": [&"purple", 5],
}

func _apply_bag_models() -> void:
	for id: StringName in BAG_ITEMS:
		var it := ItemDB.get_item(id)
		if it == null:
			continue
		var s: StringName = BAG_ITEMS[id][0]
		var g: int = BAG_ITEMS[id][1]
		var file := Storage.model_file(&"bag", s, g)
		if file != "":
			var packed := Models.grounded(file)
			if packed != null:
				it.world_scene = packed
				it.hand_scene = packed
		var icon := Storage.icon_for(&"bag", s, g)
		if icon != null:
			it.icon = icon
		it.description = QuestText.EMPTY_BAG_DESC if g == 0 else QuestText.FULL_BAG_DESC

## Vente de rue des missions (pochons « weed_pack » du fournisseur) : on garde les missions
## mais le pochon devient un sachet d'Amnesia (modèle et icône du bag). Objet séparé exprès :
## les clients du téléphone ne le prennent pas (sinon un pochon gratuit vaudrait 1 700 $).
const STREET_BAG := &"weed_pack"

func _reskin_street_bag() -> void:
	var it := ItemDB.get_item(STREET_BAG)
	var bag := ItemDB.get_item(&"canabis_jar_full")
	if it == null or bag == null:
		return
	it.display_name = "Amnesia Street Bag"
	it.description = QuestText.STREET_BAG_DESC
	it.icon = bag.icon
	if bag.world_scene != null:
		it.world_scene = bag.world_scene
	if bag.hand_scene != null:
		it.hand_scene = bag.hand_scene

func _store_icon(kind: StringName, s: StringName, g: int, full: ItemData, empty: ItemData) -> Texture2D:
	var src: Texture2D = full.icon if g > 0 or empty == null else empty.icon
	var tint := Color(1, 1, 1) if kind == &"jar" else Color(0.85, 0.7, 0.5)   # large bag : provisoire, plus brun
	if g > 0:
		var t := Strains.icon_tint_of(s)
		tint = Color(tint.r * t.r, tint.g * t.g, tint.b * t.b)
	return src if tint == Color(1, 1, 1) else _dark_icon(src, tint)

## Modèle seul : celui d'enzo s'il existe, sinon provisoire (bocal du jeu agrandi / sac).
func _store_model(kind: StringName) -> PackedScene:
	if _store_models.has(kind):
		return _store_models[kind]
	var root := _store_model_node(kind)
	var packed := PackedScene.new()
	_own(root, root)
	if packed.pack(root) != OK:
		packed = null
	Models.free_detached(root)
	_store_models[kind] = packed
	return packed

func _store_model_node(kind: StringName) -> Node3D:
	var root := Node3D.new()
	root.name = "Model"
	if kind == &"jar":
		var full := ItemDB.get_item(&"canabis_jar_full")
		if full != null and full.world_scene != null:
			var v := full.world_scene.instantiate() as Node3D
			if v != null:
				v.scale = Vector3.ONE * 1.5
				root.add_child(v)
				return root
	if Storage.is_bang(kind):
		_bang_placeholder(root)
		return root
	var size: Vector3 = Storage.KINDS[kind]["size"]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.82, 0.86, 0.8, 1) if kind == &"largebag" else Color(0.7, 0.8, 0.75)
	mat.roughness = 0.6
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(size.x * 0.9, size.y * 0.8, size.z * 0.6)
	body.mesh = box
	body.material_override = mat
	body.position.y = box.size.y * 0.5
	root.add_child(body)
	var seal := MeshInstance3D.new()
	var strip := BoxMesh.new()
	strip.size = Vector3(size.x * 0.92, size.y * 0.08, size.z * 0.5)
	seal.mesh = strip
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.25, 0.45, 0.3)
	seal.material_override = smat
	seal.position.y = box.size.y + strip.size.y * 0.5
	root.add_child(seal)
	return root

## Meuble posé : StaticBody3D (hw_store.gd) + Shape + Inventory + Interactable + modèle.
func _store_scene(kind: StringName) -> PackedScene:
	if _store_scenes.has(kind):
		return _store_scenes[kind]
	var size: Vector3 = Storage.KINDS[kind]["size"]
	var root := StaticBody3D.new()
	root.name = "HW_" + String(kind)
	root.set_script(load("res://mods/hood_weed/hw_store.gd"))
	root.set(&"kind", kind)
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y * 0.5
	root.add_child(shape)
	var inv := Node.new()
	inv.name = "Inventory"
	inv.set_script(load("res://scripts/gameplay/inventory.gd"))
	inv.set(&"shared", true)
	root.add_child(inv)
	var ia := Area3D.new()
	ia.name = "Interactable"
	ia.set_script(load("res://scripts/gameplay/interactable.gd"))
	var ishape := CollisionShape3D.new()
	var ibox := BoxShape3D.new()
	ibox.size = size + Vector3(0.08, 0.08, 0.08)
	ishape.shape = ibox
	ishape.position.y = size.y * 0.5
	ia.add_child(ishape)
	root.add_child(ia)
	root.add_child(_store_model_node(kind))
	_own(root, root)
	var packed := PackedScene.new()
	var err := packed.pack(root)
	Models.free_detached(root)
	if err != OK:
		push_error(TAG + "scène du contenant impossible : " + String(kind))
		return null
	_store_scenes[kind] = packed
	return packed

## Propriétaire pour l'empaquetage ; une scène du jeu instanciée reste une référence.
func _own(n: Node, root: Node) -> void:
	for c: Node in n.get_children():
		c.owner = root
		if c.scene_file_path == "":
			_own(c, root)

# ===================== POTS =====================

## Scripts du jeu remplacés par une version étendue (même code + ajouts du mod).
const EXTENSIONS := {
	"res://scripts/ProductProduce/Canabis/canabis_pot.gd": "res://mods/hood_weed/pot_ext.gd",
	"res://scripts/ProductProduce/Canabis/canabis_dry_rack.gd": "res://mods/hood_weed/rack_ext.gd",
	"res://scripts/npc/npc.gd": "res://mods/hood_weed/npc_shop_ext.gd",
	"res://scripts/player/food_buffs.gd": "res://mods/hood_weed/buffs_ext.gd",   # effets nommés
	"res://scripts/ui/hud_buffs.gd": "res://mods/hood_weed/hud_buffs_ext.gd",    # couleurs par variété
	"res://scripts/ui/perk_tree_view.gd": "res://mods/hood_weed/hw_perk_view.gd", # colonne GROWING
	"res://scripts/ui/world_prompt.gd": "res://mods/hood_weed/hw_world_prompt.gd", # noms de variété en couleur
	"res://scripts/npc/weed_client_npc.gd": "res://mods/hood_weed/hw_client_npc.gd", # clients du mod au rendez-vous
	"res://scripts/ui/phone_window.gd": "res://mods/hood_weed/hw_phone.gd",          # appli Messages
}
## PNJ (npc.gd) étendus seulement pour ces archétypes, avec ce script (les autres gardent le jeu).
const NPC_GAME := "res://scripts/npc/npc.gd"
const NPC_EXT := {
	&"gardener": "res://mods/hood_weed/npc_shop_ext.gd",     # graines, jar
	&"pawn_vendor": "res://mods/hood_weed/npc_shop_ext.gd",  # bangs
	&"wanderer": "res://mods/hood_weed/hw_passerby.gd",      # recrutement avec un joint
	&"neighbour": "res://mods/hood_weed/hw_passerby.gd",
}
## Autoloads du jeu étendus au démarrage (nœud, script du jeu attendu, script du mod).
const AUTOLOAD_EXT := [
	["/root/WeedDeals", "res://scripts/autoload/weed_deals.gd", "res://mods/hood_weed/hw_deals.gd"],   # clients du mod
	["/root/Gangs", "res://scripts/autoload/gangs.gd", "res://mods/hood_weed/hw_gangs.gd"],            # plus de commande en gros
]
var _ext_scripts := {}

func _extend_autoloads() -> void:
	for row: Array in AUTOLOAD_EXT:
		var n := get_node_or_null(NodePath(String(row[0])))
		var s := n.get_script() as Script if n != null else null
		if s == null or s.resource_path != String(row[1]):
			push_warning(TAG + "autoload non étendu (absent ou script inattendu) : " + String(row[0]))
			continue
		if _extend_with(n, String(row[2])):
			# script remplacé après _ready : Godot n'active pas tout seul _input
			if n.has_method(&"_input"):
				n.set_process_input(true)
			print(TAG, "autoload étendu : ", row[0])

## Recettes ajoutées à l'établi du jeu (celui de l'appart a une liste blanche).
const BENCH_RECIPES := ["hw_bag", "hw_largebag"]

func _patch_bench(n: Node) -> void:
	if not is_instance_valid(n) or not ("allowed_recipe_ids" in n):
		return
	if StringName(n.get("station_id")) != &"crafting_table":
		return
	var allowed: PackedStringArray = n.get("allowed_recipe_ids")
	if allowed.is_empty():
		return   # pas de liste blanche : l'établi montre déjà toutes les recettes
	var changed := false
	for id: String in BENCH_RECIPES:
		if not allowed.has(id):
			allowed.append(id)
			changed = true
	if changed:
		n.set("allowed_recipe_ids", allowed)

## L'interface peut exister avant le mod (barre d'effets, arbre des compétences) :
## on la cherche dans l'arbre au démarrage.
const HUD_BUFFS := "res://scripts/ui/hud_buffs.gd"
const PERK_VIEW := "res://scripts/ui/perk_tree_view.gd"
const WORLD_PROMPT := "res://scripts/ui/world_prompt.gd"
const PHONE := "res://scripts/ui/phone_window.gd"

func _extend_existing_hud(node: Node = null) -> void:
	if node == null:
		node = get_tree().root
	var s := node.get_script() as Script
	if s != null and [HUD_BUFFS, PERK_VIEW, WORLD_PROMPT, PHONE].has(s.resource_path):
		var path := s.resource_path
		_extend(node, path)
		if path == HUD_BUFFS:
			node.set_process(true)
		elif node.has_method(&"hw_hook"):
			node.call(&"hw_hook")
		print(TAG, "interface étendue (déjà présente) : ", node.get_path())
	for c in node.get_children():
		_extend_existing_hud(c)

func _on_node_added(n: Node) -> void:
	if n is StaticBody3D and "allowed_recipe_ids" in n:
		_patch_bench.call_deferred(n)
	var s := n.get_script() as Script
	if s != null and s.resource_path == PACKAGING:
		_retire_packaging.call_deferred(n)
		return
	if s == null or not EXTENSIONS.has(s.resource_path):
		return
	if s.resource_path == NPC_GAME:
		var arch := StringName(n.get("archetype"))
		if not NPC_EXT.has(arch):
			return
		if _extend_with(n, String(NPC_EXT[arch])) and Strains.DEBUG:
			print(TAG, "PNJ étendu : ", n.name, " (", arch, ")")
		return
	_extend(n, s.resource_path)
	if s.resource_path == PERK_VIEW and n.has_method(&"hw_hook"):
		n.call_deferred(&"hw_hook")

## Textes de la quête « Pack It Up » : la table d'emballage ne sert plus, on explique les bags.
## Une Translation par langue (quest_text.gd) remplace ces phrases exactes dans les Label
## (traduction automatique de Godot). Godot prend la 1re traduction de la langue qui répond :
## les traductions du jeu (Loc._wrappers) sont donc remises après les nôtres.
const QuestText := preload("res://mods/hood_weed/quest_text.gd")

func _install_quest_text() -> void:
	for loc: String in QuestText.TEXT:
		var t := Translation.new()
		t.locale = loc
		var vals: Array = QuestText.TEXT[loc]
		for i in QuestText.KEYS.size():
			if vals[i] != null:
				t.add_message(QuestText.KEYS[i], vals[i])
		TranslationServer.add_translation(t)
	_quest_text_first.call_deferred()
	get_tree().create_timer(3.0).timeout.connect(_quest_text_first)

## Textes de l'économie (téléphone, clients, passants) dans les langues du jeu (eco_text.gd).
## Certains ont des valeurs ({who}, {n}...) : la traduction du jeu (HoodTranslation) sait
## reconnaître ces gabarits, on l'utilise donc autour de nos textes. Remis avant ceux du jeu
## par _quest_text_first.
const EcoText := preload("res://mods/hood_weed/eco_text.gd")

func _install_eco_text() -> void:
	var wrap_script: Variant = load("res://scripts/core/hood_translation.gd")
	var n := 0
	for loc: String in EcoText.LOCALES:
		var t := Translation.new()
		t.locale = loc
		for key: String in EcoText.TEXT:
			var row: Dictionary = EcoText.TEXT[key]
			if row.has(loc):
				t.add_message(key, String(row[loc]))
				n += 1
		var w: Variant = null
		if wrap_script != null:
			w = wrap_script.call(&"wrap", t)
		TranslationServer.add_translation(w if w is Translation else t)
	print(TAG, "textes de l'économie : ", n, " traductions (", EcoText.LOCALES.size(), " langues)")

func _quest_text_first() -> void:
	var loc_script: Variant = load("res://scripts/core/loc.gd")
	var wr: Variant = loc_script.get(&"_wrappers") if loc_script != null else null
	if wr is Array and not (wr as Array).is_empty():
		for w: Variant in wr:
			if w is Translation:
				TranslationServer.remove_translation(w)
		for w: Variant in wr:
			if w is Translation:
				TranslationServer.add_translation(w)
	print(TAG, "textes de quête (", TranslationServer.get_locale(), ") : ", TranslationServer.translate(QuestText.KEYS[2]))
	print(TAG, "texte éco (", TranslationServer.get_locale(), ") : ", TranslationServer.translate(
		EcoText.HAND_MANY.format({"n": 2, "strain": "Mac 1", "money": "$7,000"})))

## Étapes « acheter / poser la table d'emballage » : un Jar ou un Large Bag compte à la place.
## Les conditions de la quête sont en const : le serveur valide lui-même ces étapes (QuestLog.complete).
## Les Jar / Large Bag posés sont aussi dans le groupe de la table (hw_store) → repères de quête.
const PACK_OBJ_BUY := &"pack_buy_station"
const PACK_OBJ_PLACE := &"pack_place"
const HW_CONTAINERS := &"hw_container"
var _pack_wait := 0.0

func _tick_pack_quest(delta: float) -> void:
	_pack_wait -= delta
	if _pack_wait > 0.0:
		return
	_pack_wait = 1.0
	var ql := get_node_or_null(^"/root/QuestLog")
	if ql == null or not ql.has_method(&"objective_open") or not ql.has_method(&"complete"):
		return
	var buy_open := bool(ql.call(&"objective_open", PACK_OBJ_BUY))
	var place_open := bool(ql.call(&"objective_open", PACK_OBJ_PLACE))
	if not buy_open and not place_open:
		return
	var placed := false
	for n: Node in get_tree().get_nodes_in_group(HW_CONTAINERS):
		if is_instance_valid(n) and not n.has_meta(&"build_ghost") and n.is_inside_tree():
			placed = true
			break
	if buy_open and (placed or _someone_holds_container()):
		ql.call(&"complete", PACK_OBJ_BUY)
	if place_open and placed:
		ql.call(&"complete", PACK_OBJ_PLACE)

func _someone_holds_container() -> bool:
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		var inv: Variant = p.get(&"inventory")
		if inv == null or not (&"slots" in inv):
			continue
		for slot: Variant in inv.slots:
			if slot is Dictionary:
				var k: StringName = Storage.parse(StringName((slot as Dictionary).get("id", &""))).get("kind", &"")
				if k == &"jar" or k == &"largebag":
					return true
	return false

## Table d'emballage du jeu : inutile avec le mod (bags, jars, large bags) → plus d'interaction.
## Son contenu éventuel est perdu (prévenu dans la description du mod).
const PACKAGING := "res://scripts/ProductProduce/Canabis/canabis_packaging_station.gd"

func _retire_packaging(n: Node) -> void:
	if not is_instance_valid(n):
		return
	var it := n.get_node_or_null(^"Interactable")
	if it != null and "enabled" in it:
		it.set(&"enabled", false)
		if Strains.DEBUG:
			print(TAG, "table d'emballage désactivée : ", n.name)

## Remplace le script du nœud par sa version étendue en gardant ses valeurs (export de la scène, état).
func _extend(n: Node, game_path: String) -> void:
	_extend_with(n, String(EXTENSIONS[game_path]))

## Remplace le script du nœud par la version du mod (qui étend celui du jeu), en gardant
## les valeurs des variables. Faux si le script du mod ne compile pas (le jeu garde le sien).
func _extend_with(n: Node, ext_path: String) -> bool:
	if not _ext_scripts.has(ext_path):
		var sc: Script = load(ext_path)
		if sc == null or not sc.can_instantiate():
			push_error(TAG + "ne compile pas : " + ext_path + " (laissé au jeu)")
			sc = null
		_ext_scripts[ext_path] = sc
	var ext: Script = _ext_scripts[ext_path]
	if ext == null or n.get_script() == ext:
		return false
	var keep := {}
	for p: Dictionary in n.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			keep[p["name"]] = n.get(p["name"])
	n.set_script(ext)
	for k in keep:
		n.set(k, keep[k])
	_extended += 1
	return true

# ===================== COMPÉTENCES « GROWING » =====================
## Achat d'une compétence de la colonne GROWING (arbre PERKS du planificateur) : le serveur
## vérifie, prend l'argent de la banque familiale et la range avec les compétences du jeu.

const Grow := preload("res://mods/hood_weed/grow.gd")

func request_grow_unlock(id: StringName) -> void:
	if multiplayer.multiplayer_peer == null or multiplayer.is_server():
		_server_grow_unlock(multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 1, id)
	else:
		_rpc_grow_unlock.rpc_id(1, id)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_grow_unlock(id: StringName) -> void:
	if multiplayer.is_server():
		_server_grow_unlock(multiplayer.get_remote_sender_id(), id)

func _server_grow_unlock(peer: int, id: StringName) -> void:
	var why := Grow.blocker(id)
	if why != "":
		_tell_peer(peer, why)
		return
	var cost := Grow.price(id)
	if cost > 0 and not bool(GameState.bank_try_spend(cost)):
		_tell_peer(peer, "Need %s in the family bank." % GameState.format_money(cost))
		return
	var heists := get_node_or_null(^"/root/Heists")
	var perks: Variant = heists.get(&"_perks") if heists != null else null
	if not (perks is Dictionary):
		push_error(TAG + "compétences du jeu introuvables (Heists._perks)")
		return
	(perks as Dictionary)[String(id)] = true
	print(TAG, "compétence débloquée : ", id)
	if heists.has_method(&"_toast_all"):
		heists.call(&"_toast_all", "%s unlocked." % Grow.label(id), true)
	if heists.has_method(&"_notify"):
		heists.call(&"_notify")       # rafraîchit l'arbre des compétences
	if heists.has_method(&"_push_state"):
		heists.call(&"_push_state")   # envoie aux autres joueurs (sauvegardé avec la maison, comme le jeu)

func _tell_peer(peer: int, text: String) -> void:
	var me := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 1
	if peer == me or multiplayer.multiplayer_peer == null:
		UIManager.toast(text, UIManager.ToastKind.WARN, 2.4)
	else:
		_rpc_tell.rpc_id(peer, text)

@rpc("authority", "call_remote", "reliable")
func _rpc_tell(text: String) -> void:
	UIManager.toast(text, UIManager.ToastKind.WARN, 2.4)

# ===================== CLIC : BANG, CONTENANTS, GRAINES DE VARIÉTÉ =====================

## Bang à la bouche : pas d'objet en main, pas de poings, pas de changement d'emplacement.
const BANG_BLOCKED := [&"use_item", &"alt_use_item", &"holster_weapon", &"hotbar_next", &"hotbar_prev",
	&"drop_item", &"reload", &"hotbar_1", &"hotbar_2", &"hotbar_3", &"hotbar_4", &"hotbar_5",
	&"hotbar_6", &"hotbar_7", &"hotbar_8", &"hotbar_9"]

func _bang_in_mouth() -> bool:
	var p := _local_player()
	return p != null and _bangs.has(int(p.get(&"peer_id")))

func _input(event: InputEvent) -> void:
	if not _bangs.is_empty() and _bang_in_mouth():
		for a: StringName in BANG_BLOCKED:
			if InputMap.has_action(a) and event.is_action(a):
				get_viewport().set_input_as_handled()
				return
	# clic gauche = verser dans le jar / large bag posé ; clic droit = en reprendre
	var take := event.is_action_pressed(&"alt_use_item")
	if not (take or event.is_action_pressed(&"use_item")) or event.is_echo():
		return
	var p = _local_player()
	if p == null or p.inventory == null:
		return
	if _hand_put_on_store(p, take):
		get_viewport().set_input_as_handled()
		return
	if take:
		return
	if p.inventory.selected_item_id() == TEST_GROW and UIManager.gameplay_has_focus():
		var tpot: Node = CanabisActions.pot_under(p)
		if tpot != null and tpot.has_method(&"server_test_grow"):
			get_viewport().set_input_as_handled()
			if multiplayer.multiplayer_peer == null or multiplayer.is_server():
				tpot.call(&"server_test_grow", p)
			else:
				tpot.rpc_id(1, &"rpc_test_grow")
		return
	var strain: StringName = Strains.by_seed(p.inventory.selected_item_id())
	if strain == &"" or strain == Strains.DEFAULT:
		return   # graine du jeu : le jeu s'en occupe
	if not UIManager.gameplay_has_focus():
		return
	var pot: Node = CanabisActions.pot_under(p)
	if pot == null:
		return
	get_viewport().set_input_as_handled()
	if not pot.has_method(&"server_add_strain_seed"):
		push_warning(TAG + "pot non étendu, impossible de planter " + String(strain))
		UIManager.toast("hood_weed: pot not extended (see log).", UIManager.ToastKind.WARN, 2.0)
		return
	if multiplayer.multiplayer_peer == null or multiplayer.is_server():
		pot.call(&"server_add_strain_seed", p, strain)
	else:
		pot.rpc_id(1, &"rpc_add_strain_seed", strain)

## Clic gauche sur un jar / large bag posé avec un bag ou des têtes séchées en main.
func _hand_put_on_store(p: Node, take: bool = false) -> bool:
	var id: StringName = p.inventory.selected_item_id()
	var held := Storage.parse(id)
	var container: bool = not held.is_empty() and (held["kind"] == &"jar" or held["kind"] == &"largebag")
	var ok: bool = (id == Storage.EMPTY_BAG or container) if take \
		else (Storage.accepts_in_hand(id) or (container and int(held["grams"]) > 0))
	if not ok or not UIManager.gameplay_has_focus():
		return false
	var store := _aimed_store(p)
	if store == null:
		return false
	store.call(&"request_hand_put", p, take)
	return true

## Jar / large bag posé visé. Avec un objet posable en main (jar, large bag), le jeu coupe la
## visée des objets : on cherche alors nous-mêmes le contenant dans l'axe de la caméra.
func _aimed_store(p: Node) -> Node:
	var inter: Variant = p.get(&"interaction")
	if inter != null:
		var n: Variant = inter.get(&"focused")
		while n != null and is_instance_valid(n):
			if (n as Node).has_method(&"request_hand_put"):
				return n
			n = (n as Node).get_parent()
	if not p.has_method(&"aim_origin") or not p.has_method(&"aim_direction"):
		return null
	var from: Vector3 = p.call(&"aim_origin")
	var dir: Vector3 = (p.call(&"aim_direction") as Vector3).normalized()
	var best: Node = null
	var best_d := INF
	for node: Node in get_tree().get_nodes_in_group(HW_CONTAINERS):
		var n3 := node as Node3D
		if n3 == null or not n3.has_method(&"request_hand_put"):
			continue
		var to := n3.global_position + Vector3.UP * 0.15 - from
		var along := to.dot(dir)
		if along < 0.2 or along > 3.0:
			continue
		var off := (to - dir * along).length()
		if off > 0.4 or off >= best_d:
			continue
		best = n3
		best_d = off
	return best

func _local_player() -> Node:
	var ui := get_node_or_null(^"/root/UIManager")
	if ui == null:
		return null
	var p: Variant = ui.get(&"local_player")
	return p if p != null and is_instance_valid(p) else null

# ===================== EXPORT DES MODÈLES DU JEU (pour enzo) =====================
## Une seule fois : si le dossier n'existe pas, exporte les modèles de la plante en .glb
## (avec leurs textures) et la planche de texture en .png, dans Documents.

## Outil pour enzo (exporter les modèles du jeu) : désactivé dans les versions publiées.
const DEV_EXPORT := false
const EXPORT_SUBDIR := "HOOD MOD/WEED MOD/modeles_jeu"
const EXPORT_MODELS := [
	"Canabis_Stage01", "Canabis_Stage02", "Canabis_Stage03", "Canabis_Stage04",
	"Canabis_Grown", "Canabis_Dry", "Canabis_Seed", "Canabis_Pot_Soil", "Canabis_Pot_Empty",
	"Canabis_Jar_Full", "Canabis_Jar_Empty",
]
const EXPORT_DIR_RES := "res://assets/ProduceProducts/Canabis/"

func _export_models() -> void:
	var out_dir := "user://hood_weed_export"
	if DirAccess.dir_exists_absolute(out_dir):
		return
	if DirAccess.make_dir_recursive_absolute(out_dir) != OK:
		push_warning(TAG + "export : dossier impossible à créer " + out_dir)
		return
	var done := 0
	for m: String in EXPORT_MODELS:
		var packed := load(EXPORT_DIR_RES + m + ".glb") as PackedScene
		if packed == null:
			print(TAG, "export : introuvable ", m)
			continue
		var node := packed.instantiate()
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_scene(node, state)
		if err == OK:
			err = doc.write_to_filesystem(state, out_dir.path_join(m + ".glb"))
		node.free()
		if err == OK:
			done += 1
		else:
			print(TAG, "export : échec ", m, " (", err, ")")
	var tex := load(EXPORT_DIR_RES + "Sheet_Canabiss.png") as Texture2D
	if tex != null and tex.get_image() != null:
		var img := tex.get_image()
		if img.is_compressed():
			img.decompress()
		img.save_png(out_dir.path_join("Sheet_Canabiss.png"))
		done += 1
	print(TAG, "export des modèles : ", done, " fichier(s) dans ", out_dir)

## Modèles de référence pour les contenants (demande d'enzo) : exportés une fois chacun
## (si le fichier manque) dans Documents/HOOD MOD/WEED MOD/modeles_jeu/stockage.
const EXTRA_EXPORTS := {
	"trashBag": "res://assets/Furniture/ApartmentFurniturePSX/props/trashBag.glb",
	"trashBag2": "res://assets/Furniture/ApartmentFurniturePSX/props/trashBag2.glb",
	"TrashBag_rue": "res://assets/Buildings/Shops/Meshes/TrashBag.res",
	"Canabis_Soil": "res://assets/ProduceProducts/Canabis/Canabis_Soil.glb",
	"Canabis_Jar_Empty": "res://assets/ProduceProducts/Canabis/Canabis_Jar_Empty.glb",
	"Canabis_Jar_Full": "res://assets/ProduceProducts/Canabis/Canabis_Jar_Full.glb",
}

func _export_extra() -> void:
	var out_dir := "user://hood_weed_export".path_join("stockage")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var done := 0
	for name: String in EXTRA_EXPORTS:
		var path := out_dir.path_join(name + ".glb")
		if FileAccess.file_exists(path):
			continue
		var res := load(EXTRA_EXPORTS[name])
		var node: Node = null
		if res is PackedScene:
			node = (res as PackedScene).instantiate()
		elif res is Mesh:
			var mi := MeshInstance3D.new()
			mi.name = name
			mi.mesh = res
			node = mi
		if node == null:
			print(TAG, "export : introuvable ", EXTRA_EXPORTS[name])
			continue
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_scene(node, state)
		if err == OK:
			err = doc.write_to_filesystem(state, path)
		node.free()
		if err == OK:
			done += 1
		else:
			print(TAG, "export échoué : ", name, " (", err, ")")
	if done > 0:
		print(TAG, "export stockage : ", done, " modèle(s) dans ", out_dir)

# ===================== BANG =====================
## Taffe : le serveur retire 1 g puis prévient tout le monde (hw_store._hw_rpc_hit -> bang_hit).
## Sur chaque machine : effets (buffs du jeu) + le joueur prend le bang (modèle posé caché,
## copie qui monte à la bouche en vue FPS et sur le corps vu par les autres, puis redescend).

## Placement du bang à la bouche. Repère « Mouth » de la caméra (FPS) : avant = -Z ;
## repère « Mouth » de la tête (corps) : avant = +Z. Le haut du bang penche vers le joueur.
## Vue FPS reprise de la vue Blender d'enzo (bang_1, 2026-12-05) : caméra 19 cm au-dessus de
## l'embout, objectif 50 mm (champ vertical ≈ 22,9°), regard vers le foyer. Repère Godot (Y haut).
## Mise à jour : caméra « Camera » posée par enzo dans bang.blend (bang_1 agrandi x1,84, ramené
## à l'échelle 1) : 42 cm au-dessus de l'embout dans l'axe, penchée de 16° vers le foyer, 50 mm.
const BANG_VIEW_POS := Vector3(-0.0122, 0.4220, 0.0)
const BANG_VIEW_BASIS := Basis(Vector3(0.0, 0.0, 1.0), Vector3(0.9617, 0.274, 0.0), Vector3(-0.274, 0.9617, 0.0))
const BANG_VIEW_VFOV := 22.9
## Position de départ du support FPS (remplacée aussitôt par le cadrage ci-dessus, voir _bang_attach).
const BANG_FP_POS := Vector3(0.0, -0.015, 0.03)
const BANG_FP_TILT_DEG := 60.0
const BANG_TP_POS := Vector3(0.0, -0.02, 0.07)
const BANG_TP_TILT_DEG := -28.0
const BANG_RISE := Vector3(0.0, -0.45, 0.0)      # d'où il monte (relatif à la position finale)
const BANG_UP_T := 0.55                          # durée de la montée (s)
const BANG_DOWN_T := 0.55                        # durée de la descente (s)

var _bangs: Dictionary = {}       # peer -> {t, bang, spec, nodes, smoked}
var _resist_hp: Dictionary = {}   # serveur : peer -> PV au dernier tick

func bang_hit(bang: Node, peer: int, s: StringName) -> void:
	var spec: Dictionary = Storage.BANG.get(s, {})
	var p := _player_by_peer(peer)
	if spec.is_empty() or p == null:
		return
	var kind: StringName = bang.get(&"kind") if bang != null and is_instance_valid(bang) else &"bang"
	var secs := float(Storage.KINDS.get(kind, Storage.KINDS[&"bang"])["seconds"])
	var buffs: Variant = p.get(&"buffs")
	if buffs != null and buffs.has_method(&"hw_add"):
		# effet nommé (« MAC 1 BANG ») ; regroupe résistance, vitesse et saut
		buffs.call(&"hw_add", "%s Bang" % Strains.label(s), {"resist": float(spec["resist"]),
			"speed": float(spec["speed"]), "jump": float(spec.get("jump", 0.0))}, secs)
	if bool(p.get(&"is_local")):
		var joints_main: Node = _joints_node()
		if joints_main != null and joints_main.has_method(&"set_high_palette"):
			joints_main.call(&"set_high_palette", s)
		# pas de notification des effets (immersion, demande d'enzo) : la barre des buffs suffit
		_short_high(float(spec["high"]), float(spec["high_seconds"]))
		_bang_glow = maxf(_bang_glow if _bang_glow_on(p) else 0.0, float(spec["high"]) * BANG_GLOW)
	_bang_end(peer)
	if bang != null and is_instance_valid(bang) and bang.has_method(&"hw_set_taken"):
		bang.call(&"hw_set_taken", true)
	_bangs[peer] = {"t": 0.0, "bang": bang, "strain": s, "nodes": _bang_attach(p, bang, s), "smoked": false}

## Effet visuel court : celui du mod des joints s'il est installé.
func _short_high(strength: float, secs: float) -> void:
	var joints: Node = _joints_node()
	if joints == null or joints.get(&"_high_left") == null:
		return
	var fade := 6.0
	joints.set(&"_high_strength", maxf(strength, float(joints.get(&"_high_strength")) if float(joints.get(&"_high_left")) > 0.0 else 0.0))
	joints.set(&"_high_fade", fade)
	joints.set(&"_high_left", maxf(float(joints.get(&"_high_left")), secs + fade))

func _player_by_peer(peer: int) -> Node:
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		if int(node.get(&"peer_id")) == peer:
			return node
	return null

func _process(delta: float) -> void:
	if not _bangs.is_empty():
		_tick_bangs(delta)
		if _bang_in_mouth():
			# le jeu lit aussi le clic gauche/droit en continu : on le relâche de force
			for a: StringName in [&"use_item", &"alt_use_item"]:
				if InputMap.has_action(a) and Input.is_action_pressed(a):
					Input.action_release(a)
	if _bang_glow > 0.0:
		_tick_glow()
	_fight_tint_left -= delta
	if _fight_tint_left <= 0.0:
		_fight_tint_left = 0.15
		_tint_fight_option()

## Option « se battre » de la trahison d'un gros client : écrite en rouge dans la fenêtre de dialogue
## (le jeu n'a pas de couleur par option ; on teinte le libellé une fois les options affichées).
var _fight_tint_left := 0.0
const FIGHT_RED := Color(1.0, 0.32, 0.28)

func _tint_fight_option() -> void:
	var ui := get_node_or_null(^"/root/UIManager")
	if ui == null:
		return
	var win: Variant = ui.call(&"find_window", &"dialogue")
	if win == null or not is_instance_valid(win) or not (win as CanvasItem).is_visible_in_tree():
		return
	var box: Variant = (win as Node).get(&"options_box")
	if box == null or not is_instance_valid(box):
		return
	for b: Node in (box as Node).find_children("*", "Button", true, false):
		if (b as Button).text == Bulk.T_OPT_FIGHT:
			var slot := b.get_parent() as CanvasItem
			if slot != null and slot.modulate != FIGHT_RED:
				slot.modulate = FIGHT_RED

## Effet léger qui reste pendant tout l'effet du bang (après le gros effet du début).
const BANG_GLOW := 0.3          # part de l'intensité du début (Amnesia ≈ 0,1, Mac 1 ≈ 0,19, Purple ≈ 0,26)
const BANG_GLOW_FADE := 30.0    # s : s'efface doucement sur la fin de l'effet
var _bang_glow := 0.0

func _bang_glow_on(p: Node) -> bool:
	return _resist_left(p) > 0.0

func _resist_left(p: Node) -> float:
	if p == null:
		return 0.0
	var buffs: Variant = p.get(&"buffs")
	if buffs == null:
		return 0.0
	return float(buffs.call(&"hw_left", "Bang")) if buffs.has_method(&"hw_left") else 0.0

func _tick_glow() -> void:
	var p := _local_player()
	var left := _resist_left(p)
	if left <= 0.0 or p == null or bool(p.call(&"is_dead")):
		_bang_glow = 0.0
		return
	var joints: Node = _joints_node()
	if joints == null or joints.get(&"_high_left") == null:
		return
	var floor_k := _bang_glow * clampf(left / BANG_GLOW_FADE, 0.0, 1.0)
	var fade := maxf(float(joints.get(&"_high_fade")), 0.1)
	var now := float(joints.get(&"_high_strength")) * clampf(float(joints.get(&"_high_left")) / fade, 0.0, 1.0)
	if now < floor_k:
		# même rendu que les joints (filtre + léger balancement), maintenu à ce niveau
		joints.set(&"_high_strength", floor_k)
		joints.set(&"_high_left", fade)

func _physics_process(delta: float) -> void:
	if multiplayer.multiplayer_peer == null or multiplayer.is_server():
		_tick_resist()
		_tick_pack_quest(delta)
	_tick_jump()

## Saut plus haut (Purple Cream) : vitesse de saut du joueur x (1 + bonus), remise à la fin.
func _tick_jump() -> void:
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		var buffs: Variant = p.get(&"buffs")
		if buffs == null or not buffs.has_method(&"hw_sum") or p.get(&"jump_velocity") == null:
			continue
		if not p.has_meta(&"hw_jump_base"):
			p.set_meta(&"hw_jump_base", float(p.get(&"jump_velocity")))
		var want := float(p.get_meta(&"hw_jump_base")) * (1.0 + float(buffs.call(&"hw_sum", "jump")))
		if not is_equal_approx(float(p.get(&"jump_velocity")), want):
			p.set(&"jump_velocity", want)

## Résistance « sûre » : après chaque coup encaissé, le serveur rend une part des dégâts.
func _tick_resist() -> void:
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		var peer := int(p.get(&"peer_id"))
		var hp := float(p.get(&"health"))
		var buffs: Variant = p.get(&"buffs")
		var resist := float(buffs.call(&"hw_sum", "resist")) if buffs != null and buffs.has_method(&"hw_sum") else 0.0
		if resist <= 0.0:
			_resist_hp.erase(peer)
			continue
		var last := float(_resist_hp.get(peer, hp))
		if hp < last and hp > 0.0 and not bool(p.call(&"is_dead")) and not bool(p.get(&"_downed")):
			var maxhp := float(p.get(&"max_health"))
			hp = minf(hp + (last - hp) * minf(resist, 0.9), maxhp)
			p.set(&"health", hp)
			p.call(&"_sync_health")
		_resist_hp[peer] = hp

func _tick_bangs(delta: float) -> void:
	for peer: int in _bangs.keys():
		var b: Dictionary = _bangs[peer]
		b["t"] = float(b["t"]) + delta
		var t := float(b["t"])
		var p := _player_by_peer(peer)
		if t >= Storage.BANG_ANIM or p == null or bool(p.call(&"is_dead")):
			_bang_end(peer)
			continue
		# montée, tenue, descente
		var k := 1.0
		if t < BANG_UP_T:
			k = ease(t / BANG_UP_T, 0.4)
		elif t > Storage.BANG_ANIM - BANG_DOWN_T:
			k = ease((Storage.BANG_ANIM - t) / BANG_DOWN_T, 0.4)
		for n: Variant in b["nodes"]:
			if is_instance_valid(n):
				var h := n as Node3D
				var base: Transform3D = h.get_meta(&"hw_base")
				h.transform = Transform3D(base.basis, base.origin + base.basis * (BANG_RISE * (1.0 - k)))
				# en FPS on le cache quand on vise
				if h.has_meta(&"hw_fp"):
					var hand: Variant = p.get(&"hand")
					var aim := float(hand.call(&"aim_blend")) if hand != null and is_instance_valid(hand) and hand.has_method(&"aim_blend") else 0.0
					h.visible = aim < 0.15
		_bang_burn(b["nodes"], t)
		_bang_hide_hands(p, b)
		# on souffle la fumée quand le bang redescend
		if not bool(b["smoked"]) and t >= Storage.BANG_ANIM - BANG_DOWN_T:
			b["smoked"] = true
			var bk: Variant = b["bang"]
			_bang_exhale(p, is_instance_valid(bk) and StringName(bk.get(&"kind")) == &"bigbang")

## Petite fumée de cigarette du jeu, dans le repère du bang : elle remonte le tube vers l'embout.
func _tube_smoke() -> GPUParticles3D:
	var fx := GPUParticles3D.new()
	fx.name = "TubeSmoke"
	fx.amount = 60
	fx.lifetime = 0.7
	fx.randomness = 0.4
	fx.fixed_fps = 18
	fx.interpolate = true
	fx.local_coords = true
	fx.emitting = false
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.visibility_aabb = AABB(Vector3(-0.3, -0.3, -0.3), Vector3(0.6, 0.8, 0.6))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.022, 0.022)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = Color(0.9, 0.88, 0.85, 0.65)
	quad.material = mat
	fx.draw_pass_1 = quad
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc.emission_sphere_radius = 0.015
	proc.direction = Vector3(0, 1, 0)
	proc.spread = 8.0
	proc.initial_velocity_min = 0.18
	proc.initial_velocity_max = 0.3
	proc.gravity = Vector3.ZERO
	proc.tangential_accel_min = -0.1
	proc.tangential_accel_max = 0.1
	proc.scale_min = 0.4
	proc.scale_max = 1.6
	var tsc := Curve.new()
	tsc.max_value = 3.0
	tsc.add_point(Vector2(0.0, 0.5))
	tsc.add_point(Vector2(1.0, 2.2))
	var tst := CurveTexture.new()
	tst.curve = tsc
	proc.scale_curve = tst
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	grad.colors = PackedColorArray([Color(0.86, 0.84, 0.8, 0.0), Color(0.86, 0.84, 0.8, 0.55), Color(0.7, 0.7, 0.68, 0.0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	proc.color_ramp = ramp
	fx.process_material = proc
	return fx

## La weed du foyer rougit (braise) puis finit presque noire, pendant la taffe seulement.

func _bang_burn(nodes: Array, t: float) -> void:
	var start := BANG_UP_T
	var stop := Storage.BANG_ANIM - BANG_DOWN_T
	var x := clampf((t - start) / maxf(stop - start, 0.01), 0.0, 1.0)
	for n: Variant in nodes:
		if not is_instance_valid(n) or not (n as Node).has_meta(&"hw_burn"):
			continue
		var tube: Variant = (n as Node).get_meta(&"hw_tube", null)
		if tube != null and is_instance_valid(tube):
			(tube as GPUParticles3D).emitting = t > start + 0.15 and t < stop
		for row: Array in (n as Node).get_meta(&"hw_burn"):
			var m := row[0] as ShaderMaterial
			m.set_shader_parameter("burn", x)
			m.set_shader_parameter("t", t)

var _burn_sh: Shader

## Combustion façon « teinte/saturation » animée : la texture garde ses détails (luminance),
## sa teinte glisse vers le rouge braise (avec une lueur qui pulse), puis se désature et noircit.
func _burn_shader() -> Shader:
	if _burn_sh != null:
		return _burn_sh
	_burn_sh = Shader.new()
	_burn_sh.code = """
shader_type spatial;
uniform sampler2D tex : source_color, filter_nearest_mipmap;
uniform bool has_tex = true;
uniform vec4 base_color : source_color = vec4(1.0);
uniform float burn = 0.0;
uniform float t = 0.0;
void fragment() {
	vec4 c = base_color;
	if (has_tex) { c *= texture(tex, UV); }
	vec3 col = c.rgb;
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	// 1) teinte vers le rouge-orangé en gardant les détails (luminance)
	vec3 ember = vec3(l * 1.9 + 0.12, l * 0.55 + 0.02, l * 0.18);
	float a = smoothstep(0.0, 0.45, burn);
	// 2) désaturation puis noir (cendre)
	float b = smoothstep(0.4, 1.0, burn);
	vec3 ash = vec3(l * 0.22 + 0.015);
	vec3 res = mix(mix(col, ember, a * 0.85), ash, b);
	ALBEDO = res;
	// braise : lueur qui monte puis s'éteint, avec un léger scintillement par pixel
	float flick = 0.8 + 0.2 * sin(t * 19.0 + UV.x * 40.0 + UV.y * 31.0);
	float glow = a * (1.0 - b) * flick;
	EMISSION = vec3(1.0, 0.3, 0.06) * glow * (0.4 + l * 1.4);
	ROUGHNESS = 0.9;
}
"""
	return _burn_sh

## Pendant la taffe, l'objet en main disparaît (vue FPS et vu par les autres), remis à la fin.
func _bang_hide_hands(p: Node, b: Dictionary) -> void:
	var hid: Dictionary = b.get("hid", {})
	b["hid"] = hid
	var nodes: Array = []
	if bool(p.get(&"is_local")):
		for prop: StringName in [&"hand", &"pistol_view", &"shotgun_view", &"rifle_view", &"phone"]:
			nodes.append(p.get(prop))
	var ch: Variant = p.get(&"character")
	if ch != null and is_instance_valid(ch):
		nodes.append(ch.get(&"_held_visual"))
	for n: Variant in nodes:
		if n == null or not is_instance_valid(n) or not (n is Node3D):
			continue
		var n3 := n as Node3D
		if not hid.has(n3):
			hid[n3] = n3.visible
		n3.visible = false

func _bang_show_hands(b: Dictionary) -> void:
	var hid: Dictionary = b.get("hid", {})
	for n: Variant in hid:
		if is_instance_valid(n):
			(n as Node3D).visible = bool(hid[n])

func _bang_end(peer: int) -> void:
	var b: Variant = _bangs.get(peer)
	_bangs.erase(peer)
	if b == null:
		return
	_bang_show_hands(b)
	for n: Variant in b["nodes"]:
		if is_instance_valid(n):
			(n as Node).queue_free()
	var bang: Variant = b["bang"]
	if bang != null and is_instance_valid(bang):
		var still := false
		for other: int in _bangs:
			if _bangs[other]["bang"] == bang:
				still = true
		if not still:
			bang.call(&"hw_set_taken", false)

## Copie du bang accrochée à la bouche : sur le corps (vu par les autres) et en vue FPS.
func _bang_attach(p: Node, bang: Node, s: StringName) -> Array:
	var out: Array = []
	var grams := int(bang.get(&"grams")) if bang != null and is_instance_valid(bang) else 1
	var kind: StringName = bang.get(&"kind") if bang != null and is_instance_valid(bang) else &"bang"
	var ch: Variant = p.get(&"character")
	if ch != null and is_instance_valid(ch):
		if ch.get(&"mouth_anchor") == null and (ch as Node).has_method(&"_ensure_smoke_anchors"):
			ch.call(&"_ensure_smoke_anchors")
		var anchor: Variant = ch.get(&"mouth_anchor")
		if anchor is Node3D:
			var tp := _bang_holder(kind, s, grams, BANG_TP_POS, BANG_TP_TILT_DEG)
			_copy_layers(tp, ch as Node)
			(anchor as Node3D).add_child(tp)
			out.append(tp)
	if bool(p.get(&"is_local")):
		var mouth: Variant = p.get(&"mouth")
		var cam: Variant = p.get(&"camera")
		if mouth is Node3D and cam is Camera3D:
			var fp := _bang_holder(kind, s, grams, BANG_FP_POS, BANG_FP_TILT_DEG)
			var arms: Variant = p.get(&"arms_view")
			if arms != null and is_instance_valid(arms):
				_copy_layers(fp, arms as Node)
			fp.set_meta(&"hw_fp", true)
			# accroché à la caméra, cadré comme la vue Blender d'enzo (au-dessus de l'embout,
			# regard vers le foyer), distance adaptée au champ de vision du jeu
			var c3 := cam as Camera3D
			var f := tan(deg_to_rad(BANG_VIEW_VFOV * 0.5)) / tan(deg_to_rad(maxf(c3.fov, 20.0) * 0.5))
			# même cadrage à l'écran : profondeur x f, décalages haut/bas/côtés inchangés
			var view := Transform3D(BANG_VIEW_BASIS, BANG_VIEW_POS)   # caméra dans le repère du bang (origine = embout)
			var base: Transform3D = view.affine_inverse()
			base.origin.z *= f
			fp.set_meta(&"hw_base", base)
			fp.transform = base
			(cam as Camera3D).add_child(fp)
			out.append(fp)
	return out

func _bang_holder(kind: StringName, s: StringName, grams: int, pos: Vector3, tilt_deg: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "HoodWeedBang"
	var file := Storage.model_file(kind, s, grams)
	var packed := Models.grounded(file) if file != "" else null
	var model: Node3D = packed.instantiate() as Node3D if packed != null else _store_model_node(kind)
	Models.set_fill(model, grams > 0)
	# matériaux de la weed du foyer, copiés pour la combustion pendant la taffe
	var burn: Array = []
	for n: Node in model.find_children("*Fill*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i) as BaseMaterial3D
			if src == null:
				continue
			var m := ShaderMaterial.new()
			m.shader = _burn_shader()
			m.set_shader_parameter("tex", src.albedo_texture)
			m.set_shader_parameter("has_tex", src.albedo_texture != null)
			m.set_shader_parameter("base_color", src.albedo_color)
			m.set_shader_parameter("burn", 0.0)
			mi.set_surface_override_material(i, m)
			burn.append([m])
	holder.set_meta(&"hw_burn", burn)
	# fumée qui monte dans le tube pendant la taffe (allumée dans _bang_burn)
	var tube := _tube_smoke()
	tube.position = Vector3(0.0, -0.16, 0.0)
	holder.add_child(tube)
	holder.set_meta(&"hw_tube", tube)
	holder.add_child(model)
	# le point « Mouth » du modèle (embout) vient sur l'origine du support
	var mouth_pos := Vector3(0.0, float(Storage.KINDS[kind]["size"].y), 0.0)
	var m := model.find_child("*Mouth*", true, false) as Node3D
	if m != null:
		var xf := Transform3D.IDENTITY
		var walk: Node = m
		while walk != null and walk != holder:
			if walk is Node3D:
				xf = (walk as Node3D).transform * xf
			walk = walk.get_parent()
		mouth_pos = xf.origin
	model.position -= mouth_pos
	var base := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(tilt_deg)), pos)
	holder.set_meta(&"hw_base", base)
	holder.transform = Transform3D(base.basis, base.origin + base.basis * BANG_RISE)
	for gi: Node in holder.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return holder

## Mêmes calques de rendu qu'un mesh de référence (bras FPS ou corps).
func _copy_layers(target: Node3D, ref: Node) -> void:
	var layers := 0
	for gi: Node in ref.find_children("*", "GeometryInstance3D", true, false):
		if (gi as GeometryInstance3D).visible:
			layers = (gi as GeometryInstance3D).layers
			break
	if layers == 0:
		return
	for gi: Node in target.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).layers = layers

## Nuage de fumée soufflé devant la bouche (vu par tout le monde).
func _bang_exhale(p: Node, big := false) -> void:
	var from: Node3D = null
	var fwd := Vector3.FORWARD
	if bool(p.get(&"is_local")):
		from = p.get(&"mouth") as Node3D
		var cam := p.get(&"camera") as Camera3D
		if cam != null:
			fwd = -cam.global_transform.basis.z
	else:
		var ch: Variant = p.get(&"character")
		if ch != null and is_instance_valid(ch):
			from = ch.get(&"mouth_anchor") as Node3D
			if from != null:
				fwd = from.global_transform.basis.z
	if from == null or not from.is_inside_tree():
		print(TAG, "fumée du bang : pas de repère bouche")
		return
	# même rendu que la fumée de cigarette du jeu (cigarette.gd) : petits carrés pixel sans
	# texture, couleur qui s'efface, mais beaucoup plus de particules et un vrai nuage
	var fx := GPUParticles3D.new()
	fx.name = "HoodWeedSmoke"
	fx.one_shot = true
	var k := 1.4 if big else 1.0
	fx.amount = 240 if big else 160
	fx.lifetime = 2.6 * (1.2 if big else 1.0)
	fx.explosiveness = 0.55
	fx.randomness = 0.5
	fx.fixed_fps = 18
	fx.interpolate = true
	fx.local_coords = false
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	fx.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 3, 4))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.045, 0.045)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = Color(0.88, 0.86, 0.82, 0.6)
	quad.material = mat
	fx.draw_pass_1 = quad
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc.emission_sphere_radius = 0.03
	proc.direction = Vector3(0.0, 0.25, -1.0)      # vers l'avant (repère tourné vers le regard)
	proc.spread = 26.0
	proc.initial_velocity_min = 0.35 * k
	proc.initial_velocity_max = 1.1 * k
	proc.gravity = Vector3(0.0, 0.35, 0.0)
	proc.damping_min = 0.6
	proc.damping_max = 1.2
	proc.tangential_accel_min = -0.12
	proc.tangential_accel_max = 0.12
	# tailles très variées, et chaque bouffée grossit nettement en s'éloignant (en s'effaçant)
	proc.scale_min = 0.35 * k
	proc.scale_max = 2.0 * k
	var sc := Curve.new()
	sc.max_value = 5.0
	sc.add_point(Vector2(0.0, 0.35))
	sc.add_point(Vector2(0.3, 1.3))
	sc.add_point(Vector2(0.7, 2.8))
	sc.add_point(Vector2(1.0, 4.0))
	var sct := CurveTexture.new()
	sct.curve = sc
	proc.scale_curve = sct
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.18, 0.65, 1.0])
	grad.colors = PackedColorArray([
		Color(0.86, 0.84, 0.8, 0.55),
		Color(0.78, 0.76, 0.72, 0.38),
		Color(0.68, 0.68, 0.66, 0.14),
		Color(0.6, 0.6, 0.58, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	proc.color_ramp = ramp
	fx.process_material = proc
	# le monde est dans un SubViewport (boot.gd) : la fumée va dans le même monde que le joueur
	var world: Node = p.get_parent() if p.get_parent() != null else get_tree().current_scene
	world.add_child(fx)
	var at := from.global_position + fwd * 0.1
	fx.global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), at)
	fx.emitting = true
	get_tree().create_timer(fx.lifetime + 1.0).timeout.connect(fx.queue_free)

## Bang provisoire (en attendant le modèle d'enzo) : vase en verre, eau, tube, foyer.
func _bang_placeholder(root: Node3D) -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.75, 0.92, 0.85, 0.35)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.roughness = 0.1
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.45, 0.6, 0.5, 0.55)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.55, 0.55, 0.58)
	metal.metallic = 0.7
	metal.roughness = 0.35
	_cyl(root, 0.075, 0.075, 0.13, Vector3(0, 0.065, 0), Vector3.ZERO, glass)       # vase
	_cyl(root, 0.066, 0.066, 0.07, Vector3(0, 0.04, 0), Vector3.ZERO, water)        # eau
	_cyl(root, 0.03, 0.05, 0.05, Vector3(0, 0.15, 0), Vector3.ZERO, glass)          # épaule
	_cyl(root, 0.026, 0.026, 0.2, Vector3(0, 0.27, 0), Vector3.ZERO, glass)         # tube
	_cyl(root, 0.009, 0.009, 0.11, Vector3(0.055, 0.09, 0), Vector3(0, 0, -50), metal)   # douille
	_cyl(root, 0.022, 0.012, 0.025, Vector3(0.1, 0.13, 0), Vector3(0, 0, -50), metal)   # foyer
	var mouth := Node3D.new()
	mouth.name = "Mouth"
	mouth.position = Vector3(0, 0.37, 0)
	root.add_child(mouth)

func _cyl(root: Node3D, top: float, bottom: float, h: float, pos: Vector3, rot_deg: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = 12
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	root.add_child(mi)

## Nœud du mod hood_joints : « hood_joints » avec notre loader, « Mod_hood_joints » avec HOOD Mod Loader,
## « Entry_hood_joints » avec le loader officiel du jeu (HOOD 0.14.38+).
func _joints_node() -> Node:
	var p := get_parent()
	if p == null:
		return null
	for n: String in ["hood_joints", "Mod_hood_joints", "Entry_hood_joints"]:
		var j := p.get_node_or_null(NodePath(n))
		if j != null:
			return j
	return null
