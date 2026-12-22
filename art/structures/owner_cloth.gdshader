shader_type canvas_item;

uniform vec4 cloth_dark : source_color;
uniform vec4 cloth_base : source_color;

varying vec4 sprite_modulate;

void vertex() {
	sprite_modulate = COLOR;
}

void fragment() {
	vec4 texel = texture(TEXTURE, UV);
	// These two RGB values are reserved for cloth in the blue castle and tower art.
	if (distance(texel.rgb, vec3(38.0, 67.0, 154.0) / 255.0) < 0.001) {
		texel.rgb = cloth_dark.rgb;
	} else if (distance(texel.rgb, vec3(59.0, 111.0, 224.0) / 255.0) < 0.001) {
		texel.rgb = cloth_base.rgb;
	}
	COLOR = texel * sprite_modulate;
}
