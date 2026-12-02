extends Node2D

var escena_enemigo: PackedScene = preload("res://escenas/Enemigo.tscn")

# Carriles exactos para resolución 1020x1020
var centros_carriles: Array[float] = [102.0, 306.0, 510.0, 714.0, 918.0]
var bolsa_carriles: Array[float] = []

func _ready() -> void:


	add_to_group("spawner")      # <- línea nueva
	randomize()
	_rellenar_bolsa()

func _rellenar_bolsa() -> void:
	bolsa_carriles = centros_carriles.duplicate()
	bolsa_carriles.shuffle()

func _on_timer_timeout() -> void:
	if bolsa_carriles.is_empty():
		_rellenar_bolsa()
		
	# Saca un carril sin repetir
	var x_base = bolsa_carriles.pop_back()
	
	# Desplazamiento leve (±25px) para que no sea robótico, pero sin salirse del carril
	var x_pos = x_base + randf_range(-25.0, 25.0)
	
	# Y = 60 ubica al enemigo en el margen superior dentro de la pantalla 1020x1020
	var y_pos = 60.0
	
	var enemigo = escena_enemigo.instantiate()
	enemigo.global_position = Vector2(x_pos, y_pos)
	add_child(enemigo)
