shader_type canvas_item;
uniform float flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 pixel = COLOR;
	COLOR = vec4(mix(pixel.rgb, vec3(1.6, 1.45, 1.15), flash), pixel.a);
}

