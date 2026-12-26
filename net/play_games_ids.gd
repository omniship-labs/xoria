class_name XoriaPlayGamesIds
extends RefCounted
## What Play Console calls Xoria, its achievements and its leaderboards (Grow
## users, Play Games Services). Google makes these up when one is created, so unlike
## Game Center's they can't follow from the game's own ids. None of them is a
## secret: every copy of the app carries them.

## The Play Games Services project, which the Android manifest names
## (addons/xoria_native/play_games_export.gd).
const GAME_ID := "235566673964"

## The game's achievement id -> Google's.
const ACHIEVEMENTS := {
	"first_win": "CgkIrOD4xu0GEAIQBA",
	"win_online": "CgkIrOD4xu0GEAIQAw",
	"every_land": "CgkIrOD4xu0GEAIQBg",
	"beat_beginner": "CgkIrOD4xu0GEAIQBQ",
	"beat_casual": "CgkIrOD4xu0GEAIQCg",
	"beat_strong": "CgkIrOD4xu0GEAIQBw",
	"beat_expert": "CgkIrOD4xu0GEAIQAA",
	"beat_mirrow": "CgkIrOD4xu0GEAIQAg",
	"clean_sweep": "CgkIrOD4xu0GEAIQCQ",
	"all_lands": "CgkIrOD4xu0GEAIQCA",
	"no_land": "CgkIrOD4xu0GEAIQAQ",
	"ten_friends": "CgkIrOD4xu0GEAIQEw",
	"full_tie": "CgkIrOD4xu0GEAIQDw",
	"tie_expert": "CgkIrOD4xu0GEAIQDA",
	"first_steps": "CgkIrOD4xu0GEAIQDg",
	"wanderer": "CgkIrOD4xu0GEAIQCw",
	"top_of_world": "CgkIrOD4xu0GEAIQFA",
	"old_pine": "CgkIrOD4xu0GEAIQFQ",
	"every_tree": "CgkIrOD4xu0GEAIQDQ",
	"swim_lands": "CgkIrOD4xu0GEAIQEA",
	"round_rim": "CgkIrOD4xu0GEAIQEQ",
	"humble_pie": "CgkIrOD4xu0GEAIQEg",
}

## The game's leaderboard name (XoriaAchievements.leaderboard_scores) -> Google's.
const LEADERBOARDS := {
	"online_wins": "CgkIrOD4xu0GEAIQGA",
	"online_win_rate": "CgkIrOD4xu0GEAIQGQ",
	"online_wins.weekly": "CgkIrOD4xu0GEAIQGg",
	"wins_expert": "CgkIrOD4xu0GEAIQGw",
	"wins_expert.weekly": "CgkIrOD4xu0GEAIQHA",
	"win_rate_beginner": "CgkIrOD4xu0GEAIQHQ",
	"win_rate_casual": "CgkIrOD4xu0GEAIQHg",
	"win_rate_strong": "CgkIrOD4xu0GEAIQHw",
	"win_rate_expert": "CgkIrOD4xu0GEAIQIA",
	"win_rate_mirrow": "CgkIrOD4xu0GEAIQIQ",
	"fewest_moves_beginner": "CgkIrOD4xu0GEAIQIg",
	"fewest_moves_casual": "CgkIrOD4xu0GEAIQIw",
	"fewest_moves_strong": "CgkIrOD4xu0GEAIQJA",
	"fewest_moves_expert": "CgkIrOD4xu0GEAIQJQ",
	"fewest_moves_mirrow": "CgkIrOD4xu0GEAIQJg",
}
