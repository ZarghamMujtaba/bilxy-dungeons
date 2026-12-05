shader_type spatial;
render_mode cull_disabled, vertex_lighting;

uniform vec3 color : source_color;
uniform vec3 color2 : source_color;
uniform sampler2D noise;
uniform float noiseScale = 20.0;

varying vec3 bladeCol;

void vertex() {
	vec3 worldPos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float n = texture(noise, worldPos.xz / noiseScale).r;
	bladeCol = mix(color, color2, 1.0 - UV.y) * mix(color, color2, n);
}

void fragment() {
	ALBEDO = bladeCol;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}