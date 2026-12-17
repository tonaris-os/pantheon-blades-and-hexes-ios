extends Node

const D := DebuffData.Kind
const M := SkillData.Mode
const F := SkillData.Form
const W := ClassData.Weapon
var cjk_font: Font

var classes: Array[ClassData] = []
var _by_id: Dictionary = {}

func _ready() -> void:
	cjk_font = load("res://scenes/UI/PantheonTC.ttf") as Font
	if cjk_font != null:
		ThemeDB.fallback_font = cjk_font
	_register_classes()

func get_class_data(id: StringName) -> ClassData:
	return _by_id.get(id) as ClassData

func _register_classes() -> void:
	var knight := _role("heavy_knight", "黑銀重騎士", "#a6c9e0", W.SHIELD, "塔盾與長劍", Vector4(190, 82, 25, 195), 82, Vector4(1, 0.82, 1.14, 1.55), ["橫斬", "盾擊", "突刺", "重劈"])
	knight.defense = 0.24
	knight.combo[1].effects = [_debuff(D.STUN, 1.30)]
	knight.combo[3].reaction_requires = [D.STUN]
	knight.combo[3].reaction_multiplier = 2.0
	knight.combo[3].effects = [_debuff(D.ARMOR_BREAK, 4.0)]
	knight.skills = [
		_skill("聖銀盾震", 15, 5.0, 1.35, 103, [_debuff(D.STUN, 2.1)], 135),
		_reaction(_skill("碎甲重劈", 21, 7.0, 1.70, 100, [_debuff(D.ARMOR_BREAK, 5.0)], 105), [D.STUN], 2.0),
	]

	var samurai := _role("samurai", "戰國妖刀武士", "#e66a87", W.KATANA, "太刀與脇差", Vector4(129, 100, 29, 245), 89, Vector4(0.94, 1.04, 1.18, 1.44), ["八相斬", "逆風斬", "十字斬", "雙刀重劈"], true)
	samurai.skills = [
		_skill("緋月拔刀", 16, 4.8, 1.82, 106, [_debuff(D.BLEED, 5.0, 9.0)], 145),
		_form(_skill("修羅覺醒", 24, 11.0, 0.0, 0), F.SHURA, 7.0, M.FORM),
	]

	var taoist := _role("taoist", "茅山道士", "#e8c477", W.TALISMAN, "桃木劍與黃符", Vector4(115, 123, 22, 226), 226, Vector4(0.85, 0.93, 1.06, 1.32), ["發符", "御符", "追符", "敕令"], true)
	var ritual := _skill("趕屍儀式", 24, 12.0, 0.0, 0)
	ritual.mode = M.RITUAL
	ritual.duration = 19.0
	taoist.skills = [ritual, _skill("紫金破甲符", 16, 5.8, 1.42, 250, [_debuff(D.ARMOR_BREAK, 5.0)], 36)]

	var hexer := _role("hex_master", "南洋降頭師", "#75d5a7", W.HEX, "骨杖與巫缽", Vector4(113, 117, 24, 218), 215, Vector4(0.89, 0.97, 1.04, 1.27), ["噬魂", "蠱焰", "靈針", "鬼火"], true)
	hexer.skills = [
		_skill("劇毒巫蠱", 16, 4.7, 1.18, 235, [_debuff(D.POISON, 7.0, 6.0), _debuff(D.CURSE, 7.0)], 42),
		_form(_reaction(_skill("反噬變身", 25, 12.0, 1.40, 245, [], 110), [D.CURSE], 1.75), F.BACKLASH, 7.0),
	]

	var jester := _role("jester", "詭譎道化師", "#df8bdd", W.KNIVES, "戲法飛刀", Vector4(108, 107, 25, 254), 203, Vector4(0.80, 0.84, 1.12, 1.43), ["擲影", "反擲", "散刃", "謝幕"], true)
	jester.skills = [
		_skill("倒錯幻戲", 14, 6.5, 1.22, 219, [_debuff(D.CONFUSE, 4.5)], 55),
		_skill("厄運標記", 18, 6.0, 0.97, 244, [_debuff(D.MISFORTUNE, 6.0, 10.0)], 33),
	]

	var corpse := _role("corpse_guard", "紫金屍衛", "#b59ad7", W.HALBERD, "鎮魂長戟", Vector4(176, 82, 26, 189), 92, Vector4(0.96, 1.03, 1.19, 1.40), ["鎮拳", "戟挑", "錯戟", "墜戟"])
	corpse.defense = 0.29
	corpse.reflect = 0.25
	corpse.skills = [
		_skill("屍毒鉤戟", 13, 5.0, 1.47, 113, [_debuff(D.POISON, 6.0, 8.0)], 90),
		_skill("鎮魂磐地", 19, 7.4, 1.40, 118, [_debuff(D.SLOW, 4.5)], 360),
	]

	var berserker := _role("berserker", "狂戰士", "#f29365", W.AXE, "裂山巨斧", Vector4(158, 77, 31, 217), 86, Vector4(0.97, 1.12, 1.30, 1.54), ["斷骨", "回斧", "斧牙", "裂山"])
	berserker.low_hp_bonus = 0.75
	berserker.skills = [
		_skill("斷脈巨斧", 15, 5.9, 1.76, 101, [_debuff(D.HEAL_BLOCK, 6.0, 0.55)], 113),
		_skill("血怒旋斧", 20, 7.8, 1.63, 121, [_debuff(D.BLEED, 4.0, 9.0)], 360),
	]

	var shadow := _role("shadow_assassin", "影舞刺客", "#a8a6ff", W.DAGGERS, "影舞雙匕", Vector4(105, 100, 27, 278), 70, Vector4(0.84, 0.98, 1.11, 1.45), ["穿影", "反刺", "切脈", "影落"])
	var backstab := _skill("背刺・割脈", 17, 5.5, 1.58, 93, [_debuff(D.BLEED, 4.5, 10.0)], 75, 28)
	backstab.backstab_multiplier = 1.70
	shadow.skills = [_skill("遮目煙刃", 13, 6.6, 1.02, 110, [_debuff(D.BLIND, 4.0, 0.65)], 360), backstab]

	var elementalist := _role("elementalist", "元素使", "#86c4f4", W.ORB, "元素法球", Vector4(98, 134, 27, 220), 243, Vector4(0.87, 0.91, 1.09, 1.29), ["星芒", "環流", "極光", "隕星"], true)
	elementalist.skills = [
		_skill("焚星火種", 14, 4.6, 1.26, 255, [_debuff(D.BURN, 4.2, 4.0)], 42),
		_reaction(_skill("極霜・冰火爆破", 21, 6.0, 1.46, 255, [_debuff(D.SLOW, 4.8)], 55), [D.BURN, D.SLOW], 1.85),
	]

	var oracle := _role("oracle", "神諭祭司", "#f1df99", W.STAFF, "聖光權杖", Vector4(130, 128, 22, 211), 218, Vector4(0.86, 0.97, 1.05, 1.31), ["晨光", "聖印", "調律", "審判"], true)
	var cleanse := _skill("神諭淨化", 20, 7.0, 0.0, 0)
	cleanse.mode = M.CLEANSE_STRIKE
	oracle.skills = [cleanse, _skill("聖庭審判", 17, 5.7, 1.48, 243, [_debuff(D.VULNERABLE, 6.0, 0.24)], 75)]

	var ranger := _role("ranger", "荒野遊俠", "#aad592", W.BOW, "荒野長弓", Vector4(109, 100, 25, 252), 265, Vector4(0.86, 0.99, 1.10, 1.35), ["瞄射", "快射", "拆弦", "穿林"], true)
	var trap := _skill("捕獸夾定身", 15, 6.4, 1.23, 155, [_debuff(D.ROOT, 2.8)], 360)
	trap.mode = M.TRAP
	trap.duration = 9.0
	ranger.skills = [_skill("翠蛇毒箭", 13, 4.5, 1.38, 300, [_debuff(D.POISON, 6.0, 7.0)], 26), trap]

	var monk := _role("monk", "苦行武僧", "#e7b97e", W.FISTS, "拳腳與護腕", Vector4(145, 87, 24, 253), 75, Vector4(0.87, 1.01, 1.20, 1.39), ["震掌", "崩拳", "掃腿", "破山"])
	monk.defense = 0.12
	monk.skills = [
		_skill("截脈內傷", 13, 5.4, 1.26, 91, [_debuff(D.INNER_WOUND, 6.0, 15.0)], 90, 12),
		_skill("定神點穴", 18, 6.8, 1.43, 91, [_debuff(D.STUN, 1.8)], 64, 18),
	]

func _role(id: String, label: String, color: String, weapon: ClassData.Weapon, weapon_name: String, stats: Vector4, reach: float, ratios: Vector4, names: Array, planted: bool = false) -> ClassData:
	var data := ClassData.new()
	data.id = StringName(id)
	data.display_name = label
	data.primary = Color(color)
	data.weapon = weapon
	data.weapon_name = weapon_name
	data.max_hp = stats.x
	data.max_mp = stats.y
	data.attack = stats.z
	data.speed = stats.w
	var ranged := reach > 140.0
	for index in range(4):
		var arcs := [132.0, 88.0, 49.0, 155.0]
		var advances := [10.0, 7.0, 16.0, 18.0]
		var ranged_arcs := [38.0, 56.0, 26.0, 67.0]
		var move := _skill(names[index], 0, 0.0, ratios[index], reach + index * 3.0, [],
			ranged_arcs[index] if ranged else arcs[index], 0.0 if planted else advances[index])
		move.windup = [0.11, 0.10, 0.125, 0.18][index]
		move.recovery = [0.19, 0.17, 0.19, 0.25][index]
		data.combo.append(move)
	classes.append(data)
	_by_id[data.id] = data
	return data

func _skill(label: String, mana: float, cooldown: float, damage: float, reach: float, effects: Array[DebuffData] = [], arc: float = 45.0, advance: float = 0.0) -> SkillData:
	var skill := SkillData.new()
	skill.display_name = label
	skill.mana = mana
	skill.cooldown = cooldown
	skill.damage_multiplier = damage
	skill.reach = reach
	skill.arc = arc
	skill.advance = advance
	skill.windup = 0.20
	skill.recovery = 0.27
	skill.effects = effects
	return skill

func _debuff(type: DebuffData.Kind, duration: float, power: float = 0.0) -> DebuffData:
	if is_zero_approx(power):
		match type:
			D.SLOW:
				power = 0.50
			D.ARMOR_BREAK:
				power = 0.30
			D.CURSE:
				power = 0.25
	return DebuffData.make(type, duration, power)

func _reaction(skill: SkillData, required: Array[DebuffData.Kind], multi: float) -> SkillData:
	skill.reaction_requires = required
	skill.reaction_multiplier = multi
	return skill

func _form(skill: SkillData, form: SkillData.Form, seconds: float, mode: SkillData.Mode = M.STRIKE) -> SkillData:
	skill.mode = mode
	skill.form = form
	skill.duration = seconds
	return skill
