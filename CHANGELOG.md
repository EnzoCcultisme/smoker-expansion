# Changelog

## 1.1.2 (beta) - 2026-12-09
Grow & Sell 1.1.2 only (Smoke stays 1.0.1). Loads with the game's own mod loader (HOOD 0.14.38): HOOD Mod Loader is no longer needed.
- Fixed: with the game's own mod loader, Grow & Sell didn't find Smoke, so smoking a bang had no visual effect.

## 1.1.1 (beta) - 2026-12-09
Grow & Sell 1.1.1 only (Smoke stays 1.0.1), for HOOD Mod Loader 0.9.9.
- Fixed: during a bulk deal, the log filled up with "Invalid call. Nonexistent 'String' constructor" errors in `_hw_prune_clients` (hw_deals.gd) as soon as a regular NPC was around. The check that removes a duplicate buyer near the van now works.

## 1.1.0 (beta) - 2026-12-08
Grow & Sell 1.1.0 and Smoke 1.0.1, for HOOD 0.14.35 and HOOD Mod Loader 0.9.9.

**Smoker Expansion : Grow & Sell**
- New: bulk buyers. Every 30 deliveries, a bulk buyer may call you (up to 3, BULK QUANTITY badge in Messages). They order a full Large Bag, then Sports Bags, 20% below street price. Meetings on parking lots with a black van, 4 armed guards and the buyer. Loyalty goes up every 5 deliveries.
- Bulk deals can go wrong: betrayal (never at the first meeting; walk away or fight), police after the exchange. Attacking the guards, the buyer or the van turns everyone hostile and costs 2 loyalty; if the buyer dies, the contact is lost.
- New: Sports Bag (100 g, $700 at the gardener). Carried in your hands like the money bag, fits in vehicle trunks, 5 fill stages per strain.
- Jars and Large Bags: left click pours into a placed Jar, a placed Large Bag or a Sports Bag; right click takes weed back out.
- You can accept an order without having the weed on you.

**Smoker Expansion : Smoke**
- Fixed: the camera stayed tilted after smoking a joint.
- The first-person joint is hidden in vehicles, on a skateboard and in third person (other players still see it).

Known issues: bulk buyer texts are in English only for now; multiplayer not tested yet.

## 1.0.1 (beta) - 2026-12-07
Grow & Sell only, for HOOD 0.14.35. Not released on its own: included in 1.1.0.
- Polish texts (new game language in HOOD 0.14.35).
- Fixed: full bags showed the old jar description.
- Fixed: harvesting Mac 1 / Purple Cream or collecting their dried buds with full pockets now works like the game's 0.14.35 fix (nothing is lost).

## 1.0.0 (beta) - 2026-12-06
First public beta, for HOOD 0.14.34 and HOOD Mod Loader 0.9.9.

**Smoker Expansion : Smoke**
- Rolling tray (crafted at the workbench) and joints for Amnesia, Mac 1 and Purple Cream, each with its own effects.

**Smoker Expansion : Grow & Sell**
- New strains: Amnesia (base), Mac 1 and Purple Cream, unlocked in a new GROWING perk column.
- Bags (5 g), jars (15 g), large bags (50 g), placeable as storage.
- Bang, Bubble Bang and Large Bang (sold at the pawn shop).
- New client economy: recruit passers-by with a joint, loyalty, daily orders (bags or a full jar), clients that buy several strains.
- Texts in 11 languages.

Known issues: multiplayer not tested yet.
