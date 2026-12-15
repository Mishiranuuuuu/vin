class_name DemoStory
extends VNScript
## Faithful Godot 4 port of VisualBean's MyGame.java Ultimate Showcase Demo!

const SAKURA := "Sakura"


func run() -> void:
	fake_error(
		"Warning",
		"This demo contains features that directly interact with your computer and operating system.\nAll changes can be easily reverted."
	)

	window_title("VisualBean (Godot) - Demo Showcase")
	play_music("Beautiful Day")
	window_center(800, "EASE_OUT_BOUNCE")

	if not await narrator("Welcome to the Ultimate Visual Novel Engine Demo!"): return
	if not await narrator("This demo showcases all the VisualBean features reworked in Godot 4."): return
	if not await narrator("From character animations to multi-window tricks, we have it all!"): return

	scene("council")
	await sleep(100)

	show_char(SAKURA, "demo_girl_neutral", -400, 50, 0.8)
	move_char(SAKURA, 100, 50, 1000, "EASE_OUT_CUBIC")

	if not await say(SAKURA, "Hello there! My name is Sakura, and I'll be your guide today!"): return

	show_char(SAKURA, "demo_girl_happy")
	if not await say(SAKURA, "I'm SO excited to show you everything this engine can do!"): return

	var running := true
	while running and not is_aborted():
		resize_window_centered(1280, 720, 800, "EASE_IN_OUT_CUBIC")
		show_char(SAKURA, "demo_girl_smile")
		if not await say(SAKURA, "What would you like to see?"): return

		var choice := await menu([
			"Character Features (Expressions, Movement, Scale)",
			"Window & UI Effects (Shake, Slide, Dialog)",
			"Sub-Window Magic (Multi-window demo)",
			"System Features (Save/Load, Errors, Wallpaper, Force Close)",
			"Kinetic Text Renderer (Animated text effects)",
			"End Demo",
		])
		if choice < 0 or is_aborted():
			return

		match choice:
			0: await _character_demo()
			1: await _window_demo()
			2: await _sub_window_demo()
			3: await _system_demo()
			4: await _kinetic_text_demo()
			_: running = false

	if not is_aborted():
		await _conclusion()


func _character_demo() -> void:
	show_char(SAKURA, "demo_girl_smug")
	if not await say(SAKURA, "Let's start with the basics: Expressions and Movement!"): return

	if not await narrator("Characters can have many expressions."): return

	var expressions := [
		"demo_girl_smile",
		"demo_girl_surprised",
		"demo_girl_sad",
		"demo_girl_angry",
		"demo_girl_awkward",
		"demo_girl_happy",
	]
	for expr in expressions:
		show_char(SAKURA, expr)
		if not await sleep(500): return

	if not await say(SAKURA, "And that's just a few of them!"): return

	if not await narrator("We can also move smoothly across the screen."): return
	show_char(SAKURA, "demo_girl_happy")

	move_char(SAKURA, 400, 50, 800, "EASE_IN_OUT_CUBIC")
	if not await say(SAKURA, "Sliding to the right!"): return

	move_char(SAKURA, 100, 50, 800, "EASE_OUT_BOUNCE")
	if not await say(SAKURA, "Bouncing back to the left!"): return

	if not await narrator("And scaling!"): return
	scale_char(SAKURA, 1.2, 500, "EASE_OUT_ELASTIC")
	show_char(SAKURA, "demo_girl_surprised")
	if not await say(SAKURA, "Whoa! Too close!"): return

	scale_char(SAKURA, 0.8, 500)
	show_char(SAKURA, "demo_girl_smile")
	await say(SAKURA, "That's better.")


func _window_demo() -> void:
	show_char(SAKURA, "demo_girl_smug")
	if not await say(SAKURA, "Now for the fun meta-magic!"): return

	window_shake(14, 500)
	show_char(SAKURA, "demo_girl_surprised")
	if not await say(SAKURA, "Earthquake! (That was a window shake)"): return

	if not await say(SAKURA, "I can move the actual game window!"): return
	window_slide(100, 100, 800, "EASE_IN_OUT_CUBIC")
	if not await say(SAKURA, "Up here now!"): return

	window_center(800, "EASE_OUT_BOUNCE")
	if not await say(SAKURA, "And back to center."): return

	resize_window(960, 600, 800, "EASE_IN_OUT_CUBIC")
	if not await say(SAKURA, "I can even change the window size dynamically."): return

	if not await say(SAKURA, "Oh, and I can change the window title too!"): return
	window_title("Hello from Sakura!")
	if not await say(SAKURA, "See? Check the title bar!"): return
	window_title("VisualBean (Godot) - Demo Showcase")

	if not await narrator("The dialog box can also be animated."): return
	dialog_slide(100, 100, 800, "EASE_OUT_CUBIC")
	if not await say(SAKURA, "See? I'm floating up here!"): return
	dialog_reset()
	if not await say(SAKURA, "And back to where it belongs."): return

	if not await say(SAKURA, "I can force fullscreen mode too!"): return
	window_fullscreen(true)
	if not await say(SAKURA, "Now I'm in fullscreen mode!"): return
	window_fullscreen(false)
	await say(SAKURA, "Back to normal.")


func _sub_window_demo() -> void:
	show_char(SAKURA, "demo_girl_happy")
	if not await say(SAKURA, "This is my favorite feature: Multi-Window support!"): return
	resize_window(960, 540, 800, "EASE_OUT_ELASTIC")
	window_slide(640, 250, 800, "EASE_IN_OUT_CUBIC")

	var sub_id := "clone_win"
	create_sub_window(sub_id, "Sakura's Clone", 640, 360)
	sub_window_pos(sub_id, 40, 60)
	sub_window_bg(sub_id, "council")

	show_in_sub_window(sub_id, "Clone", "demo_girl_happy", 80, 10, 0.85)

	if not await say(SAKURA, "I've created a clone in another real OS window!"): return

	sub_window_say(sub_id, "Clone", "Hi! I'm running in a separate window!")
	if not await say(SAKURA, "She can talk, move, and emote independently."): return

	move_in_sub_window(sub_id, "Clone", 320, 10)
	sub_window_say(sub_id, "Clone", "I'm moving inside my window!")

	show_in_sub_window(sub_id, "Clone", "demo_girl_smug", 320, 10, 0.85)
	if not await say(SAKURA, "You can control as many of these as your PC can handle!"): return

	if not await say(SAKURA, "Bye bye clone!"): return
	close_sub_window(sub_id)
	await say(SAKURA, "And she's gone.")


func _system_demo() -> void:
	show_char(SAKURA, "demo_girl_smile")
	if not await say(SAKURA, "There are also powerful system features."): return

	if not await say(SAKURA, "For example, native system error popups."): return
	fake_error("System Warning", "This is a native error popup triggered by the script!")
	if not await say(SAKURA, "Did you see that popup? Useful for fourth-wall breaks!"): return

	show_char(SAKURA, "demo_girl_happy")
	if not await say(SAKURA, "I can also send Windows notifications!"): return
	notify("VisualBean", "Hello from Sakura! This is a system notification!")
	if not await say(SAKURA, "Did you see that notification appear in the corner? Pretty cool, right?"): return

	if not await narrator("The engine supports a full 9-slot Save/Load system with visual previews."): return
	if not await narrator("You can save or load anytime from the top-right toolbar."): return

	if not await say(SAKURA, "Wanna visit the original VisualBean GitHub page?"): return
	var web_choice := await menu(["Yes, open it!", "Maybe later."])
	if web_choice < 0 or is_aborted(): return
	if web_choice == 0:
		open_web("https://github.com/Mishiranuuuuu/VisualBean")
		if not await say(SAKURA, "Opened it for you!"): return
	else:
		if not await say(SAKURA, "No problem!"): return

	show_char(SAKURA, "demo_girl_smug")
	if not await say(SAKURA, "Here's a fun one: I can change your desktop wallpaper!"): return

	var current_wp := get_wallpaper()
	if not current_wp.is_empty():
		if not await say(SAKURA, "Your current wallpaper is: " + current_wp): return
	else:
		if not await say(SAKURA, "I couldn't detect your current wallpaper, but I can still try to change it!"): return

	if not await say(SAKURA, "Want me to change your wallpaper?"): return
	var wp_choice := await menu(["Sure, go ahead!", "No way!"])
	if wp_choice < 0 or is_aborted(): return
	if wp_choice == 0:
		change_wallpaper("res://assets/images/Windows10.png")
		show_char(SAKURA, "demo_girl_happy")
		if not await say(SAKURA, "Check your desktop! I changed your wallpaper!"): return
		if not await say(SAKURA, "Don't worry, I'll change it back now."): return
		restore_wallpaper()
		if not await say(SAKURA, "All restored! Your original wallpaper is back."): return
	else:
		show_char(SAKURA, "demo_girl_smile")
		if not await say(SAKURA, "That's fair! It is a pretty powerful trick though."): return

	show_char(SAKURA, "demo_girl_scared")
	if not await say(SAKURA, "And I have one last trick that's quite dramatic..."): return
	if not await say(SAKURA, "That's force [shake rate=20.0 level=8]close window...[/shake]!"): return
	show_char(SAKURA, "demo_girl_happy")
	if not await say(SAKURA, "But don't worry! The game auto-saves right before closing."): return
	show_char(SAKURA, "demo_girl_smile")
	if not await say(SAKURA, "When you re-open the game, click 'Resume Interrupted Session' on the title screen to pick up right here!"): return
	if not await say(SAKURA, "Do you want me to close the game?"): return

	var shutdown_choice := await menu(["Yes, close the game!", "No way!"])
	if shutdown_choice < 0 or is_aborted(): return
	if shutdown_choice == 0:
		show_char(SAKURA, "demo_girl_scared")
		if not await say(SAKURA, "Ready?"): return
		if not await say(SAKURA, "3..."): return
		if not await say(SAKURA, "2..."): return
		if not await say(SAKURA, "1..."): return
		force_close_window()
		# On resume after force_close_window(), replay lands right here!
		show_char(SAKURA, "demo_girl_neutral")
		if not await say(SAKURA, "You should be here by now..."): return
		show_char(SAKURA, "demo_girl_happy")
		if not await say(SAKURA, "Ah! You're back!"): return
		if not await say(SAKURA, "How was that? Pretty cool, right?"): return
	else:
		await say(SAKURA, "That's fair! It is a pretty dramatic trick though.")


func _kinetic_text_demo() -> void:
	show_char(SAKURA, "demo_girl_happy")
	if not await say(SAKURA, "Finally, let's see the Kinetic Text Renderer in action!"): return
	if not await say(SAKURA, "Godot's RichTextLabel supports animated BBCode effects natively!"): return
	if not await say(SAKURA, "Here's an example of how it works:"): return
	if not await say(SAKURA, "This is [shake rate=20.0 level=7]shaking[/shake], this is [wave amp=35.0 freq=6.0]waving[/wave], and this is [color=#ff4444]red text[/color]!"): return
	await say(SAKURA, "You can combine [wave amp=25.0 freq=5.0][color=#ffd166]effects together[/color][/wave] or even add [rainbow]rainbow text[/rainbow]!")


func _conclusion() -> void:
	show_char(SAKURA, "demo_girl_happy")
	if not await say(SAKURA, "And that concludes our demo!"): return
	if not await say(SAKURA, "Thank you for checking out VisualBean reworked in Godot 4."): return
	if not await say(SAKURA, "Have fun creating your own fourth-wall-breaking stories!"): return

	move_char(SAKURA, 1300, 50, 1000, "EASE_IN_CUBIC")
	await narrator("~ THE END ~")

	stop_music()
	window_title("Demo Complete!")
