extends Node3D
## Affiche le modèle .glb déposé dans HOOD/mods/hood_joints/models/ s'il existe,
## sinon un modèle provisoire construit en code.

const MOD_NAME := "hood_joints"

@export var glb_name := ""
@export var placeholder: StringName = &"tray"

static var _glb_cache: Dictionary = {}

func _ready() -> void:
	var model := load_glb(glb_name)
	if model == null:
		model = _build_placeholder()
	add_child(model)

static func models_dir() -> String:
	return "res://mods/%s/models" % MOD_NAME   # dans le pack du mod

## Charge un .glb depuis le disque à l'exécution (pas besoin de l'éditeur Godot).
static func load_glb(file_name: String) -> Node3D:
	if file_name == "":
		return null
	var path := models_dir().path_join(file_name)
	if not FileAccess.file_exists(path):
		return null
	var packed: PackedScene = _glb_cache.get(path)
	if packed == null:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(path, state) != OK:
			push_warning("[hood_joints] glb illisible : " + path)
			return null
		var scene := doc.generate_scene(state)
		if scene == null:
			return null
		packed = PackedScene.new()
		packed.pack(scene)
		scene.free()
		_glb_cache[path] = packed
	return packed.instantiate() as Node3D

func _build_placeholder() -> Node3D:
	var root := Node3D.new()
	root.name = "Placeholder"
	if placeholder == &"tray":
		var wood := _mat(Color(0.33, 0.2, 0.12))
		var paper := _mat(Color(0.92, 0.9, 0.84))
		var green := _mat(Color(0.25, 0.42, 0.18))
		_box(root, Vector3(0.4, 0.015, 0.3), Vector3(0, 0.0075, 0), wood)
		_box(root, Vector3(0.4, 0.03, 0.015), Vector3(0, 0.03, 0.1425), wood)
		_box(root, Vector3(0.4, 0.03, 0.015), Vector3(0, 0.03, -0.1425), wood)
		_box(root, Vector3(0.015, 0.03, 0.27), Vector3(0.1925, 0.03, 0), wood)
		_box(root, Vector3(0.015, 0.03, 0.27), Vector3(-0.1925, 0.03, 0), wood)
		_box(root, Vector3(0.11, 0.003, 0.05), Vector3(-0.08, 0.017, 0.03), paper)
		_box(root, Vector3(0.05, 0.02, 0.05), Vector3(0.1, 0.025, -0.06), green)
	return root

static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m

static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
