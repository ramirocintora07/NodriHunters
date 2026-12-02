extends Control

const GAME_SCENE := "res://PANTALLA.tscn" # Ruta a tu escena de juego principal
const MENU_SCENE := "res://menu.tscn"     # Ruta a tu menú principal

@onready var replay_button: Button = %PlayButton  # Reemplaza por el nombre real de tu botón de reiniciar
@onready var quit_button: Button = %QuitButton    # Reemplaza por el nombre real de tu botón de salir

func _ready() -> void:
	if replay_button:
		replay_button.pressed.connect(_on_replay_pressed)
	if quit_button:
		quit_button.pressed.connect(_on_quit_pressed)

func _on_replay_pressed() -> void:
	get_tree().change_scene_to_file("res://escenas/animacion entrada.tscn")

func _on_quit_pressed() -> void:
	get_tree().change_scene_to_file(MENU_SCENE)
