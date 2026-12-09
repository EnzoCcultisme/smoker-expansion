# Smoker Expansion (beta)

Two mods for **HOOD**. Since HOOD 0.14.38 the game loads them itself: no extra mod loader needed.

| Mod | Zip | What it adds |
|---|---|---|
| Smoker Expansion : Smoke | `hood_joints.zip` | Rolling tray and joints (Amnesia, Mac 1, Purple Cream) with their own effects. |
| Smoker Expansion : Grow & Sell | `hood_weed.zip` | New strains, bags, jars, large bags, sports bags, bangs, a new weed economy and bulk buyers. **Requires Smoke.** |

Current version: **v1.1.2-beta** (Grow & Sell 1.1.2, Smoke 1.0.1). Loads with the game's own mod loader (HOOD 0.14.38).

> [!NOTE]
> The same content is also on the Steam Workshop as one mod, **Smoker Expansion**. Use **either** the Workshop version **or** these two zips, not both. If both are on, the Workshop version stays off and the zips run.

## Install
1. Close the game.
2. Download **[hood_joints.zip](https://github.com/EnzoCcultisme/smoker-expansion/releases/download/v1.1.2-beta/hood_joints.zip)** and **[hood_weed.zip](https://github.com/EnzoCcultisme/smoker-expansion/releases/download/v1.1.2-beta/hood_weed.zip)**, or from the [Releases](https://github.com/EnzoCcultisme/smoker-expansion/releases) page.
3. Put both zips in `HOOD\mods` **without unzipping them**.

> [!WARNING]
> Download the two zips listed above, **not** the green **Code → Download ZIP** button or the "Source code" files of the release. Those contain the source code and will fail to load ("cannot compile ... mod_main.gd"). Your `HOOD\mods` folder should only contain `hood_joints.zip` and `hood_weed.zip`.

4. Launch the game, open **MODS** on the title screen and turn both mods on (the game asks you to confirm because they contain code). Restart the game when it asks.

If you used HOOD Mod Loader (Imaakaw) before, remove its `override.cfg` from the game folder: the game runs these zips itself now and tells you about it on the title screen.

Always close the game before adding, replacing or removing the zips. To update, close the game and replace both zips with the new ones.

## How to fill your bags

> [!IMPORTANT]
> The game's packaging table is **disabled**. You fill everything by hand: aim at a placed container, then **left click** to put weed in, **right click** to take it out.

| Container | Holds | Where to get it |
|---|---|---|
| Empty Bag | 5 g | Gardener, or workbench (2 plastic shards) |
| Jar | 15 g | Gardener |
| Large Bag | 50 g | Workbench (4 plastic shards) |
| Sports Bag | 100 g | Gardener, $700 (it drops on the ground in front of you) |

1 dried bud = 1 g. A container holds only one strain.

### Bags (5 g)
1. **Place** a Jar or a Large Bag in your home.
2. **Fill it**: hold dried buds and **left-click** it (or press **E** on it and drop them in).
3. **Bag it**: hold an **Empty Bag** and **left-click** the Jar / Large Bag. It takes **5 g** and the full bag goes into your pockets.

To empty a full bag back into a container, hold it and left-click the container.

### Jars and Large Bags
Hold a Jar or a Large Bag from your pockets and aim at a **placed** Jar or Large Bag:
- **Left click**: pours what you hold into the placed one.
- **Right click**: fills what you hold from the placed one, as much as it can take.

This is how you fill a **full Jar** or a **full Large Bag** to sell to a client.

### Sports Bag (for bulk buyers)
The Sports Bag does not go in your pockets: you carry it in your hands like the money bag, and it fits in vehicle trunks. Put it down, then aim at it:
- **Left click** with dried buds, a full bag, a Jar or a Large Bag: pours them into the Sports Bag.
- **Left click** with an Empty Bag: takes 5 g out into the bag.
- **Right click** with an Empty Bag, a Jar or a Large Bag: fills it from the Sports Bag.

Its look changes as it fills. A bulk buyer only accepts a **full** Sports Bag (100 g) of the strain they ordered.

## Before you play
- The game's packaging table is disabled (bags are filled from jars and large bags). Anything left in it is lost.
- The game's phone clients and Castel's bulk orders are replaced by the new client system.
- If you remove the mods later, their items (new strains, bags, jars, bangs, joints) disappear from your save.

## Multiplayer
**Not tested yet.** Every player needs the exact same version of both zips (the loader compares mods when you join). Please report what works and what doesn't in the Issues.

## Grow & Sell in short

> [!IMPORTANT]
> The selling price of weed has dropped significantly, you should produce better-quality products and take good care of your client if you want to make as much money as before.

- **Strains**: Amnesia (base), Mac 1 and Purple Cream. Amnesia is available from the start; unlock Mac 1 and Purple Cream in the GROWING column of the perks planner. Seeds at the gardener.
- **Storage**: Empty Bag (5 g), Jar (15 g), Large Bag (50 g), Sports Bag (100 g). Jars and large bags can be placed and filled. One strain per container. See [How to fill your bags](#how-to-fill-your-bags).
- **Bangs**: Bang, Bubble Bang (6 g, 4 min effect) and Large Bang (10 g, 8 min effect), sold at the pawn shop. Hold E to take a hit.
- **Economy**: offer a joint to a passer-by to recruit a client (or get the cops called). Clients order through the phone, pay depending on strain and loyalty, and can order 2 bags or a full jar when they trust you. Give them a joint of another strain and they start buying it too. You can accept an order without having the weed on you.
- **Bulk buyers**: every 30 deliveries, a bulk buyer may call you (up to 3, marked BULK QUANTITY in Messages). They want a full Large Bag at first, then Sports Bags, at 20% below street price. You meet them on a parking lot: a black van, 4 armed guards and the buyer in a suit. Hand over a Large Bag in person; load Sports Bags into the van, then talk to the buyer. Loyalty goes up every 5 deliveries (better prices, less risk).
  - A deal can go wrong: the buyer may betray you (never at the first meeting), and the police may show up after the exchange.
  - Attacking the guards, the buyer or the van turns everyone hostile and costs 2 loyalty. If the buyer dies, you lose the contact.

## Build from source
Each folder (`hood_joints/`, `hood_weed/`) mirrors `res://` once mounted.

```
python tools/make_zip.py hood_joints hood_joints.zip
python tools/make_zip.py hood_weed hood_weed.zip
```

## Credits
Mods, models and textures by Enzo Jacquemmoz

## License
[MIT](LICENSE): free to use, modify and share, as long as the license and credit are kept.
