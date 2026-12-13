shader_type canvas_item;
// Blurs and darkens everything drawn below this node.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float blur_level : hint_range(0.0, 5.0) = 2.2;
uniform vec4 tint : source_color = vec4(0.04, 0.06, 0.12, 0.55);

void fragment() {
	vec3 color = textureLod(screen_texture, SCREEN_UV, blur_level).rgb;
	COLOR = vec4(mix(color, tint.rgb, tint.a), COLOR.a);
}
