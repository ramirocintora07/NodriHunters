extends CanvasLayer
## Transicion: cambia de escena con un fundido a negro.
## Uso desde cualquier script:  Transicion.cambiar_escena("res://escenas/menu.tscn")

const DURACION := 0.35

var _cortina: ColorRect
var _ocupada := false


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS

	_cortina = ColorRect.new()
	_cortina.color = Color.BLACK
	_cortina.modulate.a = 0.0
	_cortina.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cortina)
	_cortina.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func cambiar_escena(ruta: String) -> void:
	if _ocupada:
		return
	_ocupada = true
	_cortina.mouse_filter = Control.MOUSE_FILTER_STOP

	await _fundido(1.0)

	var error := get_tree().change_scene_to_file(ruta)
	if error != OK:
		push_error("Transicion: no se pudo cargar '%s' (error %d)." % [ruta, error])
	else:
		await get_tree().process_frame
		await get_tree().process_frame

	await _fundido(0.0)
	_cortina.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ocupada = false


func _fundido(alpha_final: float) -> void:
	var tween := create_tween()
	tween.tween_property(_cortina, "modulate:a", alpha_final, DURACION)
	await tween.finished
