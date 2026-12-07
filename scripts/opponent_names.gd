class_name OpponentNames
extends RefCounted

## Retro-flavoured CPU opponent names (50s diner + 70s disco/roller-rink). Keep them short:
## they sit in the scorecard header next to "FRAME n". Add your own freely.
const NAMES: Array[String] = [
	"Big Lou",
	"Dapper Dan",
	"Pinball Pete",
	"Sweet Sue",
	"Lucky Lenny",
	"Disco Dave",
	"Bowlin' Bev",
	"Hot Rod Hank",
	"Polly Pins",
	"Groovy Gus",
	"Fast Eddie",
	"Mabel Strike",
	"Jukebox Jim",
	"Soda Pop Sal",
	"Vinny Vinyl",
	"Shaggy Sam",
	"Malt Shop Mo",
	"Rockin' Ron",
	"Patty Poodle",
	"Gutter Gertie",
	"Chrome Chuck",
	"Beehive Bea",
	"Cruisin' Carl",
	"Lava Larry",
	"Strike Stan",
	"Roller Rita",
	"Tubular Tina",
	"Hi-Fi Harry",
	"Drive-In Dot",
	"Mr. Kingpin",
	"Cap'n Spare",
]

## A random name, never the same one twice in a row.
static func pick(previous: String = "") -> String:
	var name := NAMES[randi() % NAMES.size()]
	var tries := 0
	while name == previous and tries < 10:
		name = NAMES[randi() % NAMES.size()]
		tries += 1
	return name
