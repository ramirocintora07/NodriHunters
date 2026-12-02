extends Area2D

var speed: float = 1200.0
var dano: int = 1            # daño que le hace al jefe (el disparo cargado lo sube)
var perfora := false         # si es true, atraviesa a los enemigos comunes


func _physics_process(delta: float) -> void:
	# Antes: position.y -= speed * delta
	# Ahora avanza hacia "arriba" respecto de su propia rotación.
	# Con rotación 0 es exactamente igual que antes.
	position += Vector2.UP.rotated(rotation) * speed * delta


func _on_visible_on_screen_notifier_2d_screen_exited() -> void:
	queue_free()


func _on_area_entered(area: Area2D) -> void:
	if area.has_method("recibir_dano_jefe"):
		area.recibir_dano_jefe(dano)
		queue_free()                     # ni el disparo cargado atraviesa al jefe
	elif area.has_method("recibir_dano_enemigo"):
		area.recibir_dano_enemigo()
		if not perfora:
			queue_free()
