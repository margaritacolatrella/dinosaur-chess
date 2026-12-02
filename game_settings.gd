class_name GameSettings
extends RefCounted
## Opciones de la partida (se eligen en la pantalla de introducción).

static var vs_ai: bool = true
static var difficulty: int = 1   # 0 fácil, 1 media, 2 difícil
static var player_side: int = 0  # 0 blancas, 1 negras (solo contra la IA)
