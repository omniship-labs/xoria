class_name XoriaExpert
extends XoriaMCTS
## Expert (Game design, section 6): Monte Carlo tree search with a time budget
## per move. Hard to beat; later it also checks puzzles and analyses games.


func _init(p_seed: int = 0) -> void:
	super(p_seed)
	level_name = "Expert"
