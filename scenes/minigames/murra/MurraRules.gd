class_name MurraRules
extends RefCounted
## MurraRules — regole pure della Murra (solo funzioni statiche, nessun nodo).
##
## Una mossa è un dizionario {"fingers": int, "guess": int}:
## - fingers: dita mostrate, da 1 a 5 (il pugno chiuso non è ammesso);
## - guess: somma dichiarata delle dita di entrambi, da 2 a 10 e coerente con
##   le proprie dita (tra fingers + 1 e fingers + 5).
## Fa un punto solo chi indovina la somma; se la indovinano entrambi o nessuno,
## il punto non va a nessuno.


const MIN_FINGERS: int = 1
const MAX_FINGERS: int = 5
const MIN_GUESS: int = 2
const MAX_GUESS: int = 10
## Punti per vincere se non viene indicato altro (1 = "Murra secca").
const DEFAULT_POINTS_TO_WIN: int = 3

## Esito di una mano.
enum Outcome {
	NOBODY,    ## nessuno ha indovinato: nessun punto
	PLAYER,    ## solo il giocatore ha indovinato: punto al giocatore
	OPPONENT,  ## solo l'avversario ha indovinato: punto all'avversario
	BOTH,      ## hanno indovinato entrambi: nessun punto
	MISSED,    ## il giocatore non ha giocato in tempo: nessun punto
}


## Crea una mossa nel formato usato ovunque.
static func make_move(fingers: int, guess: int) -> Dictionary:
	return {"fingers": fingers, "guess": guess}


## Motivo per cui [param move] non è valida, oppure "" se è valida.
## Accetta solo numeri interi veri: "3", 3.0 o true vengono rifiutati.
static func move_error(move: Variant) -> String:
	if typeof(move) != TYPE_DICTIONARY:
		return "la mossa non è un dizionario"
	var data: Dictionary = move
	if not data.has("fingers") or not data.has("guess"):
		return "la mossa deve avere 'fingers' e 'guess'"
	var fingers: Variant = data["fingers"]
	var guess: Variant = data["guess"]
	if typeof(fingers) != TYPE_INT or typeof(guess) != TYPE_INT:
		return "dita e somma devono essere numeri interi"
	if fingers < MIN_FINGERS or fingers > MAX_FINGERS:
		return "le dita devono essere tra %d e %d (ricevuto %d)" % [MIN_FINGERS, MAX_FINGERS, fingers]
	if guess < MIN_GUESS or guess > MAX_GUESS:
		return "la somma deve essere tra %d e %d (ricevuto %d)" % [MIN_GUESS, MAX_GUESS, guess]
	if not valid_guesses(fingers).has(guess):
		return "con %d dita la somma deve stare tra %d e %d (ricevuto %d)" % [
			fingers, fingers + MIN_FINGERS, fingers + MAX_FINGERS, guess]
	return ""


static func is_valid_move(move: Variant) -> bool:
	return move_error(move).is_empty()


## Somme dichiarabili con [param fingers] dita: da fingers+1 a fingers+5,
## limitate a 2..10. Vuoto se le dita non sono valide.
static func valid_guesses(fingers: int) -> Array[int]:
	var result: Array[int] = []
	if fingers < MIN_FINGERS or fingers > MAX_FINGERS:
		return result
	var low: int = maxi(fingers + MIN_FINGERS, MIN_GUESS)
	var high: int = mini(fingers + MAX_FINGERS, MAX_GUESS)
	for guess: int in range(low, high + 1):
		result.append(guess)
	return result


## Somma reale delle dita di due mosse valide.
static func real_sum(player_move: Dictionary, opponent_move: Dictionary) -> int:
	return int(player_move["fingers"]) + int(opponent_move["fingers"])


## Esito di una mano tra due mosse valide (la validazione spetta al chiamante).
static func hand_outcome(player_move: Dictionary, opponent_move: Dictionary) -> Outcome:
	var total: int = real_sum(player_move, opponent_move)
	var player_guessed: bool = int(player_move["guess"]) == total
	var opponent_guessed: bool = int(opponent_move["guess"]) == total
	if player_guessed and opponent_guessed:
		return Outcome.BOTH
	if player_guessed:
		return Outcome.PLAYER
	if opponent_guessed:
		return Outcome.OPPONENT
	return Outcome.NOBODY
