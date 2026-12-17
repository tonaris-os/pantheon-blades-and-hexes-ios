class_name SkillData
extends Resource

enum Mode { STRIKE, FORM, RITUAL, CLEANSE_STRIKE, TRAP }
enum Form { NONE, SHURA, BACKLASH }

@export var display_name: String = ""
@export var mode: Mode = Mode.STRIKE
@export var form: Form = Form.NONE
@export var duration: float = 0.0
@export var mana: float = 0.0
@export var cooldown: float = 0.0
@export var damage_multiplier: float = 1.0
@export var reach: float = 70.0
@export var arc: float = 100.0
@export var advance: float = 0.0
@export var windup: float = 0.13
@export var recovery: float = 0.21
@export var effects: Array[DebuffData] = []
@export var reaction_requires: Array[DebuffData.Kind] = []
@export var reaction_multiplier: float = 1.0
@export var reaction_consumes: bool = true
@export var backstab_multiplier: float = 1.0
