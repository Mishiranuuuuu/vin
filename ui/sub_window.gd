extends Window
## Independent floating OS sub-window with its own background, characters, and dialogue box.

@onready var _bg_rect: TextureRect = $Root/Background
@onready var _char_layer: Control = $Root/CharacterLayer
@onready var _dialog_panel: PanelContainer = $Root/DialogPanel
@onready var _name_label: Label = $Root/DialogPanel/VBox/NameLabel
@onready var _text_label: RichTextLabel = $Root/DialogPanel/VBox/TextLabel

var _characters: Dictionary = {} # char_name -> TextureRect


func _ready() -> void:
	_dialog_panel.visible = false


func set_background(image_name: String) -> void:
	var tex := AssetLoader.load_background(image_name)
	_bg_rect.texture = tex


func show_character(char_name: String, image_name: String, x: float, y: float, scale_factor: float = 1.0) -> void:
	var sprite: TextureRect = _characters.get(char_name)
	if sprite == null:
		sprite = TextureRect.new()
		sprite.name = char_name
		sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_char_layer.add_child(sprite)
		_characters[char_name] = sprite

	var tex := AssetLoader.load_character(image_name)
	if tex != null:
		sprite.texture = tex
		var tex_size := tex.get_size()
		var h := 300.0 * scale_factor
		var w := (tex_size.x / maxf(tex_size.y, 1.0)) * h
		sprite.size = Vector2(w, h)
	sprite.position = Vector2(x, y)


func move_character(char_name: String, x: float, y: float) -> void:
	var sprite: TextureRect = _characters.get(char_name)
	if sprite != null:
		var tw := create_tween()
		tw.tween_property(sprite, "position", Vector2(x, y), 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func set_dialogue(speaker: String, text: String) -> void:
	_dialog_panel.visible = not text.is_empty()
	_name_label.text = speaker
	_name_label.visible = not speaker.is_empty()
	_text_label.text = text
