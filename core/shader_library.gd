class_name ShaderLibrary
extends RefCounted
## Built-in shader preset library and custom .gdshader loader for Vin Studio & Runtime.
## Every built-in preset compiles cleanly under Godot 4 GL Compatibility and supports
## both full-screen post-processing (hint_screen_texture) AND per-sprite targets
## (Background / Character TextureRects with alpha preservation).

const CUSTOM_SHADER_DIR := "res://assets/shaders"

static var _shader_cache: Dictionary = {} # key -> Shader

const PRESET_ORDER := [
	"glitch",
	"crt_vhs",
	"vignette",
	"blur",
	"flashback",
	"chromatic",
	"wave_distort",
	"hologram",
	"silhouette",
]

const PRESETS := {
	"glitch": {
		"label": "Glitch / Digital Tear",
		"description": "RGB split, horizontal tear bands, and static interference",
		"default_target": "screen",
		"params": [
			{"name": "speed", "label": "Speed", "type": "float", "default": 6.0, "min": 0.5, "max": 20.0, "step": 0.5},
			{"name": "block_size", "label": "Slice Density", "type": "float", "default": 28.0, "min": 6.0, "max": 80.0, "step": 1.0},
		],
	},
	"crt_vhs": {
		"label": "CRT / VHS Retro",
		"description": "Scanlines, phosphor color bleed, and subtle tape jitter",
		"default_target": "screen",
		"params": [
			{"name": "scanlines", "label": "Scanline Density", "type": "float", "default": 220.0, "min": 60.0, "max": 480.0, "step": 10.0},
			{"name": "jitter", "label": "Tape Jitter", "type": "float", "default": 0.35, "min": 0.0, "max": 1.0, "step": 0.05},
		],
	},
	"vignette": {
		"label": "Vignette / Darkness",
		"description": "Cinematic or horror edge darkening with custom tint",
		"default_target": "screen",
		"params": [
			{"name": "softness", "label": "Softness", "type": "float", "default": 0.45, "min": 0.05, "max": 0.95, "step": 0.05},
			{"name": "tint", "label": "Edge Color", "type": "color", "default": "#05030a"},
		],
	},
	"blur": {
		"label": "Blur / Depth of Field",
		"description": "Smooth radial blur (ideal on Background for focus shift)",
		"default_target": "background",
		"params": [
			{"name": "radius", "label": "Blur Radius", "type": "float", "default": 6.0, "min": 1.0, "max": 20.0, "step": 0.5},
		],
	},
	"flashback": {
		"label": "Flashback / Sepia",
		"description": "Warm nostalgic sepia grade with soft film grain",
		"default_target": "screen",
		"params": [
			{"name": "warmth", "label": "Warmth", "type": "float", "default": 0.85, "min": 0.0, "max": 1.0, "step": 0.05},
			{"name": "grain", "label": "Film Grain", "type": "float", "default": 0.25, "min": 0.0, "max": 1.0, "step": 0.05},
		],
	},
	"chromatic": {
		"label": "Chromatic Aberration",
		"description": "Radial RGB lens split for impact or tension",
		"default_target": "screen",
		"params": [
			{"name": "spread", "label": "RGB Spread", "type": "float", "default": 8.0, "min": 1.0, "max": 28.0, "step": 0.5},
		],
	},
	"wave_distort": {
		"label": "Dream / Wave Distort",
		"description": "Flowing sine-wave distortion for dreams, heat, or dizzy beats",
		"default_target": "screen",
		"params": [
			{"name": "frequency", "label": "Wave Frequency", "type": "float", "default": 18.0, "min": 4.0, "max": 60.0, "step": 1.0},
			{"name": "speed", "label": "Flow Speed", "type": "float", "default": 3.0, "min": 0.2, "max": 12.0, "step": 0.2},
		],
	},
	"hologram": {
		"label": "Hologram / Ghost",
		"description": "Translucent cyan scanline flicker (great on characters)",
		"default_target": "character",
		"params": [
			{"name": "scan_speed", "label": "Scan Speed", "type": "float", "default": 4.0, "min": 0.5, "max": 16.0, "step": 0.5},
			{"name": "tint", "label": "Glow Color", "type": "color", "default": "#4dd6ff"},
		],
	},
	"silhouette": {
		"label": "Silhouette / Outline",
		"description": "Mystery character silhouette with customizable rim outline",
		"default_target": "character",
		"params": [
			{"name": "outline_size", "label": "Outline Width", "type": "float", "default": 3.0, "min": 0.0, "max": 12.0, "step": 0.5},
			{"name": "fill_tint", "label": "Body Color", "type": "color", "default": "#0c0f18"},
			{"name": "rim_tint", "label": "Outline Color", "type": "color", "default": "#70bafa"},
		],
	},
}


static func clear_cache() -> void:
	_shader_cache.clear()


static func is_builtin(shader_name: String) -> bool:
	return PRESETS.has(shader_name)


static func get_display_label(shader_name: String) -> String:
	if PRESETS.has(shader_name):
		return String(PRESETS[shader_name]["label"])
	var base := shader_name.get_file().get_basename()
	return base.replace("_", " ").capitalize() if not base.is_empty() else "Shader"


static func get_default_target(shader_name: String) -> String:
	if PRESETS.has(shader_name):
		return String(PRESETS[shader_name].get("default_target", "screen"))
	return "screen"


static func list_custom_shaders() -> Array[String]:
	var results: Array[String] = []
	var da := DirAccess.open(CUSTOM_SHADER_DIR)
	if da == null:
		return results
	da.list_dir_begin()
	var f := da.get_next()
	while not f.is_empty():
		if not da.current_is_dir() and f.to_lower().ends_with(".gdshader"):
			results.append(f.get_basename())
		f = da.get_next()
	da.list_dir_end()
	results.sort()
	return results


static func list_all_shaders() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for pid in PRESET_ORDER:
		var info: Dictionary = PRESETS[pid]
		items.append({
			"id": pid,
			"label": String(info["label"]),
			"description": String(info["description"]),
			"default_target": String(info["default_target"]),
			"builtin": true,
		})
	for cname in list_custom_shaders():
		items.append({
			"id": cname,
			"label": get_display_label(cname) + " (Custom)",
			"description": "Custom shader from assets/shaders/%s.gdshader" % cname,
			"default_target": "screen",
			"builtin": false,
		})
	return items


static func resolve_custom_shader_path(shader_name: String) -> String:
	if shader_name.begins_with("res://") or shader_name.begins_with("user://"):
		return shader_name if FileAccess.file_exists(shader_name) or ResourceLoader.exists(shader_name) else ""
	var candidate := "%s/%s.gdshader" % [CUSTOM_SHADER_DIR, shader_name]
	if FileAccess.file_exists(candidate) or ResourceLoader.exists(candidate):
		return candidate
	var exact := "%s/%s" % [CUSTOM_SHADER_DIR, shader_name]
	if FileAccess.file_exists(exact) or ResourceLoader.exists(exact):
		return exact
	return ""


static func load_shader(shader_name: String, is_screen: bool) -> Shader:
	if shader_name.is_empty():
		return null
	var mode_tag := "screen" if is_screen else "sprite"
	var cache_key := "%s::%s" % [shader_name, mode_tag]
	if _shader_cache.has(cache_key):
		return _shader_cache[cache_key] as Shader

	if PRESETS.has(shader_name):
		var code := _build_preset_code(shader_name, is_screen)
		if code.is_empty():
			return null
		var sh := Shader.new()
		sh.code = code
		_shader_cache[cache_key] = sh
		return sh

	var path := resolve_custom_shader_path(shader_name)
	if path.is_empty():
		push_warning("[ShaderLibrary] Shader not found: %s" % shader_name)
		return null

	var loaded: Shader = null
	if ResourceLoader.exists(path):
		loaded = load(path) as Shader
	if loaded == null and FileAccess.file_exists(path):
		var raw := FileAccess.get_file_as_string(path)
		if not raw.is_empty():
			loaded = Shader.new()
			loaded.code = raw
	if loaded != null:
		_shader_cache[cache_key] = loaded
	return loaded


static func create_material(shader_name: String, is_screen: bool, intensity: float = 0.65, uniforms: Dictionary = {}) -> ShaderMaterial:
	var sh := load_shader(shader_name, is_screen)
	if sh == null:
		return null
	var mat := ShaderMaterial.new()
	mat.shader = sh
	# Apply schema defaults first, then user overrides
	for spec in get_shader_params_schema(shader_name):
		var pname := String(spec["name"])
		var val = uniforms.get(pname, spec.get("default", 0.0))
		mat.set_shader_parameter(pname, _coerce_uniform_value(val, String(spec.get("type", "float"))))
	# Also forward any extra user-supplied uniforms (for custom shaders)
	for k in uniforms.keys():
		var ks := String(k)
		if ks == "intensity":
			continue
		var v = uniforms[k]
		if v is String and String(v).begins_with("#"):
			mat.set_shader_parameter(ks, Color.from_string(String(v), Color.WHITE))
		else:
			mat.set_shader_parameter(ks, v)
	mat.set_shader_parameter("intensity", clampf(intensity, 0.0, 1.0))
	return mat


static func get_shader_params_schema(shader_name: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if PRESETS.has(shader_name):
		for p in PRESETS[shader_name].get("params", []):
			out.append((p as Dictionary).duplicate(true))
		return out

	var path := resolve_custom_shader_path(shader_name)
	if path.is_empty():
		return out
	var code := ""
	if FileAccess.file_exists(path):
		code = FileAccess.get_file_as_string(path)
	elif ResourceLoader.exists(path):
		var s := load(path) as Shader
		if s != null:
			code = s.code
	if code.is_empty():
		return out
	return parse_uniforms_from_code(code)


## Parses `uniform <type> <name> [: hints] [= default];` declarations from custom .gdshader code
## so Vin Studio automatically exposes sliders, toggles, and color pickers in the Inspector.
static func parse_uniforms_from_code(code: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rx := RegEx.new()
	rx.compile("uniform\\s+(float|int|bool|vec4)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::\\s*([^=;]+))?(?:=\\s*([^;]+))?\\s*;")
	for m in rx.search_all(code):
		var utype := m.get_string(1).strip_edges()
		var uname := m.get_string(2).strip_edges()
		var hints := m.get_string(3).strip_edges()
		var def_str := m.get_string(4).strip_edges()
		if uname == "intensity":
			continue
		var label := uname.replace("_", " ").capitalize()
		if utype == "float":
			var mn := 0.0
			var mx := 1.0
			var st := 0.05
			var range_rx := RegEx.new()
			range_rx.compile("hint_range\\s*\\(\\s*([-0-9.]+)\\s*,\\s*([-0-9.]+)(?:\\s*,\\s*([-0-9.]+))?\\s*\\)")
			var rm := range_rx.search(hints)
			if rm != null:
				mn = float(rm.get_string(1))
				mx = float(rm.get_string(2))
				if not rm.get_string(3).is_empty():
					st = float(rm.get_string(3))
				else:
					st = maxf(0.01, (mx - mn) / 100.0)
			var dv := float(def_str) if not def_str.is_empty() else clampf(0.5, mn, mx)
			out.append({"name": uname, "label": label, "type": "float", "default": dv, "min": mn, "max": mx, "step": st})
		elif utype == "int":
			var mn_i := 0
			var mx_i := 100
			var range_rx2 := RegEx.new()
			range_rx2.compile("hint_range\\s*\\(\\s*([-0-9]+)\\s*,\\s*([-0-9]+)")
			var rm2 := range_rx2.search(hints)
			if rm2 != null:
				mn_i = int(rm2.get_string(1))
				mx_i = int(rm2.get_string(2))
			var dvi := int(def_str) if not def_str.is_empty() else mn_i
			out.append({"name": uname, "label": label, "type": "int", "default": dvi, "min": mn_i, "max": mx_i, "step": 1})
		elif utype == "bool":
			var dvb := (def_str.to_lower() == "true")
			out.append({"name": uname, "label": label, "type": "bool", "default": dvb})
		elif utype == "vec4" and hints.contains("source_color"):
			var col := Color.WHITE
			var vrx := RegEx.new()
			vrx.compile("vec4\\s*\\(\\s*([-0-9.]+)\\s*,\\s*([-0-9.]+)\\s*,\\s*([-0-9.]+)(?:\\s*,\\s*([-0-9.]+))?\\s*\\)")
			var vm := vrx.search(def_str)
			if vm != null:
				var a := float(vm.get_string(4)) if not vm.get_string(4).is_empty() else 1.0
				col = Color(float(vm.get_string(1)), float(vm.get_string(2)), float(vm.get_string(3)), a)
			out.append({"name": uname, "label": label, "type": "color", "default": "#" + col.to_html(false)})
	return out


static func _coerce_uniform_value(val: Variant, utype: String) -> Variant:
	match utype:
		"color":
			if val is Color:
				return val
			return Color.from_string(String(val), Color.WHITE)
		"int":
			return int(val)
		"bool":
			return bool(val)
		_:
			return float(val)


static func target_slot_key(target: String, character: String = "") -> String:
	match target:
		"background":
			return "background"
		"character":
			return "character:" + character
		_:
			return "screen"


# ==============================================================================
# Built-in GL Compatibility CanvasItem Shader Generators (Screen & Sprite modes)
# ==============================================================================

static func _build_preset_code(preset_id: String, is_screen: bool) -> String:
	var header := "shader_type canvas_item;\n"
	if is_screen:
		header += "uniform sampler2D src_tex : hint_screen_texture, filter_linear_mipmap;\n"
	var sample_uv := "SCREEN_UV" if is_screen else "UV"
	var px_size := "SCREEN_PIXEL_SIZE" if is_screen else "TEXTURE_PIXEL_SIZE"
	var tex_id := "src_tex" if is_screen else "TEXTURE"

	match preset_id:
		"glitch":
			return header + """
uniform float intensity : hint_range(0.0, 1.0) = 0.65;
uniform float speed : hint_range(0.5, 20.0) = 6.0;
uniform float block_size : hint_range(6.0, 80.0) = 28.0;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void fragment() {
	vec2 base_uv = %s;
	vec2 px = %s;
	float t = floor(TIME * speed);
	float band = floor(UV.y * block_size);
	float n = hash11(band + t * 17.3);
	float trigger = step(1.0 - intensity * 0.45, n);
	float shift = (hash11(band * 3.1 + t) - 0.5) * 34.0 * intensity * trigger * px.x;
	float chroma = (2.0 + 10.0 * intensity) * px.x;

	vec4 orig = texture(%s, base_uv);
	float r = texture(%s, base_uv + vec2(shift + chroma, 0.0)).r;
	float g = texture(%s, base_uv + vec2(shift, 0.0)).g;
	float b = texture(%s, base_uv + vec2(shift - chroma, 0.0)).b;
	float a = texture(%s, base_uv + vec2(shift, 0.0)).a;
	vec3 col = vec3(r, g, b);
	float scan = sin(UV.y * 280.0 + TIME * 12.0) * 0.05 * intensity;
	col += scan * trigger;
	COLOR = vec4(mix(orig.rgb, col, clamp(intensity * 1.25, 0.0, 1.0)), %s);
}
""" % [sample_uv, px_size, tex_id, tex_id, tex_id, tex_id, tex_id, "1.0" if is_screen else "max(orig.a, a)"]

		"crt_vhs":
			return header + """
uniform float intensity : hint_range(0.0, 1.0) = 0.65;
uniform float scanlines : hint_range(60.0, 480.0) = 220.0;
uniform float jitter : hint_range(0.0, 1.0) = 0.35;

float hash11(float p) {
	return fract(sin(p * 127.1) * 43758.5453);
}

void fragment() {
	vec2 base_uv = %s;
	vec2 px = %s;
	float jit = (hash11(floor(UV.y * 90.0) + floor(TIME * 24.0)) - 0.5) * 4.0 * jitter * intensity * px.x;
	float sep = 2.2 * intensity * px.x;
	vec4 orig = texture(%s, base_uv);
	float r = texture(%s, base_uv + vec2(jit + sep, 0.0)).r;
	float g = texture(%s, base_uv + vec2(jit, 0.0)).g;
	float b = texture(%s, base_uv + vec2(jit - sep, 0.0)).b;
	vec3 col = vec3(r, g, b);
	float sl = 1.0 - (0.28 * intensity) * (0.5 + 0.5 * sin(UV.y * scanlines * 3.14159));
	col *= sl;
	vec2 d = UV - vec2(0.5);
	float vig = 1.0 - dot(d, d) * 0.85 * intensity;
	col *= clamp(vig, 0.15, 1.0);
	COLOR = vec4(mix(orig.rgb, col, intensity), %s);
}
""" % [sample_uv, px_size, tex_id, tex_id, tex_id, tex_id, "1.0" if is_screen else "orig.a"]

		"vignette":
			return header + """
uniform float intensity : hint_range(0.0, 1.0) = 0.7;
uniform float softness : hint_range(0.05, 0.95) = 0.45;
uniform vec4 tint : source_color = vec4(0.02, 0.01, 0.04, 1.0);

void fragment() {
	vec4 orig = texture(%s, %s);
	float dist = distance(UV, vec2(0.5)) * 1.4142;
	float edge = smoothstep(max(0.05, 0.95 - intensity * 0.65), 1.05 + softness * 0.35, dist);
	vec3 col = mix(orig.rgb, tint.rgb, clamp(edge * intensity * 1.35, 0.0, 0.96));
	COLOR = vec4(col, %s);
}
""" % [tex_id, sample_uv, "1.0" if is_screen else "orig.a"]

		"blur":
			return header + """
uniform float intensity : hint_range(0.0, 1.0) = 0.65;
uniform float radius : hint_range(1.0, 20.0) = 6.0;

void fragment() {
	vec2 base_uv = %s;
	vec2 px = %s * radius * intensity;
	vec4 sum = texture(%s, base_uv) * 0.20;
	sum += texture(%s, base_uv + vec2(px.x, 0.0)) * 0.10;
	sum += texture(%s, base_uv + vec2(-px.x, 0.0)) * 0.10;
	sum += texture(%s, base_uv + vec2(0.0, px.y)) * 0.10;
	sum += texture(%s, base_uv + vec2(0.0, -px.y)) * 0.10;
	sum += texture(%s, base_uv + vec2(px.x, px.y) * 0.707) * 0.10;
	sum += texture(%s, base_uv + vec2(-px.x, px.y) * 0.707) * 0.10;
	sum += texture(%s, base_uv + vec2(px.x, -px.y) * 0.707) * 0.10;
	sum += texture(%s, base_uv + vec2(-px.x, -px.y) * 0.707) * 0.10;
	COLOR = vec4(sum.rgb, %s);
}
""" % [sample_uv, px_size, tex_id, tex_id, tex_id, tex_id, tex_id, tex_id, tex_id, tex_id, tex_id, "1.0" if is_screen else "sum.a"]

		"flashback":
			return header + """
uniform float intensity : hint_range(0.0, 1.0) = 0.75;
uniform float warmth : hint_range(0.0, 1.0) = 0.85;
uniform float grain : hint_range(0.0, 1.0) = 0.25;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec4 orig = texture(%s, %s);
	float lum = dot(orig.rgb, vec3(0.299, 0.587, 0.114));
	vec3 sepia = vec3(lum * 1.12, lum * 0.95, lum * 0.72);
	vec3 graded = mix(vec3(lum), sepia, warmth);
	float g = (hash21(UV * 320.0 + fract(TIME * 7.0)) - 0.5) * 0.14 * grain;
	graded += g;
	float dist = distance(UV, vec2(0.5)) * 1.4142;
	graded *= mix(1.0, clamp(1.0 - dist * 0.42, 0.45, 1.0), intensity);
	COLOR = vec4(mix(orig.rgb, graded, intensity), %s);
}
""" % [tex_id, sample_uv, "1.0" if is_screen else "orig.a"]

		"chromatic":
			return header + """
uniform float intensity : hint_range(0.0, 1.0) = 0.65;
uniform float spread : hint_range(1.0, 28.0) = 8.0;

void fragment() {
	vec2 base_uv = %s;
	vec2 dir = (UV - vec2(0.5)) * 2.0;
	vec2 off = dir * spread * intensity * %s;
	vec4 orig = texture(%s, base_uv);
	float r = texture(%s, base_uv + off).r;
	float g = orig.g;
	float b = texture(%s, base_uv - off).b;
	COLOR = vec4(mix(orig.rgb, vec3(r, g, b), clamp(intensity * 1.2, 0.0, 1.0)), %s);
}
""" % [sample_uv, px_size, tex_id, tex_id, tex_id, "1.0" if is_screen else "orig.a"]

		"wave_distort":
			return header + """
uniform float intensity : hint_range(0.0, 1.0) = 0.55;
uniform float frequency : hint_range(4.0, 60.0) = 18.0;
uniform float speed : hint_range(0.2, 12.0) = 3.0;

void fragment() {
	vec2 base_uv = %s;
	vec2 px = %s;
	float wx = sin(UV.y * frequency + TIME * speed) * 14.0 * intensity * px.x;
	float wy = cos(UV.x * frequency * 0.7 + TIME * speed * 0.85) * 8.0 * intensity * px.y;
	vec4 col = texture(%s, base_uv + vec2(wx, wy));
	COLOR = vec4(col.rgb, %s);
}
""" % [sample_uv, px_size, tex_id, "1.0" if is_screen else "col.a"]

		"hologram":
			return header + """
uniform float intensity : hint_range(0.0, 1.0) = 0.75;
uniform float scan_speed : hint_range(0.5, 16.0) = 4.0;
uniform vec4 tint : source_color = vec4(0.30, 0.84, 1.0, 1.0);

void fragment() {
	vec2 base_uv = %s;
	vec2 px = %s;
	float wave = sin(UV.y * 140.0 - TIME * scan_speed * 6.0) * 0.5 + 0.5;
	float flicker = 0.88 + 0.12 * sin(TIME * 23.0);
	float jitter = sin(UV.y * 24.0 + TIME * scan_speed * 3.0) * 2.5 * intensity * px.x;
	vec4 orig = texture(%s, base_uv + vec2(jitter, 0.0));
	float lum = dot(orig.rgb, vec3(0.299, 0.587, 0.114));
	vec3 holo = tint.rgb * (0.45 + lum * 0.95) * (0.75 + 0.35 * wave) * flicker;
	vec3 out_rgb = mix(orig.rgb, holo, intensity);
	float out_a = %s;
	COLOR = vec4(out_rgb, out_a);
}
""" % [sample_uv, px_size, tex_id, "1.0" if is_screen else "orig.a * mix(1.0, 0.72 + 0.24 * wave, intensity)"]

		"silhouette":
			if is_screen:
				return header + """
uniform float intensity : hint_range(0.0, 1.0) = 0.8;
uniform float outline_size : hint_range(0.0, 12.0) = 3.0;
uniform vec4 fill_tint : source_color = vec4(0.047, 0.059, 0.094, 1.0);
uniform vec4 rim_tint : source_color = vec4(0.439, 0.729, 0.980, 1.0);

void fragment() {
	vec2 base_uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE * max(1.0, outline_size);
	vec4 orig = texture(src_tex, base_uv);
	float l0 = dot(orig.rgb, vec3(0.299, 0.587, 0.114));
	float lx = dot(texture(src_tex, base_uv + vec2(px.x, 0.0)).rgb, vec3(0.299, 0.587, 0.114));
	float ly = dot(texture(src_tex, base_uv + vec2(0.0, px.y)).rgb, vec3(0.299, 0.587, 0.114));
	float edge = clamp((abs(l0 - lx) + abs(l0 - ly)) * 5.0, 0.0, 1.0);
	vec3 styled = mix(fill_tint.rgb, rim_tint.rgb, edge);
	COLOR = vec4(mix(orig.rgb, styled, intensity), 1.0);
}
"""
			else:
				return header + """
uniform float intensity : hint_range(0.0, 1.0) = 0.85;
uniform float outline_size : hint_range(0.0, 12.0) = 3.0;
uniform vec4 fill_tint : source_color = vec4(0.047, 0.059, 0.094, 1.0);
uniform vec4 rim_tint : source_color = vec4(0.439, 0.729, 0.980, 1.0);

void fragment() {
	vec4 orig = texture(TEXTURE, UV);
	vec2 px = TEXTURE_PIXEL_SIZE * outline_size;
	float neigh = 0.0;
	if (outline_size > 0.01) {
		neigh = max(neigh, texture(TEXTURE, UV + vec2(px.x, 0.0)).a);
		neigh = max(neigh, texture(TEXTURE, UV + vec2(-px.x, 0.0)).a);
		neigh = max(neigh, texture(TEXTURE, UV + vec2(0.0, px.y)).a);
		neigh = max(neigh, texture(TEXTURE, UV + vec2(0.0, -px.y)).a);
		neigh = max(neigh, texture(TEXTURE, UV + vec2(px.x, px.y) * 0.707).a);
		neigh = max(neigh, texture(TEXTURE, UV + vec2(-px.x, px.y) * 0.707).a);
		neigh = max(neigh, texture(TEXTURE, UV + vec2(px.x, -px.y) * 0.707).a);
		neigh = max(neigh, texture(TEXTURE, UV + vec2(-px.x, -px.y) * 0.707).a);
	}
	float rim = clamp(neigh - orig.a, 0.0, 1.0);
	vec3 body = mix(orig.rgb, fill_tint.rgb, intensity);
	vec3 col = mix(body, rim_tint.rgb, rim * intensity);
	float out_a = max(orig.a, rim * intensity);
	COLOR = vec4(col, out_a);
}
"""

	return ""
