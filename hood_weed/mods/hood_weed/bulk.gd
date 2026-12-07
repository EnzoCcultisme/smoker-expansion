extends RefCounted
## Gros clients (hood_weed v2, plan d'enzo du 2026-12-07) : règles et calculs.
## Un gros client = un dictionnaire simple sauvegardé tel quel (voir new_client).
## Les rendez-vous, la synchro et la sauvegarde vivent dans WeedDeals étendu (hw_deals.gd).
##
## - un appel toutes les 30 commandes livrées (clients normaux), 3 gros clients au plus ;
## - fidélité +1 toutes les 5 livraisons (prix un peu plus haut, trahison moins probable) ;
## - une commande tous les 3 à 5 jours : large bag plein (50 g), puis sac de sport (100 g),
##   puis 2 sacs de sport à haute fidélité ; Amnesia au début, un bocal plein d'une autre
##   variété offert au rendez-vous = 50 % de chances qu'il l'adopte ;
## - rendez-vous sur un parking : van noir coffre ouvert, 4 gardes armés, client en costard ;
## - à l'échange : trahison (10 % de base, 2 % à 20 % selon la fidélité) ou, sinon,
##   police en nombre (10 %), qui ne débarque qu'APRÈS l'échange.

const Eco := preload("res://mods/hood_weed/eco.gd")
const Strains := preload("res://mods/hood_weed/strains.gd")
const Storage := preload("res://mods/hood_weed/storage.gd")
const SportsBag := preload("res://mods/hood_weed/sportsbag.gd")

## MODE TEST (à remettre à false avant de diffuser) : appel dès 1 commande livrée, commande
## prête le jour même, fidélité +1 à chaque livraison, objet « Grow Booster (TEST) » chez le
## jardinier, et par gros client : 1er échange normal, 2e trahison (pas de police).
const TEST := false

const CALL_EVERY := 30          # commandes livrées entre deux appels
const MAX_CLIENTS := 3
const LOY_EVERY := 5            # livraisons pour +1 de fidélité
const LOY_MIN := -2
const LOY_MAX := 4
const LOY_PRICE := 0.05         # +5 % (ou -5 %) par niveau de fidélité
const WHOLESALE := 0.8          # prix en gros : -20 % sur le prix du bag de 5 g (validé par enzo)
const DAYS_MIN := 3             # jours entre deux commandes
const DAYS_MAX := 5
const WAIT_HOURS := 8.0         # heures de jeu pour venir au rendez-vous
## Trahison selon la fidélité (en %) : 20 % au plus bas, 10 % au départ, 2 % au plus haut.
const BETRAY := {-2: 20, -1: 15, 0: 10, 1: 8, 2: 6, 3: 4, 4: 2}
const POLICE := 10              # % : police en nombre après un échange réussi
const ADOPT := 50               # % : adopte une variété goûtée (bocal plein offert)
const TRAITOR_CASH := Vector2i(2000, 4000)   # argent sur le client qui trahit
const GUARDS := 4
const COPS := 6
const SPAWN_NEAR := 140.0       # la scène apparaît quand un joueur approche du parking (m)
const LEAVE_FAR := 60.0         # après l'échange, la scène disparaît quand plus personne n'est près

## Commande selon la fidélité : fidélité <= 0 : 1 large bag plein ; 1-2 : 1 sac de sport ;
## 3 et plus : 2 sacs de sport.
const SPORT_AT := 1
const TWO_SPORT_AT := 3

## Look des gardes (modèles du jeu, choisis au hasard) et tenue du client.
## Gardes : corps personnalisable du jeu (accepte les vêtements) + tenues de mercenaire.
const GUARD_MODEL := "res://assets/Characters/BaseCharacterPSX.glb"
const GUARD_WORN := [
	"9:ski_mask_camo,2:hoodie,3:cargo_pants_camo,4:boots_black,7:tactical_gloves,5:body_vest_medium",
	"1:beanie,2:bomber_jacket,3:cargo_pants_camo,4:boots_black,7:tactical_gloves,5:body_vest_medium",
	"9:robber_mask,2:puffer_jacket,3:jeans_black,4:boots_black,7:tactical_gloves,5:body_vest_medium",
	"1:baseball_cap,2:hoodie,3:cargo_pants_camo,4:boots_suede,7:camo_gloves,5:body_vest_medium",
]
## Client : corps personnalisable du jeu (seul à cacher le corps sous les vêtements), visage tiré
## d'après son identifiant (toujours le même d'un rendez-vous à l'autre).
const CLIENT_MODEL := "res://assets/Characters/BaseCharacterPSX.glb"
const SUITS := [
	"1:suit_jacket_black,2:suit_pants_black,3:dress_shoes_black,4:sunglasses",
	"1:suit_jacket_navy,2:suit_pants_navy,3:dress_shoes_black",
	"1:suit_jacket_grey_plaid,2:suit_pants_grey_plaid,3:dress_shoes_brown,4:sunglasses",
	"1:suit_jacket_brown,2:suit_pants_brown,3:dress_shoes_tan",
]
const FIRST := ["Vincent", "Marcus", "Dimitri", "Salvatore", "Anton", "Rafael", "Nikolai", "Leon",
	"Karim", "Elias", "Gordon", "Silvio"]
const LAST := ["Moreau", "Castellano", "Volkov", "Baptiste", "Reyes", "Albrecht", "Navarro",
	"Kessler", "Marchetti", "Draganov", "Ortega", "Lindgren"]

## Parkings relevés par enzo (Basic Car rouge cerise posées dans sa sauvegarde, 2026-12-07) :
## position et orientation du véhicule ; le van du client prend la même place.
const PARKINGS := [
	{"pos": Vector3(71.817, -0.02, 193.732), "yaw": 1.4423},
	{"pos": Vector3(144.533, -0.04, 186.8), "yaw": -2.833},
	{"pos": Vector3(70.945, -3.05, -27.798), "yaw": 2.94},
	{"pos": Vector3(-93.834, -0.049, 133.424), "yaw": -0.0498},
	{"pos": Vector3(-83.76, -0.05, 87.821), "yaw": -1.6651},
	{"pos": Vector3(-101.952, 2.95, 33.552), "yaw": 2.8503},
]
const VAN_SCENE := "res://scenes/vehicles/base_van.tscn"
# La peinture doit être dans le dossier du modèle (le jeu ne remplace que les textures de ce dossier).
const VAN_PAINT := "res://assets/Vehicles/BaseVan/BaseVan_car4_HWBlack.res"
const VAN_MODS := {"wheels": "sport", "skirts": "flat", "front_lip": "chin", "rear_lip": "twin_exhaust"}

# ---------- fiche ----------

static func new_client(num: int, day: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return {
		"id": "hw_b_%d" % num,
		"first": FIRST[rng.randi() % FIRST.size()],
		"last": LAST[rng.randi() % LAST.size()],
		"model": CLIENT_MODEL,
		"outfit": SUITS[rng.randi() % SUITS.size()],
		"strains": [String(Strains.DEFAULT)],
		"t": snappedf(rng.randf(), 0.001),
		"loy": 0,
		"n": 0,
		"next": day if TEST else day + rng.randi_range(DAYS_MIN, DAYS_MAX),
		"told": false,          # appel « commande prête » déjà fait pour cette commande
	}

static func sanitize(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var c: Dictionary = (raw as Dictionary).duplicate()
	var id := String(c.get("id", ""))
	if not id.begins_with("hw_b_"):
		return {}
	c["id"] = id
	c["first"] = String(c.get("first", "Client"))
	c["last"] = String(c.get("last", ""))
	# corps personnalisable obligatoire : sur les autres modèles le costume se superpose aux
	# habits peints du corps (on voyait un « passant » en bleu dans le client)
	c["model"] = CLIENT_MODEL
	c["outfit"] = String(c.get("outfit", SUITS[0]))
	var arr: Array = []
	for x: StringName in strains_of(c):
		arr.append(String(x))
	c["strains"] = arr
	c["t"] = clampf(float(c.get("t", 0.5)), 0.0, 1.0)
	c["loy"] = loyalty(c)
	c["n"] = maxi(0, int(c.get("n", 0)))
	c["next"] = int(c.get("next", 1))
	c["told"] = bool(c.get("told", false))
	return c

static func full_name(c: Dictionary) -> String:
	return "%s %s" % [String(c.get("first", "")), String(c.get("last", ""))]

static func first_name(c: Dictionary) -> String:
	return String(c.get("first", "Client"))

static func loyalty(c: Dictionary) -> int:
	return clampi(int(c.get("loy", 0)), LOY_MIN, LOY_MAX)

static func add_loyalty(c: Dictionary, delta: int) -> int:
	var before := loyalty(c)
	c["loy"] = clampi(before + delta, LOY_MIN, LOY_MAX)
	return int(c["loy"]) - before

## Livraison faite : renvoie true si elle fait gagner un niveau (toutes les 5).
static func note_delivery(c: Dictionary) -> bool:
	c["n"] = int(c.get("n", 0)) + 1
	return int(c["n"]) % loy_every() == 0 and add_loyalty(c, 1) > 0

static func strains_of(c: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	var raw: Variant = c.get("strains", [])
	if raw is Array:
		for v: Variant in raw:
			var s := StringName(String(v))
			if Strains.has(s) and Eco.BAG_PRICE.has(s) and not out.has(s):
				out.append(s)
	if out.is_empty():
		out.append(Strains.DEFAULT)
	return out

static func add_strain(c: Dictionary, s: StringName) -> bool:
	var list := strains_of(c)
	if list.has(s) or not Eco.BAG_PRICE.has(s):
		return false
	list.append(s)
	var arr: Array = []
	for x: StringName in list:
		arr.append(String(x))
	c["strains"] = arr
	return true

static func next_order_day(day: int) -> int:
	if TEST:
		return day
	return day + randi_range(DAYS_MIN, DAYS_MAX)

static func call_every() -> int:
	return 1 if TEST else CALL_EVERY

static func loy_every() -> int:
	return 1 if TEST else LOY_EVERY

## Une commande attend qu'on l'accepte (jour atteint).
static func order_ready(c: Dictionary, day: int) -> bool:
	return day >= int(c.get("next", 1 << 30))

# ---------- commande et prix ----------

## Commande du jour : {"s": variété, "k": "largebag" / "sportsbag", "n": nombre, "g": grammes par unité}.
## Variété tirée parmi les siennes, fixe pour un jour (même tirage chez tous et au rechargement).
static func want(c: Dictionary, day: int) -> Dictionary:
	var l := loyalty(c)
	var list := strains_of(c)
	var key := "%s|%d" % [String(c.get("id", "")), day]
	var s: StringName = list[absi(key.hash()) % list.size()]
	if l >= TWO_SPORT_AT:
		return {"s": String(s), "k": "sportsbag", "n": 2, "g": SportsBag.CAP}
	if l >= SPORT_AT:
		return {"s": String(s), "k": "sportsbag", "n": 1, "g": SportsBag.CAP}
	return {"s": String(s), "k": "largebag", "n": 1, "g": Storage.cap(&"largebag")}

## Prix de 5 g pour ce client (comme un client normal, tiré par client) en gros, avec sa fidélité.
static func price_per_5g(c: Dictionary, s: StringName) -> float:
	var r: Vector2i = Eco.BAG_PRICE.get(s, Eco.BAG_PRICE[Strains.DEFAULT])
	var base := lerpf(r.x, r.y, clampf(float(c.get("t", 0.5)), 0.0, 1.0))
	return base * WHOLESALE * (1.0 + LOY_PRICE * loyalty(c))

static func total(c: Dictionary, w: Dictionary) -> int:
	var grams := int(w.get("g", 50)) * int(w.get("n", 1))
	var t := price_per_5g(c, StringName(String(w.get("s", "amnesia")))) * grams / 5.0
	return maxi(100, roundi(t / 100.0) * 100)

## Objet attendu (unité pleine) : large bag de 50 g de la variété, ou sac de sport de 100 g.
static func full_item(w: Dictionary) -> StringName:
	var s := StringName(String(w.get("s", "amnesia")))
	if String(w.get("k", "")) == "sportsbag":
		return SportsBag.id_of(s, SportsBag.CAP)
	return Storage.id_of(&"largebag", s, Storage.cap(&"largebag"))

static func what_text(w: Dictionary) -> String:
	var s := Strains.label(StringName(String(w.get("s", "amnesia"))))
	var n := int(w.get("n", 1))
	if String(w.get("k", "")) == "sportsbag":
		return ("%d Sports Bags of %s (100g each)" % [n, s]) if n > 1 else ("a Sports Bag of %s (100g)" % s)
	return "a full Large Bag of %s (50g)" % s

static func betray_chance(c: Dictionary) -> int:
	return int(BETRAY.get(loyalty(c), 10))

# ---------- textes (anglais ; traductions à ajouter dans eco_text.gd) ----------

const T_CALL := "Unknown number: \"Word is you move a lot of product. I buy in bulk. Save my number.\" ({who})"
const T_ORDER := "{who} is calling: \"I need {what}. Check your phone.\""
# appel au téléphone (sonnerie + texte tapé à l'écran, comme les appels du jeu)
const T_CALLER_UNKNOWN := "Unknown number"
const T_CALL_WORDS := "Word is you move a lot of product. I buy in bulk, and I pay well. Name's {who}. Save my number, I'll call when I need something."
const T_ORDER_WORDS := "It's {who}. I need {what}. Open my file in Messages and pick a time. Come alone, my people will be there."
const T_MISSED := "Missed call from {who}."
const T_NOTHING := "{who} has no order for you right now."
const T_MEET := "{who} is waiting at the marked parking lot for {h} hours. Come ready."
const T_LAPSED := "{who} waited for nothing. He won't forget it."
const T_HOSTILE := "You went after {who}'s people. Now they're coming for you."
const T_GUARD_LINES := ["Talk to the boss, not me.", "Keep your hands where I can see them.",
	"Eyes front.", "Not your business.", "We're working. Move along."]
const T_KILLED := "Your buyer is dead. That contact is gone."
const T_REFUSE := "That's not full. I don't pay for air. Take your stuff back."
const T_IN_VAN := "Put the bags in the back of the van, then talk to me."
const T_SHORT := "Where's the product? I want {what}."
const T_BETRAY := "Not paying you this time. Nothing personal."
const T_BETRAY_ASK := "What if I told you I'm not paying you today? The product stays with me. Walk away and nobody gets hurt."
const T_OPT_LET := "Fine. Take it and go."
const T_OPT_FIGHT := "Nobody robs me."
const FIGHT_DELAY := 2.0   # secondes avant que le client et les gardes ouvrent le feu
const T_BADGE := "BULK QUANTITY"
const T_BETRAY_LET_LINE := "Smart. Don't call this number again."
const T_BETRAY_GONE := "{who} took your product without paying. That contact is gone."
const T_BETRAY_TOAST := "{who} set you up!"
const T_PAID := "{who} paid {money}."
const T_THANKS := "Good doing business. I'll call you."
const T_POLICE := "Cops! They were watching the deal. Get out of there!"
const T_TASTE_NO := "Not for us. We stick to what we know."
const T_TASTE_YES := "{strain}... yeah. My people will want that too."
const T_OPEN := "{what}. {money}. Let's be quick."
const T_OPT_GIVE := "Hand over the Large Bag  ({money})"
const T_OPT_VAN := "It's in the van  ({money})"
const T_LOADED := "Looks good. Come talk to me."
const T_OPT_TASTE := "Let him taste a jar of {strain}"
const T_STATUS := "Meet {who} at the parking lot  ·  {h}h"
const T_WANTS := "Wants {what}"
const T_NO_ORDER := "No order yet. He'll call."
