class_name MurraOpponent
extends RefCounted
## MurraOpponent — interfaccia di una strategia per l'avversario della Murra.
##
## Per una nuova strategia basta estendere questa classe e ridefinire choose_move().
## Lo stato ricevuto è una copia (vedi MurraMatch.get_state()):
##   {points_to_win, player_points, opponent_points, missed_streak, hands_played,
##    history: [{hand, player:{fingers,guess}, opponent:{fingers,guess}, total,
##               outcome, player_missed, player_guessed, opponent_guessed, ...}, ...]}
## Non contiene la mossa del giocatore per la mano in corso. Nelle mani saltate
## dal giocatore (player_missed) "player" è {} e "total" è -1.
## La mossa restituita deve rispettare MurraRules.move_error(), altrimenti la
## sfida la rifiuta e segnala l'errore.


## Restituisce la mossa per la mano in corso: {"fingers": int, "guess": int}.
func choose_move(_state: Dictionary) -> Dictionary:
	push_error("MurraOpponent: choose_move() va ridefinito nella strategia.")
	return {}
