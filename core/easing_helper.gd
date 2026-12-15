class_name EasingHelper
extends RefCounted
## Maps VisualBean easing names (e.g. "EASE_OUT_BOUNCE", "EASE_IN_OUT_CUBIC")
## to Godot Tween TransitionType + EaseType pairs, and provides a math fallback
## for manual window animations.


static func to_tween_params(easing_name: String) -> Dictionary:
	match easing_name.to_upper():
		"LINEAR":
			return {"trans": Tween.TRANS_LINEAR, "ease": Tween.EASE_IN_OUT}
		"EASE_IN_QUAD":
			return {"trans": Tween.TRANS_QUAD, "ease": Tween.EASE_IN}
		"EASE_OUT_QUAD":
			return {"trans": Tween.TRANS_QUAD, "ease": Tween.EASE_OUT}
		"EASE_IN_OUT_QUAD":
			return {"trans": Tween.TRANS_QUAD, "ease": Tween.EASE_IN_OUT}
		"EASE_IN_CUBIC":
			return {"trans": Tween.TRANS_CUBIC, "ease": Tween.EASE_IN}
		"EASE_OUT_CUBIC":
			return {"trans": Tween.TRANS_CUBIC, "ease": Tween.EASE_OUT}
		"EASE_IN_OUT_CUBIC":
			return {"trans": Tween.TRANS_CUBIC, "ease": Tween.EASE_IN_OUT}
		"EASE_OUT_BOUNCE":
			return {"trans": Tween.TRANS_BOUNCE, "ease": Tween.EASE_OUT}
		"EASE_OUT_ELASTIC":
			return {"trans": Tween.TRANS_ELASTIC, "ease": Tween.EASE_OUT}
		"EASE_IN_OUT_SINE":
			return {"trans": Tween.TRANS_SINE, "ease": Tween.EASE_IN_OUT}
		_:
			return {"trans": Tween.TRANS_CUBIC, "ease": Tween.EASE_IN_OUT}


static func apply_tween_easing(tweener: Tweener, easing_name: String) -> void:
	var params := to_tween_params(easing_name)
	if tweener is PropertyTweener:
		(tweener as PropertyTweener).set_trans(params["trans"]).set_ease(params["ease"])
	elif tweener is MethodTweener:
		(tweener as MethodTweener).set_trans(params["trans"]).set_ease(params["ease"])
