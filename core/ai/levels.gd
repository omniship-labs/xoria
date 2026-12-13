class_name XoriaComputerLevels
extends RefCounted
## The computer levels and their time budgets (Technical design, Computer
## players). The game asks for a player here, then calls think() on it.

enum Level { BEGINNER, CASUAL, STRONG, EXPERT, MIRROW }

## Time budgets per move in milliseconds. **Default, to confirm.** Beginner
## needs no thinking time.
const BUDGET_MS := {
	Level.BEGINNER: 0,
	Level.CASUAL: 50,
	Level.STRONG: 300,
}


## A new player for the level, with a seed (use the same seed to replay a game).
static func make(level: Level, p_seed: int = 0) -> XoriaComputerPlayer:
	match level:
		Level.BEGINNER:
			return XoriaBeginner.new(p_seed)
		Level.CASUAL:
			return XoriaCasual.new(p_seed)
		Level.STRONG:
			return XoriaStrong.new(p_seed)
	push_error("Computer level %d isn't built yet" % level)
	return null


## The thinking time for a level's move, in milliseconds.
static func budget_ms(level: Level) -> int:
	return BUDGET_MS.get(level, 0)
