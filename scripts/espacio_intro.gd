extends ParallaxBackground

# Velocidad a la que bajan las estrellas
@export var velocidad_scroll_y: float = 1000.0

func _process(delta: float) -> void:
	# Mueve el fondo hacia abajo constantemente de forma fluida
	scroll_offset.y += velocidad_scroll_y * delta
