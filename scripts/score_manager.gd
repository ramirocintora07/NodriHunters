extends Node
## ScoreManager — autoload (singleton) de NodriHunters.
##
## Qué hace:
##   * Lleva el puntaje de la partida actual.
##   * Guarda un Top 10 local en el dispositivo (funciona sin internet).
##   * Si configurás `api_url`, envía cada puntaje a tu servidor y descarga el ranking online.
##     Si el envío falla (sin internet), el puntaje queda en cola y se reintenta solo.
##
## CONTRATO CON TU SERVIDOR (lo que el juego espera):
##
##   POST {api_url}/scores
##        Body JSON: {"name": "ANA", "score": 1200, "device_id": "a1b2...", "played_at": "2026-10-20T18:00:00"}
##        Respuesta: cualquier 2xx = guardado OK.
##
##   GET  {api_url}/scores?limit=10
##        Respuesta JSON: [{"name": "ANA", "score": 1200}, ...]   (ya ordenado de mayor a menor)
##        (también se acepta {"scores": [ ... ]})
##
## IMPORTANTE: el juego NUNCA debe hablar directo con la base de datos ni llevar sus credenciales.
## Poné una pequeña API en el medio (ver explicación en el chat).

signal score_changed(new_score: int)
signal run_finished(final_score: int, is_new_best: bool)
signal leaderboard_updated(entries: Array, ok: bool)
signal upload_state_changed(state: String)   # "sending" | "ok" | "error"

const SAVE_FILE := "user://nodrihunters_scores.json"
const MAX_LOCAL := 10
const MAX_NAME_LEN := 12
const DEFAULT_NAME := "JUGADOR"
const RETRY_SECONDS := 30.0

## URL base de tu API, SIN barra final. Ej: "https://mi-servidor.com/api"
## Vacío = modo solo-local (no se hace ninguna conexión).
var api_url: String = ""
## Clave simple para que tu API distinga tu juego de tráfico random (se envía en X-API-Key).
## Ojo: al ir dentro del juego, NO es secreta de verdad. Sirve para filtrar, no para blindar.
var api_key: String = ""

var score := 0
var player_name := DEFAULT_NAME
var device_id := ""
var local_scores: Array = []   # [{name, score, date}] ordenado de mayor a menor
var pending: Array = []        # puntajes todavía no enviados al servidor

var _run_active := false
var _sending := false
var _retry_scheduled := false
var _http_submit: HTTPRequest
var _http_fetch: HTTPRequest


func _ready() -> void:
	_http_submit = HTTPRequest.new()
	_http_submit.timeout = 10.0
	add_child(_http_submit)
	_http_submit.request_completed.connect(_on_submit_done)

	_http_fetch = HTTPRequest.new()
	_http_fetch.timeout = 10.0
	add_child(_http_fetch)
	_http_fetch.request_completed.connect(_on_fetch_done)

	_load()
	_flush_pending()


# ------------------------------------------------------------------ API para el juego

func is_online_enabled() -> bool:
	return api_url != ""


## Llamala al empezar una partida (el menú ya lo hace al tocar INICIAR JUEGO).
func start_run() -> void:
	score = 0
	_run_active = true
	score_changed.emit(score)


## Sumá puntos cuando pase algo: ScoreManager.add_points(100)
func add_points(amount: int) -> void:
	_run_active = true
	score = maxi(0, score + amount)
	score_changed.emit(score)


## Llamala cuando el jugador muere / termina la partida.
## Guarda el puntaje en el Top local y lo manda al servidor (si está configurado).
func finish_run() -> void:
	if not _run_active:
		return
	_run_active = false
	if score <= 0:
		run_finished.emit(score, false)
		return

	var entry := {
		"name": player_name,
		"score": score,
		"date": Time.get_datetime_string_from_system(true),
	}
	var is_best := local_scores.is_empty() or score > int(local_scores[0]["score"])

	local_scores.append(entry)
	local_scores.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]))
	if local_scores.size() > MAX_LOCAL:
		local_scores.resize(MAX_LOCAL)

	if is_online_enabled():
		pending.append(entry)
	_save()
	run_finished.emit(score, is_best)
	_flush_pending()


func get_best() -> int:
	if local_scores.is_empty():
		return 0
	return int(local_scores[0]["score"])


func set_player_name(new_name: String) -> void:
	var clean := new_name.strip_edges().replace("\n", "").replace("\t", "")
	clean = clean.substr(0, MAX_NAME_LEN).strip_edges()
	player_name = clean if clean != "" else DEFAULT_NAME
	_save()


## Pide el ranking al servidor. El resultado llega por la señal leaderboard_updated.
func fetch_leaderboard(limit: int = 10) -> void:
	if not is_online_enabled():
		leaderboard_updated.emit([], false)
		return
	_http_fetch.cancel_request()
	var err := _http_fetch.request(
		"%s/scores?limit=%d" % [api_url, limit], _headers(false), HTTPClient.METHOD_GET)
	if err != OK:
		leaderboard_updated.emit([], false)


# ------------------------------------------------------------------ envío al servidor

func _headers(with_json: bool) -> PackedStringArray:
	var h := PackedStringArray()
	if with_json:
		h.append("Content-Type: application/json")
	if api_key != "":
		h.append("X-API-Key: " + api_key)
	return h


func _flush_pending() -> void:
	if _sending or pending.is_empty() or not is_online_enabled():
		return
	_sending = true
	upload_state_changed.emit("sending")
	var e: Dictionary = pending[0]
	var body := JSON.stringify({
		"name": e["name"],
		"score": int(e["score"]),
		"device_id": device_id,
		"played_at": e["date"],
	})
	var err := _http_submit.request(
		api_url + "/scores", _headers(true), HTTPClient.METHOD_POST, body)
	if err != OK:
		_sending = false
		upload_state_changed.emit("error")
		_schedule_retry()


func _on_submit_done(result: int, code: int, _headers_in: PackedStringArray, _body: PackedByteArray) -> void:
	_sending = false
	if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300:
		pending.pop_front()
		_save()
		upload_state_changed.emit("ok")
		_flush_pending()
		return
	# 4xx (salvo timeout/rate-limit) = el servidor rechazó ese puntaje: lo descartamos
	# para que no trabe la cola para siempre.
	if result == HTTPRequest.RESULT_SUCCESS and code >= 400 and code < 500 and code != 408 and code != 429:
		pending.pop_front()
		_save()
		push_warning("ScoreManager: el servidor rechazó un puntaje (HTTP %d)." % code)
		_flush_pending()
		return
	upload_state_changed.emit("error")
	_schedule_retry()


func _schedule_retry() -> void:
	if _retry_scheduled:
		return
	_retry_scheduled = true
	await get_tree().create_timer(RETRY_SECONDS).timeout
	_retry_scheduled = false
	_flush_pending()


func _on_fetch_done(result: int, code: int, _headers_in: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code < 200 or code >= 300:
		leaderboard_updated.emit([], false)
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if typeof(data) == TYPE_DICTIONARY and data.has("scores"):
		data = data["scores"]
	if typeof(data) != TYPE_ARRAY:
		leaderboard_updated.emit([], false)
		return
	var entries: Array = []
	for e in data:
		if typeof(e) == TYPE_DICTIONARY:
			entries.append({"name": str(e.get("name", "???")), "score": int(e.get("score", 0))})
	leaderboard_updated.emit(entries, true)


# ------------------------------------------------------------------ guardado local

func _save() -> void:
	var f := FileAccess.open(SAVE_FILE, FileAccess.WRITE)
	if f == null:
		push_warning("ScoreManager: no se pudo guardar los puntajes.")
		return
	f.store_string(JSON.stringify({
		"device_id": device_id,
		"player_name": player_name,
		"scores": local_scores,
		"pending": pending,
	}))


func _load() -> void:
	if FileAccess.file_exists(SAVE_FILE):
		var f := FileAccess.open(SAVE_FILE, FileAccess.READ)
		if f != null:
			var data = JSON.parse_string(f.get_as_text())
			if typeof(data) == TYPE_DICTIONARY:
				device_id = str(data.get("device_id", ""))
				player_name = str(data.get("player_name", DEFAULT_NAME))
				local_scores = _clean_list(data.get("scores", []))
				pending = _clean_list(data.get("pending", []))
	if device_id == "":
		device_id = Crypto.new().generate_random_bytes(8).hex_encode()
		_save()


func _clean_list(raw) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for e in raw:
		if typeof(e) == TYPE_DICTIONARY and e.has("score"):
			out.append({
				"name": str(e.get("name", DEFAULT_NAME)),
				"score": int(e["score"]),
				"date": str(e.get("date", "")),
			})
	return out
