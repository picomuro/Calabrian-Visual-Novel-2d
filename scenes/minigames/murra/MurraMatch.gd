class_name MurraMatch
extends RefCounted
## MurraMatch — una sfida di Murra tra giocatore e avversario (logica pura, nessun nodo).
##
## Uso:
##   var match := MurraMatch.new(3, MurraRandomOpponent.new())
##   match.start_hand()                        # l'avversario sceglie in segreto
##   var result := match.play_hand(MurraRules.make_move(3, 7))
##   # oppure, se il giocatore non ha scelto in tempo:
##   result = match.miss_hand()
##   if match.is_finished(): ...
##
## La mossa dell'avversario viene chiesta all'inizio della mano e resta privata:
## si conosce solo nel risultato di play_hand()/miss_hand(), cioè alla rivelazione.
## Le mosse non valide vengono rifiutate: si ottiene {} e [member last_error]
## spiega il motivo.
## Una mano saltata non dà punti a nessuno; dopo [member max_consecutive_misses]
## mani saltate di fila il giocatore perde a tavolino.


const DEFAULT_MAX_CONSECUTIVE_MISSES: int = 3

## Punti necessari per vincere (almeno 1).
var points_to_win: int = MurraRules.DEFAULT_POINTS_TO_WIN
## Mani saltate di fila che fanno perdere a tavolino (0 = mai).
var max_consecutive_misses: int = DEFAULT_MAX_CONSECUTIVE_MISSES
var player_points: int = 0
var opponent_points: int = 0
## Mani saltate di fila dal giocatore (si azzera quando gioca).
var missed_streak: int = 0
## true se il giocatore ha perso a tavolino.
var forfeited: bool = false
## Mani giocate, nell'ordine (vedi play_hand() per il formato).
var history: Array[Dictionary] = []
## Motivo dell'ultimo rifiuto ("" se l'ultima operazione è riuscita).
var last_error: String = ""

var _opponent: MurraOpponent
## Mossa scelta dall'avversario per la mano in corso: non va mai esposta prima della rivelazione.
var _opponent_move: Dictionary = {}
var _hand_open: bool = false


## [param target_points] minore di 1 diventa il valore predefinito (con un avviso).
## Senza [param opponent] si usa la strategia casuale.
func _init(target_points: int = MurraRules.DEFAULT_POINTS_TO_WIN, opponent: MurraOpponent = null,
		max_misses: int = DEFAULT_MAX_CONSECUTIVE_MISSES) -> void:
	if target_points < 1:
		push_warning("MurraMatch: punti per vincere non validi (%d), uso %d." % [
			target_points, MurraRules.DEFAULT_POINTS_TO_WIN])
		target_points = MurraRules.DEFAULT_POINTS_TO_WIN
	points_to_win = target_points
	max_consecutive_misses = maxi(max_misses, 0)
	_opponent = opponent if opponent != null else MurraRandomOpponent.new()


## Cambia strategia. Se una mano è già aperta, il nuovo avversario sceglie subito
## la sua mossa al posto di quella vecchia.
func set_opponent(opponent: MurraOpponent) -> void:
	if opponent == null:
		return
	_opponent = opponent
	if _hand_open:
		_hand_open = false
		_opponent_move = {}
		start_hand()


func is_finished() -> bool:
	return forfeited or player_points >= points_to_win or opponent_points >= points_to_win


## true se la sfida è finita e l'ha vinta il giocatore.
func is_player_winner() -> bool:
	return not forfeited and player_points >= points_to_win


## Apre una nuova mano: l'avversario sceglie la sua mossa senza conoscere quella
## del giocatore. Richiamarla con la mano già aperta non cambia la scelta.
## Ritorna false se la sfida è finita o se l'avversario dà una mossa non valida.
func start_hand() -> bool:
	if is_finished():
		last_error = "la sfida è già finita"
		return false
	if _hand_open:
		last_error = ""
		return true
	var move: Variant = _opponent.choose_move(get_state())
	var error: String = MurraRules.move_error(move)
	if not error.is_empty():
		# È un difetto della strategia, non del giocatore: va segnalato.
		last_error = "mossa dell'avversario non valida: " + error
		push_error("MurraMatch: " + last_error)
		return false
	_opponent_move = MurraRules.make_move(int(move["fingers"]), int(move["guess"]))
	_hand_open = true
	last_error = ""
	return true


## Gioca la mano in corso (aprendola se serve) con la mossa del giocatore.
## Ritorna il resoconto della mano, oppure {} se la mossa è rifiutata:
## {hand, player:{fingers,guess}, opponent:{fingers,guess}, total, outcome,
##  player_missed, player_guessed, opponent_guessed, player_points,
##  opponent_points, missed_streak, forfeited, finished}
func play_hand(player_move: Variant) -> Dictionary:
	if is_finished():
		last_error = "la sfida è già finita"
		return {}
	var error: String = MurraRules.move_error(player_move)
	if not error.is_empty():
		last_error = "mossa del giocatore non valida: " + error
		return {}
	if not _hand_open and not start_hand():
		return {}

	var player: Dictionary = MurraRules.make_move(int(player_move["fingers"]), int(player_move["guess"]))
	var opponent: Dictionary = _take_opponent_move()
	var total: int = MurraRules.real_sum(player, opponent)
	var outcome: MurraRules.Outcome = MurraRules.hand_outcome(player, opponent)
	if outcome == MurraRules.Outcome.PLAYER:
		player_points += 1
	elif outcome == MurraRules.Outcome.OPPONENT:
		opponent_points += 1
	missed_streak = 0
	return _record_hand(player, opponent, total, outcome)


## Il giocatore non ha scelto in tempo: la mano dell'avversario si rivela ma
## nessuno fa punto. Alla [member max_consecutive_misses]-esima mano saltata
## di fila il giocatore perde a tavolino. Nel resoconto "player" è {} e "total" è -1.
func miss_hand() -> Dictionary:
	if is_finished():
		last_error = "la sfida è già finita"
		return {}
	if not _hand_open and not start_hand():
		return {}
	var opponent: Dictionary = _take_opponent_move()
	missed_streak += 1
	if max_consecutive_misses > 0 and missed_streak >= max_consecutive_misses:
		forfeited = true
	return _record_hand({}, opponent, -1, MurraRules.Outcome.MISSED)


## Copia dello stato pubblico della sfida, passata all'avversario: non contiene
## la mossa del giocatore per la mano in corso, e modificarla non cambia la sfida.
func get_state() -> Dictionary:
	return {
		"points_to_win": points_to_win,
		"player_points": player_points,
		"opponent_points": opponent_points,
		"missed_streak": missed_streak,
		"hands_played": history.size(),
		"history": history.duplicate(true),
	}


## Consuma la mossa segreta dell'avversario e chiude la mano.
func _take_opponent_move() -> Dictionary:
	var move: Dictionary = _opponent_move
	_opponent_move = {}
	_hand_open = false
	return move


func _record_hand(player: Dictionary, opponent: Dictionary, total: int, outcome: MurraRules.Outcome) -> Dictionary:
	var record: Dictionary = {
		"hand": history.size() + 1,
		"player": player,
		"opponent": opponent,
		"total": total,
		"outcome": outcome,
		"player_missed": outcome == MurraRules.Outcome.MISSED,
		"player_guessed": not player.is_empty() and player["guess"] == total,
		"opponent_guessed": opponent["guess"] == total,
		"player_points": player_points,
		"opponent_points": opponent_points,
		"missed_streak": missed_streak,
		"forfeited": forfeited,
		"finished": is_finished(),
	}
	history.append(record)
	last_error = ""
	return record.duplicate(true)
