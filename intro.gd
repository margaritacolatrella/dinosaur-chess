extends Control
## Pantalla de presentación: equivalencias dinosaurio ↔ pieza.

const CARDS := [
	{"type": ChessBoard.PieceType.KING, "piece": "Rey", "dino": "Tiranosaurio Rex",
		"move": "1 casilla en cualquier dirección"},
	{"type": ChessBoard.PieceType.QUEEN, "piece": "Reina", "dino": "Cuellolargo",
		"move": "Cualquier número de casillas en línea recta u oblicua"},
	{"type": ChessBoard.PieceType.ROOK, "piece": "Torre", "dino": "Anquilosaurio",
		"move": "Cualquier número de casillas en horizontal o vertical"},
	{"type": ChessBoard.PieceType.BISHOP, "piece": "Alfil", "dino": "Pteranodón",
		"move": "Cualquier número de casillas en diagonal"},
	{"type": ChessBoard.PieceType.KNIGHT, "piece": "Caballo", "dino": "Triceratops",
		"move": "Salto en \"L\" (2 + 1); puede saltar piezas"},
	{"type": ChessBoard.PieceType.PAWN, "piece": "Peón", "dino": "Velociraptor",
		"move": "1 casilla adelante (2 la primera vez); captura en diagonal"},
]

var _spinners: Array[Node3D] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.11, 0.09)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "Ajedrez Jurásico"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", Color(0.95, 0.85, 0.55))
	vbox.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(grid)
	for card in CARDS:
		grid.add_child(_make_card(card))

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 16)
	vbox.add_child(bottom)

	var mode := _make_option(["2 jugadores", "Contra la IA"], 1 if GameSettings.vs_ai else 0)
	var diff := _make_option(["IA fácil", "IA media", "IA difícil"], GameSettings.difficulty)
	var color_opt := _make_option(["Jugás con blancas", "Jugás con negras"], GameSettings.player_side)
	diff.disabled = not GameSettings.vs_ai
	color_opt.disabled = not GameSettings.vs_ai
	mode.item_selected.connect(func(i: int):
		GameSettings.vs_ai = (i == 1)
		diff.disabled = (i == 0)
		color_opt.disabled = (i == 0))
	diff.item_selected.connect(func(i: int): GameSettings.difficulty = i)
	color_opt.item_selected.connect(func(i: int): GameSettings.player_side = i)
	bottom.add_child(mode)
	bottom.add_child(diff)
	bottom.add_child(color_opt)

	var start := Button.new()
	start.text = "¡Comenzar partida!"
	start.custom_minimum_size = Vector2(320, 80)
	start.add_theme_font_size_override("font_size", 30)
	start.pressed.connect(func(): get_tree().change_scene_to_file("res://Main.tscn"))
	bottom.add_child(start)


func _make_option(items: Array, selected: int) -> OptionButton:
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(230, 80)
	ob.add_theme_font_size_override("font_size", 22)
	ob.get_popup().add_theme_font_size_override("font_size", 24)
	for it in items:
		ob.add_item(it)
	ob.select(selected)
	return ob


func _process(delta: float) -> void:
	for s in _spinners:
		s.rotate_y(delta * 0.9)


func _make_card(card: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.22, 0.17)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	panel.add_child(hb)

	# Modelo 3D que rota, dentro de su propio mundo 3D
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = Vector2(150, 170)
	hb.add_child(svc)

	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.size = Vector2i(150, 170)
	svc.add_child(sv)

	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	sv.add_child(we)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -30, 0)
	sv.add_child(light)

	var cam := Camera3D.new()
	cam.fov = 45
	cam.position = Vector3(0, 1.3, 3.0)
	cam.rotation_degrees = Vector3(-12, 0, 0)
	sv.add_child(cam)

	var model := PieceFactory.build(card.type, ChessBoard.Side.WHITE)
	sv.add_child(model)
	_spinners.append(model)

	# Textos
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(vb)

	var name_lbl := Label.new()
	name_lbl.text = "%s = %s" % [card.dino, card.piece]
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.custom_minimum_size = Vector2(200, 0)
	name_lbl.add_theme_font_size_override("font_size", 24)
	name_lbl.add_theme_color_override("font_color", Color(0.95, 0.85, 0.55))
	vb.add_child(name_lbl)

	var desc := Label.new()
	desc.text = card.move
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(200, 0)
	desc.add_theme_font_size_override("font_size", 18)
	vb.add_child(desc)
	return panel
