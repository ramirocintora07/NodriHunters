extends CharacterBody2D

@onready var sound_game_over = $"../game_over"
@onready var sound_game_over2 = $"../game_over2"
@onready var sound_laser = $"../Laser_Jugador"
signal vida_cambiada(actual: int, maxima: int)
signal murio

var vida_maxima = 20
var vida_actual = vida_maxima


var speed = 430.0

# ---------- Estado que maneja el evento del jefe ----------
var controles_activos := true      # false durante las cinemáticas
var invulnerable := false          # true durante las cinemáticas

# ---------- Habilidades (algunas se desbloquean durante la pelea) ----------
var carga_habilitada := true
var dash_habilitado := false
var disparo_multiple := false
var escudo_golpes := 0

# ---------- Disparo cargado ----------
const CARGA_MINIMA := 0.35         # segundos manteniendo Z antes de empezar a cargar
const CARGA_MAXIMA := 1.6
var _carga := 0.0
var _cargando := false

# ---------- Dash ----------
const DASH_VELOCIDAD := 1100.0
const DASH_DURACION := 0.18
const DASH_ENFRIAMIENTO := 0.4
var _dash_tiempo := 0.0
var _dash_enfriamiento := 0.0
var _dash_direccion := Vector2.ZERO

var _tween_golpe: Tween

# La escena del láser: dejá la ruta que ya tenías (clic derecho → Copiar ruta).
var laser_escena = preload("res://escenas/disparo enterprise.tscn")

@onready var canon_izq = $"cañon izquierdo"
@onready var canon_der = $"cañon derecho"

var _escudo_visual: EscudoVisual
var _carga_visual: CargaVisual


func _ready() -> void:
	# Aseguramos que la nave tenga el grupo para que los enemigos la encuentren
	if not is_in_group("jugador"):
		add_to_group("jugador")

	# Posiciona la nave en el centro horizontal (510) y abajo en el mapa (920)
	global_position = Vector2(510.0, 920.0)

	_registrar_acciones()

	_escudo_visual = EscudoVisual.new()
	_escudo_visual.visible = false
	add_child(_escudo_visual)

	_carga_visual = CargaVisual.new()
	_carga_visual.position = Vector2(0, -60)
	add_child(_carga_visual)


# Crea la acción "Dash" (tecla Shift) por código, así no hace falta tocar el Mapa de Entrada.
func _registrar_acciones() -> void:
	if not InputMap.has_action("Dash"):
		InputMap.add_action("Dash")
		var tecla := InputEventKey.new()
		tecla.physical_keycode = KEY_SHIFT
		InputMap.action_add_event("Dash", tecla)


func _physics_process(delta: float) -> void:
	_dash_enfriamiento = maxf(0.0, _dash_enfriamiento - delta)

	# Durante las cinemáticas la nave no responde a nada.
	if not controles_activos:
		velocity = Vector2.ZERO
		if _dash_tiempo > 0.0:
			_dash_tiempo = 0.0
			_terminar_dash()
		_cancelar_carga()
		return

	# ---------- Movimiento (normal o dash) ----------
	if _dash_tiempo > 0.0:
		_dash_tiempo -= delta
		velocity = _dash_direccion * DASH_VELOCIDAD
		if _dash_tiempo <= 0.0:
			_terminar_dash()
	else:
		var input_dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
		velocity = input_dir * speed
		if dash_habilitado and _dash_enfriamiento <= 0.0 \
				and input_dir != Vector2.ZERO and Input.is_action_just_pressed("Dash"):
			_empezar_dash(input_dir)
	move_and_slide()

	# ---------- Disparo ----------
	_manejar_disparo(delta)


# ------------------------------------------------------------------ dash

func _empezar_dash(direccion: Vector2) -> void:
	_dash_direccion = direccion.normalized()
	_dash_tiempo = DASH_DURACION
	_dash_enfriamiento = DASH_ENFRIAMIENTO
	if _tween_golpe:
		_tween_golpe.kill()
	modulate = Color(0.5, 1.0, 1.0, 0.45)       # "fantasma": es invulnerable mientras dura


func _terminar_dash() -> void:
	modulate = Color.WHITE


# ------------------------------------------------------------------ disparo

func _manejar_disparo(delta: float) -> void:
	# Al apretar Z sale un disparo normal al instante (sin esperar a ver si mantenés).
	if Input.is_action_just_pressed("Disparar"):
		disparar()
		_carga = 0.0
		_cargando = false

	# Si seguís manteniendo Z, se va acumulando carga.
	if carga_habilitada and Input.is_action_pressed("Disparar"):
		_carga = minf(_carga + delta, CARGA_MAXIMA)
		_cargando = _carga >= CARGA_MINIMA

	var nivel := 0.0
	if _cargando:
		nivel = clampf((_carga - CARGA_MINIMA) / (CARGA_MAXIMA - CARGA_MINIMA), 0.0, 1.0)
	_carga_visual.actualizar(nivel, _cargando)

	# Al soltar Z: si había carga, sale el disparo potente.
	if Input.is_action_just_released("Disparar"):
		if _cargando:
			_disparar_cargado(nivel)
		_cancelar_carga()


func _cancelar_carga() -> void:
	_carga = 0.0
	_cargando = false
	_carga_visual.actualizar(0.0, false)


func disparar() -> void:
	sound_laser.play()
	_lanzar_laser(canon_izq.global_position, 0.0, 1)
	_lanzar_laser(canon_der.global_position, 0.0, 1)

	# Disparo múltiple (se desbloquea en la fase final): cuatro láseres en abanico.
	if disparo_multiple:
		var centro: Vector2 = (canon_izq.global_position + canon_der.global_position) / 2.0
		for grados in [-24.0, -12.0, 12.0, 24.0]:
			_lanzar_laser(centro, deg_to_rad(grados), 1)


func _disparar_cargado(nivel: float) -> void:
	var dano := int(lerpf(4.0, 10.0, nivel))
	var escala := lerpf(1.8, 3.2, nivel)
	var centro: Vector2 = (canon_izq.global_position + canon_der.global_position) / 2.0
	_lanzar_laser(centro, 0.0, dano, escala)


func _lanzar_laser(pos: Vector2, angulo: float, dano: int, escala: float = 1.0) -> void:
	var laser = laser_escena.instantiate()
	# Primero se agrega al mundo principal (NO como hijo de la nave) y después se configura.
	get_tree().current_scene.add_child(laser)
	laser.global_position = pos
	laser.rotation = angulo
	laser.dano = dano
	if escala > 1.0:                      # disparo cargado: grande, celeste y atraviesa enemigos
		laser.perfora = true
		laser.scale = Vector2(escala, escala)
		laser.modulate = Color(0.5, 1.0, 1.0)


# ------------------------------------------------------------------ daño y escudo

func recibir_daño_jugador(cantidad: int = 1) -> void:
	if invulnerable or _dash_tiempo > 0.0:
		return

	# El escudo absorbe el golpe completo.
	if escudo_golpes > 0:
		escudo_golpes -= 1
		_escudo_visual.visible = escudo_golpes > 0
		_escudo_visual.modulate = Color(2.5, 2.5, 2.5)
		create_tween().tween_property(_escudo_visual, "modulate", Color.WHITE, 0.25)
		return

	vida_actual = maxi(0, vida_actual - cantidad)
	vida_cambiada.emit(vida_actual, vida_maxima)

	modulate = Color(1.0, 0.4, 0.4)
	_tween_golpe = create_tween()
	_tween_golpe.tween_property(self, "modulate", Color.WHITE, 0.25)

	if vida_actual <= 0:
		sound_game_over.play()
		sound_game_over2.play()
		murio.emit()
		queue_free()


func dar_escudo(golpes: int) -> void:
	escudo_golpes += golpes
	_escudo_visual.visible = true


func habilitar_dash() -> void:
	dash_habilitado = true


func habilitar_disparo_multiple() -> void:
	disparo_multiple = true


# ------------------------------------------------------------------ dibujos hechos por código

class EscudoVisual extends Node2D:
	var radio := 75.0

	func _draw() -> void:
		draw_circle(Vector2.ZERO, radio, Color(0.3, 0.8, 1.0, 0.16))
		draw_arc(Vector2.ZERO, radio, 0.0, TAU, 48, Color(0.5, 0.95, 1.0, 0.95), 4.0)


class CargaVisual extends Node2D:
	var nivel := 0.0
	var activo := false

	func actualizar(nuevo_nivel: float, esta_activo: bool) -> void:
		if is_equal_approx(nivel, nuevo_nivel) and activo == esta_activo:
			return
		nivel = nuevo_nivel
		activo = esta_activo
		queue_redraw()

	func _draw() -> void:
		if not activo:
			return
		var r := lerpf(8.0, 34.0, nivel)
		draw_circle(Vector2.ZERO, r, Color(0.4, 1.0, 1.0, 0.35))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, Color(0.7, 1.0, 1.0, 1.0), 3.0)
