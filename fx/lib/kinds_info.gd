extends RefCounted
## What each effect kind is called, what it is for and how the "+ Add effect" menu groups them (English; the app
## translates through i18n.gd). Shared by the app and the command mode (MCP info).

const NAMES := {"hit": "Hit", "guard": "Guard", "explosion": "Explosion", "pickup": "Pickup",
	"land": "Landing", "slash": "Slash", "defeat": "Defeat", "muzzle": "Muzzle flash", "dash": "Dash / jump",
	"heal": "Heal", "levelup": "Level up", "charge": "Charge", "teleport": "Teleport", "slam": "Ground slam"}

## The "+ Add effect" menu, grouped.
const GROUPS := [
	["Combat", ["hit", "guard", "slash", "explosion", "muzzle", "slam", "defeat"]],
	["Movement", ["land", "dash", "teleport"]],
	["Items and status", ["pickup", "heal", "levelup", "charge"]],
]

## What each kind is for.
const INFO := {
	"hit": "A blow connects", "guard": "A blow is blocked or parried", "slash": "The trail of a weapon swing",
	"explosion": "A blast on the ground or in the air", "muzzle": "A gun fires or a spell leaves the hand",
	"slam": "A heavy blow or fall into the floor", "defeat": "An enemy is defeated", "land": "Landing from a fall",
	"dash": "Dust from a dash or a jump", "teleport": "Appearing or vanishing",
	"pickup": "An item, coin or gem is collected", "heal": "Health comes back", "levelup": "A level-up or power-up",
	"charge": "Power gathers, then releases",
}

## What candidates 1-4 are (slash trails have their own).
const VARIANTS := ["Base", "More sparks", "Brighter flash", "Smokier"]
const SLASH_VARIANTS := ["Base", "Thin trail", "Wide band", "Double trail"]

## Where each kind's origin goes, for people and AI agents (Recipes.ANCHOR is the machine-readable form).
const ORIGINS := {
	"hit": "the contact point", "guard": "the contact point", "explosion": "the blast centre (the floor is ground_px / ground_m below)",
	"pickup": "the item's centre", "land": "between the feet, on the floor", "slash": "the swing pivot (shoulder)",
	"defeat": "the body's centre", "muzzle": "the muzzle or casting hand", "dash": "between the feet, on the floor",
	"heal": "between the feet, on the floor", "levelup": "between the feet, on the floor",
	"charge": "where the power gathers", "teleport": "between the feet, on the floor",
	"slam": "the impact point on the floor",
}
