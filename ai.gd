class_name ChessAI
extends RefCounted
## Oponente de IA: negamax con poda alfa-beta, profundización iterativa y límite de tiempo.
## Trabaja SIEMPRE sobre una copia del tablero (ChessBoard.clone()), por eso es seguro
## ejecutarlo en un hilo aparte sin congelar la interfaz.

const INF_SCORE := 1000000
const MATE := 100000
# Valor de cada pieza, indexado por ChessBoard.PieceType (EMPTY, PAWN, ROOK, KNIGHT, BISHOP, QUEEN, KING)
const VALUES := [0, 100, 500, 320, 330, 900, 0]

## Ponelo en true desde otro hilo para abortar la búsqueda.
var cancel: bool = false

var _chess: ChessBoard
var _deadline: int = 0
var _timeout: bool = false
var _nodes: int = 0


## Devuelve {from, to} con la mejor jugada, o {} si no hay jugadas.
## randomness: margen en centipeones; elige al azar entre las jugadas dentro de ese margen
## de la mejor (sirve para niveles fáciles y para variar las partidas).
func best_move(chess: ChessBoard, max_depth: int, time_ms: int, randomness: int = 0) -> Dictionary:
	_chess = chess
	_deadline = Time.get_ticks_msec() + time_ms
	_timeout = false
	_nodes = 0

	var root_moves: Array = _ordered_moves(chess.turn)
	if root_moves.is_empty():
		return {}
	var found: Dictionary = root_moves[0]

	for depth in range(1, max_depth + 1):
		var alpha := -INF_SCORE
		var best_idx := 0
		var scores: Array[int] = []
		for i in root_moves.size():
			var m: Dictionary = root_moves[i]
			var rec := _chess.apply_move(m.from, m.to, ChessBoard.PieceType.QUEEN)
			var lo := -INF_SCORE if randomness > 0 else alpha
			var score := -_negamax(depth - 1, -INF_SCORE, -lo, 1)
			_chess.undo_move(rec)
			if _timeout:
				break
			scores.append(score)
			if score > alpha:
				alpha = score
				best_idx = i
		if _timeout:
			break  # iteración incompleta: nos quedamos con la anterior

		var chosen := best_idx
		if randomness > 0:
			var pool: Array[int] = []
			for i in scores.size():
				if scores[i] >= alpha - randomness:
					pool.append(i)
			chosen = pool[randi() % pool.size()]
		found = root_moves[chosen]

		if alpha >= MATE - 100:
			break  # mate forzado encontrado

		# La mejor jugada va primero en la siguiente profundidad (mejor poda)
		var first: Dictionary = root_moves[best_idx]
		root_moves.remove_at(best_idx)
		root_moves.push_front(first)
	return {"from": found.from, "to": found.to}


func _negamax(depth: int, alpha: int, beta: int, ply: int) -> int:
	_nodes += 1
	if cancel or ((_nodes & 255) == 0 and Time.get_ticks_msec() > _deadline):
		_timeout = true
	if _timeout:
		return 0

	var side := _chess.turn
	if depth == 0:
		return _evaluate(side)

	var moves := _ordered_moves(side)
	if moves.is_empty():
		if _chess.is_in_check(side):
			return -(MATE - ply)
		return 0

	for m in moves:
		var rec := _chess.apply_move(m.from, m.to, ChessBoard.PieceType.QUEEN)
		var score := -_negamax(depth - 1, -beta, -alpha, ply + 1)
		_chess.undo_move(rec)
		if _timeout:
			return 0
		if score >= beta:
			return beta
		if score > alpha:
			alpha = score
	return alpha


## Movimientos legales ordenados: capturas valiosas primero (MVV-LVA) y promociones.
func _ordered_moves(side: int) -> Array:
	var moves: Array = _chess.get_all_legal_moves(side)
	for m in moves:
		var piece = _chess.get_piece(m.from)
		var target = _chess.get_piece(m.to)
		var s := 0
		if target != null:
			s = 10 * VALUES[target.type] - VALUES[piece.type]
		elif piece.type == ChessBoard.PieceType.PAWN and m.to.x != m.from.x:
			s = 1000  # captura al paso
		if piece.type == ChessBoard.PieceType.PAWN \
				and m.to.y == _chess.home_row(_chess.opposite(piece.side)):
			s += 800
		m["score"] = s
	moves.sort_custom(func(a, b): return a.score > b.score)
	return moves


## Evaluación estática desde el punto de vista de `side` (material + posición).
func _evaluate(side: int) -> int:
	var score := 0
	for y in 8:
		var row: Array = _chess.board[y]
		for x in 8:
			var p = row[x]
			if p == null:
				continue
			var v: int = VALUES[p.type] + _positional(p.type, p.side, x, y)
			if p.side == side:
				score += v
			else:
				score -= v
	return score


func _positional(type: int, side: int, x: int, y: int) -> int:
	var r := y if side == ChessBoard.Side.WHITE else 7 - y  # filas avanzadas desde su lado
	var cd := maxf(absf(x - 3.5), absf(y - 3.5))
	var center := int((3.5 - cd) * 10.0)  # 0 en el borde .. 30 en el centro
	match type:
		ChessBoard.PieceType.PAWN:
			return r * 8 + (8 if (x == 3 or x == 4) and r >= 2 else 0)
		ChessBoard.PieceType.KNIGHT:
			return center
		ChessBoard.PieceType.BISHOP:
			return int(center * 0.5)
		ChessBoard.PieceType.ROOK:
			return 12 if r == 6 else 0
		ChessBoard.PieceType.QUEEN:
			return int(center * 0.3)
		ChessBoard.PieceType.KING:
			if r == 0 and (x <= 2 or x >= 6):
				return 20  # rey a salvo (enrocado)
			return -r * 6
	return 0
