extends RefCounted
## Économie weed de hood_weed (v1) : réglages et calculs sur les clients du mod.
## Les clients vivent dans WeedDeals étendu (hw_deals.gd) : sauvegarde, synchro, rendez-vous.
## Un client = un dictionnaire simple (voir new_client), sauvegardé tel quel.

const Strains := preload("res://mods/hood_weed/strains.gd")
const Storage := preload("res://mods/hood_weed/storage.gd")
const T := preload("res://mods/hood_weed/eco_text.gd")

## Prix de base d'un bag de 5 g, tiré au hasard par client entre ces bornes (décision d'enzo).
const BAG_PRICE := {
	&"amnesia": Vector2i(1700, 2000),
	&"mac1": Vector2i(3300, 3600),
	&"purple": Vector2i(4400, 4700),
}
## Fidélité : de -3 (-30 % sur le prix de base) à +5 (+50 %), 10 % par niveau.
const LOY_MIN := -3
const LOY_MAX := 5
const LOY_STEP := 0.10
const LOY_EVERY := 10        # toutes les 10 livraisons à un client : fidélité +1
## Recrutement d'un passant avec un joint : 25 % client, 25 % police (niveau 2), 50 % refus.
const RECRUIT_POLICE := 25
const RECRUIT_CLIENT := 25
const MAX_CLIENTS := 20
## Commandes par jour de jeu (le contact est grisé ensuite) : 1, ou 2 pour un client fidèle.
const ORDERS_PER_DAY := 1
const ORDERS_LOYAL := 2
const LOYAL_AT := 3
## Commande voulue par le client (demande d'enzo) : 1 bag ; dès la fidélité 2, parfois 2 bags ;
## dès la fidélité 4, parfois une jar pleine (15 g = 3 bags, payée 3 bags).
const TWO_AT := 2
const TWO_CHANCE := 50
const JAR_AT := 4
const JAR_CHANCE := 35
const JAR_GRAMS := 15
const JAR_BAGS := 3
## Joint de chaque variété (mod hood_joints).
const JOINTS := {&"amnesia": &"joint_classic", &"mac1": &"joint_mac1", &"purple": &"joint_purple"}

const FIRST_M := ["Marco", "Yusuf", "Rico", "Theo", "Kofi", "Dario", "Jonas", "Viktor", "Bram",
	"Omar", "Teddy", "Luca", "Malik", "Hugo", "Stan", "Ayo", "Idris", "Pavel", "Remy", "Tariq",
	"Sami", "Niko", "Andre", "Felix", "Bilal"]
const FIRST_F := ["Dana", "Lena", "Nadia", "Inès", "Mila", "Sasha", "Amira", "Rosa", "Leila",
	"Selin", "Nina", "Farah", "Zoe", "Elif", "Priya", "Greta", "Noor", "Kasia", "Lou", "Maya",
	"Yasmin", "Carla", "Ivy", "Tess", "Alba"]
const LAST := ["Silva", "Novak", "Haddad", "Brandt", "Okafor", "Moretti", "Kowalski", "Benali",
	"Lindqvist", "Ramos", "Petrov", "Duarte", "Yilmaz", "Fischer", "Mensah", "Costa", "Varga",
	"Romero", "Jansen", "Nikolic", "Achterberg", "Diallo", "Ferreira", "Weiss", "Kaya", "Sato",
	"Dubois", "Horvat", "Quinn", "Abara"]
const JOBS := ["Bike courier", "Bartender", "Line cook", "Nurse", "Taxi driver", "Student",
	"Security guard", "Barber", "Warehouse picker", "Call center", "Tattoo artist", "DJ",
	"Night porter", "Mechanic", "Cleaner", "Painter", "Bookkeeper", "Unlisted"]
const STREETS := ["Canal row", "Market street", "Station road", "Harbour lane", "Old mill yard",
	"Chapel street", "Tower block B", "Ring road", "Garage row", "Plaza side"]

# ---------- prix et fidélité ----------

static func strain_of(c: Dictionary) -> StringName:
	var s := StringName(c.get("strain", "amnesia"))
	return s if BAG_PRICE.has(s) else Strains.DEFAULT

## Variétés que le client achète (la première = celle de son recrutement ; un joint d'une autre
## variété offert au rendez-vous en ajoute une, demande d'enzo).
static func strains_of(c: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	var raw: Variant = c.get("strains", [])
	if raw is Array:
		for v: Variant in raw:
			var s := StringName(String(v))
			if BAG_PRICE.has(s) and not out.has(s):
				out.append(s)
	if out.is_empty():
		out.append(strain_of(c))
	return out

static func add_strain(c: Dictionary, strain: StringName) -> bool:
	var list := strains_of(c)
	if not BAG_PRICE.has(strain) or list.has(strain):
		return false
	list.append(strain)
	var arr: Array = []
	for x: StringName in list:
		arr.append(String(x))
	c["strains"] = arr
	return true

static func base_price(c: Dictionary, strain: StringName = &"") -> int:
	var r: Vector2i = BAG_PRICE[strain if BAG_PRICE.has(strain) else strain_of(c)]
	return roundi(lerpf(r.x, r.y, clampf(float(c.get("t", 0.5)), 0.0, 1.0)) / 10.0) * 10

## Prix d'un bag pour ce client : prix de base x fidélité, arrondi à 10 $.
static func price(c: Dictionary, strain: StringName = &"") -> int:
	var f := 1.0 + LOY_STEP * loyalty(c)
	return maxi(10, roundi(base_price(c, strain) * f / 10.0) * 10)

static func loyalty(c: Dictionary) -> int:
	return clampi(int(c.get("loy", 0)), LOY_MIN, LOY_MAX)

## Commande voulue aujourd'hui : {"lines": [{"s": variété, "k": "bag"/"jar", "n": nombre}], "n": total}.
## Variété(s) tirée(s) parmi celles du client ; dès la fidélité 2, parfois 2 bags (2 variétés
## possibles) ; dès la fidélité 4, parfois une jar pleine. Tirage fixe pour un jour et un rang de
## commande (même résultat chez tous les joueurs et après rechargement).
static func want(c: Dictionary, day: int) -> Dictionary:
	var l := loyalty(c)
	var used := int(c.get("today", 0)) if int(c.get("day", -1)) == day else 0
	var key := "%s|%d|%d" % [String(c.get("id", "")), day, used]
	var roll := absi(key.hash()) % 100
	var list := strains_of(c)
	var s1: StringName = list[absi((key + "|a").hash()) % list.size()]
	var s2: StringName = list[absi((key + "|b").hash()) % list.size()]
	var lines: Array = []
	if l >= JAR_AT and roll < JAR_CHANCE:
		lines = [{"s": String(s1), "k": "jar", "n": 1}]
	elif l >= TWO_AT and roll < JAR_CHANCE + TWO_CHANCE:
		if s1 == s2:
			lines = [{"s": String(s1), "k": "bag", "n": 2}]
		else:
			lines = [{"s": String(s1), "k": "bag", "n": 1}, {"s": String(s2), "k": "bag", "n": 1}]
	else:
		lines = [{"s": String(s1), "k": "bag", "n": 1}]
	return {"lines": lines, "n": lines_count(lines)}

static func lines_count(lines: Array) -> int:
	var n := 0
	for ln: Dictionary in lines:
		n += int(ln.get("n", 1))
	return n

## Objet demandé pour une ligne (bag de 5 g ou jar pleine de la variété).
static func line_item(ln: Dictionary) -> StringName:
	var strain := StringName(String(ln.get("s", "amnesia")))
	if String(ln.get("k", "bag")) == "jar":
		return Storage.id_of(&"jar", strain, JAR_GRAMS)
	return Strains.bag_of(strain)

## Prix d'une ligne (une jar = 3 bags) et total de la commande.
static func line_price(c: Dictionary, ln: Dictionary) -> int:
	var each := price(c, StringName(String(ln.get("s", "amnesia"))))
	return each * int(ln.get("n", 1)) * (JAR_BAGS if String(ln.get("k", "bag")) == "jar" else 1)

static func order_total(c: Dictionary, lines: Array) -> int:
	var t := 0
	for ln: Dictionary in lines:
		t += line_price(c, ln)
	return t

## L'inventaire contient toute la commande.
static func has_order(inv: Object, lines: Array) -> bool:
	if inv == null or lines.is_empty():
		return false
	for ln: Dictionary in lines:
		if int(inv.call(&"count_of", line_item(ln))) < int(ln.get("n", 1)):
			return false
	return true

## Texte d'une commande : texts = [jar, un bag, plusieurs bags, deux variétés] ; extra = autres valeurs.
static func order_text(lines: Array, texts: Array, extra: Dictionary = {}) -> String:
	var info := extra.duplicate()
	if lines.is_empty():
		return ""
	var a: Dictionary = lines[0]
	info["strain"] = Strains.label(StringName(String(a.get("s", "amnesia"))))
	info["n"] = int(a.get("n", 1))
	var t: String = texts[1]
	if lines.size() >= 2:
		info["a"] = info["strain"]
		info["b"] = Strains.label(StringName(String((lines[1] as Dictionary).get("s", "amnesia"))))
		t = texts[3]
	elif String(a.get("k", "bag")) == "jar":
		t = texts[0]
	elif int(a.get("n", 1)) > 1:
		t = texts[2]
	return t.format(info)

static func per_day(c: Dictionary) -> int:
	return ORDERS_LOYAL if loyalty(c) >= LOYAL_AT else ORDERS_PER_DAY

static func orders_left(c: Dictionary, day: int) -> int:
	var used := int(c.get("today", 0)) if int(c.get("day", -1)) == day else 0
	return maxi(0, per_day(c) - used)

static func note_order(c: Dictionary, day: int) -> void:
	if int(c.get("day", -1)) != day:
		c["day"] = day
		c["today"] = 0
	c["today"] = int(c.get("today", 0)) + 1

## Renvoie le changement de fidélité réel (0 si déjà au bout).
static func add_loyalty(c: Dictionary, delta: int) -> int:
	var before := loyalty(c)
	c["loy"] = clampi(before + delta, LOY_MIN, LOY_MAX)
	return int(c["loy"]) - before

## Livraison faite : renvoie true si elle fait gagner un niveau de fidélité (toutes les 10).
static func note_delivery(c: Dictionary) -> bool:
	c["n"] = int(c.get("n", 0)) + 1
	return int(c["n"]) % LOY_EVERY == 0 and add_loyalty(c, 1) > 0

# ---------- noms et fiche ----------

static func first_name(c: Dictionary) -> String:
	return String(c.get("first", "Client"))

static func full_name(c: Dictionary) -> String:
	var last := String(c.get("last", ""))
	return first_name(c) if last == "" else "%s %s" % [first_name(c), last]

static func bag_item(c: Dictionary) -> StringName:
	return Strains.bag_of(strain_of(c))

static func joint_of(strain: StringName) -> StringName:
	return JOINTS.get(strain, &"")

## Variété d'un joint (&"" si ce n'est pas un joint connu).
static func strain_of_joint(item_id: StringName) -> StringName:
	for s: StringName in JOINTS:
		if JOINTS[s] == item_id:
			return s
	return &""

## Nouveau client (dictionnaire sauvegardé tel quel). model = modèle du personnage,
## origin = archétype du passant recruté (sa teinte est reprise), &"" pour le premier client.
static func new_client(num: int, model: String, origin: StringName, strain: StringName, starter: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var names: Array = FIRST_F if model != "" and CharacterVisual.is_female_model(model) else FIRST_M
	return {
		"id": "hw_c_%d" % num,
		"first": names[rng.randi() % names.size()],
		"last": LAST[rng.randi() % LAST.size()],
		"born": rng.randi_range(1966, 2003),
		"job": JOBS[rng.randi() % JOBS.size()],
		"addr": "%s, %d" % [STREETS[rng.randi() % STREETS.size()], rng.randi_range(2, 48)],
		"model": model,
		"origin": String(origin),
		"strain": String(strain if BAG_PRICE.has(strain) else Strains.DEFAULT),
		"strains": [String(strain if BAG_PRICE.has(strain) else Strains.DEFAULT)],
		"t": snappedf(rng.randf(), 0.001),
		"loy": 0,
		"n": 0,
		"day": -1,
		"today": 0,
		"starter": starter,
		"tip": false,
	}

## Nettoie une ligne lue (sauvegarde, réseau) : types sûrs, valeurs bornées.
static func sanitize(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var c: Dictionary = (raw as Dictionary).duplicate()
	var id := String(c.get("id", ""))
	if not id.begins_with("hw_c_"):
		return {}
	c["id"] = id
	c["first"] = String(c.get("first", "Client"))
	c["last"] = String(c.get("last", ""))
	c["born"] = int(c.get("born", 0))
	c["job"] = String(c.get("job", ""))
	c["addr"] = String(c.get("addr", ""))
	c["model"] = String(c.get("model", ""))
	c["origin"] = String(c.get("origin", ""))
	c["strain"] = String(strain_of(c))
	var arr: Array = []
	for x: StringName in strains_of(c):
		arr.append(String(x))
	c["strains"] = arr
	c["t"] = clampf(float(c.get("t", 0.5)), 0.0, 1.0)
	c["loy"] = loyalty(c)
	c["n"] = maxi(0, int(c.get("n", 0)))
	c["day"] = int(c.get("day", -1))
	c["today"] = maxi(0, int(c.get("today", 0)))
	c["starter"] = bool(c.get("starter", false))
	c["tip"] = bool(c.get("tip", false))
	return c
