class_name SkillCastAnimator
extends RefCounted

enum Phase { REST, ANTICIPATION, RELEASE, RECOVERY }

var style := ""
var started := 0
var released := 0
var active_until := 0
var ends := 0
var phase := Phase.REST
var angle := -0.8
var thrust := 0.0
var lift := 0.0
var brace := 0.0
var flash := 0.0
var trail := false

func begin(now: int, impact: int, last_impact: int, end: int, mode: String) -> void:
	style=mode
	started=now
	released=maxi(now,impact)
	ends=maxi(end,released+2)
	active_until=mini(ends-1,maxi(last_impact+53,released+70))

func reset() -> void:
	ends=0
	sample(0)

func sample(now: int, stopped_until := 0) -> void:
	thrust=0.0
	lift=0.0
	brace=0.0
	flash=0.0
	trail=false
	phase=Phase.REST
	angle=-0.8
	if now>=ends or style.is_empty():
		return
	var key: Array = ClassMotionProfiles.KEYS[style]
	if now<released:
		phase=Phase.ANTICIPATION
		var winding := smoothstep(0.0,1.0,float(now-started)/maxi(1,released-started))
		angle=lerpf(key[0],key[1],winding)
		brace=winding
		thrust=-2.7*winding
		lift=-8.0*winding if style=="cleave" else 0.0
		flash=winding*0.6
	elif now<active_until or now<stopped_until:
		phase=Phase.RELEASE
		var progress := clampf(float(now-released)/maxi(1,active_until-released),0.0,1.0)
		var swing := 1.0-pow(1.0-progress,3.0) if now>=stopped_until else 0.91
		angle=lerpf(key[1],key[2],swing)
		brace=1.0
		thrust=float(key[4])*swing
		lift=-6.0*(1.0-swing) if style=="cleave" else 0.0
		flash=(1.0-progress)*0.92
		trail=style in ClassMotionProfiles.STRIKES
	else:
		phase=Phase.RECOVERY
		var settling := smoothstep(0.0,1.0,float(now-active_until)/maxi(1,ends-active_until))
		angle=lerpf(key[3],key[0],settling)
		brace=1.0-settling
		thrust=float(key[4])*(1.0-settling)*0.72
