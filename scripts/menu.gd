extends Control
## Menú principal de NodriHunters.
## Maneja: animaciones, parallax del fondo, nombre del jugador y panel de puntajes.

const GAME_SCENE := "res://NodriHunters.tscn"
const TILE_HEIGHT := 512.0   # alto de las texturas de estrellas (para el scroll infinito)

const COLOR_GOLD := Color(1.0, 0.84, 0.3)
const COLOR_SILVER := Color(0.82, 0.88, 0.95)
const COLOR_BRONZE := Color(0.92, 0.6, 0.35)
const COLOR_NORMAL := Color(0.85, 0.93, 1.0)

@onready var stars_far: Control = $StarsFar
@onready var stars_near: Control = $StarsNear
@onready var emblem: Control = %Emblem
@onready var main_menu: Control = %MainMenu
@onready var name_edit: LineEdit = %NameEdit
@onready var play_button: Button = %PlayButton
@onready var scores_button: Button = %ScoresButton
@onready var quit_button: Button = %QuitButton
@onready var best_label: Label = %BestLabel
@onready var overlay: Control = %Overlay
@onready var local_tab: Button = %LocalTab
@onready var online_tab: Button = %OnlineTab
@onready var status_label: Label = %StatusLabel
@onready var rows: VBoxContainer = %Rows
@onready var back_button: Button = %BackButton

var _time := 0.0
var _tab := "local"
var _starting := false


func _ready() -> void:
	play_button.pressed.connect(_on_play_pressed)
	scores_button.pressed.connect(_open_scores)
	quit_button.pressed.connect(_on_quit_pressed)
	back_button.pressed.connect(_close_scores)
	local_tab.pressed.connect(_show_local)
	online_tab.pressed.connect(_show_online)
	name_edit.text_submitted.connect(_on_name_submitted)
	name_edit.focus_exited.connect(_commit_name)
	ScoreManager.leaderboard_updated.connect(_on_leaderboard_updated)

	name_edit.max_length = ScoreManager.MAX_NAME_LEN
	name_edit.text = ScoreManager.player_name
	online_tab.disabled = not ScoreManager.is_online_enabled()
	if online_tab.disabled:
		online_tab.tooltip_text = "El ranking online todavía no está configurado"
	_refresh_best()

	var buttons: Array[Button] = [play_button, scores_button, quit_button, back_button]
	for b in buttons:
		b.mouse_entered.connect(_hover.bind(b, true))
		b.mouse_exited.connect(_hover.bind(b, false))
		b.focus_entered.connect(_hover.bind(b, true))
		b.focus_exited.connect(_hover.bind(b, false))

	_intro()
	await get_tree().process_frame
	play_button.grab_focus()


func _process(delta: float) -> void:
	_time += delta
	_scroll(stars_far, 10.0 * delta)
	_scroll(stars_near, 26.0 * delta)
	# El emblema "respira" y se balancea apenas.
	emblem.pivot_offset = emblem.size / 2.0
	emblem.rotation = sin(_time * 0.7) * 0.06
	var s := 1.0 + sin(_time * 1.6) * 0.025
	emblem.scale = Vector2(s, s)


func _unhandled_input(event: InputEvent) -> void:
	if overlay.visible and event.is_action_pressed("ui_cancel"):
		_close_scores()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- animaciones

func _scroll(layer: Control, amount: float) -> void:
	layer.position.y += amount
	if layer.position.y >= 0.0:
		layer.position.y -= TILE_HEIGHT


func _intro() -> void:
	main_menu.modulate.a = 0.0
	var t := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(main_menu, "modulate:a", 1.0, 0.8)
	var delay := 0.35
	for b in [play_button, scores_button, quit_button]:
		b.modulate.a = 0.0
		t.tween_property(b, "modulate:a", 1.0, 0.5).set_delay(delay)
		delay += 0.12


func _hover(b: Button, on: bool) -> void:
	b.pivot_offset = b.size / 2.0
	var t := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(b, "scale", Vector2.ONE * (1.06 if on else 1.0), 0.15)


# ---------------------------------------------------------------- botones

func _on_play_pressed() -> void:
	if _starting:
		return
	_starting = true
	_commit_name()
	ScoreManager.start_run()
	var t := create_tween()
	t.tween_property(self, "modulate", Color(0, 0, 0, 1), 0.35)
	await t.finished
	get_tree().change_scene_to_file("res://escenas/animacion entrada.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_name_submitted(_text: String) -> void:
	_commit_name()
	name_edit.release_focus()


func _commit_name() -> void:
	ScoreManager.set_player_name(name_edit.text)
	name_edit.text = ScoreManager.player_name


func _refresh_best() -> void:
	best_label.text = "MEJOR PUNTAJE: %d" % ScoreManager.get_best()


# ---------------------------------------------------------------- puntajes

func _open_scores() -> void:
	_commit_name()
	main_menu.process_mode = Node.PROCESS_MODE_DISABLED
	overlay.modulate.a = 0.0
	overlay.show()
	create_tween().tween_property(overlay, "modulate:a", 1.0, 0.2)
	local_tab.button_pressed = true
	_show_local()
	back_button.grab_focus()


func _close_scores() -> void:
	overlay.hide()
	main_menu.process_mode = Node.PROCESS_MODE_INHERIT
	_refresh_best()
	scores_button.grab_focus()


func _show_local() -> void:
	_tab = "local"
	if ScoreManager.local_scores.is_empty():
		status_label.text = "Todavía no jugaste. ¡A cazar!"
	else:
		status_label.text = "Tus mejores partidas en este dispositivo"
	_fill_rows(ScoreManager.local_scores)


func _show_online() -> void:
	_tab = "online"
	status_label.text = "Cargando..."
	_fill_rows([])
	ScoreManager.fetch_leaderboard()


func _on_leaderboard_updated(entries: Array, ok: bool) -> void:
	if _tab != "online" or not overlay.visible:
		return
	if not ok:
		status_label.text = "No se pudo conectar con el servidor"
		_fill_rows([])
		return
	status_label.text = "Ranking mundial" if not entries.is_empty() else "Todavía no hay puntajes"
	_fill_rows(entries)


func _fill_rows(entries: Array) -> void:
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	for i in mini(entries.size(), 10):
		rows.add_child(_make_row(i + 1, entries[i]))


func _make_row(rank: int, entry: Dictionary) -> Control:
	var color := COLOR_NORMAL
	match rank:
		1: color = COLOR_GOLD
		2: color = COLOR_SILVER
		3: color = COLOR_BRONZE

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)

	var rank_label := _cell("%d." % rank, color, HORIZONTAL_ALIGNMENT_RIGHT)
	rank_label.custom_minimum_size.x = 60
	var name_label := _cell(str(entry.get("name", "???")), color, HORIZONTAL_ALIGNMENT_LEFT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var score_label := _cell(str(int(entry.get("score", 0))), color, HORIZONTAL_ALIGNMENT_RIGHT)
	score_label.custom_minimum_size.x = 160

	row.add_child(rank_label)
	row.add_child(name_label)
	row.add_child(score_label)
	return row


func _cell(text: String, color: Color, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", 24)
	return l
