shader_type spatial;
render_mode cull_disabled;
// Vrstvy textury: základ -> monokly -> ruměnec/nevolnost -> oči -> pusa -> slzy
uniform sampler2D base_tex : source_color, filter_linear_mipmap;
uniform sampler2D eyes_tex : source_color, filter_linear_mipmap;
uniform sampler2D mouth_tex : source_color, filter_linear_mipmap;
uniform sampler2D mono_l_tex : source_color, filter_linear_mipmap;
uniform sampler2D mono_r_tex : source_color, filter_linear_mipmap;
uniform sampler2D tears_tex : source_color, filter_linear_mipmap;
uniform sampler2D blush_tex : source_color, filter_linear_mipmap;
uniform sampler2D nausea_tex : source_color, filter_linear_mipmap;
uniform float mono_l_on = 0.0;
uniform float mono_r_on = 0.0;
uniform float tears_on = 0.0;
uniform float blush_on = 0.0;
uniform float nausea_on = 0.0;

// rány v 3D: promáčkliny (typ 0) a řezy (typ 1), souřadnice v prostoru modelu
const int MAXW = 24;
uniform int wound_n = 0;
uniform vec4 w_a[MAXW];   // střed / začátek řezu, w = poloměr
uniform vec4 w_b[MAXW];   // konec řezu, w = typ
uniform vec4 w_n[MAXW];   // směr dovnitř, w = hloubka
const int MAXI = 8;
uniform int infl_n = 0;
uniform vec4 inf_a[MAXI];     // střed (svět), w = poloměr
uniform float inf_amt[MAXI];
uniform float rad_on = 0.0;
uniform float rage_on = 0.0;
uniform float char_amt = 0.0;
uniform float burn_on = 0.0;
uniform float shock_on = 0.0;
uniform float drown_on = 0.0;
uniform float freeze_amt = 0.0;
uniform float sock_l = 0.0;
uniform float sock_r = 0.0;
uniform vec2 sock_ctr_l = vec2(0.5615234, 0.2109375);
uniform vec2 sock_ctr_r = vec2(0.8115234, 0.2109375);
uniform float sock_rad = 0.115;
vec3 socket(vec3 c, vec2 uv, vec2 ctr, float on) {
	float d = distance(uv, ctr) / sock_rad;
	if (on < 0.5 || d > 1.0) return c;
	vec3 s = mix(vec3(0.05, 0.0, 0.01), vec3(0.45, 0.02, 0.06), smoothstep(0.35, 0.85, d));
	s = mix(s, vec3(0.06, 0.0, 0.02), step(0.88, d));
	return s;
}
uniform float acid_on = 0.0;
// oholení strojkem: body ve světě (w = poloměr) + celkově holá
const int MAXS = 48;
uniform int shave_n = 0;
uniform vec4 sh_p[MAXS];
uniform float bald_all = 0.0;
uniform float clip_on = 0.0;
uniform float melt = 0.0;
uniform vec3 melt_c = vec3(0.0);
uniform vec4 hole_c = vec4(0.0);
uniform vec3 hole_n = vec3(0.0, 0.0, 1.0);
uniform vec3 hole_u = vec3(0.0, 1.0, 0.0);
uniform vec2 hole_sz = vec2(0.09, 0.08);
uniform vec4 clip_plane = vec4(0.0, 0.0, 1.0, 0.0);
varying vec3 v_wp;
varying float v_infl;
varying float v_cut;
varying float v_dent;
varying float v_melt;

void vertex() {
	float wc = 0.0; float wd = 0.0;
	vec3 P = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; vec3 P0 = P;
	for (int i = 0; i < wound_n; i++) {
		vec3 a = w_a[i].xyz; vec3 b = w_b[i].xyz; float r = w_a[i].w;
		vec3 ab = b - a; float t = clamp(dot(P - a, ab) / max(dot(ab, ab), 1e-8), 0.0, 1.0);
		float d = length(P - (a + ab * t));
		if (w_b[i].w > 0.5) {
			float f = 1.0 - smoothstep(0.0, r, d);
			f *= pow(sin(t * 3.14159), 0.6);
			P += w_n[i].xyz * w_n[i].w * f * f;
			wc = max(wc, f);
		} else {
			float f = 1.0 - smoothstep(0.0, r, d);
			float rim = smoothstep(r * 0.55, r, d) * (1.0 - smoothstep(r, r * 1.5, d));
			P += w_n[i].xyz * w_n[i].w * (f * f * (3.0 - 2.0 * f) - rim * 0.3);
			wd = max(wd, f * min(1.0, w_n[i].w / max(r * 0.25, 1e-5)));
		}
	}
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float inf = 0.0;
	for (int i = 0; i < infl_n; i++) {
		float d = distance(P0, inf_a[i].xyz);
		float f = 1.0 - smoothstep(0.0, inf_a[i].w, d);
		f = f * f * (3.0 - 2.0 * f);
		P += normalize(P0 - inf_a[i].xyz + vec3(1e-5)) * inf_amt[i] * f;
		inf = max(inf, f * clamp(inf_amt[i] * 12.0, 0.0, 1.0));
	}
	v_infl = inf;
	if (melt > 0.0) {
		// rozpouštění zaživa: tělo se slévá k zemi a roztéká do louže
		float h = max(P.y - melt_c.y, 0.0);
		float drip = 0.5 + 0.5 * sin(P.x * 40.0 + TIME * 0.8) * sin(P.z * 37.0 - TIME * 0.6);
		float m = clamp(melt * (0.7 + 0.5 * drip), 0.0, 1.0);
		P.y = melt_c.y + h * (1.0 - m * 0.92);
		vec2 o = P.xz - melt_c.xz;
		P.xz += normalize(o + vec2(1e-4)) * m * m * (0.18 + 0.25 * (1.0 - clamp(h * 1.5, 0.0, 1.0)));
		v_melt = m;
	}
	VERTEX += (inverse(MODEL_MATRIX) * vec4(P - P0, 0.0)).xyz;
	v_cut = wc; v_dent = wd; v_wp = P;
}

vec3 lay(vec3 c, sampler2D t, vec2 uv, float on) { vec4 l = texture(t, uv); return mix(c, l.rgb, l.a * on); }

void fragment() {
	if (clip_on > 0.5 && dot(v_wp, clip_plane.xyz) > clip_plane.w) discard;
	float hrim = 0.0;
	if (hole_c.w > 0.0) {
		vec3 hd = v_wp - hole_c.xyz;
		if (dot(hd, hole_n) > -0.02 && (FRONT_FACING || dot(hd, hole_n) > -0.005)) {   // jen přední stěna – zadní zůstane vidět (žádné průhledné místo)
			vec3 hr = normalize(cross(hole_n, hole_u));
			float ex = dot(hd, hr) / (hole_sz.x * hole_c.w + 0.004);
			float ey = dot(hd, hole_u) / hole_sz.y;
			float he = ex * ex + ey * ey;
			if (he < 1.0) discard;
			hrim = 1.0 - smoothstep(1.0, 1.6, he);
		}
	}
	vec3 c = texture(base_tex, UV).rgb;
	float shv = bald_all;
	for (int i = 0; i < shave_n; i++) {
		float d = distance(v_wp, sh_p[i].xyz);
		shv = max(shv, 1.0 - smoothstep(sh_p[i].w * 0.6, sh_p[i].w, d));
	}
	if (shv > 0.0) {
		float stub = 0.5 + 0.5 * sin(UV.x * 900.0) * sin(UV.y * 870.0);
		// oholené: zachová texturu (obličej, kresba), jen kratší a tmavší srst se strništěm
		vec3 skin = c * mix(vec3(0.92, 0.8, 0.74), vec3(0.72, 0.58, 0.52), stub * 0.5) + vec3(0.06, 0.03, 0.03);
		c = mix(c, skin, shv * 0.85);
	}
	c = lay(c, nausea_tex, UV, nausea_on);
	c = lay(c, mono_l_tex, UV, mono_l_on);
	c = lay(c, mono_r_tex, UV, mono_r_on);
	c = lay(c, blush_tex, UV, blush_on);
	c = lay(c, eyes_tex, UV, 1.0);
	c = lay(c, mouth_tex, UV, 1.0);
	c = socket(c, UV, sock_ctr_l, sock_l);
	c = socket(c, UV, sock_ctr_r, sock_r);
	c = lay(c, tears_tex, UV, tears_on);
	// podlitina v promáčklině
	c = mix(c, c * vec3(0.55, 0.3, 0.45), clamp(v_dent, 0.0, 1.0) * 0.75);
	// řez: kreslený styl — černý obrys, plná červená, tmavé jádro, světlý odlesk
	float outl = step(0.22, v_cut);
	float inner = step(0.36, v_cut);
	float core = step(0.8, v_cut);
	float hl = step(0.5, v_cut) * (1.0 - step(0.58, v_cut));
	vec3 cutc = mix(vec3(0.05, 0.0, 0.02), vec3(0.86, 0.08, 0.16), inner);
	cutc = mix(cutc, vec3(1.0, 0.55, 0.6), hl * 0.8);
	cutc = mix(cutc, vec3(0.35, 0.0, 0.05), core);
	c = mix(c, cutc, outl);
	float cut = inner;
	// promáčklina: kreslený obrys podlitiny
	float dring = step(0.18, v_dent) * (1.0 - step(0.26, v_dent));
	c = mix(c, vec3(0.3, 0.1, 0.25), dring * 0.6);
	// nafouknutá kůže je napnutá a lesklejší, trochu růžovější
	c = mix(c, c * vec3(1.08, 0.86, 0.9), v_infl * 0.6);
	// radiace: nazelenalá kůže
	c = mix(c, c * vec3(0.7, 1.15, 0.55), rad_on * 0.6);
	// injekce: zuřivá – rudá kůže, naběhlé žíly, svítící oči
	vec3 remis = vec3(0.0);
	if (rage_on > 0.0) {
		float pulse = 0.5 + 0.5 * sin(TIME * 9.0);
		c = mix(c, c * vec3(1.35, 0.5, 0.45), rage_on * 0.65);
		vec2 q = UV * vec2(22.0, 18.0);
		float w1 = abs(sin(q.x + 2.2 * sin(q.y * 0.7) + 1.3 * sin(q.x * 0.31 + q.y * 0.5)));
		float w2 = abs(sin(q.y * 1.1 + 2.0 * sin(q.x * 0.6 + 1.7)));
		float vein = max(1.0 - smoothstep(0.0, 0.16, w1), 1.0 - smoothstep(0.0, 0.11, w2));
		float patch = smoothstep(0.1, 0.7, sin(UV.x * 13.0 + 1.0) * sin(UV.y * 11.0 + 2.0) * 0.5 + 0.5);
		vein *= patch * rage_on * (1.0 - texture(eyes_tex, UV).a) * (1.0 - texture(mouth_tex, UV).a);
		c = mix(c, vec3(0.45, 0.02, 0.12), vein * 0.95);
		remis += vec3(0.9, 0.05, 0.05) * vein * pulse * 0.4;
		vec4 ev = texture(eyes_tex, UV);
		float lum = dot(ev.rgb, vec3(0.333));
		float pupil = ev.a * (1.0 - smoothstep(0.25, 0.5, lum));
		float sclera = ev.a * smoothstep(0.55, 0.85, lum);
		c = mix(c, vec3(0.75, 0.0, 0.02), pupil * rage_on);
		c = mix(c, vec3(1.0, 0.86, 0.86), sclera * rage_on);
		remis += vec3(0.55, 0.0, 0.0) * pupil * rage_on * (0.5 + 0.5 * pulse);
	}
	// utonutí: promodralá
	c = mix(c, c * vec3(0.55, 0.7, 1.15), drown_on * 0.75);
	// zmrznutí: ledově modrá s jinovatkou
	if (freeze_amt > 0.0) {
		float fr = 0.5 + 0.5 * sin(UV.x * 140.0) * sin(UV.y * 120.0 + 0.7);
		c = mix(c, mix(vec3(0.62, 0.8, 1.0), vec3(0.95, 0.98, 1.0), fr), freeze_amt * 0.72);
	}
	// ohoření: černá spálená kůže s doutnajícími prasklinami
	if (char_amt > 0.0 || burn_on > 0.0) {
		vec2 q2 = UV * vec2(26.0, 22.0);
		float cr = abs(sin(q2.x + 1.8 * sin(q2.y * 0.8)) * sin(q2.y + 1.5 * sin(q2.x * 0.6)));
		float crack = 1.0 - smoothstep(0.0, 0.12, cr);
		float n = 0.5 + 0.5 * sin(UV.x * 57.0) * sin(UV.y * 43.0 + 1.3);
		float ch = clamp(char_amt * 1.3 - n * 0.3, 0.0, 1.0);
		c = mix(c, vec3(0.07, 0.045, 0.035), ch);
		float glow = crack * (burn_on * 0.8 + char_amt * 0.4) * (0.6 + 0.4 * sin(TIME * 7.0 + UV.x * 30.0));
		c = mix(c, vec3(1.0, 0.45, 0.05), glow * 0.8);
		remis += vec3(1.4, 0.45, 0.05) * glow;
	}
	// elektřina: blikání do bíla/modra
	if (shock_on > 0.0) {
		float fl = step(0.5, fract(TIME * 13.0));
		c = mix(c, mix(vec3(0.05, 0.05, 0.1), vec3(0.85, 0.95, 1.0), fl), shock_on * 0.7);
		remis += vec3(0.4, 0.7, 1.6) * shock_on * fl;
	}
	// okraj otevřeného bříška: rozedraná kůže a maso
	c = mix(c, mix(vec3(0.45, 0.02, 0.06), vec3(0.8, 0.18, 0.22), smoothstep(0.4, 1.0, hrim)), hrim);
	if (melt > 0.0) {
		vec3 goo = mix(c * vec3(0.7, 0.45, 0.3), vec3(0.55, 0.12, 0.08), 0.4 + 0.3 * sin(v_wp.y * 90.0 + TIME * 2.0));
		c = mix(c, goo, clamp(v_melt * 1.2, 0.0, 0.9));
	}
	if (!FRONT_FACING) {
		// vnitřek těla: masová hmota (místo průhledné díry)
		// maso: jemné vlákno + tukové žilky
		vec3 q = v_wp * 160.0;
		float fib = 0.5 + 0.5 * sin(q.y * 1.7 + 0.6 * sin(q.x * 0.9) + 0.4 * sin(q.z * 1.3));
		float blot = 0.5 + 0.5 * sin(q.x * 0.31 + 2.0 * sin(q.z * 0.27)) * sin(q.y * 0.23 + q.z * 0.19);
		float fat = smoothstep(0.82, 0.95, blot);
		c = mix(vec3(0.58, 0.07, 0.11), vec3(0.78, 0.2, 0.24), fib * 0.6 + blot * 0.4);
		c = mix(c, vec3(0.96, 0.82, 0.78), fat * 0.8);
		NORMAL = -NORMAL;
	}
	ALBEDO = c;
	EMISSION = vec3(0.25, 1.0, 0.15) * rad_on * (0.35 + 0.25 * sin(TIME * 5.0)) + remis;
	ROUGHNESS = mix(mix(mix(0.8, 0.35, cut), 0.25, v_infl), 0.08, clamp(v_melt * 1.5, 0.0, 1.0));
	SPECULAR = mix(0.25, 0.7, cut);
}
