class_name XoriaTesters
extends RefCounted
## The people who test Xoria, thanked by name on the About screen, in this
## order. To add or change a name, edit the list: spell it the way its owner
## wants it shown, since the game and this file are public, and change the
## same line on the website (site/index.html); a test keeps the two alike.

const NAMES: Array[String] = ["Mittu", "Swag", "Mom", "Dad", "Maggi", "Sai", "Heman", "Viks", "MJ"]


## The names as one line of text, which wraps where it needs to.
static func thanks(names: Array[String] = NAMES) -> String:
	return ", ".join(names)
