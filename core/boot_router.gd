extends Node
## Lightweight startup router:
## - In Godot Editor / Studio builds -> launches Vin Studio (res://studio/studio.tscn)
## - In exported VinPlayer builds    -> launches the VN Game Player (res://ui/main.tscn)


func _ready() -> void:
	if OS.has_feature("vin_player") or GameBootstrap.is_packaged_game or not ResourceLoader.exists("res://studio/studio.tscn"):
		get_tree().call_deferred("change_scene_to_file", "res://ui/main.tscn")
	else:
		get_tree().call_deferred("change_scene_to_file", "res://studio/studio.tscn")
