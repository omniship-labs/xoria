class_name XoriaComputerLevels
extends RefCounted
## The computer levels and their time budgets (Technical design, Computer
## players). The game asks for a player here, then calls think() on it.

enum Level { BEGINNER, CASUAL, STRONG, EXPERT, MIRROW }

## Time budgets per move in milliseconds, on desktop. **Default, to confirm.**
## Beginner needs no thinking time. Phones give Expert and Mirrow 1 s
## (see budget_ms).
const BUDGET_MS := {
	Level.BEGINNER: 0,
	Level.CASUAL: 50,
	Level.STRONG: 300,
	Level.EXPERT: 1500,
	Level.MIRROW: 1500,
}


## The character each level is shown as: a name, and the level's word under
## it on the New game cards ("Torrent · Strong"). Expert is shown as
## Impossible. Names only for now; looks come later.
const NAMES := {
	Level.BEGINNER: "Wisp",
	Level.CASUAL: "Drift",
	Level.STRONG: "Torrent",
	Level.EXPERT: "Tempest",
	Level.MIRROW: "Mirrow",
}
const LEVEL_WORDS := {
	Level.BEGINNER: "Beginner",
	Level.CASUAL: "Casual",
	Level.STRONG: "Strong",
	Level.EXPERT: "Impossible",
	Level.MIRROW: "",
}


## Expert's and Mirrow's budget on a phone.
const PHONE_SEARCH_MS := 1000


## A new player for the level, with a seed (use the same seed to replay a game).
## Mirrow takes the player's profile (a new one when left out).
static func make(level: Level, p_seed: int = 0,
		profile: XoriaMirrowProfile = null) -> XoriaComputerPlayer:
	match level:
		Level.BEGINNER:
			return XoriaBeginner.new(p_seed)
		Level.CASUAL:
			return XoriaCasual.new(p_seed)
		Level.STRONG:
			return XoriaStrong.new(p_seed)
		Level.EXPERT:
			return XoriaExpert.new(p_seed)
		Level.MIRROW:
			return XoriaMirrow.new(p_seed, profile)
	return null


## The thinking time for a level's move, in milliseconds. Mirrow's grows as it
## learns, so pass its profile.
static func budget_ms(level: Level, on_phone: bool = false,
		profile: XoriaMirrowProfile = null) -> int:
	if level == Level.MIRROW and profile != null:
		return XoriaMirrow.new(0, profile).budget_ms(on_phone)
	if on_phone and level in [Level.EXPERT, Level.MIRROW]:
		return PHONE_SEARCH_MS
	return BUDGET_MS.get(level, 0)


## The character's name for a level, such as "Drift" for Casual.
static func character_name(level: Level) -> String:
	return NAMES.get(level, "Computer")


## The level's word shown with the name, such as "Casual" (Impossible for
## Expert). Empty for Mirrow, whose name says it all.
static func level_word(level: Level) -> String:
	return LEVEL_WORDS.get(level, "")
