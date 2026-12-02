extends Area2D
var escena_disparo: PackedScene = preload("res://escenas/disparo enemigo.tscn")

@onready var punto_disparo: Marker2D = $LaserEnemigo
@export var puntos: int = 100
@export var puntos_rastreador: int = 200
var velocidad_bajada: float = 50.0  # Todos caen a esta velocidad
var velocidad_lateral: float = 50.0  # Velocidad a la que el rojo se desliza de lado
var destruyendose: bool = false

# Variables para el testeo
var es_rastreador: bool = false
var objetivo_jugador: Node2D = null
var temporizador_disparo: float = 0.0

func _ready() -> void:
	add_to_group("enemigos")
	# Buscar al jugador
	objetivo_jugador = get_tree().get_first_node_in_group("jugador")
	
	# 30% de probabilidad de ser rastreador (enemigo rojo)
	if randf() < 0.5:
		es_rastreador = true
		modulate = Color(1.0, 0.5, 0.5)
		
	# Temporizador inicial aleatorio para que no disparen todos a la vez
	temporizador_disparo = randf_range(0.8, 1.0)

func _physics_process(delta: float) -> void:
	if destruyendose:
		return
		
	# 1. TODOS BAJAN EXACTAMENTE IGUAL, lento y recto hacia abajo
	position.y += velocidad_bajada * delta
	
	# 2. Solo los rastreadores se deslizan horizontalmente
	# is_instance_valid evita crasheos si tu nave fue destruida
	if es_rastreador and is_instance_valid(objetivo_jugador):
		var direccion_x = sign(objetivo_jugador.global_position.x - global_position.x)
		position.x += direccion_x * velocidad_lateral * delta
		
	# 3. Temporizador de disparo interno
	temporizador_disparo -= delta
	if temporizador_disparo <= 0.0:
		disparar()
		# Reinicia el temporizador para el siguiente tiro
		temporizador_disparo = randf_range(0.5, 1.0) 

func disparar() -> void:
	if not is_inside_tree() or destruyendose:
		return
		
	# --- AUDIO DE LÁSER ENEMIGO ---
	var audio_laser = AudioStreamPlayer2D.new()
	audio_laser.stream = load("res://Sonidos/laser_enemigo.mp3") # Ajusta la ruta exacta si es necesaria
	get_tree().current_scene.add_child(audio_laser)
	audio_laser.global_position = global_position
	audio_laser.play()
	# -----------------------------
		
	var nuevo_disparo = escena_disparo.instantiate()
	nuevo_disparo.global_position = punto_disparo.global_position
	
	if es_rastreador and is_instance_valid(objetivo_jugador):
		var direccion_hacia_nave = (objetivo_jugador.global_position - punto_disparo.global_position).normalized()
		nuevo_disparo.direccion = direccion_hacia_nave
		nuevo_disparo.rotation = direccion_hacia_nave.angle() + deg_to_rad(90)
	else:
		nuevo_disparo.direccion = Vector2.DOWN
		nuevo_disparo.rotation = 0
		
	get_parent().add_child(nuevo_disparo)

func recibir_dano_enemigo() -> void:
	if destruyendose:
		return
	destruyendose = true
	ScoreManager.add_points(puntos_rastreador if es_rastreador else puntos)
	
	# --- AUDIO DE EXPLOSIÓN DEL ENEMIGO ---
	var audio_bum = AudioStreamPlayer2D.new()
	audio_bum.stream = load("res://Sonidos/enemigo_bum.mp3") # Ajusta la ruta exacta si es necesaria
	get_tree().current_scene.add_child(audio_bum)
	audio_bum.global_position = global_position
	audio_bum.play()
	# --------------------------------------
	
	# Desactiva sus colisiones para que no reciba daño extra ni haga daño
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	
	print("¡Boom! Enemigo destruido.")
	queue_free()
	if destruyendose:
		return
	destruyendose = true
	ScoreManager.add_points(puntos_rastreador if es_rastreador else puntos)
	
	# Desactiva sus colisiones para que no reciba daño extra ni haga daño
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	
	print("¡Boom! Enemigo destruido.")
	queue_free()
