class_name XoriaAgeRatings
extends RefCounted
## The age ratings Xoria was given for Google Play through the IARC
## questionnaire (25 Dec 2026), as the About screen shows them, in words.
##
## Words only, never the rating bodies' logos or a drawing that looks like
## one: the logos are their trademarks, PEGI's needs a licence, and every
## picture in this repository is our own (AGENTS.md).
##
## They belong to the Google Play version alone. Apple rates its apps itself,
## and its rules bar naming another store in an iPhone or Mac app, so shown()
## is true only in the Google Play build.
##
## After a new questionnaire, change the list here and the same line on the
## website (site/index.html); a test keeps the two alike.

const RATINGS: Array[String] = ["ESRB Everyone", "PEGI 3", "USK ab 0", "IARC 3+"]


## True in the Google Play build, the only one that carries Google's library.
static func shown() -> bool:
	return XoriaPlayGames.is_supported()
