extends RefCounted
## Modèles 3D d'enzo pour les variétés, chargés à l'exécution depuis
## HOOD/mods/hood_weed/models/ (.glb avec texture incluse). Pas d'éditeur Godot nécessaire.

static var _cache: Dictionary = {}
static var _exists: Dictionary = {}   # fichier -> présent (vérifié une fois par lancement)
static var _dir := ""

static func models_dir() -> String:
	if _dir == "":
		_dir = "res://mods/hood_weed/models"   # dans le pack du mod (pas de chemin vers le dossier du jeu)
	return _dir

static func exists(file_name: String) -> bool:
	if file_name == "":
		return false
	if not _exists.has(file_name):
		_exists[file_name] = FileAccess.file_exists(models_dir().path_join(file_name))
	return _exists[file_name]

static func load_glb(file_name: String) -> Node3D:
	if not exists(file_name):
		return null
	var path := models_dir().path_join(file_name)
	var packed: PackedScene = _cache.get(path)
	if packed == null:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(path, state) != OK:
			push_warning("[hood_weed] glb illisible : " + path)
			return null
		var scene := doc.generate_scene(state)
		if scene == null:
			return null
		packed = PackedScene.new()
		packed.pack(scene)
		free_detached(scene)
		_cache[path] = packed
	return packed.instantiate() as Node3D

## Libère un nœud 3D qui n'est pas dans l'arbre (scène instanciée pour la copier / l'empaqueter).
## On retire d'abord meshes et matériaux : sinon le serveur de rendu met à jour l'instance au moment
## de la libération, alors que ses matériaux sont déjà libérés (« Parameter "material" is null »).
static func free_detached(node: Node) -> void:
	if node == null:
		return
	for n: Node in node.find_children("*", "GeometryInstance3D", true, false) + [node]:
		var gi := n as GeometryInstance3D
		if gi == null:
			continue
		gi.material_override = null
		gi.material_overlay = null
		var mi := gi as MeshInstance3D
		if mi != null:
			mi.mesh = null
	node.free()

## Donne aux meshes du modèle le rendu du matériau du jeu (filtrage, transparence, ombrage),
## en gardant la texture du modèle.
static func restyle(model: Node, ref: Material) -> void:
	var base := ref as BaseMaterial3D
	if model == null or base == null:
		return
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var own := mi.mesh.surface_get_material(i) as BaseMaterial3D
			var m := base.duplicate() as BaseMaterial3D
			if own != null and own.albedo_texture != null:
				m.albedo_texture = own.albedo_texture
			mi.set_surface_override_material(i, m)

## Premier matériau trouvé sous un nœud du jeu (référence de rendu).
static func first_material(root: Node) -> Material:
	if root == null:
		return null
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			# matériau d'origine du jeu : jamais la version assombrie posée par notre teinte
			# (sinon nos modèles héritent de la couleur sombre de la teinte)
			var m: Material = null
			if mi.has_meta(&"hw_orig"):
				var orig: Array = mi.get_meta(&"hw_orig")
				if not orig.is_empty():
					m = orig[0]
			if m == null:
				m = mi.mesh.surface_get_material(0)
			if m == null:
				m = mi.get_active_material(0)
			if m != null:
				return m
	return null

## Modèle de contenant prêt à poser : posé au sol (bas de la boîte englobante à y = 0),
## centré en x/z, textures en filtrage net (style du jeu), matériaux d'enzo gardés
## (le verre du jar reste transparent). Mis en cache par fichier.
static var _grounded: Dictionary = {}

static func grounded(file_name: String) -> PackedScene:
	if _grounded.has(file_name):
		return _grounded[file_name]
	var model := load_glb(file_name)
	if model == null:
		_grounded[file_name] = null
		return null
	var box := AABB()
	var first := true
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var walk: Node = mi
		while walk != null and walk != model:
			if walk is Node3D:
				xf = (walk as Node3D).transform * xf
			walk = walk.get_parent()
		var part := xf * mi.get_aabb()
		box = part if first else box.merge(part)
		first = false
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if mat != null:
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
				# plastique / verre semi-transparent : même réglage que le jeu applique à son verre
				# (transparence par la couleur OU par l'alpha de la texture, ex. verre + logo opaque)
				# (matériau en découpe/MASK, ex. couvercle du jar : laissé tel quel, sinon l'intérieur passe devant)
				# (l'import glTF met une pré-passe de profondeur qui rend la surface opaque)
				if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and mat.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and (mat.albedo_color.a < 0.98 or mat.albedo_texture != null):
					mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					mat.cull_mode = BaseMaterial3D.CULL_DISABLED
					# eau dessinée avant le verre qui l'entoure (sinon l'ordre change avec la caméra : scintillement)
					if mat.resource_name.to_lower().contains("water"):
						mat.render_priority = -1
	var root := Node3D.new()
	root.name = "Model"
	# 2 mm au-dessus du sol : un fond transparent collé au sol scintille (z-fighting)
	model.position = -Vector3(box.get_center().x, box.position.y - 0.002, box.get_center().z)
	root.add_child(model)
	_own_all(model, root)
	var packed := PackedScene.new()
	if packed.pack(root) != OK:
		packed = null
	free_detached(root)
	_grounded[file_name] = packed
	return packed

## Weed du foyer (objets « *Fill* » du modèle d'enzo) : visible seulement si chargé.
static func set_fill(root: Node, on: bool) -> void:
	for n: Node in root.find_children("*Fill*", "Node3D", true, false):
		(n as Node3D).visible = on

static var _nofill: Dictionary = {}

## Même modèle que grounded() mais foyer vide (objets vides de l'inventaire, au sol, en main).
static func grounded_empty(file_name: String) -> PackedScene:
	if _nofill.has(file_name):
		return _nofill[file_name]
	var full := grounded(file_name)
	if full == null:
		return null
	var root := full.instantiate()
	set_fill(root, false)   # (les nœuds instanciés gardent leur propriétaire : rien à refaire)
	var packed := PackedScene.new()
	if packed.pack(root) != OK:
		packed = null
	free_detached(root)
	_nofill[file_name] = packed
	return packed

static func _own_all(n: Node, root: Node) -> void:
	n.owner = root
	for c: Node in n.get_children():
		_own_all(c, root)
