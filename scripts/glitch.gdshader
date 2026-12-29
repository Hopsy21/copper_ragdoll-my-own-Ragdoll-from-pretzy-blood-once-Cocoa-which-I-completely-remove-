shader_type canvas_item;
uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear;
uniform float amt = 0.0;
uniform float red = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = SCREEN_UV;
	float t = floor(TIME * 14.0);
	float row = floor(uv.y * 36.0);
	float n = h(vec2(t, row));
	uv.x += step(1.0 - amt * 0.4, n) * (n - 0.5) * 0.12 * amt;
	float blk = h(vec2(t * 1.7, floor(uv.y * 9.0) + floor(uv.x * 5.0) * 13.0));
	uv += step(1.0 - amt * 0.08, blk) * vec2(0.03, -0.01);
	float ca = 0.008 * amt;
	vec3 c = vec3(texture(SCREEN_TEXTURE, uv + vec2(ca, 0.0)).r, texture(SCREEN_TEXTURE, uv).g, texture(SCREEN_TEXTURE, uv - vec2(ca, 0.0)).b);
	c *= mix(1.0, 0.85 + 0.15 * sin(SCREEN_UV.y * 900.0), clamp(amt * 1.5, 0.0, 1.0));
	c = mix(c, vec3(h(SCREEN_UV * 731.0 + TIME)), amt * 0.1);
	float vig = smoothstep(0.85, 0.25, distance(SCREEN_UV, vec2(0.5)));
	c = mix(c, c * vec3(0.9, 0.25, 0.25) * (0.4 + 0.6 * vig), red);
	COLOR = vec4(c, 1.0);
}
