extends "res://scripts/player/food_buffs.gd"
## Buffs du joueur étendus par hood_weed : effets NOMMÉS par source (« MAC 1 JOINT »,
## « PURPLE CREAM BANG »…) dans la barre des buffs du jeu, chacun avec plusieurs effets :
## regen (PV/s), speed (+x vitesse), resist (part des dégâts rendue), jump (+x vitesse de saut).
## Les buffs de nourriture du jeu (speed / regen) marchent comme avant.

var _hw_sync := 0.0

## Ajoute ou rafraîchit un effet nommé (même nom = durée remise au maximum).
func hw_add(label: String, fx: Dictionary, secs: float) -> void:
	var key := StringName(label)
	var cur: Dictionary = _active.get(key, {})
	_active[key] = {
		"power": 0.0,
		"left": maxf(secs, float(cur.get("left", 0.0))),
		"seconds": maxf(secs, float(cur.get("seconds", 0.0))),
		"hw": fx,
	}
	set_process(true)

## Somme d'un effet sur tous les effets nommés actifs.
func hw_sum(what: String) -> float:
	var t := 0.0
	for k: StringName in _active:
		var r: Dictionary = _active[k]
		if r.has("hw"):
			t += float((r["hw"] as Dictionary).get(what, 0.0))
	return t

## Temps restant de l'effet nommé le plus long contenant ce mot (ex. « Bang »).
func hw_left(word: String) -> float:
	var best := 0.0
	for k: StringName in _active:
		var r: Dictionary = _active[k]
		if r.has("hw") and String(k).contains(word):
			best = maxf(best, float(r.get("left", 0.0)))
	return best

func speed_multiplier() -> float:
	return super.speed_multiplier() * (1.0 + hw_sum("speed"))

func _process(delta: float) -> void:
	super._process(delta)
	_hw_regen(delta)

func _hw_regen(delta: float) -> void:
	var regen := hw_sum("regen")
	if regen <= 0.0 or _player == null or not is_instance_valid(_player):
		return
	if not (multiplayer.multiplayer_peer == null or multiplayer.is_server()):
		return
	if bool(_player.call(&"is_dead")) or float(_player.health) >= float(_player.max_health):
		return
	_player.health = minf(float(_player.health) + regen * delta, float(_player.max_health))
	_hw_sync -= delta
	if _hw_sync <= 0.0:
		_hw_sync = 0.5
		_player.call(&"_sync_health")
