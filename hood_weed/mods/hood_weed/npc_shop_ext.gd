extends "res://scripts/npc/npc.gd"
## PNJ marchand étendu par hood_weed : graines, jar et sac de sport chez le jardinier, bangs au pawn shop.
## (Le stock du jeu est une constante ; le serveur vérifie aussi les achats avec cette liste.)

## [objet ajouté, placé après cet objet (fin de liste sinon)]
const SHOP_EXTRA := {
	&"gardener": [[&"canabis_seed_mac1", &"canabis_seed"], [&"canabis_seed_purple", &"canabis_seed_mac1"], [&"hw_jar_empty", &"canabis_jar_empty"], [&"hw_sportsbag_empty", &"hw_jar_empty"], [&"hw_test_grow", &"hw_sportsbag_empty"]],
	&"pawn_vendor": [[&"hw_bang_empty", &""], [&"hw_bang2_empty", &"hw_bang_empty"], [&"hw_bigbang_empty", &"hw_bang2_empty"]],
}

const Storage := preload("res://mods/hood_weed/storage.gd")
const Grow := preload("res://mods/hood_weed/grow.gd")

## Graines de variété : verrouillées tant que la compétence GROWING n'est pas débloquée
## (même mécanique que les armes du marché noir ; le serveur refuse aussi l'achat).
func shop_locked(item_id: StringName) -> bool:
	if archetype == &"gardener" and Grow.item_locked(item_id):
		return true
	return super.shop_locked(item_id)
const TEST_DRY := [&"canabis_dry", &"canabis_dry_mac1", &"canabis_dry_purple"]

func shop_stock() -> Array[StringName]:
	var out: Array[StringName] = super.shop_stock()
	if Storage.TEST_SELL_DRY and archetype == &"gardener":
		for id: StringName in TEST_DRY:
			if not out.has(id) and ItemDB.has_item(id):
				out.append(id)
	for row: Array in SHOP_EXTRA.get(archetype, []):
		var id: StringName = row[0]
		if out.has(id) or not ItemDB.has_item(id):
			continue
		var at := out.find(row[1])
		out.insert(at + 1 if at >= 0 else out.size(), id)
	return out
