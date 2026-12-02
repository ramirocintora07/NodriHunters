extends CanvasLayer

@export_file("*.tscn") var escena_menu: String = "res://escenas/menu.tscn"

@onready var barra: TextureProgressBar = %Barra
@onready var puntaje: Label = %Puntaje
@onready var fin: Label = %Fin


func _ready() -> void:
	print("HUD cargado")
	fin.hide()
	ScoreManager.score_changed.connect(_on_score_changed)
	_on_score_changed(ScoreManager.score)

	# Esperamos un frame: así la nave ya corrió su _ready() y está en el grupo "jugador".
	await get_tree().process_frame
	var nave = get_tree().get_first_node_in_group("jugador")
	if nave == null:
		return
	nave.vida_cambiada.connect(_on_vida_cambiada)
	nave.murio.connect(_on_murio)
	_on_vida_cambiada(nave.vida_actual, nave.vida_maxima)


func _on_score_changed(valor: int) -> void:
	puntaje.text = "%06d" % valor     # seis dígitos con ceros: 000450


func _on_vida_cambiada(actual: int, maxima: int) -> void:
	barra.max_value = maxima
	barra.value = actual
	var p := float(actual) / float(maxima)
	if p > 0.5:
		barra.tint_progress = Color(0.3, 1.0, 0.5)     # verde
	elif p > 0.25:
		barra.tint_progress = Color(1.0, 0.8, 0.2)     # amarillo
	else:
		barra.tint_progress = Color(1.0, 0.3, 0.3)     # rojo


func _on_murio() -> void:
	ScoreManager.finish_run()       # guarda el puntaje en el Top local
	fin.show()
	get_tree().create_timer(3.0).timeout.connect(_volver_al_menu)


func _volver_al_menu() -> void:
	Transicion.cambiar_escena(escena_menu)
