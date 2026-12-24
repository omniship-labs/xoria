class_name XoriaVillagerLives
extends RefCounted
## Who each villager is inside (issue #54; Game design, Villagers): two quirks,
## a friend in their land, the player they lean towards, and what they look
## like at work. How they look is in art/villagers/scripts/people.py; both
## follow the land sheets.

const R = preload("res://core/rules.gd")
const Act = XoriaVillagerFigure.Act

enum Quirk {
	## First to a new mark, or slow to get there.
	EARLY, LATE,
	## Comes to look at a mark only once the crowd has gone.
	SHY,
	## Waves at the sky and dances at every mark.
	SHOW_OFF,
	## Falls asleep beside a mark.
	NAPPER,
	## Runs to the field being chosen and holds their head.
	WORRIER,
	## Cheers for one player only, and sulks when the other does well.
	FAN,
	## Does what the lead villager does.
	COPYCAT,
	## Gazes at the sky at night.
	STARGAZER,
	## Dances on and on when their land is won.
	DANCER,
	## Claps slowly for every land won, never more.
	ELDER,
	## Turns their back and grumbles when their land is won, whoever won it.
	GRUMBLER,
	## Goes through the grass by a mark for something to keep.
	COLLECTOR,
	## Waves at whoever flies past.
	GREETER,
	## Runs everywhere.
	RACER,
	## Always seeks out company.
	CHATTER,
	## Hard to tear away from work.
	DILIGENT,
	## Points out every new mark.
	POINTER,
}
const Q = Quirk

## What some do for their land besides (Game design, Villagers, Quirks): light
## the lamps at dusk, leave a loaf at the foot of each new mark, shake a
## branch so petals fall on it, or let a small reed boat drift past it.
enum Chore { LAMPS, LOAF, PETALS, BOAT }

## By land and name, from the land sheets: Wick lights the village green's iron
## lamps, Bryony is its baker and Pell its ferry-keeper; Ysolde taps a branch
## over each mark in the blossom hills and Lumi, who makes the paper lanterns,
## lights them. Default, to confirm: Pip lights the pine wood's lanterns (late,
## as ever), Ondo the welder the rust wastes' work lamps.
const CHORES := {
	"pine_wood": {"pip": [Chore.LAMPS]},
	"rust_wastes": {"ondo": [Chore.LAMPS]},
	"village_green": {"wick": [Chore.LAMPS], "bryony": [Chore.LOAF], "pell": [Chore.BOAT]},
	"blossom_hills": {"ysolde": [Chore.PETALS], "lumi": [Chore.LAMPS]},
}


## What someone does for their land besides.
static func chores(land: String, who: String) -> Array:
	return (CHORES.get(land, {}) as Dictionary).get(who, [])


## What work looks like: a few poses gone through in turn.
const HANDS := [Act.WORK, Act.WORK, Act.WORK, Act.STAND]
const LOOKOUT := [Act.POINT, Act.STAND, Act.STAND]
const MUSIC := [Act.WORK, Act.DANCE, Act.DANCE]
const CALLING := [Act.WAVE, Act.STAND, Act.POINT]

## Places in each land where there is work to do besides everyone's own post, most
## of them out in the outskirts, past the fields: [where (board space, metres),
## how near they stand, who works there (empty for anyone of that land)]. They
## stand round it facing it, wherever there is ground.
const SITES := {
	# The Old Pine, the tall pines at the back, and the logs by the north rim.
	"pine_wood": [[Vector2(-14.0, -14.1), 1.9, []], [Vector2(-13.3, -21.6), 1.6, ["ferrel", "pip"]],
		[Vector2(-7.5, -26.1), 1.4, ["bram", "helper"]], [Vector2(-21.0, -8.5), 1.5, ["hazel", "child"]]],
	# Cutting ice on the lake, the Ice Hall, and the frozen fall.
	"snowy_ridge": [[Vector2(2.4, -20.2), 1.5, []], [Vector2(-3.6, -17.4), 1.6, ["brannock", "tilde", "ottla"]],
		[Vector2(1.6, -22.1), 2.2, ["ottla", "kit"]]],
	# The terraces under the cliff, the pool, and the land east of the stream.
	"cliff_falls": [[Vector2(12.0, -20.6), 1.4, []], [Vector2(13.6, -21.4), 2.0, ["fenn", "saska"]],
		[Vector2(19.0, -13.0), 1.6, ["tobin", "lune", "helper"]]],
	# The Old Engine first of all, the buggy, and the saw.
	"rust_wastes": [[Vector2(-21.2, -2.4), 3.4, []], [Vector2(-21.2, -2.4), 3.4, ["wexa", "ondo", "helper"]],
		[Vector2(-20.9, 1.7), 1.7, ["rivet", "child"]], [Vector2(-9.0, -6.2), 1.5, ["pell", "ondo"]]],
	# The well, the Bell Mill and the bakery.
	"village_green": [[Vector2(0.2, 0.0), 1.6, []], [Vector2(5.1, -5.1), 1.8, ["helper", "corran", "child"]],
		[Vector2(-5.7, -3.3), 1.8, ["bryony"]]],
	# The pier's end, and the ship pulled up on the beach.
	"pirate_cove": [[Vector2(22.0, 0.0), 2.6, []], [Vector2(20.5, 6.6), 2.4, ["jory", "nell", "helper"]]],
	# The Festival Tree, the pond and its hives, and the pagoda.
	"blossom_hills": [[Vector2(-21.6, 12.7), 2.8, []], [Vector2(-9.7, 20.2), 2.6, ["bram", "helper"]],
		[Vector2(-23.2, 7.0), 1.9, ["lumi", "pip"]]],
	# The kapok by the south edge, the jungle behind it, and the foot of the fall.
	"jungle_falls": [[Vector2(5.7, 18.0), 1.5, []], [Vector2(-5.0, 23.5), 1.5, ["tamsa", "lio", "helper"]],
		[Vector2(1.5, 23.0), 1.5, ["reni", "child"]]],
	# The telescope, the hut, the fallen stone and the edge stones.
	"standing_stones": [[Vector2(13.7, 10.1), 1.3, ["orlo"]], [Vector2(7.5, 6.5), 2.2, []],
		[Vector2(14.8, 17.7), 1.6, ["wenna", "helper"]], [Vector2(7.2, 24.6), 1.5, ["ash", "tibb"]]],
}


## By land and name: [first quirk, second quirk, friend, leans to, work].
const LIVES := {
	"pine_wood": {
		"ferrel": [Q.POINTER, Q.DILIGENT, "hazel", R.CROSS, HANDS],
		"pip": [Q.LATE, Q.RACER, "ferrel", R.RING, HANDS],
		"hazel": [Q.COLLECTOR, Q.SHY, "ferrel", R.CROSS, HANDS],
		"bram": [Q.ELDER, Q.CHATTER, "helper", R.RING, HANDS],
		"child": [Q.COPYCAT, Q.EARLY, "ferrel", R.CROSS, HANDS],
		"helper": [Q.NAPPER, Q.GREETER, "bram", R.RING, HANDS],
	},
	"snowy_ridge": {
		"brannock": [Q.SHOW_OFF, Q.CHATTER, "tilde", R.RING, HANDS],
		"tilde": [Q.DILIGENT, Q.WORRIER, "brannock", R.RING, HANDS],
		"kit": [Q.RACER, Q.FAN, "child", R.CROSS, CALLING],
		"ottla": [Q.STARGAZER, Q.SHY, "helper", R.CROSS, HANDS],
		"child": [Q.COPYCAT, Q.DANCER, "kit", R.RING, HANDS],
		"helper": [Q.NAPPER, Q.GREETER, "ottla", R.CROSS, HANDS],
	},
	"cliff_falls": {
		"saska": [Q.SHOW_OFF, Q.EARLY, "lune", R.CROSS, LOOKOUT],
		"tobin": [Q.WORRIER, Q.DILIGENT, "lune", R.RING, HANDS],
		"lune": [Q.SHY, Q.DILIGENT, "tobin", R.CROSS, HANDS],
		"fenn": [Q.GREETER, Q.STARGAZER, "child", R.RING, CALLING],
		"child": [Q.COPYCAT, Q.RACER, "fenn", R.CROSS, HANDS],
		"helper": [Q.NAPPER, Q.POINTER, "saska", R.RING, HANDS],
	},
	"rust_wastes": {
		"wexa": [Q.EARLY, Q.DILIGENT, "ondo", R.RING, HANDS],
		"rivet": [Q.RACER, Q.FAN, "wexa", R.CROSS, CALLING],
		"pell": [Q.COLLECTOR, Q.SHY, "helper", R.RING, HANDS],
		"ondo": [Q.DANCER, Q.CHATTER, "wexa", R.CROSS, HANDS],
		"child": [Q.COPYCAT, Q.SHOW_OFF, "wexa", R.RING, HANDS],
		"helper": [Q.NAPPER, Q.WORRIER, "pell", R.CROSS, HANDS],
	},
	"village_green": {
		"pell": [Q.ELDER, Q.POINTER, "bryony", R.CROSS, LOOKOUT],
		"bryony": [Q.EARLY, Q.CHATTER, "wick", R.RING, HANDS],
		"corran": [Q.WORRIER, Q.LATE, "pell", R.CROSS, CALLING],
		"wick": [Q.STARGAZER, Q.SHY, "bryony", R.RING, HANDS],
		"child": [Q.COPYCAT, Q.RACER, "corran", R.CROSS, HANDS],
		"helper": [Q.FAN, Q.DILIGENT, "corran", R.RING, HANDS],
	},
	"pirate_cove": {
		"rue": [Q.GREETER, Q.POINTER, "jory", R.CROSS, LOOKOUT],
		"nell": [Q.GRUMBLER, Q.NAPPER, "pim", R.RING, HANDS],
		"jory": [Q.EARLY, Q.SHOW_OFF, "rue", R.RING, LOOKOUT],
		"pim": [Q.DANCER, Q.CHATTER, "nell", R.CROSS, MUSIC],
		"child": [Q.COPYCAT, Q.FAN, "rue", R.CROSS, HANDS],
		"helper": [Q.DILIGENT, Q.STARGAZER, "pim", R.RING, HANDS],
	},
	"blossom_hills": {
		"ysolde": [Q.ELDER, Q.DILIGENT, "bram", R.RING, HANDS],
		"bram": [Q.LATE, Q.SHY, "ysolde", R.CROSS, HANDS],
		"lumi": [Q.WORRIER, Q.STARGAZER, "pip", R.RING, HANDS],
		"pip": [Q.NAPPER, Q.SHOW_OFF, "lumi", R.CROSS, CALLING],
		"child": [Q.COPYCAT, Q.COLLECTOR, "pip", R.CROSS, HANDS],
		"helper": [Q.FAN, Q.CHATTER, "bram", R.RING, HANDS],
	},
	"jungle_falls": {
		"tamsa": [Q.POINTER, Q.EARLY, "reni", R.CROSS, HANDS],
		"obi": [Q.STARGAZER, Q.GREETER, "lio", R.RING, LOOKOUT],
		"reni": [Q.DILIGENT, Q.COLLECTOR, "tamsa", R.CROSS, HANDS],
		"lio": [Q.RACER, Q.DANCER, "obi", R.RING, CALLING],
		"child": [Q.COPYCAT, Q.SHOW_OFF, "lio", R.CROSS, HANDS],
		"helper": [Q.NAPPER, Q.FAN, "reni", R.RING, HANDS],
	},
	"standing_stones": {
		"orlo": [Q.STARGAZER, Q.ELDER, "ash", R.RING, LOOKOUT],
		"tibb": [Q.CHATTER, Q.LATE, "wenna", R.CROSS, CALLING],
		"wenna": [Q.DILIGENT, Q.FAN, "tibb", R.RING, HANDS],
		"ash": [Q.NAPPER, Q.WORRIER, "orlo", R.CROSS, LOOKOUT],
		"child": [Q.COPYCAT, Q.GREETER, "ash", R.RING, HANDS],
		"helper": [Q.COLLECTOR, Q.SHY, "wenna", R.CROSS, HANDS],
	},
}
