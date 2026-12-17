shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec2 p = UV;
	float tide = sin(p.x * 0.063 + p.y * 0.121 - TIME * 0.84);
	float crossing = sin(p.x * 0.082 - p.y * 0.164 + TIME * 0.56 + tide * 0.82);
	float crest = smoothstep(0.64, 1.0, tide * 0.60 + crossing * 0.40);
	float broken = 0.58 + 0.42 * sin(p.x * 0.094 + TIME * 0.24);
	float alpha = COLOR.a * (0.16 + crest * broken * 0.57);
	COLOR = vec4(mix(vec3(0.10, 0.22, 0.27), vec3(0.44, 0.68, 0.67), crest), alpha);
}
