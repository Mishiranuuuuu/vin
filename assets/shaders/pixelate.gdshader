shader_type canvas_item;
// Example custom Vin Studio post-processing shader!
// Drop any .gdshader file into res://assets/shaders/ and Vin Studio will
// automatically list it in Assets & Inspector with live controls for its uniforms.

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float intensity : hint_range(0.0, 1.0) = 0.65;
uniform float pixel_size : hint_range(2.0, 24.0) = 8.0;
uniform bool grayscale = false;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * max(1.0, pixel_size * intensity);
	vec2 snapped_uv = floor(SCREEN_UV / px) * px + px * 0.5;
	vec4 orig = texture(screen_tex, SCREEN_UV);
	vec4 pix = texture(screen_tex, snapped_uv);
	vec3 col = mix(orig.rgb, pix.rgb, step(0.01, intensity));
	if (grayscale) {
		float l = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(l), intensity);
	}
	COLOR = vec4(col, 1.0);
}
