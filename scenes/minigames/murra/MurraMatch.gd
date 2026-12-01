class_name MurraMatch
extends RefCounted
## MurraMatch — una sfida di Murra tra giocatore e avversario (logica pura, nessun nodo).
##
## Uso:
##   var match := MurraMatch.new(3, MurraRandomOpponent.new())
##   match.start_hand()                        # l'avversario sceglie in segreto
##   var result := match.play_hand(MurraRules.make_move(3, 7))
##   if match.is_finished(): ...
##
## La mossa dell'avversario viene chiesta all'inizio della mano e resta privata:
## si conosce solo nel risultato di play_hand(), cioè alla rivelazione.
## Le mosse non valide vengono rifiutate: play_hand() restituisce {} e
## [member last_error] spiega il motivo.


## Punti necessari per vincere (almeno 1).
var points_to_win: int = MurraRules.DEFAULT_POINTS_TO_WIN
var player_points: int = 0
var opponent_points: int = 0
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
func _init(target_points: int = MurraRules.DEFAULT_POINTS_TO_WIN, opponent: MurraOpponent = null) -> void:
	if target_points < 1:
		push_warning("MurraMatch: punti per vincere non validi (%d), uso %d." % [
			target_points, MurraRules.DEFAULT_POINTS_TO_WIN])
		target_points = MurraRules.DEFAULT_POINTS_TO_WIN
	points_to_win = target_points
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
	return player_points >= points_to_win or opponent_points >= points_to_win


## true se la sfida è finita e l'ha vinta il giocatore.
func is_player_winner() -> bool:
	return player_points >= points_to_win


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
##  player_guessed, opponent_guessed, player_points, opponent_points, finished}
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
	var opponent: Dictionary = _opponent_move
	_opponent_move = {}
	_hand_open = false

	var total: int = MurraRules.real_sum(player, opponent)
	var outcome: MurraRules.Outcome = MurraRules.hand_outcome(player, opponent)
	if outcome == MurraRules.Outcome.PLAYER:
		player_points += 1
	elif outcome == MurraRules.Outcome.OPPONENT:
		opponent_points += 1

	var record: Dictionary = {
		"hand": history.size() + 1,
		"player": player,
		"opponent": opponent,
		"total": total,
		"outcome": outcome,
		"player_guessed": player["guess"] == total,
		"opponent_guessed": opponent["guess"] == total,
		"player_points": player_points,
		"opponent_points": opponent_points,
		"finished": is_finished(),
	}
	history.append(record)
	last_error = ""
	return record.duplicate(true)


## Copia dello stato pubblico della sfida, passata all'avversario: non contiene
## la mossa del giocatore per la mano in corso, e modificarla non cambia la sfida.
func get_state() -> Dictionary:
	return {
		"points_to_win": points_to_win,
		"player_points": player_points,
		"opponent_points": opponent_points,
		"hands_played": history.size(),
		"history": history.duplicate(true),
	}
