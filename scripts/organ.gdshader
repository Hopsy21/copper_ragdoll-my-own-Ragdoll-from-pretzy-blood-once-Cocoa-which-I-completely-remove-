shader_type spatial;
render_mode cull_disabled;
uniform vec4 albedo : source_color = vec4(0.8, 0.3, 0.35, 1.0);
uniform float vein = 0.3;
uniform float marble = 0.0;
uniform float use_vcol = 0.0;
uniform float wobble = 0.0;
uniform float phase = 0.0;
varying vec3 v_wpos;
void vertex() {
	if (wobble > 0.0) {
		float w = sin(TIME * 3.1 + phase + VERTEX.y * 2.0) * 0.6 + sin(TIME * 4.7 + phase * 1.7 + VERTEX.x * 2.5) * 0.4;
		VERTEX += NORMAL * w * wobble + vec3(sin(TIME * 2.3 + phase), cos(TIME * 1.9 + phase), 0.0) * wobble * 0.6;
	}
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 c = mix(albedo.rgb, COLOR.rgb, use_vcol);
	float n = sin(v_wpos.x * 210.0 + sin(v_wpos.y * 170.0) * 2.0) * sin(v_wpos.z * 190.0 + v_wpos.y * 80.0);
	c *= mix(0.9 + 0.12 * n, 1.0, use_vcol);
	float v = 1.0 - smoothstep(0.0, 0.08, abs(sin(v_wpos.x * 90.0 + 3.0 * sin(v_wpos.y * 60.0 + v_wpos.z * 40.0))));
	c = mix(c, c * vec3(0.55, 0.25, 0.4), v * vein);
	if (marble > 0.0) {
		// maso: vlákna + tuk
		vec3 q = v_wpos * 160.0;
		float fib = 0.5 + 0.5 * sin(q.y * 1.7 + 0.6 * sin(q.x * 0.9) + 0.4 * sin(q.z * 1.3));
		float blot = 0.5 + 0.5 * sin(q.x * 0.31 + 2.0 * sin(q.z * 0.27)) * sin(q.y * 0.23 + q.z * 0.19);
		vec3 m = mix(vec3(0.55, 0.07, 0.1), vec3(0.8, 0.22, 0.26), fib * 0.6 + blot * 0.4);
		m = mix(m, vec3(0.96, 0.84, 0.8), smoothstep(0.8, 0.95, blot) * 0.8);
		c = mix(c, m, marble);
	}
	if (!FRONT_FACING) c *= 0.75;
	// šťavnatý kreslený lesk: světlý okraj a trochu vlastního světla, ať orgány ve tmě nešednou
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	EMISSION = c * 0.16 * use_vcol + c * rim * 0.35 * use_vcol;
	ALBEDO = c; ROUGHNESS = 0.22; SPECULAR = 0.6;
}
