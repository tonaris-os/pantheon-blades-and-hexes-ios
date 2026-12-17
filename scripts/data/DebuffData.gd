class_name DebuffData
extends Resource

enum Kind {
	STUN, SLOW, BLEED, POISON, BURN, ARMOR_BREAK, CURSE, CONFUSE, ROOT,
	MISFORTUNE, HEAL_BLOCK, VULNERABLE, INNER_WOUND, BLIND,
}

const NAMES := [
	"暈眩", "緩速", "流血", "劇毒", "灼燒", "碎甲", "詛咒", "混亂", "定身",
	"厄運", "重傷", "審判易傷", "內傷", "致盲",
]
const TONES := [
	Color.GOLD, Color.SKY_BLUE, Color.INDIAN_RED, Color.YELLOW_GREEN, Color.ORANGE,
	Color.LIGHT_SALMON, Color.MEDIUM_PURPLE, Color.HOT_PINK, Color.TURQUOISE,
	Color.PLUM, Color.TOMATO, Color.KHAKI, Color.CORAL, Color.SLATE_BLUE,
]

@export var kind: Kind = Kind.STUN
@export var duration: float = 1.0
@export var power: float = 0.0

static func make(type: Kind, seconds: float, strength: float = 0.0) -> DebuffData:
	var data := DebuffData.new()
	data.kind = type
	data.duration = seconds
	data.power = strength
	return data
