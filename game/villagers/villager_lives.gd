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
