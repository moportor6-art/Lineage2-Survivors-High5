shader_type canvas_item;
// Suelo real de L2: mezcla las texturas del cliente usando las máscaras de terreno del mapa.

uniform sampler2D m1 : filter_linear, repeat_disable;
uniform sampler2D m2 : filter_linear, repeat_disable;
uniform sampler2D m3 : filter_linear, repeat_disable;
uniform sampler2D base_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D l0 : filter_linear_mipmap, repeat_enable;
uniform sampler2D l1 : filter_linear_mipmap, repeat_enable;
uniform sampler2D l2 : filter_linear_mipmap, repeat_enable;
uniform sampler2D l3 : filter_linear_mipmap, repeat_enable;
uniform sampler2D l4 : filter_linear_mipmap, repeat_enable;
uniform sampler2D l5 : filter_linear_mipmap, repeat_enable;
uniform sampler2D l6 : filter_linear_mipmap, repeat_enable;
uniform sampler2D l7 : filter_linear_mipmap, repeat_enable;
uniform sampler2D l8 : filter_linear_mipmap, repeat_enable;
uniform float mask_world = 10240.0;  // píxeles del mundo que cubre la máscara
uniform float tex_world = 320.0;     // tamaño de repetición de las texturas
uniform bool sea = false;
uniform float t = 0.0;

varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec2 muv = world / mask_world;
	vec2 tuv = world / tex_world;
	vec4 a = vec4(0.0);
	vec4 b = vec4(0.0);
	vec4 c = vec4(0.0);
	if (muv.x >= 0.0 && muv.y >= 0.0 && muv.x <= 1.0 && muv.y <= 1.0) {
		// dentro del mapa
		a = texture(m1, muv);
		b = texture(m2, muv);
		c = texture(m3, muv);
	}
	vec3 col = texture(base_tex, tuv).rgb;
	col = mix(col, texture(l0, tuv).rgb, a.r);
	col = mix(col, texture(l1, tuv).rgb, a.g);
	col = mix(col, texture(l2, tuv).rgb, a.b);
	col = mix(col, texture(l3, tuv).rgb, a.a);
	col = mix(col, texture(l4, tuv).rgb, b.r);
	col = mix(col, texture(l5, tuv).rgb, b.g);
	col = mix(col, texture(l6, tuv).rgb, b.b);
	col = mix(col, texture(l7, tuv).rgb, b.a);
	col = mix(col, texture(l8, tuv).rgb, c.r);
	if (sea) {
		float land = c.g;
		float w = sin(world.x * 0.013 + t * 1.3) * cos(world.y * 0.011 - t * 0.9);
		vec3 water = vec3(0.10, 0.25, 0.33) + w * 0.025;
		vec3 shore = mix(water, vec3(0.55, 0.52, 0.40), smoothstep(0.0, 0.35, land));
		col = mix(shore, col, smoothstep(0.3, 0.7, land));
	}
	COLOR = vec4(col * 0.92, 1.0);
}
