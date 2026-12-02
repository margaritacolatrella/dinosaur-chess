class_name PieceFactory
extends RefCounted
## Construye el modelo 3D de cada pieza.
## - Si existe el .glb indicado en MODEL_PATHS, usa ese modelo.
## - Si no, genera un dinosaurio provisional con formas simples.
## Convención: la pieza "mira" hacia -Z (las blancas) y se gira PI para las negras.

# Rutas de los modelos reales (copialos a res://models/ con estos nombres).
const MODEL_PATHS := {
	ChessBoard.PieceType.KING: "res://models/trex.glb",
	ChessBoard.PieceType.QUEEN: "res://models/brachiosaurus.glb",
	ChessBoard.PieceType.ROOK: "res://models/ankylosaurus.glb",
	ChessBoard.PieceType.BISHOP: "res://models/pteranodon.glb",
	ChessBoard.PieceType.KNIGHT: "res://models/triceratops.glb",
	ChessBoard.PieceType.PAWN: "res://models/velociraptor.glb",
}

# Ajustes por modelo si el .glb viene muy grande/chico o mirando para otro lado.
# Ejemplo: ChessBoard.PieceType.KING: 0.35
const MODEL_SCALE: Dictionary = {}
# Rotación en grados sobre el eje Y para que el modelo mire a -Z.
const MODEL_YAW: Dictionary = {}


static func build(type: int, side: int) -> Node3D:
	var root := Node3D.new()
	var is_white := side == ChessBoard.Side.WHITE
	var main_col := Color(0.93, 0.86, 0.62) if is_white else Color(0.16, 0.34, 0.30)
	var accent := Color(0.85, 0.45, 0.25) if is_white else Color(0.55, 0.85, 0.5)
	var base_col := Color(0.96, 0.96, 0.92) if is_white else Color(0.08, 0.08, 0.10)

	# Base circular: distingue el bando incluso con modelos importados.
	_add(root, _cyl(0.36, 0.1), Vector3(0, 0.05, 0), base_col)

	var body := Node3D.new()
	root.add_child(body)
	if not is_white:
		body.rotation.y = PI

	var path: String = MODEL_PATHS.get(type, "")
	var loaded := false
	if path != "" and ResourceLoader.exists(path):
		var res = load(path)
		if res is PackedScene:
			var model := res.instantiate() as Node3D
			if model != null:
				model.scale = Vector3.ONE * float(MODEL_SCALE.get(type, 1.0))
				model.rotation_degrees.y = float(MODEL_YAW.get(type, 0.0))
				model.position.y = 0.1
				body.add_child(model)
				loaded = true
	if not loaded:
		match type:
			ChessBoard.PieceType.PAWN:
				_build_raptor(body, main_col, accent)
			ChessBoard.PieceType.ROOK:
				_build_ankylosaur(body, main_col, accent)
			ChessBoard.PieceType.KNIGHT:
				_build_triceratops(body, main_col, accent)
			ChessBoard.PieceType.BISHOP:
				_build_pteranodon(body, main_col, accent)
			ChessBoard.PieceType.QUEEN:
				_build_longneck(body, main_col, accent)
			ChessBoard.PieceType.KING:
				_build_trex(body, main_col, accent)
	return root


# ---------------------------------------------------------------------------
# Dinosaurios provisionales
# ---------------------------------------------------------------------------

static func _build_raptor(b: Node3D, c: Color, a: Color) -> void:  # Peón
	_add(b, _capsule(0.14, 0.55), Vector3(0, 0.5, 0), c, Vector3(-65, 0, 0))
	_add(b, _sphere(0.12), Vector3(0, 0.68, -0.28), c)
	_add(b, _cone(0.06, 0.18), Vector3(0, 0.66, -0.42), a, Vector3(-90, 0, 0))
	_add(b, _cone(0.10, 0.40), Vector3(0, 0.42, 0.33), c, Vector3(105, 0, 0))
	_add(b, _box(0.05, 0.05, 0.35), Vector3(0, 0.66, 0.02), a)
	for sx in [-1, 1]:
		_add(b, _cyl(0.045, 0.35), Vector3(0.09 * sx, 0.275, 0.02), c)


static func _build_ankylosaur(b: Node3D, c: Color, a: Color) -> void:  # Torre
	_add(b, _box(0.6, 0.3, 0.8), Vector3(0, 0.45, 0), c)
	_add(b, _box(0.5, 0.1, 0.7), Vector3(0, 0.65, 0), a)
	_add(b, _box(0.25, 0.2, 0.25), Vector3(0, 0.42, -0.48), c)
	_add(b, _box(0.12, 0.12, 0.3), Vector3(0, 0.4, 0.5), c)
	_add(b, _sphere(0.14), Vector3(0, 0.4, 0.66), a)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_add(b, _cone(0.06, 0.2), Vector3(0.22 * sx, 0.8, 0.22 * sz), a)
			_add(b, _box(0.12, 0.2, 0.12), Vector3(0.22 * sx, 0.2, 0.28 * sz), c)


static func _build_triceratops(b: Node3D, c: Color, a: Color) -> void:  # Caballo
	_add(b, _capsule(0.25, 0.8), Vector3(0, 0.5, 0.1), c, Vector3(90, 0, 0))
	_add(b, _sphere(0.2), Vector3(0, 0.52, -0.38), c)
	_add(b, _cyl(0.3, 0.06), Vector3(0, 0.66, -0.2), a, Vector3(90, 0, 0))
	for sx in [-1, 1]:
		_add(b, _cone(0.05, 0.32), Vector3(0.11 * sx, 0.78, -0.5), Color(0.95, 0.95, 0.85), Vector3(-60, 0, 0))
		for sz in [-1, 1]:
			_add(b, _cyl(0.07, 0.3), Vector3(0.16 * sx, 0.25, 0.2 * sz + 0.1), c)
	_add(b, _cone(0.045, 0.2), Vector3(0, 0.55, -0.6), Color(0.95, 0.95, 0.85), Vector3(-70, 0, 0))
	_add(b, _cone(0.1, 0.3), Vector3(0, 0.45, 0.5), c, Vector3(105, 0, 0))


static func _build_pteranodon(b: Node3D, c: Color, a: Color) -> void:  # Alfil
	_add(b, _capsule(0.12, 0.5), Vector3(0, 0.45, 0.02), c)
	_add(b, _sphere(0.13), Vector3(0, 0.78, -0.05), c)
	_add(b, _cone(0.06, 0.5), Vector3(0, 0.78, -0.32), a, Vector3(-90, 0, 0))
	_add(b, _cone(0.05, 0.3), Vector3(0, 0.84, 0.18), a, Vector3(90, 0, 0))
	_add(b, _box(0.55, 0.03, 0.28), Vector3(0.3, 0.66, 0.0), c, Vector3(0, 0, 25))
	_add(b, _box(0.55, 0.03, 0.28), Vector3(-0.3, 0.66, 0.0), c, Vector3(0, 0, -25))
	for sx in [-1, 1]:
		_add(b, _cyl(0.025, 0.25), Vector3(0.06 * sx, 0.22, 0.02), c)


static func _build_longneck(b: Node3D, c: Color, a: Color) -> void:  # Reina
	_add(b, _capsule(0.25, 0.8), Vector3(0, 0.6, 0.05), c, Vector3(90, 0, 0))
	_add(b, _cyl(0.08, 0.9, 0.06), Vector3(0, 1.1, -0.45), c, Vector3(-14, 0, 0))
	_add(b, _sphere(0.12), Vector3(0, 1.57, -0.58), c)
	_add(b, _cone(0.07, 0.16), Vector3(0, 1.75, -0.58), Color(0.95, 0.8, 0.2))
	_add(b, _cone(0.1, 0.4), Vector3(0, 0.5, 0.5), c, Vector3(105, 0, 0))
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_add(b, _cyl(0.07, 0.3), Vector3(0.15 * sx, 0.25, 0.2 * sz + 0.05), a)


static func _build_trex(b: Node3D, c: Color, a: Color) -> void:  # Rey
	_add(b, _capsule(0.25, 0.9), Vector3(0, 0.78, 0.0), c, Vector3(-30, 0, 0))
	_add(b, _box(0.3, 0.28, 0.5), Vector3(0, 1.27, -0.3), c)
	_add(b, _box(0.26, 0.09, 0.4), Vector3(0, 1.1, -0.33), a)
	_add(b, _cone(0.1, 0.18), Vector3(0, 1.5, -0.3), Color(0.95, 0.8, 0.2))
	_add(b, _cone(0.2, 0.8), Vector3(0, 0.5, 0.45), c, Vector3(110, 0, 0))
	for sx in [-1, 1]:
		_add(b, _cyl(0.1, 0.5), Vector3(0.15 * sx, 0.35, 0.05), c)
		_add(b, _box(0.05, 0.05, 0.18), Vector3(0.22 * sx, 0.95, -0.28), a)


# ---------------------------------------------------------------------------
# Helpers de mallas
# ---------------------------------------------------------------------------

static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color,
		rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func _cyl(r: float, h: float, top_r: float = -1.0) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = r
	m.top_radius = r if top_r < 0.0 else top_r
	m.height = h
	m.radial_segments = 16
	m.rings = 1
	return m


static func _cone(r: float, h: float) -> CylinderMesh:
	return _cyl(r, h, 0.0)


static func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 16
	m.rings = 8
	return m


static func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 16
	m.rings = 4
	return m


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(x, y, z)
	return m
