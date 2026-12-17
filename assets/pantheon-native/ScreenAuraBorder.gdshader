shader_type canvas_item;
render_mode unshaded;

uniform vec4 aura_color : source_color = vec4(0.92, 0.19, 0.11, 1.0);
uniform float surge : hint_range(0.0, 1.0) = 0.0;
uniform float lightning : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float time = TIME * (0.16 + lightning * 0.13);
	float edge = UV.y * 0.135;
	float field = texture(TEXTURE, fract(vec2(UV.x * 2.0 + time, UV.y * 0.65 + time * 0.68))).r;
	float crown = texture(TEXTURE, fract(vec2(UV.x * 2.8 - time * 0.62, time * 0.34))).r;
	float reach = 0.027 + crown * (0.046 + surge * 0.035);
	float veil = 1.0 - smoothstep(0.008, reach + 0.025, edge);
	float fire = smoothstep(0.30, 0.80, field - edge * 2.0) * veil;
	float strand = 1.0 - smoothstep(0.001, 0.0045, abs(edge - (0.008 + field * (0.013 + lightning * 0.018))));
	float arc = strand * smoothstep(0.28, 0.65, crown) * (0.31 + lightning * 0.49);
	float light = min(1.0, fire * 0.85 + arc);
	float dark = (1.0 - smoothstep(0.0, 0.067, edge)) * 0.57;
	vec3 lit = mix(aura_color.rgb * 0.58, aura_color.rgb, light);
	lit = mix(lit, vec3(1.0, 0.90, 0.79), arc * 0.53 + fire * surge * 0.19);
	COLOR = vec4(mix(vec3(0.027, 0.010, 0.018), lit, min(1.0, veil * 0.50 + light)), max(dark, veil * (0.11 + fire * 0.50 + arc * 0.37) * (0.73 + surge * 0.45)));
}
