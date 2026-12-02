class_name ChessBoard
extends Node
## Lógica pura de ajedrez para "Ajedrez Jurásico" (Godot 4.x).
## No depende de nodos 3D: la escena visual escucha las señales y se actualiza.
##
## Convención de coordenadas (Vector2i):
##   x = columna 0..7  (a..h)
##   y = fila    0..7  (y = 0 es la fila 1, lado de las blancas)
## Las blancas avanzan hacia y+1; las negras hacia y-1.

signal piece_moved(from: Vector2i, to: Vector2i, info: Dictionary)
signal check_declared(side: int)
signal game_over(reason: String, winner: int)  # winner: Side.WHITE, Side.BLACK o -1 (tablas)

enum PieceType { EMPTY, PAWN, ROOK, KNIGHT, BISHOP, QUEEN, KING }
# Se llama "Side" y no "Color" para no chocar con la clase integrada Color de Godot.
enum Side { WHITE, BLACK }

const NO_SQUARE := Vector2i(-1, -1)

const KNIGHT_OFFSETS := [
	Vector2i(1, 2), Vector2i(2, 1), Vector2i(2, -1), Vector2i(1, -2),
	Vector2i(-1, -2), Vector2i(-2, -1), Vector2i(-2, 1), Vector2i(-1, 2),
]
const KING_OFFSETS := [
	Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1),
	Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
]
const ROOK_DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const BISHOP_DIRS := [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

const BACK_RANK := [
	PieceType.ROOK, PieceType.KNIGHT, PieceType.BISHOP, PieceType.QUEEN,
	PieceType.KING, PieceType.BISHOP, PieceType.KNIGHT, PieceType.ROOK,
]

## board[y][x] -> null o Dictionary {type, side, moved, node}
var board: Array = []
var turn: int = Side.WHITE
var en_passant_target: Vector2i = NO_SQUARE
var halfmove_clock: int = 0
var game_finished: bool = false
var result_reason: String = ""
var winner: int = -1


func _ready() -> void:
	reset()


# ---------------------------------------------------------------------------
# Inicialización
# ---------------------------------------------------------------------------

func reset() -> void:
	board.clear()
	for y in 8:
		var row: Array = []
		row.resize(8)  # se rellena con null
		board.append(row)

	for x in 8:
		board[0][x] = _make_piece(BACK_RANK[x], Side.WHITE)
		board[1][x] = _make_piece(PieceType.PAWN, Side.WHITE)  # Velociraptors
		board[6][x] = _make_piece(PieceType.PAWN, Side.BLACK)
		board[7][x] = _make_piece(BACK_RANK[x], Side.BLACK)

	turn = Side.WHITE
	en_passant_target = NO_SQUARE
	halfmove_clock = 0
	game_finished = false
	result_reason = ""
	winner = -1


func _make_piece(type: int, side: int) -> Dictionary:
	return {"type": type, "side": side, "moved": false, "node": null}


## Vincula el nodo 3D (modelo del dinosaurio) con la pieza lógica.
func attach_node(pos: Vector2i, node: Node) -> void:
	var p = get_piece(pos)
	if p != null:
		p["node"] = node


# ---------------------------------------------------------------------------
# Utilidades
# ---------------------------------------------------------------------------

func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.x < 8 and p.y >= 0 and p.y < 8


func get_piece(p: Vector2i) -> Variant:
	if not in_bounds(p):
		return null
	return board[p.y][p.x]


func _set_piece(p: Vector2i, piece: Variant) -> void:
	board[p.y][p.x] = piece


func opposite(side: int) -> int:
	return Side.BLACK if side == Side.WHITE else Side.WHITE


func home_row(side: int) -> int:
	return 0 if side == Side.WHITE else 7


func pawn_dir(side: int) -> int:
	return 1 if side == Side.WHITE else -1


func to_algebraic(p: Vector2i) -> String:
	return "%s%d" % [char(97 + p.x), p.y + 1]


## Todas las piezas de un bando: Array de {pos, piece}.
func get_pieces(side: int) -> Array:
	var out: Array = []
	for y in 8:
		for x in 8:
			var p = board[y][x]
			if p != null and p.side == side:
				out.append({"pos": Vector2i(x, y), "piece": p})
	return out


func find_king(side: int) -> Vector2i:
	for y in 8:
		for x in 8:
			var p = board[y][x]
			if p != null and p.type == PieceType.KING and p.side == side:
				return Vector2i(x, y)
	return NO_SQUARE


# ---------------------------------------------------------------------------
# Movimientos pseudo-legales (sin comprobar si dejan al rey en jaque)
# ---------------------------------------------------------------------------

func _pseudo_moves(from: Vector2i) -> Array[Vector2i]:
	var piece = get_piece(from)
	var moves: Array[Vector2i] = []
	if piece == null:
		return moves

	match piece.type:
		PieceType.PAWN:
			moves = _pawn_moves(from)
		PieceType.KNIGHT:  # Triceratops
			moves = _step_moves(from, KNIGHT_OFFSETS)
		PieceType.KING:  # T-Rex
			moves = _step_moves(from, KING_OFFSETS)
		PieceType.BISHOP:  # Pteranodón
			moves = _slide_moves(from, BISHOP_DIRS)
		PieceType.ROOK:  # Anquilosaurio
			moves = _slide_moves(from, ROOK_DIRS)
		PieceType.QUEEN:  # Cuellolargo
			moves = _slide_moves(from, ROOK_DIRS)
			moves.append_array(_slide_moves(from, BISHOP_DIRS))
	return moves


func _pawn_moves(from: Vector2i) -> Array[Vector2i]:
	var piece = get_piece(from)
	var moves: Array[Vector2i] = []
	var dir := pawn_dir(piece.side)
	var start_row := 1 if piece.side == Side.WHITE else 6

	# Avance simple y doble
	var one := from + Vector2i(0, dir)
	if in_bounds(one) and get_piece(one) == null:
		moves.append(one)
		var two := from + Vector2i(0, 2 * dir)
		if from.y == start_row and get_piece(two) == null:
			moves.append(two)

	# Capturas diagonales y al paso
	for dx in [-1, 1]:
		var t := from + Vector2i(dx, dir)
		if not in_bounds(t):
			continue
		var target = get_piece(t)
		if target != null and target.side != piece.side:
			moves.append(t)
		elif target == null and t == en_passant_target:
			moves.append(t)
	return moves


func _step_moves(from: Vector2i, offsets: Array) -> Array[Vector2i]:
	var piece = get_piece(from)
	var moves: Array[Vector2i] = []
	for off in offsets:
		var t: Vector2i = from + off
		if not in_bounds(t):
			continue
		var target = get_piece(t)
		if target == null or target.side != piece.side:
			moves.append(t)
	return moves


func _slide_moves(from: Vector2i, dirs: Array) -> Array[Vector2i]:
	var piece = get_piece(from)
	var moves: Array[Vector2i] = []
	for d in dirs:
		var p: Vector2i = from + d
		while in_bounds(p):
			var target = get_piece(p)
			if target == null:
				moves.append(p)
			else:
				if target.side != piece.side:
					moves.append(p)
				break
			p += d
	return moves


# ---------------------------------------------------------------------------
# Jaque
# ---------------------------------------------------------------------------

## ¿Está la casilla `pos` atacada por alguna pieza del bando `by_side`?
func is_square_attacked(pos: Vector2i, by_side: int) -> bool:
	# Peones: un peón de by_side en (x±1, y - dir) ataca (x, y)
	var dir := pawn_dir(by_side)
	for dx in [-1, 1]:
		var pp = get_piece(pos + Vector2i(dx, -dir))
		if pp != null and pp.side == by_side and pp.type == PieceType.PAWN:
			return true

	# Caballos
	for off in KNIGHT_OFFSETS:
		var kp = get_piece(pos + off)
		if kp != null and kp.side == by_side and kp.type == PieceType.KNIGHT:
			return true

	# Rey
	for off in KING_OFFSETS:
		var kg = get_piece(pos + off)
		if kg != null and kg.side == by_side and kg.type == PieceType.KING:
			return true

	# Torre / Reina en líneas rectas
	for d in ROOK_DIRS:
		if _ray_hits(pos, d, by_side, PieceType.ROOK):
			return true

	# Alfil / Reina en diagonales
	for d in BISHOP_DIRS:
		if _ray_hits(pos, d, by_side, PieceType.BISHOP):
			return true

	return false


func _ray_hits(from: Vector2i, dir: Vector2i, by_side: int, slider: int) -> bool:
	var p := from + dir
	while in_bounds(p):
		var t = get_piece(p)
		if t != null:
			return t.side == by_side and (t.type == slider or t.type == PieceType.QUEEN)
		p += dir
	return false


func is_in_check(side: int) -> bool:
	var king_pos := find_king(side)
	if king_pos == NO_SQUARE:
		return false
	return is_square_attacked(king_pos, opposite(side))


## Simula el movimiento y comprueba que el rey propio no quede en jaque.
func _leaves_king_safe(from: Vector2i, to: Vector2i) -> bool:
	var piece = get_piece(from)
	var captured = get_piece(to)
	var ep_pos := NO_SQUARE
	var ep_piece = null

	if piece.type == PieceType.PAWN and to == en_passant_target \
			and from.x != to.x and captured == null:
		ep_pos = Vector2i(to.x, from.y)
		ep_piece = get_piece(ep_pos)
		_set_piece(ep_pos, null)

	_set_piece(to, piece)
	_set_piece(from, null)

	var safe := not is_in_check(piece.side)

	# Deshacer
	_set_piece(from, piece)
	_set_piece(to, captured)
	if ep_pos != NO_SQUARE:
		_set_piece(ep_pos, ep_piece)
	return safe


# ---------------------------------------------------------------------------
# Movimientos legales
# ---------------------------------------------------------------------------

## Movimientos legales de la pieza en `from` (solo si es el turno de su bando).
func get_legal_moves(from: Vector2i) -> Array[Vector2i]:
	var piece = get_piece(from)
	if piece == null or piece.side != turn:
		var empty: Array[Vector2i] = []
		return empty
	return _compute_legal_moves(from)


func _compute_legal_moves(from: Vector2i) -> Array[Vector2i]:
	var legal: Array[Vector2i] = []
	for to in _pseudo_moves(from):
		if _leaves_king_safe(from, to):
			legal.append(to)
	var piece = get_piece(from)
	if piece.type == PieceType.KING:
		legal.append_array(_castling_moves(from))
	return legal


func _castling_moves(from: Vector2i) -> Array[Vector2i]:
	var moves: Array[Vector2i] = []
	var king = get_piece(from)
	var y := home_row(king.side)
	var enemy := opposite(king.side)

	if king.moved or from != Vector2i(4, y) or is_square_attacked(from, enemy):
		return moves

	# Enroque corto (lado del rey): torre en h, casillas f y g libres y seguras
	if _can_castle(king.side, 7, [5, 6], [5, 6]):
		moves.append(Vector2i(6, y))
	# Enroque largo: torre en a, casillas b, c, d libres; c y d seguras
	if _can_castle(king.side, 0, [1, 2, 3], [3, 2]):
		moves.append(Vector2i(2, y))
	return moves


func _can_castle(side: int, rook_x: int, empty_xs: Array, safe_xs: Array) -> bool:
	var y := home_row(side)
	var rook = get_piece(Vector2i(rook_x, y))
	if rook == null or rook.type != PieceType.ROOK or rook.side != side or rook.moved:
		return false
	for x in empty_xs:
		if get_piece(Vector2i(x, y)) != null:
			return false
	for x in safe_xs:
		if is_square_attacked(Vector2i(x, y), opposite(side)):
			return false
	return true


func has_any_legal_move(side: int) -> bool:
	for entry in get_pieces(side):
		if not _compute_legal_moves(entry.pos).is_empty():
			return true
	return false


# ---------------------------------------------------------------------------
# Ejecutar movimientos
# ---------------------------------------------------------------------------

## ¿Este movimiento corona un peón? Úsalo para mostrar el menú de promoción
## antes de llamar a make_move().
func is_promotion_move(from: Vector2i, to: Vector2i) -> bool:
	var piece = get_piece(from)
	if piece == null or piece.type != PieceType.PAWN:
		return false
	return to.y == home_row(opposite(piece.side))


## Ejecuta el movimiento si es legal. Devuelve true si se realizó.
## `promotion` solo importa cuando un peón llega a la última fila
## (QUEEN, ROOK, BISHOP o KNIGHT; por defecto reina).
func make_move(from: Vector2i, to: Vector2i, promotion: int = PieceType.QUEEN) -> bool:
	if game_finished:
		return false
	if not (to in get_legal_moves(from)):
		return false

	var info := apply_move(from, to, promotion)
	info["check"] = is_in_check(turn)
	piece_moved.emit(from, to, info)
	_update_game_state(info.check)
	return true


## Aplica un movimiento SIN validarlo y SIN emitir señales (lo usa la IA para buscar).
## Devuelve un diccionario con todo lo necesario para deshacerlo con undo_move().
func apply_move(from: Vector2i, to: Vector2i, promotion: int = PieceType.QUEEN) -> Dictionary:
	var piece = get_piece(from)
	var side: int = piece.side
	var was_pawn: bool = piece.type == PieceType.PAWN
	var info := {
		"from": from,
		"to": to,
		"piece": piece,
		"captured": get_piece(to),
		"captured_pos": to,
		"castle": false,
		"rook_from": NO_SQUARE,
		"rook_to": NO_SQUARE,
		"en_passant": false,
		"promotion": PieceType.EMPTY,
		"check": false,
		"prev_type": piece.type,
		"prev_moved": piece.moved,
		"prev_ep": en_passant_target,
		"prev_halfmove": halfmove_clock,
		"prev_turn": turn,
	}

	# Captura al paso
	if was_pawn and to == en_passant_target and from.x != to.x and info.captured == null:
		var ep_pos := Vector2i(to.x, from.y)
		info.en_passant = true
		info.captured = get_piece(ep_pos)
		info.captured_pos = ep_pos
		_set_piece(ep_pos, null)

	# Enroque: el rey se mueve 2 columnas, movemos también la torre
	if piece.type == PieceType.KING and abs(to.x - from.x) == 2:
		var y := from.y
		var rook_from := Vector2i(7 if to.x > from.x else 0, y)
		var rook_to := Vector2i(5 if to.x > from.x else 3, y)
		var rook = get_piece(rook_from)
		_set_piece(rook_to, rook)
		_set_piece(rook_from, null)
		rook.moved = true
		info.castle = true
		info.rook_from = rook_from
		info.rook_to = rook_to

	# Mover la pieza
	_set_piece(to, piece)
	_set_piece(from, null)
	piece.moved = true

	# Promoción
	if was_pawn and to.y == home_row(opposite(side)):
		if not (promotion in [PieceType.QUEEN, PieceType.ROOK, PieceType.BISHOP, PieceType.KNIGHT]):
			promotion = PieceType.QUEEN
		piece.type = promotion
		info.promotion = promotion

	# Casilla de captura al paso para el siguiente turno
	if was_pawn and abs(to.y - from.y) == 2:
		en_passant_target = Vector2i(from.x, from.y + pawn_dir(side))
	else:
		en_passant_target = NO_SQUARE

	# Regla de los 50 movimientos
	if was_pawn or info.captured != null:
		halfmove_clock = 0
	else:
		halfmove_clock += 1

	turn = opposite(side)
	return info


## Deshace un movimiento hecho con apply_move().
func undo_move(info: Dictionary) -> void:
	var piece = info.piece
	piece.type = info.prev_type
	piece.moved = info.prev_moved
	_set_piece(info.from, piece)
	_set_piece(info.to, null)
	if info.captured != null:
		_set_piece(info.captured_pos, info.captured)
	if info.castle:
		var rook = get_piece(info.rook_to)
		_set_piece(info.rook_from, rook)
		_set_piece(info.rook_to, null)
		rook.moved = false
	en_passant_target = info.prev_ep
	halfmove_clock = info.prev_halfmove
	turn = info.prev_turn


## Todos los movimientos legales de un bando: Array de {from, to}.
func get_all_legal_moves(side: int) -> Array:
	var out: Array = []
	for entry in get_pieces(side):
		for to in _compute_legal_moves(entry.pos):
			out.append({"from": entry.pos, "to": to})
	return out


## Copia independiente del estado (sin nodos 3D). Sirve para pensar en otro hilo.
func clone() -> ChessBoard:
	var c := ChessBoard.new()
	c.board = []
	for y in 8:
		var row: Array = []
		for x in 8:
			var p = board[y][x]
			if p == null:
				row.append(null)
			else:
				row.append({"type": p.type, "side": p.side, "moved": p.moved, "node": null})
		c.board.append(row)
	c.turn = turn
	c.en_passant_target = en_passant_target
	c.halfmove_clock = halfmove_clock
	c.game_finished = game_finished
	return c


# ---------------------------------------------------------------------------
# Estado de la partida: jaque mate, ahogado, tablas
# ---------------------------------------------------------------------------

func _update_game_state(in_check: bool) -> void:
	if not has_any_legal_move(turn):
		game_finished = true
		if in_check:
			result_reason = "checkmate"
			winner = opposite(turn)
		else:
			result_reason = "stalemate"
			winner = -1
		game_over.emit(result_reason, winner)
		return

	if is_insufficient_material():
		_finish_draw("insufficient_material")
		return

	if halfmove_clock >= 100:
		_finish_draw("fifty_move_rule")
		return

	if in_check:
		check_declared.emit(turn)


func _finish_draw(reason: String) -> void:
	game_finished = true
	result_reason = reason
	winner = -1
	game_over.emit(reason, -1)


func is_checkmate(side: int) -> bool:
	return is_in_check(side) and not has_any_legal_move(side)


func is_stalemate(side: int) -> bool:
	return not is_in_check(side) and not has_any_legal_move(side)


## Rey vs Rey, Rey + pieza menor vs Rey, o solo alfiles del mismo color.
func is_insufficient_material() -> bool:
	var minors: Array = []
	for y in 8:
		for x in 8:
			var p = board[y][x]
			if p == null or p.type == PieceType.KING:
				continue
			if p.type in [PieceType.PAWN, PieceType.ROOK, PieceType.QUEEN]:
				return false
			minors.append({"type": p.type, "square_color": (x + y) % 2})

	if minors.size() <= 1:
		return true

	for m in minors:
		if m.type != PieceType.BISHOP or m.square_color != minors[0].square_color:
			return false
	return true
