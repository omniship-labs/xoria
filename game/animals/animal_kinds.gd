class_name XoriaAnimalKinds
extends RefCounted
## The animals (Game design, Villagers; docs/design/09-land-sheets.md): what each
## kind is like, and who lives in which land. How they look is in
## art/animals/scripts/animals.py.

const Act = XoriaAnimalGait.Act

## Where a kind lives: on the ground villagers walk on, in open water, on one
## spot it never leaves, or going round a middle of its own.
enum Home { GROUND, WATER, PERCH, ROUND }
## What it does about a mark landing near it: keeps clear, comes to look, or
## only lifts its head.
enum Temper { SHY, CURIOUS, CALM }

## How a kind gets about; each has its own poses in animal_gait.gd.
## WALK: four feet, one after the other, and a trot in a hurry. BOUND: leaps with
## a rest between (hares, squirrels, frogs). HOP: quick two-footed hops (small
## birds). STALK: slow high steps with the neck pumping (herons). WADDLE: rolls
## from foot to foot. SCUTTLE: sideways in bursts (crabs). DART: a burst, then
## stock-still (lizards). FLOP: heaves itself along (seals). PADDLE: sits on the
## water. STROKE: a sweep of the flippers, then a glide (turtles). JET: a squeeze,
## then a drift (octopuses). ARC: rises and dips in long curves (dolphins,
## whales). DRIFT: a flock or shoal, whose animals move in flock.gdshader.
enum Gait { WALK, BOUND, HOP, STALK, WADDLE, SCUTTLE, DART, FLOP, PADDLE, STROKE, JET, ARC, DRIFT }

## pace: metres a second. stride: metres to one full step, or one leap. high:
## how high it leaps or floats. idle: what it does between walks, picked at
## random. low: how far it sinks to lie down. deep: how far under the surface it
## swims. berth: how much open water it needs round it. shore: it
## keeps this near the water. leaps: how high it jumps
## out of the water. wakes: up at night, asleep
## by day.
const KINDS := {
	"deer": {"gait": Gait.WALK, "pace": 0.55, "stride": 0.8, "temper": Temper.SHY, "idle": [Act.GRAZE, Act.GRAZE, Act.LOOK, Act.REST], "low": 0.3},
	"stag": {"gait": Gait.WALK, "pace": 0.55, "stride": 0.8, "temper": Temper.CALM, "idle": [Act.GRAZE, Act.LOOK, Act.LOOK], "low": 0.3},
	"fox": {"gait": Gait.WALK, "pace": 0.75, "stride": 0.42, "temper": Temper.CURIOUS, "idle": [Act.SNIFF, Act.LOOK, Act.REST], "low": 0.11},
	"squirrel": {"gait": Gait.BOUND, "pace": 1.1, "stride": 0.42, "high": 0.09, "temper": Temper.SHY, "idle": [Act.NIBBLE, Act.NIBBLE, Act.LOOK]},
	"jay": {"gait": Gait.HOP, "pace": 0.5, "stride": 0.2, "high": 0.05, "temper": Temper.SHY, "idle": [Act.PECK, Act.LOOK]},
	"owl": {"home": Home.PERCH, "gait": Gait.HOP, "idle": [Act.LOOK, Act.SLEEP], "wakes": true},
	"snowy_owl": {"home": Home.PERCH, "gait": Gait.HOP, "idle": [Act.LOOK, Act.LOOK, Act.SLEEP]},
	"goat": {"gait": Gait.WALK, "pace": 0.55, "stride": 0.5, "temper": Temper.CURIOUS, "idle": [Act.GRAZE, Act.LOOK, Act.GRAZE], "low": 0.15},
	"brown_goat": {"gait": Gait.WALK, "pace": 0.55, "stride": 0.5, "temper": Temper.CURIOUS, "idle": [Act.GRAZE, Act.LOOK, Act.REST], "low": 0.15},
	"sheep": {"gait": Gait.WALK, "pace": 0.35, "stride": 0.38, "temper": Temper.SHY, "idle": [Act.GRAZE, Act.GRAZE, Act.LOOK, Act.REST], "low": 0.11},
	"dog": {"gait": Gait.WALK, "pace": 1.0, "stride": 0.48, "temper": Temper.CURIOUS, "idle": [Act.WAG, Act.SNIFF, Act.LOOK], "low": 0.12},
	"cat": {"home": Home.PERCH, "gait": Gait.WALK, "idle": [Act.REST, Act.SLEEP, Act.LOOK], "low": 0.085},
	"hare": {"gait": Gait.BOUND, "pace": 1.0, "stride": 0.55, "high": 0.13, "temper": Temper.SHY, "idle": [Act.NIBBLE, Act.LOOK, Act.LOOK]},
	"snow_hare": {"gait": Gait.BOUND, "pace": 1.0, "stride": 0.55, "high": 0.13, "temper": Temper.SHY, "idle": [Act.NIBBLE, Act.LOOK, Act.LOOK]},
	"raven": {"gait": Gait.HOP, "pace": 0.55, "stride": 0.28, "high": 0.06, "temper": Temper.CURIOUS, "idle": [Act.PECK, Act.LOOK]},
	"seal": {"gait": Gait.FLOP, "pace": 0.3, "stride": 0.36, "temper": Temper.CALM, "idle": [Act.LOOK, Act.REST, Act.CLAP]},
	"marmot": {"gait": Gait.WALK, "pace": 0.4, "stride": 0.26, "temper": Temper.SHY, "idle": [Act.NIBBLE, Act.REST, Act.LOOK], "low": 0.02},
	"heron": {"shore": 1.0, "gait": Gait.STALK, "pace": 0.22, "stride": 0.42, "temper": Temper.CALM, "idle": [Act.LOOK, Act.LOOK, Act.PECK]},
	"tortoise": {"gait": Gait.WALK, "pace": 0.05, "stride": 0.16, "temper": Temper.CALM, "idle": [Act.LOOK, Act.NIBBLE, Act.REST], "low": 0.05},
	"lizard": {"gait": Gait.DART, "pace": 0.9, "stride": 0.16, "temper": Temper.SHY, "idle": [Act.LOOK, Act.REST, Act.REST]},
	"songbird": {"gait": Gait.HOP, "pace": 0.45, "stride": 0.16, "high": 0.045, "temper": Temper.SHY, "idle": [Act.PECK, Act.LOOK]},
	"parrot": {"gait": Gait.WADDLE, "pace": 0.25, "stride": 0.16, "temper": Temper.CURIOUS, "idle": [Act.WAG, Act.LOOK, Act.PECK]},
	"capybara": {"shore": 1.2, "gait": Gait.WALK, "pace": 0.3, "stride": 0.4, "temper": Temper.CALM, "idle": [Act.GRAZE, Act.REST, Act.REST, Act.LOOK], "low": 0.07},
	"monkey": {"gait": Gait.WALK, "pace": 0.8, "stride": 0.42, "temper": Temper.CURIOUS, "idle": [Act.WAG, Act.NIBBLE, Act.LOOK], "low": 0.1},
	"frog": {"shore": 0.8, "gait": Gait.BOUND, "pace": 0.6, "stride": 0.45, "high": 0.17, "temper": Temper.SHY, "idle": [Act.LOOK, Act.REST, Act.REST]},
	"red_frog": {"shore": 0.8, "gait": Gait.BOUND, "pace": 0.6, "stride": 0.45, "high": 0.17, "temper": Temper.SHY, "idle": [Act.LOOK, Act.REST, Act.REST]},
	"crab": {"shore": 1.6, "gait": Gait.SCUTTLE, "pace": 0.55, "stride": 0.12, "temper": Temper.SHY, "idle": [Act.CLAP, Act.LOOK]},
	"gull": {"shore": 1.6, "gait": Gait.WADDLE, "pace": 0.3, "stride": 0.17, "temper": Temper.SHY, "idle": [Act.LOOK, Act.PECK]},
	"pelican": {"shore": 1.6, "gait": Gait.WADDLE, "pace": 0.25, "stride": 0.24, "temper": Temper.CALM, "idle": [Act.LOOK, Act.PECK]},
	"duck": {"home": Home.WATER, "berth": 0.12, "gait": Gait.PADDLE, "pace": 0.25, "stride": 0.3, "temper": Temper.SHY, "idle": [Act.FLOAT, Act.DABBLE]},
	"otter": {"home": Home.WATER, "berth": 0.2, "gait": Gait.PADDLE, "pace": 0.14, "stride": 0.3, "temper": Temper.CALM, "idle": [Act.FLOAT, Act.CLAP]},
	"turtle": {"home": Home.WATER, "berth": 0.32, "gait": Gait.STROKE, "pace": 0.17, "stride": 0.42, "temper": Temper.CALM, "idle": [Act.FLOAT], "deep": 0.03},
	"octopus": {"home": Home.WATER, "berth": 0.3, "gait": Gait.JET, "pace": 0.25, "stride": 0.5, "temper": Temper.SHY, "idle": [Act.FLOAT], "deep": 0.05},
	"dolphin": {"home": Home.WATER, "berth": 0.5, "gait": Gait.ARC, "pace": 0.75, "stride": 1.7, "temper": Temper.CURIOUS, "idle": [Act.FLOAT], "deep": 0.1, "leaps": 0.7},
	"pink_dolphin": {"home": Home.WATER, "berth": 0.3, "gait": Gait.ARC, "pace": 0.45, "stride": 1.4, "temper": Temper.CURIOUS, "idle": [Act.FLOAT], "deep": 0.1, "leaps": 0.5},
	"whale": {"home": Home.ROUND, "gait": Gait.ARC, "pace": 0.4, "deep": 0.75},
	# Many in one (art/animals/scripts/animals.py, FLOCKS): room is how wide and
	# how high they fly or swim, the rest is flock.gdshader's.
	"carp": {"home": Home.WATER, "berth": 0.18, "gait": Gait.DRIFT, "pace": 0.12, "temper": Temper.SHY, "deep": 0.07,
		"flock": {"room": Vector2(0.24, 0.02), "laps": 0.05, "bend": 0.014, "tint_amount": 0.22}},
	"silver_fish": {"home": Home.WATER, "berth": 0.55, "gait": Gait.DRIFT, "pace": 0.35, "temper": Temper.SHY, "deep": 0.1,
		"flock": {"room": Vector2(0.38, 0.03), "laps": 0.1, "bend": 0.012, "tint_amount": 0.3}},
	"bright_fish": {"home": Home.WATER, "berth": 0.4, "gait": Gait.DRIFT, "pace": 0.25, "temper": Temper.SHY, "deep": 0.08,
		"flock": {"room": Vector2(0.26, 0.02), "laps": 0.08, "bend": 0.012, "tint_amount": 0.2}},
	"butterflies": {"gait": Gait.DRIFT, "pace": 0.25, "temper": Temper.SHY, "high": 0.55,
		"flock": {"room": Vector2(0.55, 0.22), "laps": 0.07, "beats": 3.4, "lift": 1.1, "flits": 0.11}},
	"bees": {"gait": Gait.DRIFT, "pace": 0.2, "temper": Temper.SHY, "high": 0.5,
		"flock": {"room": Vector2(0.4, 0.2), "laps": 0.16, "beats": 14.0, "lift": 0.5, "flits": 0.05}},
	"fireflies": {"gait": Gait.DRIFT, "pace": 0.1, "temper": Temper.CALM, "high": 0.55, "night_only": true,
		"flock": {"room": Vector2(1.5, 0.4), "laps": 0.025, "glows": 3.0, "flits": 0.05}},
	"swifts": {"home": Home.ROUND, "gait": Gait.DRIFT,
		"flock": {"room": Vector2(2.4, 0.7), "laps": 0.13, "beats": 5.0, "lift": 0.6, "glides": 0.55, "banks": 0.7}},
	"gulls": {"home": Home.ROUND, "gait": Gait.DRIFT,
		"flock": {"room": Vector2(2.6, 0.5), "laps": 0.05, "beats": 1.4, "lift": 0.45, "glides": 0.7, "banks": 0.35}},
	"hawk": {"home": Home.ROUND, "gait": Gait.DRIFT,
		"flock": {"room": Vector2(2.4, 0.3), "laps": 0.05, "beats": 1.2, "lift": 0.4, "glides": 0.88, "banks": 0.35}},
}

## Who lives in each land, by its folder name, the ones a phone has room for
## first. at: where a perch or a middle is, in board space (metres); stays: one
## that roams elsewhere keeps to that spot here. friend:
## who it keeps near: another of the land's animals by its place in the list,
## or "lead", the land's lead villager.
const LANDS := {
	"pine_wood": [
		{"kind": "deer"}, {"kind": "squirrel"}, {"kind": "fox"}, {"kind": "stag", "friend": 0},
		{"kind": "owl", "at": Vector3(-9.95, 0.29, -7.8)}, {"kind": "jay"}],
	"snowy_ridge": [
		{"kind": "seal"}, {"kind": "goat"}, {"kind": "snow_hare"}, {"kind": "raven"},
		{"kind": "snowy_owl", "at": Vector3(5.51, 0.43, -14.52)}, {"kind": "goat", "friend": 1}],
	"cliff_falls": [
		{"kind": "goat"}, {"kind": "marmot"}, {"kind": "heron", "at": Vector3(15.7, 1.93, -20.5), "stays": true}, {"kind": "swifts", "at": Vector3(14.4, 7.6, -21.2)},
		{"kind": "brown_goat", "friend": 0}, {"kind": "songbird"}],
	"rust_wastes": [
		{"kind": "tortoise"}, {"kind": "lizard"}, {"kind": "raven"}, {"kind": "hawk", "at": Vector3(-21.5, 6.5, 0.0)},
		{"kind": "lizard"}],
	"village_green": [
		{"kind": "duck"}, {"kind": "sheep"}, {"kind": "dog", "friend": "lead"}, {"kind": "carp"},
		{"kind": "sheep", "friend": 1}, {"kind": "cat", "at": Vector3(-5.76, 2.3, -3.23)},
		{"kind": "sheep", "friend": 1}, {"kind": "heron"}],
	"pirate_cove": [
		{"kind": "dolphin"}, {"kind": "turtle"}, {"kind": "crab"}, {"kind": "silver_fish"},
		{"kind": "whale", "at": Vector3(27.1, 0.0, -1.7), "round": Vector2(0.7, 1.9)},
		{"kind": "octopus"}, {"kind": "pelican"}, {"kind": "gulls", "at": Vector3(21.8, 5.0, 0.4)},
		{"kind": "gull"}, {"kind": "silver_fish"}],
	"blossom_hills": [
		{"kind": "hare"}, {"kind": "carp"}, {"kind": "brown_goat"}, {"kind": "bees"},
		{"kind": "songbird"}, {"kind": "butterflies"}, {"kind": "heron"}],
	"jungle_falls": [
		{"kind": "capybara"}, {"kind": "pink_dolphin"}, {"kind": "monkey"}, {"kind": "bright_fish"},
		{"kind": "butterflies"}, {"kind": "frog"}, {"kind": "parrot"}, {"kind": "red_frog"}],
	"standing_stones": [
		{"kind": "sheep"}, {"kind": "otter"}, {"kind": "hare"}, {"kind": "owl", "at": Vector3(16.82, 2.08, 13.66)},
		{"kind": "fireflies"}, {"kind": "sheep", "friend": 0}],
}

## Who does what with whom, when they are near each other in the same land
## (either way round for GREET): greets, nose to nose, or chases, the first after
## the second. Play, never harm: the chased one always gets away.
enum With { GREET, CHASE }
const TOGETHER := [
	[With.GREET, "deer", "stag"], [With.CHASE, "fox", "squirrel"], [With.CHASE, "fox", "jay"],
	[With.GREET, "goat", "goat"], [With.GREET, "goat", "snow_hare"], [With.CHASE, "raven", "snow_hare"],
	[With.GREET, "seal", "raven"], [With.GREET, "goat", "brown_goat"], [With.GREET, "goat", "marmot"],
	[With.CHASE, "raven", "lizard"], [With.GREET, "tortoise", "lizard"],
	[With.CHASE, "dog", "sheep"], [With.GREET, "dog", "sheep"], [With.GREET, "sheep", "sheep"],
	[With.CHASE, "duck", "carp"], [With.GREET, "dolphin", "turtle"], [With.GREET, "dolphin", "octopus"],
	[With.CHASE, "dolphin", "silver_fish"], [With.CHASE, "gull", "crab"], [With.GREET, "pelican", "gull"],
	[With.GREET, "brown_goat", "hare"], [With.CHASE, "hare", "butterflies"],
	[With.CHASE, "pink_dolphin", "bright_fish"], [With.CHASE, "monkey", "parrot"],
	[With.GREET, "monkey", "capybara"], [With.GREET, "parrot", "capybara"], [With.GREET, "frog", "red_frog"],
	[With.CHASE, "hare", "sheep"],
]


static func home(kind: String) -> Home:
	return KINDS[kind].get("home", Home.GROUND)


static func is_flock(kind: String) -> bool:
	return KINDS[kind].has("flock")
