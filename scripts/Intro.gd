extends Node2D

const GAME_SCENE := "res://escenas/NodriHunters.tscn"  # pegá acá la ruta real (clic derecho → Copiar ruta)
const DURACION := 5.0                            # segundos que dura la intro

@onready var nave: Node2D = $nave


func _ready() -> void:
	# La nave arranca abajo y sube despacio hasta su lugar de juego (510, 920)
	nave.position = Vector2(510, 1150)
	create_tween().tween_property(nave, "position:y", 920.0, DURACION).set_trans(Tween.TRANS_SINE)
	await get_tree().create_timer(DURACION).timeout
	_empezar()


func _unhandled_input(event: InputEvent) -> void:
	# Con cualquier tecla o clic se saltea la intro
	if event.is_pressed():
		_empezar()


func _empezar() -> void:
	get_tree().change_scene_to_file(GAME_SCENE)
