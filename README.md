# Smoker Expansion (beta)

Two mods for **HOOD**, made for [HOOD Mod Loader](https://github.com/Imaakaw/HOOD-Mod-Loader) by Imaakaw.

| Mod | Zip | What it adds |
|---|---|---|
| Smoker Expansion : Smoke | `hood_joints.zip` | Rolling tray and joints (Amnesia, Mac 1, Purple Cream) with their own effects. |
| Smoker Expansion : Grow & Sell | `hood_weed.zip` | New strains, bags, jars, large bags, bangs and a new weed economy. **Requires Smoke.** |

Tested on HOOD 0.14.34 with HOOD Mod Loader 0.9.9.

## Install
1. Install HOOD Mod Loader (latest release from Imaakaw's GitHub).
2. Download **[hood_joints.zip](https://github.com/EnzoCcultisme/smoker-expansion/releases/download/v1.0.0-beta/hood_joints.zip)** and **[hood_weed.zip](https://github.com/EnzoCcultisme/smoker-expansion/releases/download/v1.0.0-beta/hood_weed.zip)**, or from the [Releases](https://github.com/EnzoCcultisme/smoker-expansion/releases) page.
3. Put both zips in `HOOD\mods` **without unzipping them**.
4. Launch the game. Both mods show up in the MODS menu.

Always close the game before adding, replacing or removing the zips.

## How to fill a bag

> [!IMPORTANT]
> The game's native packaging table is **disabled**. Bags are now filled from a **Jar** or a **Large Bag** placed in your home.

1. **Get a container**: buy a **Jar** (15 g) from the Gardener, or craft a **Large Bag** (50 g) at the workbench.
2. **Put your dried buds in it**: hold the dried buds and **left-click** the Jar / Large Bag (or press **E** on it and drop them in). One strain per container.
3. **Get Empty Bags**: from the Gardener, or craft them at the workbench (2 plastic shards).
4. **Fill**: hold an **Empty Bag** and **left-click** the Jar / Large Bag. It takes **5 dried buds** and the full bag goes into your pockets.

To empty a full bag back into a container, hold it and left-click the container.

## Before you play
- **Back up your save** (`%APPDATA%\Godot\app_userdata\HOOD\saves`).
- The game's packaging table is disabled (bags are filled from jars and large bags). Anything left in it is lost.
- The game's phone clients and Castel's bulk orders are replaced by the new client system.
- If you remove the mods later, their items (new strains, bags, jars, bangs, joints) disappear from your save.

## Multiplayer
**Not tested yet.** Every player needs the exact same version of both zips (the loader compares mods when you join). Please report what works and what doesn't in the Issues.

## Grow & Sell in short

> [!IMPORTANT]
> The selling price of weed has dropped significantly, you should produce better-quality products and take good care of your client if you want to make as much money as before.

1. **Get a container**: buy a **Jar** (15 g) from the Gardener, or craft a **Large Bag** (50 g) at the workbench.
2. **Put your dried buds in it**: hold the dried buds and **left-click** the Jar / Large Bag (or press **E** on it and drop them in). One strain per container.
3. **Get Empty Bags**: from the Gardener, or craft them at the workbench (2 plastic shards).
4. **Fill**: hold an **Empty Bag** and **left-click** the Jar / Large Bag. It takes **5 dried buds** and the full bag goes into your pockets.
- **Strains**: Amnesia (base), Mac 1 and Purple Cream. Amnesia is available from the start; unlock Mac 1 and Purple Cream in the GROWING column of the perks planner. Seeds at the gardener.
- **Storage**: Empty Bag (5 g), Jar (15 g), Large Bag (50 g). Jars and large bags can be placed and filled. One strain per container.
- **Bangs**: Bang, Bubble Bang (6 g, 4 min effect) and Large Bang (10 g, 8 min effect), sold at the pawn shop. Hold E to take a hit.
- **Economy**: offer a joint to a passer-by to recruit a client (or get the cops called). Clients order through the phone, pay depending on strain and loyalty, and can order 2 bags or a full jar when they trust you. Give them a joint of another strain and they start buying it too.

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
