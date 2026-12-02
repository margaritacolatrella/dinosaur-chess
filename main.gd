extends Node3D
## Escena principal: tablero 3D, entrada táctil, animaciones y UI.
## Coordenadas lógicas (x, y) -> mundo: x - 3.5, z = 3.5 - y (las blancas, y = 0, quedan cerca de la cámara).

const Side = ChessBoard.Side
const PT = ChessBoard.PieceType
const NO_SQ: Vector2i = ChessBoard.NO_SQUARE

const LIGHT_COL := Color(0.82, 0.85, 0.65)
const DARK_COL := Color(0.22, 0.38, 0.25)
const SELECT_COL := Color(0.95, 0.8, 0.2)

signal promotion_chosen(type: int)

var chess: ChessBoard
var camera: Camera3D
var pieces_root: Node3D
var tile_mats: Dictionary = {}        # Vector2i -> StandardMaterial3D
var tile_colors: Dictionary = {}      # Vector2i -> Color
var markers: Array[Node3D] = []
var selected: Vector2i = NO_SQ
var legal: Array[Vector2i] = []
var busy: bool = false

# --- IA ---
const AI_LEVELS := [
	{"depth": 1, "time": 1000, "random": 150},  # fácil
	{"depth": 2, "time": 3000, "random": 20},   # media
	{"depth": 4, "time": 6000, "random": 0},    # difícil (límite de 6 s por jugada)
]
var ai_side: int = Side.BLACK
var ai_thread: Thread
var ai_engine: ChessAI

var turn_label: Label
var status_label: Label
var promo_panel: PanelContainer


func _ready() -> void:
	ai_side = Side.BLACK if GameSettings.player_side == Side.WHITE else Side.WHITE
	_build_environment()
	_build_board()
	chess = ChessBoard.new()
	add_child(chess)
	chess.piece_moved.connect(_on_piece_moved)
	chess.check_declared.connect(_on_check)
	chess.game_over.connect(_on_game_over)
	_build_ui()
	_spawn_pieces()
	_refresh_turn_label()
	await get_tree().create_timer(0.6).timeout
	_maybe_ai_move()  # si la IA juega con blancas, abre ella


func tile_to_world(p: Vector2i) -> Vector3:
	return Vector3(p.x - 3.5, 0.0, 3.5 - p.y)


# ---------------------------------------------------------------------------
# Construcción de la escena
# ---------------------------------------------------------------------------

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.10, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	add_child(sun)

	camera = Camera3D.new()
	camera.fov = 40
	add_child(camera)
	# Se desplaza al costado para que el tablero quede a la derecha del panel de UI.
	# Si el jugador usa negras contra la IA, se mira el tablero desde su lado.
	var flip := GameSettings.vs_ai and GameSettings.player_side == Side.BLACK
	var sgn := -1.0 if flip else 1.0
	camera.position = Vector3(-1.2 * sgn, 9.2, 7.6 * sgn)
	camera.look_at(Vector3(-1.2 * sgn, 0, 0.5 * sgn), Vector3.UP)
	camera.current = true


func _build_board() -> void:
	var root := Node3D.new()
	root.name = "Board"
	add_child(root)

	var slab := MeshInstance3D.new()
	var slab_mesh := BoxMesh.new()
	slab_mesh.size = Vector3(8.7, 0.3, 8.7)
	slab.mesh = slab_mesh
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.30, 0.20, 0.12)
	slab.material_override = wood
	slab.position = Vector3(0, -0.25, 0)
	root.add_child(slab)

	for y in 8:
		for x in 8:
			var pos := Vector2i(x, y)
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1, 0.2, 1)
			mi.mesh = bm
			var mat := StandardMaterial3D.new()
			var col := DARK_COL if (x + y) % 2 == 0 else LIGHT_COL
			mat.albedo_color = col
			mi.material_override = mat
			mi.position = tile_to_world(pos) + Vector3(0, -0.1, 0)
			root.add_child(mi)
			tile_mats[pos] = mat
			tile_colors[pos] = col

	pieces_root = Node3D.new()
	pieces_root.name = "Pieces"
	add_child(pieces_root)


func _spawn_pieces() -> void:
	for y in 8:
		for x in 8:
			var p = chess.board[y][x]
			if p == null:
				continue
			var node := PieceFactory.build(p.type, p.side)
			node.position = tile_to_world(Vector2i(x, y))
			pieces_root.add_child(node)
			chess.attach_node(Vector2i(x, y), node)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var panel := PanelContainer.new()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)

	turn_label = _make_label("", 30)
	vb.add_child(turn_label)
	status_label = _make_label("", 24)
	status_label.custom_minimum_size = Vector2(250, 70)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(status_label)
	vb.add_child(_make_button("Reiniciar", _on_restart_pressed))
	vb.add_child(_make_button("Menú", _on_menu_pressed))

	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 16)

	# Menú de promoción (oculto hasta que haga falta)
	promo_panel = PanelContainer.new()
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 12)
	promo_panel.add_child(pv)
	var title := _make_label("Elegí la promoción", 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	pv.add_child(row)
	var options := [
		["Reina\nCuellolargo", PT.QUEEN],
		["Torre\nAnquilosaurio", PT.ROOK],
		["Alfil\nPteranodón", PT.BISHOP],
		["Caballo\nTriceratops", PT.KNIGHT],
	]
	for opt in options:
		var b := _make_button(opt[0], func(): promotion_chosen.emit(opt[1]))
		b.custom_minimum_size = Vector2(170, 90)
		b.add_theme_font_size_override("font_size", 20)
		row.add_child(b)
	layer.add_child(promo_panel)
	promo_panel.set_anchors_preset(Control.PRESET_CENTER)
	promo_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	promo_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	promo_panel.hide()


func _make_label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	return l


func _make_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(250, 70)
	b.add_theme_font_size_override("font_size", 26)
	b.pressed.connect(cb)
	return b


# ---------------------------------------------------------------------------
# Entrada táctil / ratón (Godot emula el ratón con el primer toque)
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if busy or chess.game_finished:
		return
	if GameSettings.vs_ai and chess.turn == ai_side:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var tile := _screen_to_tile(event.position)
		if tile != NO_SQ:
			_on_tile_tapped(tile)


## Rayo desde la cámara intersectado con un plano a media altura de las piezas.
func _screen_to_tile(screen_pos: Vector2) -> Vector2i:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var hit = Plane(Vector3.UP, 0.35).intersects_ray(origin, dir)
	if hit == null:
		return NO_SQ
	var x := roundi(hit.x + 3.5)
	var y := roundi(3.5 - hit.z)
	if x < 0 or x > 7 or y < 0 or y > 7:
		return NO_SQ
	return Vector2i(x, y)


func _on_tile_tapped(tile: Vector2i) -> void:
	var piece = chess.get_piece(tile)

	if selected != NO_SQ and tile in legal:
		var from := selected
		var promo: int = PT.QUEEN
		_clear_selection()
		busy = true
		if chess.is_promotion_move(from, tile):
			promo = await _ask_promotion()
		if not chess.make_move(from, tile, promo):
			busy = false
		return

	_clear_selection()
	if piece != null and piece.side == chess.turn:
		_select(tile)


func _select(tile: Vector2i) -> void:
	selected = tile
	legal = chess.get_legal_moves(tile)
	tile_mats[tile].albedo_color = SELECT_COL
	var mover = chess.get_piece(tile)
	for m in legal:
		var is_capture: bool = chess.get_piece(m) != null \
				or (mover.type == PT.PAWN and m.x != tile.x)
		_add_marker(m, is_capture)


func _clear_selection() -> void:
	if selected != NO_SQ:
		tile_mats[selected].albedo_color = tile_colors[selected]
	for m in markers:
		m.queue_free()
	markers.clear()
	legal.clear()
	selected = NO_SQ


func _add_marker(tile: Vector2i, capture: bool) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	var r := 0.48 if capture else 0.17
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = 0.03
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.25, 0.25, 0.65) if capture else Color(0.3, 0.85, 1.0, 0.85)
	mi.material_override = mat
	mi.position = tile_to_world(tile) + Vector3(0, 0.03, 0)
	add_child(mi)
	markers.append(mi)


func _ask_promotion() -> int:
	promo_panel.show()
	var chosen: int = await promotion_chosen
	promo_panel.hide()
	return chosen


# ---------------------------------------------------------------------------
# Reacción a la lógica (señales de ChessBoard) + animaciones
# ---------------------------------------------------------------------------

func _on_piece_moved(_from: Vector2i, to: Vector2i, info: Dictionary) -> void:
	status_label.text = ""
	var node: Node3D = info.piece.node

	# Pieza capturada: se encoge y desaparece
	if info.captured != null and info.captured.node != null:
		var cnode: Node3D = info.captured.node
		var ct := create_tween()
		ct.tween_interval(0.25)
		ct.tween_property(cnode, "scale", Vector3.ZERO, 0.25)
		ct.tween_callback(cnode.queue_free)

	# Enroque: la torre también se mueve
	if info.castle:
		var rook_piece = chess.get_piece(info.rook_to)
		if rook_piece != null and rook_piece.node != null:
			_hop(rook_piece.node, tile_to_world(info.rook_to), 0.3)

	await _hop(node, tile_to_world(to), 0.6)

	# Promoción: se cambia el modelo por el de la nueva pieza
	if info.promotion != PT.EMPTY:
		var new_node := PieceFactory.build(info.piece.type, info.piece.side)
		new_node.position = tile_to_world(to)
		pieces_root.add_child(new_node)
		node.queue_free()
		chess.attach_node(to, new_node)

	_refresh_turn_label()
	busy = false
	_maybe_ai_move()


func _hop(node: Node3D, dest: Vector3, height: float) -> void:
	var start := node.position
	var tw := create_tween()
	tw.tween_method(func(t: float):
		node.position = start.lerp(dest, t) + Vector3(0, sin(t * PI) * height, 0),
		0.0, 1.0, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await tw.finished


func _on_check(side: int) -> void:
	status_label.text = "¡Jaque a las %s!" % ("blancas" if side == Side.WHITE else "negras")


func _on_game_over(reason: String, winner: int) -> void:
	match reason:
		"checkmate":
			if GameSettings.vs_ai:
				status_label.text = "Jaque mate. Ganó la IA." if winner == ai_side else "¡Jaque mate! ¡Ganaste!"
			else:
				status_label.text = "¡Jaque mate! Ganan las %s." % ("blancas" if winner == Side.WHITE else "negras")
		"stalemate":
			status_label.text = "Tablas por ahogado."
		"insufficient_material":
			status_label.text = "Tablas: material insuficiente."
		"fifty_move_rule":
			status_label.text = "Tablas: regla de los 50 movimientos."
		_:
			status_label.text = "Fin de la partida."


func _refresh_turn_label() -> void:
	if chess.game_finished:
		turn_label.text = "Fin de la partida"
	elif GameSettings.vs_ai:
		turn_label.text = "Turno de la IA" if chess.turn == ai_side else "Tu turno"
	else:
		turn_label.text = "Turno: " + ("Blancas" if chess.turn == Side.WHITE else "Negras")


# ---------------------------------------------------------------------------
# Botones
# ---------------------------------------------------------------------------

func _on_restart_pressed() -> void:
	if busy:
		return
	_clear_selection()
	for c in pieces_root.get_children():
		c.queue_free()
	chess.reset()
	_spawn_pieces()
	status_label.text = ""
	_refresh_turn_label()
	_maybe_ai_move()


func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file("res://Intro.tscn")


# ---------------------------------------------------------------------------
# IA: piensa en un hilo aparte sobre una copia del tablero
# ---------------------------------------------------------------------------

func _maybe_ai_move() -> void:
	if not GameSettings.vs_ai or chess.game_finished or ai_thread != null:
		return
	if chess.turn == ai_side:
		_start_ai()


func _start_ai() -> void:
	busy = true
	status_label.text = "La IA está pensando..."
	ai_engine = ChessAI.new()
	var cfg: Dictionary = AI_LEVELS[clampi(GameSettings.difficulty, 0, AI_LEVELS.size() - 1)]
	ai_thread = Thread.new()
	ai_thread.start(_ai_worker.bind(chess.clone(), ai_engine, cfg))


func _ai_worker(snapshot: ChessBoard, engine: ChessAI, cfg: Dictionary) -> void:
	var mv := engine.best_move(snapshot, cfg.depth, cfg.time, cfg.random)
	snapshot.free()
	_on_ai_done.call_deferred(mv)


func _on_ai_done(mv: Dictionary) -> void:
	ai_thread.wait_to_finish()
	ai_thread = null
	status_label.text = ""
	if mv.is_empty() or chess.game_finished:
		busy = false
		return
	if not chess.make_move(mv.from, mv.to, PT.QUEEN):
		busy = false


func _exit_tree() -> void:
	if ai_thread != null:
		ai_engine.cancel = true
		ai_thread.wait_to_finish()
		ai_thread = null
