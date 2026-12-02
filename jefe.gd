extends Area2D
## Jefe final de NodriHunters.
## Funciona como una MÁQUINA DE ESTADOS: en cada momento está en UN solo estado
## (entrando, atacando, QTE, aturdido, muriendo) y solo hace lo que corresponde a ese estado.

signal vida_cambiada(actual: int, maxima: int)
signal fase_cambiada(fase: int)
signal especial_resuelto(exito: bool)
signal derrotado

enum Estado { ENTRANDO, ATACANDO, QTE, ATURDIDO, MURIENDO }

@export var vida_maxima: int = 600
@export var puntos_al_derrotarlo: int = 5000
@export var escena_disparo: PackedScene          # arrastrá acá tu disparo enemigo.tscn
@export var rango_horizontal: float = 220.0      # cuánto se mueve de lado a lado
@export var ancho_lluvia: float = 230.0          # ancho de la "lluvia" de disparos
@export var patron_forzado: String = ""           # SOLO PARA PROBAR: "rafaga", "abanico", "lluvia", "espiral", "anillo", "flor", "muro", "barrido", "columnas" o "tormenta"

var vida: int
var fase := 1
var estado: Estado = Estado.ENTRANDO

var _origen_x := 0.0
var _t_mov := 0.0

var _patron := ""                # "rafaga", "abanico" o "lluvia" ("" = descansando)
var _ultimo_patron := ""
var _t_patron := 0.0             # cuánto le queda al patrón actual
var _t_disparo := 0.0            # cuánto falta para el próximo disparo del patrón
var _pausa := 1.0                # descanso entre patrones
var _patrones_hechos := 0        # cuántos patrones van desde el último ataque especial

var _bolsa: Array = []           # patrones de la fase, mezclados; se sacan de a uno
var _fase_bolsa := 0
var _duracion := 3.0             # duración total del patrón actual
var _angulo := 0.0               # ángulo actual (espiral / flor)
var _giro := 1.0                 # 1 = horario, -1 = antihorario
var _invertido := false          # si la espiral ya cambió de sentido
var _hueco := 0.0                # ángulo (radianes) del hueco del anillo
var _giro_hueco := 1.0           # hacia qué lado se corre el hueco del anillo
var _hueco_x := 510.0            # posición horizontal del hueco del muro
var _ola := 0                    # cuántas veces se ejecutó el patrón actual
var _aviso_sin_disparo := false

var _aturdido := 0.0
var _tween_carga: Tween
var _qte: Qte

@onready var sprite: Node2D = $Sprite2D


func _ready() -> void:
	vida = vida_maxima
	set_deferred("monitorable", false)       # no se le puede pegar mientras está entrando

	_qte = Qte.new()
	add_child(_qte)
	_qte.terminado.connect(_on_qte_terminado)


# El EventoJefe llama a esto cuando el jefe terminó de bajar.
func activar() -> void:
	_origen_x = global_position.x
	estado = Estado.ATACANDO
	_pausa = 1.5
	set_deferred("monitorable", true)


func _physics_process(delta: float) -> void:
	match estado:
		Estado.ATACANDO:
			_mover(delta)
			_actualizar_ataques(delta)
		Estado.ATURDIDO:
			_aturdido -= delta
			if _aturdido <= 0.0:
				_fin_aturdimiento()


func _mover(delta: float) -> void:
	_t_mov += delta
	var velocidad := 0.7 + 0.35 * (fase - 1)          # cada fase se mueve más rápido
	global_position.x = _origen_x + sin(_t_mov * velocidad) * rango_horizontal


# ------------------------------------------------------------------ daño y fases

# Tus láseres normales llaman a este nombre; así el jefe también los entiende.
func recibir_dano_enemigo() -> void:
	recibir_dano_jefe(1)


func recibir_dano_jefe(cantidad: int = 1) -> void:
	if estado == Estado.ENTRANDO or estado == Estado.MURIENDO:
		return
	if estado == Estado.ATURDIDO:
		cantidad *= 2                                  # aturdido = recibe el doble de daño

	vida = maxi(0, vida - cantidad)
	ScoreManager.add_points(cantidad * 5)
	vida_cambiada.emit(vida, vida_maxima)
	_destello()

	if vida <= 0:
		_morir()
		return
	_revisar_fase()


func _revisar_fase() -> void:
	var ratio := float(vida) / float(vida_maxima)
	var nueva := 1
	if ratio <= 0.33:
		nueva = 3
	elif ratio <= 0.66:
		nueva = 2
	if nueva > fase:
		fase = nueva
		# --- AUDIO DE CAMBIO DE FASE (BAM) ---
		var s = AudioStreamPlayer2D.new(); s.stream = load("res://Sonidos/BAM.mp3"); get_tree().current_scene.add_child(s); s.global_position = global_position; s.play()
		# -------------------------------------
		_patron = ""
		_pausa = 2.0                  # respiro para que el jugador alcance a leer el aviso
		fase_cambiada.emit(fase)


func _destello() -> void:
	if estado == Estado.QTE:
		return                        # durante el QTE el sprite ya está titilando
	var base := Color(0.6, 0.9, 1.4) if estado == Estado.ATURDIDO else Color.WHITE
	sprite.modulate = Color(2.5, 2.5, 2.5)
	create_tween().tween_property(sprite, "modulate", base, 0.1)


func _morir() -> void:
	estado = Estado.MURIENDO
	if _tween_carga:
		_tween_carga.kill()
	_qte.cancelar()
	set_deferred("monitorable", false)
	_limpiar_disparos()
	ScoreManager.add_points(puntos_al_derrotarlo)
	derrotado.emit()

	var t := create_tween()
	for i in 6:
		t.tween_property(sprite, "modulate", Color(3.0, 3.0, 3.0), 0.07)
		t.tween_property(sprite, "modulate", Color(1.0, 0.3, 0.2), 0.07)
	t.tween_property(self, "modulate:a", 0.0, 0.8)
	t.tween_callback(queue_free)


func _limpiar_disparos() -> void:
	for nodo in get_parent().get_children():
		if "direccion" in nodo or nodo is Rayo:     # disparos enemigos (tienen "direccion") y rayos
			nodo.queue_free()


# ------------------------------------------------------------------ ataques normales

func _actualizar_ataques(delta: float) -> void:
	# Descansando entre patrones
	if _patron == "":
		_pausa -= delta
		if _pausa <= 0.0:
			_elegir_patron()
		return

	# Ejecutando un patrón
	_t_patron -= delta
	_t_disparo -= delta
	if _t_disparo <= 0.0:
		_t_disparo = _ejecutar_patron()      # devuelve cuánto esperar hasta el próximo disparo
	if _t_patron <= 0.0:
		_patron = ""
		_pausa = maxf(0.35, 1.4 - 0.45 * (fase - 1))      # fase 2: ~1 s, fase 3: ~0.5 s
		_patrones_hechos += 1


func _elegir_patron() -> void:
	# Cada tanto toca el ataque especial con QTE (más seguido en la fase final).
	var cada := 3 if fase < 3 else 2
	if _patrones_hechos >= cada:
		_patrones_hechos = 0
		_iniciar_especial()
		return

	_patron = _siguiente_patron()
	_ultimo_patron = _patron
	_preparar_patron()
	_t_disparo = 0.0


# Qué patrones puede usar el jefe en cada fase.
func _patrones_de_la_fase() -> Array:
	if fase == 1:
		return ["rafaga", "abanico", "lluvia"]
	if fase == 2:
		return ["espiral", "anillo", "flor", "rafaga", "muro", "barrido", "columnas"]
	return ["espiral", "anillo", "flor", "abanico", "muro", "barrido", "columnas", "tormenta"]


# "Bolsa" de patrones: se mezclan una vez y se van sacando de a uno.
# Hasta que no salen todos, ninguno se repite: es aleatorio pero parejo.
func _siguiente_patron() -> String:
	if patron_forzado != "":
		return patron_forzado
	if _bolsa.is_empty() or _fase_bolsa != fase:
		_fase_bolsa = fase
		_bolsa = _patrones_de_la_fase()
		_bolsa.shuffle()
		# pop_back() saca el último: si justo es el que acabamos de usar, invertimos el orden.
		if _bolsa.size() > 1 and _bolsa.back() == _ultimo_patron:
			_bolsa.reverse()
	return str(_bolsa.pop_back())


# Tira los "dados" de cada patrón: sentido, ángulo de arranque y hueco. Lo demás es fijo.
func _preparar_patron() -> void:
	_invertido = false
	_ola = 0
	_giro = 1.0 if randf() < 0.5 else -1.0
	_giro_hueco = 1.0 if randf() < 0.5 else -1.0
	_angulo = randf() * TAU
	_hueco = deg_to_rad(randf_range(50.0, 130.0))      # 90° = hacia abajo
	_hueco_x = _posicion_jugador().x                    # el primer muro tiene el hueco justo donde estás
	match _patron:
		"espiral":
			_duracion = 4.5
		"anillo":
			_duracion = 4.4
		"flor":
			_duracion = 4.0
		"muro":
			_duracion = 4.5
		"barrido":
			_duracion = 4.0
		"columnas":
			_duracion = 4.0
		"tormenta":
			_duracion = 5.0
		_:
			_duracion = 3.0
	_t_patron = _duracion


# Devuelve cuánto hay que esperar hasta el próximo disparo del patrón.
func _ejecutar_patron() -> float:
	var extra := maxi(fase - 2, 0)             # 0 en fase 2, 1 en fase 3
	var origen := _canon("CanonCen")
	var nucleo := global_position + Vector2(0.0, -15.0)    # los patrones circulares salen del núcleo

	match _patron:
		"rafaga":
			# Disparos dirigidos a la nave. Desde la fase 2 disparan también los cañones laterales.
			_disparar(origen, _hacia_jugador(origen), 460.0)
			if fase >= 2:
				var izq := _canon("CanonIzq")
				var der := _canon("CanonDer")
				_disparar(izq, _hacia_jugador(izq), 460.0)
				_disparar(der, _hacia_jugador(der), 460.0)
			return 0.30 - 0.07 * (fase - 1)

		"abanico":
			# Abanico de proyectiles: 9, 12 o 15 según la fase.
			var cantidad := 6 + 3 * fase
			for i in cantidad:
				var t := float(i) / float(cantidad - 1)
				var angulo := deg_to_rad(lerpf(35.0, 145.0, t))     # 90° = hacia abajo
				_disparar(origen, Vector2.from_angle(angulo), 380.0)
			return 1.0 - 0.15 * (fase - 1)

		"lluvia":
			# Disparos rectos desde posiciones al azar a lo ancho del jefe.
			var x := global_position.x + randf_range(-ancho_lluvia, ancho_lluvia)
			_disparar(Vector2(x, global_position.y + 60.0), Vector2.DOWN, 380.0 + 40.0 * fase)
			return 0.14 - 0.02 * (fase - 1)

		"espiral":
			# Brazos que giran sin parar (3 en fase 2, 4 en fase 3).
			_emitir_espiral(nucleo, 3 + extra, 290.0 + 30.0 * extra, 12.0 + 3.0 * extra)
			return 0.09

		"anillo":
			# Anillo completo con UN hueco que se corre en cada anillo, rebotando de un lado al otro.
			# Entre un anillo y el siguiente el hueco se mueve más de lo que caminando alcanzás a seguir.
			var cantidad := 32 + 6 * extra
			var mitad := deg_to_rad(13.0 - 3.0 * extra)       # el hueco es más angosto en la fase 3
			_anillo(nucleo, cantidad, 310.0 + 30.0 * extra, 0.0, _hueco, mitad)
			_mover_hueco()
			return 1.0 - 0.2 * extra

		"flor":
			# Anillos sin hueco, cada uno girado "medio paso" respecto del anterior: quedan entrelazados.
			var cantidad := 16 + 4 * extra
			_anillo(nucleo, cantidad, 290.0, _angulo)
			_angulo += PI / cantidad + _giro * deg_to_rad(4.0)
			return 0.45 - 0.08 * extra

		"muro":
			# Una pared de proyectiles que cae rápido, con un hueco. Cada pared nueva tiene el hueco
			# bastante lejos de la anterior: caminando no llegás, hay que usar el dash.
			var y := global_position.y + 140.0
			var x := 40.0
			while x < 1000.0:
				if absf(x - _hueco_x) > 110.0:
					_disparar(Vector2(x, y), Vector2.DOWN, 520.0 + 40.0 * extra, 1.3)
				x += 80.0
			_hueco_x = _nuevo_hueco_x(_hueco_x, 380.0 + 80.0 * extra)
			return 1.15 - 0.15 * extra

		"barrido":
			# Rayo horizontal que apunta a TU altura. Avisa un instante y después quema.
			# La franja es tan gruesa que caminando no te da el tiempo: hay que atravesarla con el dash.
			var tiempo_aviso := 0.6 - 0.15 * extra
			var altura := _posicion_jugador().y
			_rayo(false, altura, 190.0, tiempo_aviso)
			if extra > 0:
				# Fase final: un segundo rayo que cierra una salida (queda un pasillo en el medio).
				var segunda := altura - 380.0 if altura > 700.0 else altura + 380.0
				_rayo(false, segunda, 150.0, tiempo_aviso)
			return 1.3 - 0.2 * extra

		"columnas":
			# 5 carriles: casi todos queman, y el libre siempre es un vecino del tuyo.
			# Hay que cambiar de carril antes de que se active (un dash llega justo).
			var carriles := [102.0, 306.0, 510.0, 714.0, 918.0]
			var mio := clampi(int(_posicion_jugador().x / 204.0), 0, 4)
			var lado := 1 if randf() < 0.5 else -1
			var vecino := mio + lado
			if vecino < 0 or vecino > 4:
				vecino = mio - lado
			var libres: Array = [vecino]
			if extra == 0:                               # en la fase 2 queda un segundo carril libre
				var otro := randi() % 5
				if not libres.has(otro):
					libres.append(otro)
			for i in carriles.size():
				if not libres.has(i):
					_rayo(true, carriles[i], 200.0, 0.85 - 0.3 * extra)
			return 2.0

		"tormenta":
			# Solo en la fase final: espiral de 3 brazos + un anillo con hueco cada tanto, todo junto.
			_emitir_espiral(nucleo, 3, 300.0, 12.0)
			_ola += 1
			if _ola % 14 == 0:
				_anillo(nucleo, 30, 340.0, 0.0, _hueco, deg_to_rad(11.0))
				_mover_hueco()
			return 0.09
	return 1.0


# Espiral: cada llamada dispara un "brazo" por cada brazos y gira el ángulo un poco.
func _emitir_espiral(origen: Vector2, brazos: int, velocidad: float, paso_grados: float) -> void:
	# En la fase final, a mitad del patrón cambia el sentido: los brazos se "trenzan".
	if fase >= 3 and not _invertido and _t_patron < _duracion / 2.0:
		_giro = -_giro
		_invertido = true
	for brazo in brazos:
		var ang := _angulo + TAU * brazo / brazos
		_disparar(origen, Vector2.from_angle(ang), velocidad, 1.3)
	_angulo += _giro * deg_to_rad(paso_grados)


# Dispara un anillo de proyectiles. Si hueco_mitad > 0, no dispara los que caen dentro del hueco.
func _anillo(origen: Vector2, cantidad: int, velocidad: float, desfase: float = 0.0,
		hueco_centro: float = 0.0, hueco_mitad: float = 0.0) -> void:
	for i in cantidad:
		var ang := TAU * i / cantidad + desfase
		if hueco_mitad > 0.0 and absf(wrapf(ang - hueco_centro, -PI, PI)) < hueco_mitad:
			continue
		_disparar(origen, Vector2.from_angle(ang), velocidad, 1.3)


# El hueco del anillo avanza en cada anillo y rebota al llegar a los costados.
func _mover_hueco() -> void:
	var minimo := deg_to_rad(45.0)
	var maximo := deg_to_rad(135.0)
	_hueco += _giro_hueco * deg_to_rad(28.0)
	if _hueco > maximo or _hueco < minimo:
		_giro_hueco = -_giro_hueco
		_hueco = clampf(_hueco, minimo, maximo)


# Elige dónde va el próximo hueco del muro, al menos "minimo" píxeles lejos del anterior.
func _nuevo_hueco_x(actual: float, minimo: float) -> float:
	for intento in 12:
		var x := randf_range(150.0, 870.0)
		if absf(x - actual) >= minimo:
			return x
	return 150.0 if actual > 510.0 else 870.0


# Crea un rayo. vertical = columna (posicion es la x); si no, franja horizontal (posicion es la y).
func _rayo(vertical: bool, posicion: float, grosor: float, aviso: float) -> void:
	var r := Rayo.new()
	r.vertical = vertical
	r.grosor = grosor
	r.espera = aviso
	r.z_index = 5
	get_parent().add_child(r)
	r.global_position = Vector2(posicion, 0.0) if vertical else Vector2(0.0, posicion)


func _posicion_jugador() -> Vector2:
	var j = get_tree().get_first_node_in_group("jugador")
	if is_instance_valid(j):
		return j.global_position
	return Vector2(510.0, 900.0)


# ------------------------------------------------------------------ ataque especial (QTE)

func _iniciar_especial() -> void:
	estado = Estado.QTE
	_patron = ""
	var objetivo := 8 + 4 * (fase - 1)                  # 8, 12 y 16 pulsaciones según la fase
	_qte.iniciar("ROMPE LA [E]!", KEY_E, objetivo, 3.2)

	# Mientras "carga energía" el jefe titila en rojo.
	_tween_carga = create_tween().set_loops()
	_tween_carga.tween_property(sprite, "modulate", Color(1.8, 0.5, 0.5), 0.18)
	_tween_carga.tween_property(sprite, "modulate", Color.WHITE, 0.18)


func _on_qte_terminado(exito: bool) -> void:
	if estado != Estado.QTE:
		return
	_tween_carga.kill()
	sprite.modulate = Color.WHITE
	especial_resuelto.emit(exito)
	if exito:
		estado = Estado.ATURDIDO                       # premio: queda aturdido y recibe el doble
		_aturdido = 4.0
		sprite.modulate = Color(0.6, 0.9, 1.4)
	else:
		_nova()                                        # castigo: onda expansiva de proyectiles
		estado = Estado.ATACANDO
		_pausa = 2.5


func _fin_aturdimiento() -> void:
	estado = Estado.ATACANDO
	sprite.modulate = Color.WHITE
	_patron = ""
	_pausa = 1.0


func _nova() -> void:
	var origen := global_position + Vector2(0.0, 40.0)
	var cantidad := 24
	for anillo in 2:
		# El segundo anillo queda desfasado para tapar los huecos del primero.
		var desfase := PI / cantidad * anillo
		for i in cantidad:
			var angulo := TAU * i / cantidad + desfase
			_disparar(origen, Vector2.from_angle(angulo), 340.0 + 90.0 * anillo)


# ------------------------------------------------------------------ utilidades

func _canon(nombre: String) -> Vector2:
	var m := get_node_or_null(nombre) as Node2D
	return m.global_position if m else global_position


func _hacia_jugador(desde: Vector2) -> Vector2:
	var j = get_tree().get_first_node_in_group("jugador")
	if not is_instance_valid(j):
		return Vector2.DOWN
	return (j.global_position - desde).normalized()


func _disparar(desde: Vector2, direccion: Vector2, velocidad: float = 420.0, escala: float = 1.6) -> void:
	if escena_disparo == null:
		if not _aviso_sin_disparo:                  # avisa una sola vez en vez de fallar en silencio
			push_warning("Jefe: falta asignar 'Escena Disparo' en el Inspector del nodo raíz.")
			_aviso_sin_disparo = true
		return
	var b = escena_disparo.instantiate()
	get_parent().add_child(b)                   # mismo padre que el jefe, como hacen tus enemigos
	b.global_position = desde
	b.direccion = direccion
	b.velocidad = velocidad
	b.rotation = direccion.angle() + deg_to_rad(90)
	b.scale = Vector2(escala, escala)


# ------------------------------------------------------------------ rayos (se dibujan solos)

class Rayo extends Node2D:
	var vertical := true        # true = columna, false = franja horizontal
	var grosor := 120.0
	var espera := 0.7           # segundos de aviso antes de quemar
	var duracion := 0.35        # segundos que quema
	var _t := 0.0
	var _golpeo := false

	func _process(delta: float) -> void:
		_t += delta
		if _t >= espera and not _golpeo:
			_revisar_golpe()
		if _t >= espera + duracion:
			queue_free()
			return
		queue_redraw()

	func _revisar_golpe() -> void:
		var j = get_tree().get_first_node_in_group("jugador")
		if not is_instance_valid(j):
			return
		# Si estás en pleno dash no cuenta (invulnerable). El rayo sigue activo por si todavía
		# estás adentro cuando el dash termina.
		if j.has_method("es_invulnerable") and j.es_invulnerable():
			return
		var distancia: float
		if vertical:
			distancia = absf(j.global_position.x - global_position.x)
		else:
			distancia = absf(j.global_position.y - global_position.y)
		if distancia < grosor / 2.0 + 20.0:       # 20 = radio aproximado de la nave
			j.recibir_daño_jugador(1)
			_golpeo = true

	func _draw() -> void:
		var tam := get_viewport_rect().size
		var area: Rect2
		if vertical:
			area = Rect2(-grosor / 2.0, 0.0, grosor, tam.y)
		else:
			area = Rect2(0.0, -grosor / 2.0, tam.x, grosor)
		if _t >= espera:
			draw_rect(area.grow(12.0), Color(1.0, 0.25, 0.35, 0.4))      # halo
			draw_rect(area, Color(1.0, 0.95, 0.95, 0.95))                 # el rayo
		else:
			var latido := 0.5 + 0.5 * sin(_t * 28.0)                      # aviso titilante
			draw_rect(area, Color(1.0, 0.2, 0.3, 0.10 + 0.14 * latido))
			draw_rect(area, Color(1.0, 0.35, 0.45, 0.85), false, 3.0)
