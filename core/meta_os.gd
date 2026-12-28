extends Node
## Fourth-wall breaking OS interactions: native popups, notifications,
## browser links, and Windows desktop wallpaper manipulation with persistent crash recovery
## and a master SettingsManager.allow_os_effects safeguard.

const WALLPAPER_BACKUP_PATH := "user://wallpaper_backup.cfg"

var _saved_wallpaper_path: String = ""


func _ready() -> void:
	_load_wallpaper_backup()
	# Crash recovery: if a previous run terminated unexpectedly with a modified wallpaper,
	# restore the user's original desktop wallpaper automatically on next launch!
	if not _saved_wallpaper_path.is_empty() and is_windows() and not DisplayServer.get_name() == "headless":
		push_warning("[MetaOS] Found unrestored wallpaper backup from an interrupted session — restoring automatically.")
		restore_wallpaper()


func _notification(what: int) -> void:
	# Safety net: if the player closes the game while wallpaper is still modified, restore it.
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if has_wallpaper_backup():
			restore_wallpaper()


func is_windows() -> bool:
	return OS.get_name() == "Windows"


func is_os_effects_enabled() -> bool:
	return SettingsManager.allow_os_effects


func has_wallpaper_backup() -> bool:
	if not _saved_wallpaper_path.is_empty():
		return true
	return FileAccess.file_exists(WALLPAPER_BACKUP_PATH)


func fake_error(title: String, message: String) -> void:
	if not is_os_effects_enabled():
		push_warning("[MetaOS] fake_error suppressed (OS 4th-Wall Effects disabled in Settings).")
		return
	OS.alert(message, title)


func open_website(url: String) -> void:
	if not is_os_effects_enabled():
		push_warning("[MetaOS] open_website suppressed (OS 4th-Wall Effects disabled in Settings).")
		return
	OS.shell_open(url)


func show_notification(title: String, message: String) -> void:
	if not is_os_effects_enabled():
		push_warning("[MetaOS] show_notification suppressed (OS 4th-Wall Effects disabled in Settings).")
		return
	if is_windows():
		var safe_title := title.replace("'", "''")
		var safe_msg := message.replace("'", "''")
		var ps_cmd := (
			"Add-Type -AssemblyName System.Windows.Forms; "
			+ "$n = New-Object System.Windows.Forms.NotifyIcon; "
			+ "$n.Icon = [System.Drawing.SystemIcons]::Information; "
			+ "$n.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::Info; "
			+ "$n.BalloonTipTitle = '%s'; "
			+ "$n.BalloonTipText = '%s'; "
			+ "$n.Visible = $true; "
			+ "$n.ShowBalloonTip(5000); "
			+ "Start-Sleep -Seconds 6; "
			+ "$n.Dispose()"
		) % [safe_title, safe_msg]
		OS.create_process("powershell", ["-NoProfile", "-WindowStyle", "Hidden", "-Command", ps_cmd])
	elif OS.get_name() == "Linux":
		OS.create_process("notify-send", [title, message])
	elif OS.get_name() == "macOS":
		var script := 'display notification "%s" with title "%s"' % [
			message.replace('"', '\\"'), title.replace('"', '\\"')
		]
		OS.create_process("osascript", ["-e", script])
	else:
		push_warning("[MetaOS] System notifications not supported on %s" % OS.get_name())


func get_wallpaper() -> String:
	if not is_windows():
		return ""
	var output: Array = []
	var exit_code := OS.execute(
		"powershell",
		[
			"-NoProfile",
			"-Command",
			"[Console]::OutputEncoding = [System.Text.Encoding]::UTF8; (Get-ItemProperty -Path 'HKCU:\\Control Panel\\Desktop' -Name Wallpaper).Wallpaper",
		],
		output,
		true
	)
	if exit_code == 0 and output.size() > 0:
		return String(output[0]).strip_edges()
	return ""


func change_wallpaper(image_path: String) -> bool:
	if not is_os_effects_enabled():
		push_warning("[MetaOS] change_wallpaper suppressed (OS 4th-Wall Effects disabled in Settings).")
		return false
	if not is_windows():
		push_warning("[MetaOS] Wallpaper changing is only supported on Windows.")
		return false

	if _saved_wallpaper_path.is_empty():
		_load_wallpaper_backup()
	if _saved_wallpaper_path.is_empty():
		var cur := get_wallpaper()
		if cur.is_empty():
			push_warning("[MetaOS] Aborting change_wallpaper: could not retrieve original desktop wallpaper for recovery backup.")
			return false
		_save_wallpaper_backup(cur)

	var abs_path := _resolve_to_os_image_path(image_path)
	if abs_path.is_empty():
		push_warning("[MetaOS] Wallpaper image not found: %s" % image_path)
		return false

	return _apply_windows_wallpaper(abs_path)


func restore_wallpaper() -> bool:
	if _saved_wallpaper_path.is_empty():
		_load_wallpaper_backup()
	if not is_windows() or _saved_wallpaper_path.is_empty():
		return false
	var ok := _apply_windows_wallpaper(_saved_wallpaper_path)
	if ok:
		_clear_wallpaper_backup()
	return ok


func _save_wallpaper_backup(original_path: String) -> void:
	_saved_wallpaper_path = original_path
	var cfg := ConfigFile.new()
	cfg.set_value("recovery", "original_wallpaper", original_path)
	cfg.set_value("recovery", "saved_at", Time.get_datetime_string_from_system(false, true))
	cfg.save(WALLPAPER_BACKUP_PATH)


func _load_wallpaper_backup() -> void:
	if not FileAccess.file_exists(WALLPAPER_BACKUP_PATH):
		return
	var cfg := ConfigFile.new()
	if cfg.load(WALLPAPER_BACKUP_PATH) == OK:
		_saved_wallpaper_path = String(cfg.get_value("recovery", "original_wallpaper", ""))


func _clear_wallpaper_backup() -> void:
	_saved_wallpaper_path = ""
	if FileAccess.file_exists(WALLPAPER_BACKUP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(WALLPAPER_BACKUP_PATH))


func _resolve_to_os_image_path(path: String) -> String:
	if path.begins_with("res://"):
		var tex := AssetLoader.load_background(path)
		if tex != null:
			var img := tex.get_image()
			if img != null:
				var temp_user_path := "user://temp_wallpaper.png"
				if img.save_png(temp_user_path) == OK:
					return ProjectSettings.globalize_path(temp_user_path)
		if FileAccess.file_exists(path):
			var bytes := FileAccess.get_file_as_bytes(path)
			if not bytes.is_empty():
				var temp_raw := "user://temp_wallpaper." + path.get_extension()
				var fw := FileAccess.open(temp_raw, FileAccess.WRITE)
				if fw != null:
					fw.store_buffer(bytes)
					fw.close()
					return ProjectSettings.globalize_path(temp_raw)
		var globalized := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(globalized):
			return globalized
		return ""

	if path.begins_with("user://"):
		var globalized := ProjectSettings.globalize_path(path)
		return globalized if FileAccess.file_exists(globalized) else ""

	if FileAccess.file_exists(path):
		return path

	for prefix: String in ["res://assets/images/", "res://assets/backgrounds/", "res://"]:
		for ext: String in ["", ".png", ".jpg", ".jpeg", ".webp"]:
			var candidate: String = prefix + path + ext
			if ResourceLoader.exists(candidate) or FileAccess.file_exists(candidate):
				return _resolve_to_os_image_path(candidate)
	return ""


func _apply_windows_wallpaper(abs_path: String) -> bool:
	var escaped := abs_path.replace("/", "\\").replace("'", "''")
	var ps_script := """Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class VisualBeanWallpaper {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
}
"@
[VisualBeanWallpaper]::SystemParametersInfo(0x0014, 0, '%s', 0x01 -bor 0x02)
""" % escaped

	var script_user_path := "user://_set_wallpaper.ps1"
	var f := FileAccess.open(script_user_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(ps_script)
	f.close()

	var script_abs := ProjectSettings.globalize_path(script_user_path)
	var output: Array = []
	var code := OS.execute(
		"powershell",
		["-NoProfile", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass", "-File", script_abs],
		output,
		true
	)
	DirAccess.remove_absolute(script_abs)
	return code == 0
