extends Control

@export var primera_escena: PackedScene

func _ready() -> void:
	pass

func _process(delta: float) -> void:
	pass

func _on_button_pressed() -> void:
	get_tree().change_scene_to_file("res://NodriHunters.tscn")

func _on_button_2_pressed() -> void:
	# Para el botón de salir:
	get_tree().quit()
