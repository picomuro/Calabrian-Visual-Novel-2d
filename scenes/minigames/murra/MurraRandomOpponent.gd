class_name MurraRandomOpponent
extends MurraOpponent
## MurraRandomOpponent — avversario casuale: dita a caso (1-5) e una somma a caso
## tra quelle coerenti con le sue dita. Ignora lo storico.


var rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Con [param seed_value] >= 0 le scelte sono ripetibili (utile nei test).
func _init(seed_value: int = -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()


func choose_move(_state: Dictionary) -> Dictionary:
	var fingers: int = rng.randi_range(MurraRules.MIN_FINGERS, MurraRules.MAX_FINGERS)
	var guesses: Array[int] = MurraRules.valid_guesses(fingers)
	return MurraRules.make_move(fingers, guesses[rng.randi_range(0, guesses.size() - 1)])
