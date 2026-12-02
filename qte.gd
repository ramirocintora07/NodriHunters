class_name Qte
extends CanvasLayer
## Quick time event reutilizable: hay que apretar una tecla N veces antes de que se acabe el tiempo.
##
## Uso:
##   var qte := Qte.new()
##   add_child(qte)
##   qte.terminado.connect(mi_funcion)          # recibe un bool: true = lo logró
##   qte.iniciar("¡MARTILLEÁ [E]!", KEY_E, 10, 3.0)

signal terminado(exito: bool)

var _tecla: Key = KEY_E
var _objetivo := 10
var _cuenta := 0
var _tiempo := 0.0
var _activo := false

var _titulo: Label
var _contador: Label
var _barra_cuenta: ProgressBar
var _barra_tiempo: ProgressBar


func _ready() -> void:
	layer = 50
	_construir_ui()
	hide()


func iniciar(texto: String, tecla: Key, objetivo: int, segundos: float) -> void:
	_tecla = tecla
	_objetivo = objetivo
	_tiempo = segundos
	_cuenta = 0
	_titulo.text = texto
	_barra_cuenta.max_value = objetivo
	_barra_tiempo.max_value = segundos
	_actualizar_ui()
	show()
	_activo = true


func cancelar() -> void:
	_activo = false
	hide()


func _process(delta: float) -> void:
	if not _activo:
		return
	_tiempo -= delta
	_actualizar_ui()
	if _tiempo <= 0.0:
		_terminar(false)


func _unhandled_input(event: InputEvent) -> void:
	if not _activo:
		return
	var e := event as InputEventKey
	if e == null or not e.pressed or e.echo:
		return
	if e.keycode == _tecla or e.physical_keycode == _tecla:
		_cuenta += 1
		_actualizar_ui()
		if _cuenta >= _objetivo:
			_terminar(true)


func _terminar(exito: bool) -> void:
	_activo = false
	hide()
	terminado.emit(exito)


func _actualizar_ui() -> void:
	_barra_cuenta.value = _cuenta
	_barra_tiempo.value = maxf(0.0, _tiempo)
	_contador.text = "%d / %d" % [_cuenta, _objetivo]


# ------------------------------------------------------------------ interfaz armada por código

func _construir_ui() -> void:
	var raiz := Control.new()
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(raiz)
	raiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var centro := CenterContainer.new()
	centro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(centro)
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 12)
	caja.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centro.add_child(caja)

	# Espaciador: empuja el bloque hacia la parte baja de la pantalla.
	var espacio := Control.new()
	espacio.custom_minimum_size = Vector2(0, 330)
	espacio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caja.add_child(espacio)

	_titulo = _crear_label(52, Color(1.0, 0.9, 0.3))
	caja.add_child(_titulo)

	_barra_cuenta = _crear_barra(Color(0.3, 0.9, 1.0), Vector2(520, 30))
	caja.add_child(_barra_cuenta)

	_contador = _crear_label(28, Color.WHITE)
	caja.add_child(_contador)

	_barra_tiempo = _crear_barra(Color(1.0, 0.45, 0.3), Vector2(520, 12))
	caja.add_child(_barra_tiempo)


func _crear_label(tamano: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", tamano)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.08))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _crear_barra(color: Color, tamano: Vector2) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = tamano
	b.show_percentage = false
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fondo := StyleBoxFlat.new()
	fondo.bg_color = Color(0.03, 0.04, 0.1, 0.85)
	fondo.set_corner_radius_all(8)
	var relleno := StyleBoxFlat.new()
	relleno.bg_color = color
	relleno.set_corner_radius_all(8)
	b.add_theme_stylebox_override("background", fondo)
	b.add_theme_stylebox_override("fill", relleno)
	return b
