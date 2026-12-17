class_name ClassData
extends Resource

enum Weapon { SHIELD, KATANA, TALISMAN, HEX, KNIVES, HALBERD, AXE, DAGGERS, ORB, STAFF, BOW, FISTS }

@export var id: StringName
@export var display_name: String
@export var primary: Color
@export var weapon: Weapon
@export var weapon_name: String
@export var max_hp: float
@export var max_mp: float
@export var attack: float
@export var speed: float
@export var defense: float = 0.0
@export var reflect: float = 0.0
@export var low_hp_bonus: float = 0.0
@export var combo: Array[SkillData] = []
@export var skills: Array[SkillData] = []
