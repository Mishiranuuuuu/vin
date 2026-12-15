extends RefCounted
## Example advanced developer script hooks callable directly from a
## `</> Script Hook` clip on any Vin Studio timeline!
##
## Signature: `func my_hook(vn: TimelineRunner, state: Dictionary, arg: String) -> Variant`
## - You have full access to `vn.say(...)`, `vn.menu(...)`, `vn.window_shake(...)`, etc.
## - You can read/write shared story variables in `state`.
## - Return a Sequence name (String) to dynamically jump to another sequence, or "" to continue!


func example_hook(vn: TimelineRunner, state: Dictionary, arg: String) -> String:
	var count := int(state.get("hook_visits", 0)) + 1
	state["hook_visits"] = count
	vn.show_char("Sakura", "demo_girl_smug")
	vn.window_shake(10, 350)
	await vn.say(
		"Sakura",
		"This beat ran a [color=#38bdf8]custom GDScript hook[/color]! (Visit #%d, arg='%s')" % [count, arg]
	)
	return ""


func expression_montage(vn: TimelineRunner, _state: Dictionary, _arg: String) -> String:
	var expressions := [
		"demo_girl_smile",
		"demo_girl_surprised",
		"demo_girl_sad",
		"demo_girl_angry",
		"demo_girl_awkward",
		"demo_girl_happy",
	]
	for expr in expressions:
		vn.show_char("Sakura", expr)
		if not await vn.sleep(450):
			return ""
	return ""
