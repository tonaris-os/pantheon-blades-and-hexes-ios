shader_type canvas_item;
render_mode unshaded;

uniform vec4 rim_tint : source_color = vec4(1.0, 0.66, 0.31, 1.0);
uniform float rim_strength = 0.7;
uniform float flash = 0.0;

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	vec2 step = TEXTURE_PIXEL_SIZE * 1.45;
	float edge = max(max(texture(TEXTURE, UV + vec2(step.x, 0.0)).a,
		texture(TEXTURE, UV - vec2(step.x, 0.0)).a),
		max(texture(TEXTURE, UV + vec2(0.0, step.y)).a,
		texture(TEXTURE, UV - vec2(0.0, step.y)).a));
	float pulse = 0.72 + sin(TIME * 3.1) * 0.28;
	float rim = max(0.0, edge - art.a) * rim_strength * pulse;
	vec3 lit = mix(art.rgb, vec3(1.0), flash);
	float opacity = max(art.a, rim);
	COLOR = vec4(mix(rim_tint.rgb, lit, smoothstep(0.12, 0.92, art.a)), opacity);
}
