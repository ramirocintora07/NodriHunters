extends Node
#cuando el jugador llegue al umbral, spawneara el boss final
@onready var boss_spawn = $boss_spawn
@onready var tema_fase2 = $tema_fase2
@export var umbral: int = 3000
@export var escena_jefe: PackedScene
@export_file("*.tscn") var escena_menu: String = "res://escenas/menu.tscn"
@export var tema: Theme                                        # opcional: arrastrá menu_theme.tres
@export var nombre_jefe: String = "DEVORANODRIES"
@export var posicion_inicial: Vector2 = Vector2(510, -300)    # arriba, fuera de pantalla
@export var posicion_pelea: Vector2 = Vector2(510, 250)       # donde se queda peleando
@export var posicion_jugador: Vector2 = Vector2(510, 920)     # donde se acomoda la nave en la cinemática
@export var factor_velocidad: float = 3.5                      # cuántas veces más rápido va el fondo

var _activado := false
var _jugador = null
var _jefe = null
var _fondos: Array = []        # cada elemento: {"nodo", "prop", "original"}

# Interfaz (se arma por código en _construir_ui)
var _raiz: Control
var _destello: ColorRect
var _aviso_caja: VBoxContainer
var _aviso_titulo: Label
var _aviso_sub: Label
var _nombre: Label
var _barra: ProgressBar
var _tween_aviso: Tween


func _ready() -> void:
	_construir_ui()
	ScoreManager.score_changed.connect(_on_score_changed)


func _on_score_changed(puntaje: int) -> void:
	# El "seguro": sin esto se repetiría con 3100, 3200, 3300...
	if _activado or puntaje < umbral:
		return
	_activado = true
	_iniciar_evento()


# ------------------------------------------------------------------ secuencia principal

func _iniciar_evento() -> void:
	boss_spawn.play()
	if escena_jefe == null:
		push_warning("EventoJefe: falta asignar 'Escena Jefe' en el Inspector.")
		return

	_jugador = get_tree().get_first_node_in_group("jugador")
	_detener_enemigos()
	_bloquear_jugador(true)
	_buscar_fondos()

	# Una "línea de tiempo": cada paso empieza cuando termina el anterior.
	var s := create_tween()
	s.tween_callback(_alarma.bind(4))
	s.tween_callback(_mostrar_aviso.bind("¡ADVERTENCIA!", "Una presencia enorme se acerca...", Color(1.0, 0.3, 0.3), 3.0))
	s.tween_callback(_acelerar_fondos.bind(factor_velocidad, 2.0))
	s.tween_interval(3.4)
	s.tween_callback(_entrar_jefe)


func _entrar_jefe() -> void:
	_jefe = escena_jefe.instantiate()
	get_tree().current_scene.add_child(_jefe)
	_jefe.global_position = posicion_inicial

	_jefe.vida_cambiada.connect(_on_jefe_vida_cambiada)
	_jefe.fase_cambiada.connect(_on_fase_cambiada)
	_jefe.especial_resuelto.connect(_on_especial_resuelto)
	_jefe.derrotado.connect(_on_jefe_derrotado)

	# La barra de vida se "llena" mientras el jefe baja.
	_nombre.show()
	_barra.show()
	_barra.max_value = _jefe.vida_maxima
	_barra.value = 0.0
	create_tween().tween_property(_barra, "value", float(_jefe.vida_maxima), 4.0)

	var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(_jefe, "global_position", posicion_pelea, 5.0)
	t.tween_callback(_comenzar_pelea)


func _comenzar_pelea() -> void:
	_flash(Color.WHITE, 0.7)
	_acelerar_fondos(1.0, 2.5)                  # el fondo vuelve a su velocidad normal
	_bloquear_jugador(false)

	if is_instance_valid(_jugador):
		_jugador.dar_escudo(2)
	_mostrar_aviso("¡ESCUDO ACTIVADO!", "Absorbe 2 impactos. Mantené Z para cargar un disparo.", Color(0.4, 0.95, 1.0), 3.5)
	_jefe.activar()


# ------------------------------------------------------------------ reacciones durante la pelea

func _on_jefe_vida_cambiada(actual: int, maxima: int) -> void:
	_barra.max_value = maxima
	create_tween().tween_property(_barra, "value", float(actual), 0.15)


func _on_fase_cambiada(fase: int) -> void:
	if not is_instance_valid(_jugador):
		return
	_flash(Color(1.0, 0.3, 0.3), 0.5)
	match fase:
		2:
			tema_fase2.play()
			_jugador.habilitar_dash()
			_jugador.dar_escudo(1)
			_mostrar_aviso("¡FASE 2!", "DASH desbloqueado: Shift + una dirección", Color(1.0, 0.85, 0.3), 3.5)
		3:
			_jugador.habilitar_disparo_multiple()
			_jugador.dar_escudo(1)
			_mostrar_aviso("¡FASE FINAL!", "DISPARO MÚLTIPLE desbloqueado", Color(1.0, 0.4, 0.4), 3.5)


func _on_especial_resuelto(exito: bool) -> void:
	if exito:
		_mostrar_aviso("¡CONTRAATAQUE!", "El jefe quedó aturdido: recibe el doble de daño", Color(0.4, 0.95, 1.0), 2.5)
	else:
		_mostrar_aviso("¡NO LLEGASTE!", "Esquivá la onda expansiva", Color(1.0, 0.4, 0.4), 2.0)


func _on_jefe_derrotado() -> void:
	_barra.hide()
	_nombre.hide()
	if is_instance_valid(_jugador):
		_jugador.invulnerable = true             # para que no te maten después de ganar
	_flash(Color.WHITE, 0.9)
	_mostrar_aviso("¡VICTORIA!", "Derrotaste al jefe final", Color(1.0, 0.84, 0.3), 4.5)
	ScoreManager.finish_run()                    # guarda el puntaje en el Top
	get_tree().create_timer(5.0).timeout.connect(_volver_al_menu)


func _volver_al_menu() -> void:
	Transicion.cambiar_escena(escena_menu)


# ------------------------------------------------------------------ control de la escena

func _detener_enemigos() -> void:
	var escena := get_tree().current_scene

	# Frena el spawner: el Timer de tu escena principal.
	var timer := escena.get_node_or_null("Timer") as Timer
	if timer != null:
		timer.stop()
	if "activo" in escena:
		escena.activo = false

	# Borra enemigos y disparos enemigos que ya estén en pantalla.
	for nodo in escena.get_children():
		if nodo.has_method("recibir_dano_enemigo") or "direccion" in nodo:
			nodo.queue_free()


func _bloquear_jugador(bloquear: bool) -> void:
	if not is_instance_valid(_jugador):
		return
	_jugador.controles_activos = not bloquear
	_jugador.invulnerable = bloquear
	if bloquear:
		create_tween().tween_property(_jugador, "global_position", posicion_jugador, 1.0).set_trans(Tween.TRANS_SINE)


# Busca los nodos de fondo que se mueven y recuerda su velocidad original.
func _buscar_fondos() -> void:
	_fondos.clear()
	for n in get_tree().current_scene.find_children("*", "", true, false):
		if n is Parallax2D:
			_fondos.append({"nodo": n, "prop": "autoscroll", "original": n.autoscroll})
		elif n is ParallaxBackground or n is ParallaxLayer:
			var prop := _propiedad_velocidad(n)
			if prop != "":
				_fondos.append({"nodo": n, "prop": prop, "original": n.get(prop)})
	if _fondos.is_empty():
		push_warning("EventoJefe: no encontré fondos para acelerar.")


# Mira las variables del script del nodo y devuelve la que se llama "velocidad...".
func _propiedad_velocidad(nodo: Node) -> String:
	if nodo.get_script() == null:
		return ""
	for p in nodo.get_property_list():
		var es_variable_de_script: bool = (p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0
		if es_variable_de_script and p["type"] == TYPE_FLOAT and String(p["name"]).begins_with("velocidad"):
			return p["name"]
	return ""


func _acelerar_fondos(factor: float, duracion: float) -> void:
	for f in _fondos:
		if not is_instance_valid(f["nodo"]):
			continue
		create_tween().tween_property(f["nodo"], NodePath(f["prop"]), f["original"] * factor, duracion)


# ------------------------------------------------------------------ avisos y efectos

func _mostrar_aviso(titulo: String, sub: String, color: Color, duracion: float) -> void:
	_aviso_titulo.text = titulo
	_aviso_titulo.add_theme_color_override("font_color", color)
	_aviso_sub.text = sub
	_aviso_caja.modulate.a = 0.0
	_aviso_caja.show()
	if _tween_aviso:
		_tween_aviso.kill()
	_tween_aviso = create_tween()
	_tween_aviso.tween_property(_aviso_caja, "modulate:a", 1.0, 0.25)
	_tween_aviso.tween_interval(maxf(0.0, duracion - 0.6))
	_tween_aviso.tween_property(_aviso_caja, "modulate:a", 0.0, 0.35)
	_tween_aviso.tween_callback(_aviso_caja.hide)


func _alarma(veces: int) -> void:
	_destello.color = Color(1.0, 0.1, 0.1)
	var t := create_tween().set_loops(veces)
	t.tween_property(_destello, "modulate:a", 0.35, 0.35)
	t.tween_property(_destello, "modulate:a", 0.0, 0.35)


func _flash(color: Color, alpha: float) -> void:
	_destello.color = color
	_destello.modulate.a = alpha
	create_tween().tween_property(_destello, "modulate:a", 0.0, 0.6)


# ------------------------------------------------------------------ interfaz armada por código

func _construir_ui() -> void:
	var capa := CanvasLayer.new()
	capa.layer = 30
	add_child(capa)

	_raiz = Control.new()
	_raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz.theme = tema
	capa.add_child(_raiz)
	_raiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_destello = ColorRect.new()
	_destello.color = Color.WHITE
	_destello.modulate.a = 0.0
	_destello.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz.add_child(_destello)
	_destello.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Cartel central (título + subtítulo)
	var centro := CenterContainer.new()
	centro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz.add_child(centro)
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_aviso_caja = VBoxContainer.new()
	_aviso_caja.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aviso_caja.hide()
	centro.add_child(_aviso_caja)
	_aviso_titulo = _crear_label(64, Color.WHITE)
	_aviso_sub = _crear_label(26, Color(0.85, 0.93, 1.0))
	_aviso_caja.add_child(_aviso_titulo)
	_aviso_caja.add_child(_aviso_sub)

	# Nombre y barra de vida del jefe (arriba, debajo del HUD)
	_nombre = _crear_label(24, Color(1.0, 0.6, 0.65))
	_nombre.text = nombre_jefe
	_nombre.custom_minimum_size = Vector2(560, 0)
	_raiz.add_child(_nombre)
	_centrar_arriba(_nombre, 560.0, 36.0, 30.0)
	_nombre.hide()

	_barra = ProgressBar.new()
	_barra.custom_minimum_size = Vector2(560, 24)
	_barra.show_percentage = false
	var fondo := StyleBoxFlat.new()
	fondo.bg_color = Color(0.03, 0.04, 0.1, 0.85)
	fondo.set_corner_radius_all(8)
	fondo.set_border_width_all(2)
	fondo.border_color = Color(1.0, 0.4, 0.5, 0.8)
	var relleno := StyleBoxFlat.new()
	relleno.bg_color = Color(1.0, 0.25, 0.4)
	relleno.set_corner_radius_all(8)
	_barra.add_theme_stylebox_override("background", fondo)
	_barra.add_theme_stylebox_override("fill", relleno)
	_raiz.add_child(_barra)
	_centrar_arriba(_barra, 560.0, 74.0, 24.0)
	_barra.hide()


func _crear_label(tamano: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", tamano)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.08))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
# Centra un control horizontalmente y lo pega arriba, indicando las posiciones a mano:
# ancho, distancia desde el borde superior (y) y alto.
func _centrar_arriba(c: Control, ancho: float, y: float, alto: float) -> void:
	c.anchor_left = 0.5
	c.anchor_right = 0.5
	c.anchor_top = 0.0
	c.anchor_bottom = 0.0
	c.offset_left = -ancho / 2.0
	c.offset_right = ancho / 2.0
	c.offset_top = y
	c.offset_bottom = y + alto
