class_name FishingGame
extends RefCounted
## FishingGame — logica del minigioco di pesca (nessun nodo, nessun autoload).
##
## Il giocatore usa un solo comando, "premuto / non premuto", passato a ogni frame:
##   var game := FishingGame.new(FishData.load_all())
##   func _process(delta: float) -> void:
##       game.update(delta, touch_pressed)
##
## Fasi di un lancio (enum State):
##   IDLE      in attesa: premere inizia a caricare il lancio
##   CHARGING  tenendo premuto la potenza sale e scende tra 0 e 1; rilasciando si lancia.
##             Più il lancio è lungo, più pesci (anche rari) si possono trovare.
##   WAITING   il galleggiante è in acqua; toccare adesso fa scappare il pesce
##   BITE      il pesce abbocca: bisogna toccare entro [member bite_time_left] secondi
##   REELING   recupero con la barra: tenere premuto alza la zona, lasciare la fa scendere.
##             La cattura ([member progress]) sale quando il pesce è dentro la zona e
##             scende quando è fuori: a 1 il pesce è preso, a 0 scappa.
##   CAUGHT / ESCAPED  fine del lancio (segnale finished); restart() prepara il lancio successivo
##
## Le posizioni sulla barra vanno da 0 (in basso) a 1 (in alto).
## Il pesce viene scelto al momento del lancio ma resta segreto finché non abbocca.


signal state_changed(new_state: State, old_state: State)
## Il pesce ha abboccato ed è iniziato il recupero.
signal fish_hooked(fish: FishData)
## Fine del lancio. [param result]: vedi [member last_result].
signal finished(result: Dictionary)

enum State { IDLE, CHARGING, WAITING, BITE, REELING, CAUGHT, ESCAPED }

## Motivi della fine di un lancio (campo "reason" del risultato).
const REASON_CAUGHT: String = "caught"
## Il giocatore ha toccato prima che il pesce abboccasse.
const REASON_EARLY: String = "early"
## Il pesce ha abboccato ma il giocatore non ha toccato in tempo.
const REASON_MISSED_BITE: String = "missed_bite"
## Durante il recupero la cattura è scesa a zero.
const REASON_ESCAPED: String = "escaped"

## Taratura. "EASY" vale per difficoltà 1, "HARD" per difficoltà 5; in mezzo si interpola.
## Potenza del lancio guadagnata (o persa, al ritorno) al secondo mentre si tiene premuto.
const CAST_SPEED: float = 1.25
## Attesa prima che il pesce abbocchi, in secondi.
const MIN_WAIT: float = 1.5
const MAX_WAIT: float = 4.0
## Secondi per ferrare dopo che il pesce ha abboccato.
const BITE_WINDOW_EASY: float = 0.9
const BITE_WINDOW_HARD: float = 0.55
## Altezza della zona (frazione della barra).
const ZONE_SIZE_EASY: float = 0.32
const ZONE_SIZE_HARD: float = 0.2
## Accelerazione della zona tenendo premuto e caduta quando si lascia (barre al secondo²).
const ZONE_LIFT: float = 3.2
const ZONE_GRAVITY: float = 2.6
const ZONE_MAX_SPEED: float = 1.4
## Quanta velocità resta alla zona quando rimbalza sul fondo.
const ZONE_BOUNCE: float = 0.35
## Velocità del pesce sulla barra (barre al secondo).
const FISH_SPEED_EASY: float = 0.25
const FISH_SPEED_HARD: float = 0.6
## Ogni quanti secondi il pesce cambia meta (intervallo casuale tra min e max).
const RETARGET_EASY: Vector2 = Vector2(1.0, 2.2)
const RETARGET_HARD: Vector2 = Vector2(0.4, 1.1)
## Il pesce non va mai proprio sul bordo della barra.
const FISH_MARGIN: float = 0.05
## Cattura iniziale e velocità con cui sale (pesce nella zona) o scende (fuori), al secondo.
const START_PROGRESS: float = 0.3
const CATCH_RATE: float = 0.32
const LOSE_RATE_EASY: float = 0.25
const LOSE_RATE_HARD: float = 0.3
## Passo massimo della simulazione del recupero: un frame lento non fa "saltare" il pesce.
const MAX_REEL_STEP: float = 1.0 / 60.0

var state: State = State.IDLE
## Potenza del lancio mentre si carica (0..1).
var cast_power: float = 0.0
## Lunghezza dell'ultimo lancio (0..1).
var cast_distance: float = 0.0
## Secondi rimasti per ferrare (fase BITE).
var bite_time_left: float = 0.0
## Pesce all'amo (null prima che abbocchi).
var hooked_fish: FishData = null
## Barra del recupero: base della zona, sua altezza e velocità; posizione del pesce.
var zone_position: float = 0.0
var zone_size: float = ZONE_SIZE_EASY
var zone_velocity: float = 0.0
var fish_position: float = 0.5
## Cattura (0..1) e durata del recupero in secondi.
var progress: float = START_PROGRESS
var reel_time: float = 0.0
## Risultato dell'ultimo lancio ({} finché non finisce):
## {caught, reason, fish_id, fish_name, cast_distance, reel_time}
var last_result: Dictionary = {}

var _pool: Array[FishData] = []
var _rng: RandomNumberGenerator
var _was_pressed: bool = false
var _charge_time: float = 0.0
var _wait_time_left: float = 0.0
## Pesce scelto al lancio, ancora segreto.
var _pending_fish: FishData = null
var _fish_target: float = 0.5
var _fish_speed: float = FISH_SPEED_EASY
var _retarget_left: float = 0.0
var _lose_rate: float = LOSE_RATE_EASY


## [param fish_pool]: pesci che possono abboccare. Vuoto = un pesce generico (con un avviso).
## [param rng]: generatore casuale; passarne uno con un seme fisso rende la partita ripetibile.
func _init(fish_pool: Array[FishData] = [], rng: RandomNumberGenerator = null) -> void:
	_pool = fish_pool.duplicate()
	if _pool.is_empty():
		push_warning("FishingGame: nessun pesce disponibile, uso un pesce generico.")
		_pool.append(FishData.placeholder())
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	_rng = rng


## Copia dei pesci che possono abboccare.
func get_pool() -> Array[FishData]:
	return _pool.duplicate()


## true se il lancio è finito (pesce preso o scappato).
func is_finished() -> bool:
	return state == State.CAUGHT or state == State.ESCAPED


## true se il pesce è dentro la zona (fase REELING).
func is_fish_in_zone() -> bool:
	return fish_position >= zone_position and fish_position <= zone_position + zone_size


## Avanza di [param delta] secondi. [param pressed]: il giocatore sta toccando lo schermo.
## Nelle fasi CAUGHT ed ESCAPED non fa nulla: si riparte con restart().
func update(delta: float, pressed: bool) -> void:
	var just_pressed: bool = pressed and not _was_pressed
	_was_pressed = pressed
	delta = maxf(delta, 0.0)
	match state:
		State.IDLE:
			if just_pressed:
				_charge_time = 0.0
				cast_power = 0.0
				_set_state(State.CHARGING)
		State.CHARGING:
			if pressed:
				_charge_time += delta
				cast_power = pingpong(_charge_time * CAST_SPEED, 1.0)
			else:
				_cast()
		State.WAITING:
			if just_pressed:
				_finish(false, REASON_EARLY)
			else:
				_wait_time_left -= delta
				if _wait_time_left <= 0.0:
					bite_time_left = lerpf(BITE_WINDOW_EASY, BITE_WINDOW_HARD, _pending_fish.difficulty_ratio())
					_set_state(State.BITE)
		State.BITE:
			if just_pressed:
				_hook()
			else:
				bite_time_left -= delta
				if bite_time_left <= 0.0:
					bite_time_left = 0.0
					_finish(false, REASON_MISSED_BITE)
		State.REELING:
			var remaining: float = delta
			while remaining > 0.0 and state == State.REELING:
				var step: float = minf(remaining, MAX_REEL_STEP)
				_update_reel(step, pressed)
				remaining -= step


## Prepara un nuovo lancio (da qualsiasi fase). Un dito già appoggiato non
## fa partire la carica: bisogna sollevarlo e premere di nuovo.
func restart() -> void:
	cast_power = 0.0
	cast_distance = 0.0
	bite_time_left = 0.0
	hooked_fish = null
	_pending_fish = null
	progress = START_PROGRESS
	reel_time = 0.0
	last_result = {}
	_was_pressed = true
	_set_state(State.IDLE)


## Sceglie a caso il pesce per un lancio lungo [param distance] (0..1): tra quelli con
## min_cast raggiunto, con probabilità proporzionale a weight. Se il lancio è troppo
## corto per tutti, sceglie tra i pesci più vicini.
func choose_fish(distance: float) -> FishData:
	var eligible: Array[FishData] = []
	for fish: FishData in _pool:
		if fish.min_cast <= distance + 0.0001:
			eligible.append(fish)
	if eligible.is_empty():
		var nearest: float = INF
		for fish: FishData in _pool:
			nearest = minf(nearest, fish.min_cast)
		for fish: FishData in _pool:
			if is_equal_approx(fish.min_cast, nearest):
				eligible.append(fish)
	var total: int = 0
	for fish: FishData in eligible:
		total += fish.weight
	var roll: int = _rng.randi_range(1, total)
	for fish: FishData in eligible:
		roll -= fish.weight
		if roll <= 0:
			return fish
	return eligible.back()


func _cast() -> void:
	cast_distance = cast_power
	_pending_fish = choose_fish(cast_distance)
	_wait_time_left = _rng.randf_range(MIN_WAIT, MAX_WAIT)
	_set_state(State.WAITING)


func _hook() -> void:
	hooked_fish = _pending_fish
	var ratio: float = hooked_fish.difficulty_ratio()
	zone_size = lerpf(ZONE_SIZE_EASY, ZONE_SIZE_HARD, ratio)
	_lose_rate = lerpf(LOSE_RATE_EASY, LOSE_RATE_HARD, ratio)
	fish_position = _rng.randf_range(0.3, 0.7)
	# La zona parte attorno al pesce: il recupero inizia in una situazione giusta.
	zone_position = clampf(fish_position - zone_size / 2.0, 0.0, 1.0 - zone_size)
	zone_velocity = 0.0
	progress = START_PROGRESS
	reel_time = 0.0
	_retarget()
	_set_state(State.REELING)
	fish_hooked.emit(hooked_fish)


func _update_reel(delta: float, pressed: bool) -> void:
	reel_time += delta

	# Zona: sale tenendo premuto, cade lasciando, rimbalza un poco sul fondo.
	var acceleration: float = ZONE_LIFT if pressed else -ZONE_GRAVITY
	zone_velocity = clampf(zone_velocity + acceleration * delta, -ZONE_MAX_SPEED, ZONE_MAX_SPEED)
	zone_position += zone_velocity * delta
	var top: float = 1.0 - zone_size
	if zone_position <= 0.0:
		zone_position = 0.0
		if zone_velocity < 0.0:
			zone_velocity = -zone_velocity * ZONE_BOUNCE
	elif zone_position >= top:
		zone_position = top
		if zone_velocity > 0.0:
			zone_velocity = 0.0

	# Pesce: va verso una meta casuale e ogni tanto la cambia.
	_retarget_left -= delta
	if _retarget_left <= 0.0 or is_equal_approx(fish_position, _fish_target):
		_retarget()
	fish_position = move_toward(fish_position, _fish_target, _fish_speed * delta)

	# Cattura.
	if is_fish_in_zone():
		progress += CATCH_RATE * delta
	else:
		progress -= _lose_rate * delta
	progress = clampf(progress, 0.0, 1.0)
	if progress >= 1.0:
		_finish(true, REASON_CAUGHT)
	elif progress <= 0.0:
		_finish(false, REASON_ESCAPED)


## Nuova meta e nuova velocità del pesce; i pesci difficili cambiano idea più spesso.
func _retarget() -> void:
	var ratio: float = hooked_fish.difficulty_ratio() if hooked_fish != null else 0.0
	_fish_target = _rng.randf_range(FISH_MARGIN, 1.0 - FISH_MARGIN)
	_fish_speed = lerpf(FISH_SPEED_EASY, FISH_SPEED_HARD, ratio) * _rng.randf_range(0.6, 1.4)
	var interval: Vector2 = RETARGET_EASY.lerp(RETARGET_HARD, ratio)
	_retarget_left = _rng.randf_range(interval.x, interval.y)


func _finish(caught: bool, reason: String) -> void:
	# Se il giocatore ha toccato troppo presto il pesce non si è ancora fatto vedere.
	var fish: FishData = null if reason == REASON_EARLY else _pending_fish
	last_result = {
		"caught": caught,
		"reason": reason,
		"fish_id": fish.id if fish != null else "",
		"fish_name": fish.display_name if fish != null else "",
		"cast_distance": cast_distance,
		"reel_time": reel_time,
	}
	_set_state(State.CAUGHT if caught else State.ESCAPED)
	finished.emit(last_result.duplicate())


func _set_state(new_state: State) -> void:
	if new_state == state:
		return
	var old_state: State = state
	state = new_state
	state_changed.emit(new_state, old_state)
