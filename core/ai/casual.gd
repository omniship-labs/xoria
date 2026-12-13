class_name XoriaCasual
extends XoriaMinimax
## Casual (Game design, section 6): minimax 2 to 3 moves deep with a simple
## score. The score doesn't look at where a move sends the opponent, so it
## makes plain mistakes about that, as the design asks.


func _init(p_seed: int = 0) -> void:
	super(p_seed)
	level_name = "Casual"
	max_depth = 3


## 2 or 3 moves deep, picked at random for each move.
func _choose_depth() -> int:
	return rng.randi_range(2, 3)
