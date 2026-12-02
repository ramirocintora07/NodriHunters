extends Area2D

var speed: float = 1000.0
var direccion: Vector2 = Vector2.DOWN
@export var velocidad: float = 400.0

func _ready() -> void:
	add_to_group("disparos_enemigos")
func _physics_process(delta: float) -> void:
	# Mueve el láser en la dirección que le hayan asignado
	position += direccion * velocidad * delta

func _on_visible_on_screen_notifier_2d_screen_exited() -> void:
	# Limpieza de memoria cuando el láser enemigo sale de la pantalla
	queue_free()

func _on_area_entered(area: Area2D) -> void:
	# Si choca contra la hitbox del jugador, destruimos el láser enemigo
	if area.is_in_group("NaveJugador") or area.get_parent().is_in_group("jugador"):
		# (Aquí más adelante le restaremos vida a la nave del jugador)
		queue_free()



func _on_body_entered(body: Node2D) -> void:
	if body.has_method("recibir_daño_jugador"):
		body.recibir_daño_jugador()
		queue_free() # El láser enemigo se destruye al chocar
