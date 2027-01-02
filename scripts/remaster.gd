extends RefCounted

const T: = "res://assets/room/"
static var _cache: = {}

static func mat(c: Color, rough: = 0.7, metal: = 0.0, emis: = 0.0) -> StandardMaterial3D:
	var m: = StandardMaterial3D.new();m.albedo_color = c;m.roughness = rough;m.metallic = metal;m.metallic_specular = 0.35
	if emis > 0: m.emission_enabled = true;m.emission = c;m.emission_energy_multiplier = emis
	return m
static func tmat(n: String, uv: = Vector3.ONE, tint: = Color.WHITE, nrm: = 1.0, tri: = false, rough: = 0.85) -> StandardMaterial3D:
	var m: = mat(tint, rough);m.albedo_texture = load(T + n + ".jpg");m.uv1_scale = uv
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if ResourceLoader.exists(T + n + "_n.png"): m.normal_enabled = true;m.normal_texture = load(T + n + "_n.png");m.normal_scale = nrm
	if tri: m.uv1_triplanar = true;m.uv1_world_triplanar = false
	return m
static func add(p: Node3D, mesh: Mesh, pos: Vector3, m: Material, rot: = Vector3.ZERO, sc: = Vector3.ONE) -> MeshInstance3D:
	var mi: = MeshInstance3D.new();mi.mesh = mesh;mi.material_override = m;mi.position = pos;mi.rotation = rot;mi.scale = sc;p.add_child(mi);return mi
static func box(p: Node3D, s: Vector3, pos: Vector3, m: Material, rot: = Vector3.ZERO) -> MeshInstance3D:
	var b: = BoxMesh.new();b.size = s;return add(p, b, pos, m, rot)
static func cyl(p: Node3D, r: float, h: float, pos: Vector3, m: Material, rot: = Vector3.ZERO, r2: = -1.0, seg: = 20) -> MeshInstance3D:
	var c: = CylinderMesh.new();c.top_radius = r if r2 < 0 else r2;c.bottom_radius = r;c.height = h;c.radial_segments = seg;c.rings = 1;return add(p, c, pos, m, rot)
static func sph(p: Node3D, r: float, pos: Vector3, m: Material, sc: = Vector3.ONE) -> MeshInstance3D:
	var s: = SphereMesh.new();s.radius = r;s.height = r * 2;s.radial_segments = 20;s.rings = 10;return add(p, s, pos, m, Vector3.ZERO, sc)
static func tor(p: Node3D, r1: float, r2: float, pos: Vector3, m: Material, rot: = Vector3.ZERO, sc: = Vector3.ONE) -> MeshInstance3D:
	var q: = TorusMesh.new();q.inner_radius = r1;q.outer_radius = r2;q.rings = 16;q.ring_segments = 8;return add(p, q, pos, m, rot, sc)
static func torl(p: Node3D, r1: float, r2: float, pos: Vector3, m: Material, rot: = Vector3.ZERO, sc: = Vector3.ONE) -> MeshInstance3D:
	var o: = tor(p, r1, r2, pos, m, rot, sc);(o.mesh as TorusMesh).rings = 9;(o.mesh as TorusMesh).ring_segments = 4;o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;return o
static func omni(p: Node3D, pos: Vector3, c: Color, e: float, rng: float, flick: = false) -> OmniLight3D:
	var l: = OmniLight3D.new();l.position = pos;l.light_color = c;l.light_energy = e;l.omni_range = rng;p.add_child(l)
	if flick: l.add_to_group("flicker");l.set_meta("e", e)
	return l
static func solid(p: Node3D, s: Vector3, pos: Vector3) -> void :
	var b: = StaticBody3D.new();b.collision_layer = 1 if not p.has_meta("cl") else p.get_meta("cl");b.collision_mask = 0;b.position = pos
	var c: = CollisionShape3D.new(); var q: = BoxShape3D.new();q.size = s;c.shape = q;b.add_child(c);p.add_child(b)

static func wall(p: Node3D, L: float, H: float, m: Material, pos: Vector3, ry: float, logs: int, uvx: float, uvy: float) -> void :
	var st: = SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg: = 8 if logs > 0 else 1; var rows: = maxi(logs, 1) * seg; var r: = H / maxi(logs, 1) * 0.5
	var pr: = []
	for i in rows + 1:
		var k: = i / seg; var a: = (float(i % seg) / seg) * PI
		if logs > 0:
			for q in ([PI, 0.0] if i % seg == 0 else [a]):
				if (q == PI and i == 0) or (q == 0.0 and i == rows and i % seg == 0): continue
				var kk: = k - 1 if q == PI else k
				pr.append([kk * 2 * r + r - cos(q) * r, sin(q) * r * 0.75, - cos(q), maxf(0.12, sin(q)), kk * 0.371 + q / PI * uvy])
		else: pr.append([float(i) / rows * H, 0.0, 0.0, 1.0, float(i) / rows * uvy])
	for i in pr.size() - 1:
		var a0: Array = pr[i]; var b0: Array = pr[i + 1]
		if absf(a0[0] - b0[0]) < 0.0001: continue
		for v in [[a0, 0], [b0, 0], [b0, 1], [a0, 0], [b0, 1], [a0, 1]]:
			var q: Array = v[0];st.set_normal(Vector3(0, q[2], q[3]).normalized());st.set_tangent(Plane(1, 0, 0, 1));st.set_uv(Vector2(v[1] * uvx, - q[4]));st.add_vertex(Vector3((v[1] - 0.5) * L, q[0], q[1]))
	var mi: = add(p, st.commit(), pos, m, Vector3(0, ry, 0));mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;mi.layers = p.get_meta("lf", 1)
static func ceiling(p: Node3D, R: float, H: float, m: Material) -> void :
	var pm: = PlaneMesh.new();pm.size = Vector2(R * 2, R * 2); var c: = add(p, pm, Vector3(0, H, 0), m, Vector3(PI, 0, 0));c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
static func particles(p: Node3D, pos: Vector3, n: int, life: float, ext: Vector3, sz: float, vel: Vector2, grad: Array, add_blend: bool, up: = 1.0) -> CPUParticles3D:
	var c: = CPUParticles3D.new();c.amount = n;c.lifetime = life;c.preprocess = life;c.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX;c.emission_box_extents = ext
	c.direction = Vector3(0, up, 0);c.spread = 12.0;c.initial_velocity_min = vel.x;c.initial_velocity_max = vel.y;c.gravity = Vector3.ZERO;c.scale_amount_min = 0.5;c.scale_amount_max = 1.2
	var q: = QuadMesh.new();q.size = Vector2(sz, sz); var m: = StandardMaterial3D.new();m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED;m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA;m.vertex_color_use_as_albedo = true
	if add_blend: m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var gt: = GradientTexture2D.new();gt.fill = GradientTexture2D.FILL_RADIAL;gt.fill_from = Vector2(0.5, 0.5);gt.fill_to = Vector2(0.5, 0.0);gt.width = 32;gt.height = 32
	var g0: = Gradient.new();g0.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)]);g0.offsets = PackedFloat32Array([0.15, 1.0]);gt.gradient = g0;m.albedo_texture = gt
	q.material = m;c.mesh = q; var g: = Gradient.new();g.colors = PackedColorArray(grad); var off: = PackedFloat32Array();for i in grad.size(): off.append(float(i) / (grad.size() - 1));g.offsets = off;c.color_ramp = g
	c.position = pos;p.add_child(c);return c




static func cabin(main: Node3D, R: float, L_FLOOR: int, cl: int) -> void :
	var r: = Node3D.new();r.set_meta("lf", L_FLOOR);r.set_meta("cl", cl);main.add_child(r)
	var H: = 2.72
	var logm: = tmat("log", Vector3.ONE, Color("bfa491"), 0.9); var beam: = tmat("log", Vector3(1, 1, 1), Color("a5774f"), 0.8, true); var dark: = mat(Color("5a3822"), 0.8)
	var plank: = tmat("planks", Vector3(1.2, 1.2, 1.2), Color("e0b98a"), 0.6, true); var cream: = mat(Color("fff3df"), 0.95); var iron: = mat(Color("35302e"), 0.55, 0.6)
	for w in [[Vector3(0, 0, - R), 0.0], [Vector3(0, 0, R), PI], [Vector3( - R, 0, 0), PI / 2], [Vector3(R, 0, 0), - PI / 2]]:
		wall(r, R * 2, H, logm, w[0], w[1], 12, 2.6, 0.3)
	ceiling(r, R, H, tmat("ceil", Vector3(3, 3, 1), Color("d8b793")))
	for x in [ - R + 0.02, R - 0.02]:
		for z in [ - R + 0.02, R - 0.02]: cyl(r, 0.13, H, Vector3(x, H / 2, z), beam)
	for z in [-2.1, -0.7, 0.7, 2.1]:
		var bm: = cyl(r, 0.085, R * 2, Vector3(0, H - 0.1, z), beam, Vector3(0, 0, PI / 2));bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var w: = Node3D.new();w.position = Vector3(-0.75, 1.5, - R + 0.1);r.add_child(w)
	var ng: = StandardMaterial3D.new();ng.albedo_texture = load(T + "night.jpg");ng.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var qp: = QuadMesh.new();qp.size = Vector2(1.36, 1.02);add(w, qp, Vector3.ZERO, ng)
	for y in [-0.55, 0.55]: box(w, Vector3(1.58, 0.1, 0.1), Vector3(0, y, 0.03), plank)
	for x in [-0.73, 0.73]: box(w, Vector3(0.1, 1.2, 0.1), Vector3(x, 0, 0.03), plank)
	box(w, Vector3(0.045, 1.02, 0.05), Vector3(0, 0, 0.03), plank);box(w, Vector3(1.36, 0.045, 0.05), Vector3(0, 0.02, 0.03), plank)
	box(w, Vector3(1.74, 0.05, 0.24), Vector3(0, -0.62, 0.1), plank)
	var snow: = mat(Color("f3f7ff"), 0.9, 0.0, 0.25)
	for q in [[-0.34, -0.485, 0.5], [0.36, -0.485, 0.42], [-0.32, 0.055, 0.36], [0.33, 0.055, 0.3]]: sph(w, 0.05, Vector3(q[0], q[1], 0.035), snow, Vector3(q[2] * 11.0, 0.55, 0.45))
	var sn: = particles(w, Vector3(0, 0.5, 0.012), 46, 3.4, Vector3(0.62, 0.01, 0.002), 0.026, Vector2(0.27, 0.3), [Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.0)], false, -1.0);sn.spread = 5.0

	var cur: = mat(Color("c9481f"), 0.95);cyl(w, 0.018, 2.0, Vector3(0, 0.74, 0.15), dark, Vector3(0, 0, PI / 2));for x in [-1.0, 1.0]: sph(w, 0.035, Vector3(x, 0.74, 0.15), dark)
	for sx in [-1.0, 1.0]:
		for i in 6: cyl(w, 0.036, 1.4, Vector3(sx * (0.98 - i * 0.055), 0.04, 0.15 + 0.012 * (i % 2)), cur, Vector3(0, 0, 0), 0.03, 10)
		var tie: = box(w, Vector3(0.36, 0.05, 0.09), Vector3(sx * 0.84, -0.22, 0.155), mat(Color("ffc35c"), 0.8));tie.rotation.z = sx * 0.12

	cyl(w, 0.05, 0.1, Vector3(0.48, -0.55, 0.13), mat(Color("d9703a"), 0.8), Vector3.ZERO, 0.065);for i in 9: sph(w, 0.035, Vector3(0.48 + cos(i * 2.4) * 0.05, -0.46 + (i % 3) * 0.035, 0.13 + sin(i * 2.4) * 0.05), mat(Color("4f8f45") if i % 3 else Color("ff7a9a"), 0.9))
	_fireplace(r, Vector3(1.45, 0, - R + 0.32), plank, dark, iron, H)

	var rug: = PlaneMesh.new();rug.size = Vector2(2.9, 2.9); var rm: = mat(Color.WHITE, 1.0);rm.albedo_texture = load(T + "rug.png");rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	rm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC; var rg: = add(r, rug, Vector3(0, 0.005, 0), rm);rg.layers = L_FLOOR

	var bk: = Node3D.new();bk.position = Vector3(R - 0.27, 0, 0.9);bk.rotation.y = - PI / 2;r.add_child(bk);solid(r, Vector3(0.36, 1.8, 1.2), Vector3(R - 0.27, 0.9, 0.9))
	for x in [-0.6, 0.6]: box(bk, Vector3(0.06, 1.8, 0.34), Vector3(x, 0.9, 0), plank)
	box(bk, Vector3(1.2, 1.76, 0.03), Vector3(0, 0.9, -0.155), dark);for y in [0.06, 0.48, 0.9, 1.32, 1.77]: box(bk, Vector3(1.24, 0.045, 0.34), Vector3(0, y, 0), plank)
	var cols: = [Color("c9481f"), Color("2f6f73"), Color("e2a23b"), Color("7b3b52"), Color("5c7f45"), Color("35507e"), Color("efe0c2")]; var rn: = RandomNumberGenerator.new();rn.seed = 5
	for y in [0.085, 0.505, 0.925]:
		var x: = -0.54
		while x < (0.5 if y != 0.505 else 0.08):
			var bw: = rn.randf_range(0.03, 0.06); var bh: = rn.randf_range(0.24, 0.34); var b: = box(bk, Vector3(bw, bh, 0.22), Vector3(x + bw / 2, y + bh / 2, 0.02), mat(cols[rn.randi() % 7], 0.75));x += bw + 0.004
			if rn.randf() < 0.12: b.rotation.z = -0.14;x += 0.04
	_plush(bk, Vector3(0.3, 0.6, 0.03), Color("ffc26b"));_plush(bk, Vector3(-0.3, 1.45, 0.03), Color("8fd1b2"));sph(bk, 0.1, Vector3(0.25, 1.45, 0.02), mat(Color("4c8fc0"), 0.4));cyl(bk, 0.05, 0.05, Vector3(0.25, 1.36, 0.02), dark)

	var ch: = Node3D.new();ch.position = Vector3(-2.55, 0, 0.9);ch.rotation.y = 1.25;r.add_child(ch);solid(r, Vector3(0.75, 0.5, 0.75), Vector3(-2.55, 0.25, 0.9))
	var fab: = mat(Color("d9773a"), 1.0); var fab2: = mat(Color("ef9450"), 1.0)
	_soft(ch, Vector3(0.78, 0.26, 0.74), Vector3(0, 0.27, 0), fab);_soft(ch, Vector3(0.52, 0.16, 0.6), Vector3(0, 0.44, 0.04), fab2); var bckr: = _soft(ch, Vector3(0.7, 0.75, 0.2), Vector3(0, 0.68, -0.3), fab);bckr.rotation.x = -0.14
	for x in [-0.37, 0.37]: _soft(ch, Vector3(0.18, 0.4, 0.72), Vector3(x, 0.44, 0.02), fab)
	for q in [Vector3(-0.3, 0.07, 0.28), Vector3(0.3, 0.07, 0.28), Vector3(-0.3, 0.07, -0.28), Vector3(0.3, 0.07, -0.28)]: cyl(ch, 0.025, 0.14, q, dark, Vector3.ZERO, 0.035)
	var pil: = _soft(ch, Vector3(0.34, 0.3, 0.12), Vector3(0.05, 0.62, -0.14), mat(Color("fbe3bb"), 1.0));pil.rotation = Vector3(-0.3, 0, 0.2)

	cyl(r, 0.006, 0.42, Vector3(0, H - 0.3, 0.7), iron, Vector3.ZERO, -1, 6);cyl(r, 0.11, 0.05, Vector3(0, H - 0.52, 0.7), iron, Vector3.ZERO, 0.03);cyl(r, 0.075, 0.15, Vector3(0, H - 0.62, 0.7), mat(Color("ffd58a"), 0.3, 0.0, 2.2));cyl(r, 0.095, 0.03, Vector3(0, H - 0.71, 0.7), iron)
	omni(r, Vector3(0, H - 0.75, 0.7), Color("ffd9a0"), 0.9, 4.5)

	for q in [[Vector3(R - 0.13, 1.75, -0.75), Color("8ac5de"), 0], [Vector3(R - 0.13, 1.45, -1.45), Color("ffd489"), 1]]:
		var f: = Node3D.new();f.position = q[0];f.rotation.y = - PI / 2;f.rotation.z = 0.0;r.add_child(f)
		box(f, Vector3(0.52, 0.52, 0.04), Vector3.ZERO, plank);box(f, Vector3(0.42, 0.42, 0.02), Vector3(0, 0, 0.018), mat(q[1], 0.9))
		if q[2] == 0: for k in 3: cyl(f, 0.09 - k * 0.012, 0.13, Vector3(-0.05 + 0.0, -0.1 + k * 0.08, 0.032), mat(Color("3c7a4c")), Vector3.ZERO, 0.0, 12).scale = Vector3(1, 1, 0.08);sph(f, 0.04, Vector3(0.12, 0.12, 0.03), cream, Vector3(1, 1, 0.1))
		else: for k in 5: sph(f, 0.045 if k == 0 else 0.032, Vector3(0, -0.04, 0.03) if k == 0 else Vector3(-0.09 + (k - 1) * 0.06, 0.05 + (0.03 if k in [2, 3] else 0.0), 0.03), mat(Color("c9481f")), Vector3(1.4 if k == 0 else 1.0, 1, 0.1))

static func _soft(p: Node3D, s: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:

	var key: = "soft"; if not _cache.has(key):
		var bm: = BoxMesh.new();bm.size = Vector3.ONE;bm.subdivide_width = 8;bm.subdivide_height = 8;bm.subdivide_depth = 8; var a: = bm.get_mesh_arrays(); var vx: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i in vx.size():
			var v: = vx[i] * 2.0; var l: = pow(pow(absf(v.x), 5.0) + pow(absf(v.y), 5.0) + pow(absf(v.z), 5.0), 0.2);vx[i] = v / l * 0.5
			nn[i] = Vector3(signf(v.x) * pow(absf(v.x), 4.0), signf(v.y) * pow(absf(v.y), 4.0), signf(v.z) * pow(absf(v.z), 4.0)).normalized()
		a[Mesh.ARRAY_VERTEX] = vx;a[Mesh.ARRAY_NORMAL] = nn; var am: = ArrayMesh.new();am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a);_cache[key] = am
	return add(p, _cache[key], pos, m, Vector3.ZERO, s)
static func _plush(p: Node3D, pos: Vector3, c: Color) -> void :
	var m: = mat(c, 1.0); var n: = Node3D.new();n.position = pos;p.add_child(n); var k: = mat(Color("2a1a14"), 0.3)
	sph(n, 0.075, Vector3(0, 0, 0), m, Vector3(1, 1.05, 0.9));sph(n, 0.065, Vector3(0, 0.115, 0.01), m);sph(n, 0.028, Vector3(0, 0.1, 0.06), mat(Color("fff3df"), 1.0))
	for x in [-1, 1]: sph(n, 0.026, Vector3(x * 0.048, 0.17, 0), m);sph(n, 0.009, Vector3(x * 0.026, 0.125, 0.068), k);sph(n, 0.03, Vector3(x * 0.07, 0.02, 0.03), m);sph(n, 0.034, Vector3(x * 0.045, -0.06, 0.055), m)
	sph(n, 0.009, Vector3(0, 0.108, 0.086), k)
static func _fireplace(r: Node3D, pos: Vector3, plank: Material, dark: Material, iron: Material, H: float) -> void :
	var f: = Node3D.new();f.position = pos;r.add_child(f); var st: = tmat("hearth", Vector3(1.1, 1.1, 1.1), Color("e9ddcf"), 1.0, true);solid(r, Vector3(1.6, 1.2, 0.6), pos + Vector3(0, 0.6, 0))
	for x in [-0.6, 0.6]: box(f, Vector3(0.38, 1.05, 0.56), Vector3(x, 0.52, 0), st)
	box(f, Vector3(1.58, 0.28, 0.56), Vector3(0, 1.0, 0), st);box(f, Vector3(1.0, H - 1.2, 0.42), Vector3(0, 1.2 + (H - 1.2) / 2, -0.06), st)
	box(f, Vector3(1.84, 0.09, 0.7), Vector3(0, 1.19, 0.04), plank);box(f, Vector3(1.75, 0.07, 0.85), Vector3(0, 0.035, 0.16), st)
	box(f, Vector3(0.84, 0.8, 0.03), Vector3(0, 0.46, -0.24), mat(Color("1a1210"), 1.0));for x in [-0.405, 0.405]: box(f, Vector3(0.02, 0.8, 0.5), Vector3(x, 0.46, 0), mat(Color("231815"), 1.0))
	var bark: = tmat("log", Vector3(2, 2, 2), Color("6d4830"), 1.0, true);for q in [[-0.05, 0.13, 0.02, 0.25], [0.06, 0.13, 0.12, -0.2], [0.0, 0.22, 0.06, 0.05]]: cyl(f, 0.058, 0.52, Vector3(q[0], q[1], q[2]), bark, Vector3(0, q[3], PI / 2), -1, 12)
	for i in 12: sph(f, 0.026, Vector3(cos(i * 2.4) * 0.22 * sqrt(i / 12.0), 0.085, 0.07 + sin(i * 2.4) * 0.1), mat(Color("ff5a1a"), 0.9, 0.0, 2.6))
	particles(f, Vector3(0, 0.2, 0.06), 34, 0.75, Vector3(0.2, 0.02, 0.06), 0.24, Vector2(0.35, 0.62), [Color(0.9, 0.4, 0.08, 0.0), Color(0.9, 0.36, 0.05, 0.3), Color(0.8, 0.16, 0.02, 0.22), Color(0.4, 0.05, 0.0, 0.0)], true)
	particles(f, Vector3(0, 0.25, 0.06), 9, 1.4, Vector3(0.2, 0.02, 0.06), 0.02, Vector2(0.4, 0.8), [Color(1.0, 0.8, 0.4, 1.0), Color(1.0, 0.5, 0.1, 0.9), Color(1, 0.2, 0, 0)], true)
	omni(f, Vector3(0, 0.45, 0.5), Color("ff8a3a"), 2.0, 3.6, true).set_meta("fire", true)
	for x in [-0.34, 0.34]: cyl(f, 0.014, 0.3, Vector3(x, 0.22, 0.3), iron, Vector3.ZERO, -1, 8);sph(f, 0.026, Vector3(x, 0.38, 0.3), iron)
	box(f, Vector3(0.68, 0.02, 0.02), Vector3(0, 0.24, 0.3), iron)

	cyl(f, 0.12, 0.06, Vector3(0, 1.37, 0.1), plank, Vector3(PI / 2, 0, 0), -1, 28);cyl(f, 0.098, 0.012, Vector3(0, 1.37, 0.135), mat(Color("fff6e4")), Vector3(PI / 2, 0, 0), -1, 28);box(f, Vector3(0.2, 0.03, 0.09), Vector3(0, 1.245, 0.1), dark)
	box(f, Vector3(0.008, 0.07, 0.004), Vector3(0, 1.4, 0.144), dark);box(f, Vector3(0.05, 0.008, 0.004), Vector3(0.022, 1.37, 0.144), dark)
	for q in [[-0.62, 0.15], [-0.5, 0.1], [0.66, 0.13]]: cyl(f, 0.028, q[1], Vector3(q[0], 1.235 + q[1] / 2, 0.1), mat(Color("fff0d2"), 0.6));sph(f, 0.013, Vector3(q[0], 1.26 + q[1], 0.1), mat(Color("ffb340"), 0.5, 0.0, 4.0), Vector3(0.8, 1.7, 0.8))
	_plush(f, Vector3(0.42, 1.33, 0.12), Color("e88a4a"))

	for i in 7: var row: = 0 if i < 4 else 1;cyl(r, 0.06, 0.42, pos + Vector3(1.1 + (i - row * 4) * 0.13 + row * 0.065, 0.07 + row * 0.115, 0.05), bark, Vector3(PI / 2, 0, 0), -1, 12);cyl(r, 0.05, 0.004, pos + Vector3(1.1 + (i - row * 4) * 0.13 + row * 0.065, 0.07 + row * 0.115, 0.262), mat(Color("e2b27a"), 0.9), Vector3(PI / 2, 0, 0), -1, 12)
static func _bed(r: Node3D, pos: Vector3, plank: Material, dark: Material) -> void :
	var b: = Node3D.new();b.position = pos;r.add_child(b)
	for z in [-0.98, 0.98]:
		var h: = 0.95 if z < 0 else 0.62
		for x in [-0.52, 0.52]: cyl(b, 0.05, h, Vector3(x, h / 2, z), plank);sph(b, 0.065, Vector3(x, h + 0.03, z), dark)
		box(b, Vector3(1.0, h - 0.34, 0.05), Vector3(0, h / 2 + 0.12, z), plank)
	for x in [-0.52, 0.52]: box(b, Vector3(0.06, 0.16, 1.9), Vector3(x, 0.25, 0), plank)
	_soft(b, Vector3(1.0, 0.22, 1.9), Vector3(0, 0.36, 0), mat(Color("fff6e8"), 1.0))
	var qm: = mat(Color.WHITE, 1.0);qm.albedo_texture = load(T + "quilt.jpg");qm.uv1_triplanar = true;qm.uv1_scale = Vector3(1.0, 1.0, 1.4);_soft(b, Vector3(1.12, 0.26, 1.36), Vector3(0, 0.4, 0.28), qm)
	_soft(b, Vector3(1.13, 0.12, 0.24), Vector3(0, 0.5, -0.34), mat(Color("fff6e8"), 1.0)); var p: = _soft(b, Vector3(0.72, 0.17, 0.42), Vector3(0, 0.55, -0.68), mat(Color("ffe2b0"), 1.0));p.rotation.x = 0.18
	_plush(b, Vector3(0.28, 0.63, -0.4), Color("ff9f6b"))




static func chain(p: Node3D, from: Vector3, n: int, m: Material, sway: = 0.0) -> void :
	for i in n: torl(p, 0.017, 0.031, from + Vector3(sway * i * i * 0.0006, - i * 0.05, 0), m, Vector3(PI / 2, PI / 2 * (i % 2), 0), Vector3(1, 1, 1.45))
static func dungeon(main: Node3D, R: float, L_FLOOR: int, cl: int) -> void :
	var r: = Node3D.new();r.set_meta("lf", L_FLOOR);r.set_meta("cl", cl);main.add_child(r)
	var H: = 2.6; var stone: = tmat("stonewall", Vector3.ONE, Color("b7aea8"), 1.3, false, 0.92); var block: = tmat("stonewall", Vector3(1.0, 1.0, 1.0), Color("8f8884"), 1.2, true, 0.95)
	var wood: = tmat("log", Vector3(1.4, 1.4, 1.4), Color("7a5a42"), 1.0, true); var plank: = tmat("ceil", Vector3(1.6, 1.6, 1.6), Color("9a7a60"), 0.9, true); var iron: = mat(Color("4a474c"), 0.6, 0.5); var rust: = mat(Color("7d4a2c"), 0.8, 0.45); var steel: = mat(Color("868c94"), 0.45, 0.5); var blk: = mat(Color("141214"), 0.9)
	for w in [[Vector3(0, 0, - R), 0.0], [Vector3(0, 0, R), PI], [Vector3( - R, 0, 0), PI / 2], [Vector3(R, 0, 0), - PI / 2]]: wall(r, R * 2, H, stone, w[0], w[1], 0, 3.0, 1.25)
	ceiling(r, R, H, tmat("ceil", Vector3(2.4, 2.4, 1), Color("6e5a4c")))

	for x in [ - R + 0.12, R - 0.12]:
		for z in [ - R + 0.12, R - 0.12]: box(r, Vector3(0.42, H, 0.42), Vector3(x, H / 2, z), block);box(r, Vector3(0.54, 0.16, 0.54), Vector3(x, 0.08, z), block);box(r, Vector3(0.54, 0.14, 0.54), Vector3(x, H - 0.07, z), block)
	for z in [-1.9, -0.2, 1.5]: var bm: = box(r, Vector3(R * 2, 0.2, 0.2), Vector3(0, H - 0.1, z), wood);bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_door(r, Vector3(-1.95, 0, - R + 0.05), plank, iron, block, blk)

	cyl(r, 0.008, 0.5, Vector3(0, H - 0.25, 0.2), blk, Vector3.ZERO, -1, 6);cyl(r, 0.03, 0.07, Vector3(0, H - 0.52, 0.2), blk);sph(r, 0.05, Vector3(0, H - 0.6, 0.2), mat(Color("ffd88a"), 0.2, 0.0, 4.0))
	for i in 3: tor(r, 0.062, 0.069, Vector3(0, H - 0.6, 0.2), iron, Vector3(PI / 2, i * PI / 3, 0))
	omni(r, Vector3(0, H - 0.7, 0.2), Color("ffd2ac"), 2.0, 6.5, true)

	for q in [Vector3(-0.98, 1.55, - R + 0.1), Vector3(2.45, 1.55, - R + 0.1)]:
		box(r, Vector3(0.08, 0.22, 0.03), q, iron);cyl(r, 0.022, 0.42, q + Vector3(0, 0.06, 0.11), wood, Vector3(0.38, 0, 0), 0.035, 10);tor(r, 0.034, 0.05, q + Vector3(0, 0.13, 0.13), iron, Vector3(0.38, 0, 0)); var tip: Vector3 = q + Vector3(0, 0.3, 0.2)
		sph(r, 0.045, tip, mat(Color("e8480c"), 0.9, 0.0, 1.0));particles(r, tip, 16, 0.6, Vector3(0.02, 0.01, 0.02), 0.16, Vector2(0.3, 0.5), [Color(0.9, 0.4, 0.08, 0.0), Color(0.9, 0.36, 0.05, 0.36), Color(0.8, 0.16, 0.02, 0.25), Color(0.4, 0.05, 0, 0)], true);omni(r, tip + Vector3(0, 0.05, 0.15), Color("ff8838"), 1.3, 2.8, true).set_meta("fire", true)

	var bd: = Node3D.new();bd.position = Vector3(0.75, 1.62, - R + 0.05);r.add_child(bd);box(bd, Vector3(1.9, 0.9, 0.05), Vector3.ZERO, plank);for y in [-0.45, 0.45]: box(bd, Vector3(1.98, 0.07, 0.08), Vector3(0, y, 0), wood)
	_tools(bd, wood, steel, iron)
	_rack(r, Vector3(-2.45, 0, 0.55), wood, iron, plank)
	_cage(r, Vector3(2.55, 0, 1.75), iron, rust)

	for x in [-2.5]:
		pass
	for z in [-1.75, -1.15]:
		box(r, Vector3(0.05, 0.14, 0.14), Vector3( - R + 0.04, 1.75, z), iron);chain(r, Vector3( - R + 0.09, 1.7, z), 13, iron);tor(r, 0.05, 0.07, Vector3( - R + 0.09, 1.0, z), rust, Vector3(PI / 2, 0.4, 0))
	for q in [[1.75, 0.35, 10], [2.05, 0.1, 14]]: chain(r, Vector3(q[0], H - 0.05, - R + 0.7 + q[1]), q[2], iron, 1.0);_hook(r, Vector3(q[0], H - 0.05 - q[2] * 0.05, - R + 0.7 + q[1]), steel)

	for q in [[0.06, H - 0.32, - R + 0.1], [0.035, H - 0.46, - R + 0.08]]: cyl(r, q[0], R * 2, Vector3(0, q[1], q[2]), rust, Vector3(0, 0, PI / 2));for i in 5: cyl(r, q[0] + 0.016, 0.05, Vector3(-2.4 + i * 1.2, q[1], q[2]), iron, Vector3(0, 0, PI / 2))
	cyl(r, 0.05, H, Vector3(R - 0.12, H / 2, -1.55), rust);tor(r, 0.075, 0.1, Vector3(R - 0.27, 1.25, -1.55), mat(Color("a3261c"), 0.6, 0.3), Vector3(0, 0, PI / 2));cyl(r, 0.014, 0.16, Vector3(R - 0.2, 1.25, -1.55), iron, Vector3(0, 0, PI / 2));for i in 2: box(r, Vector3(0.012, 0.17, 0.016), Vector3(R - 0.27, 1.25, -1.55), iron, Vector3(i * PI / 2, 0, 0))
	particles(r, Vector3(R - 0.14, 0.95, -1.55), 3, 1.1, Vector3(0.02, 0, 0.02), 0.02, Vector2(0.9, 1.0), [Color(0.5, 0.65, 0.75, 0.9), Color(0.5, 0.65, 0.75, 0.9)], false, -1.0)

	for q in [Vector3(2.72, 0, -2.65), Vector3(2.72, 0, -0.72)]: _barrel(r, q, plank, iron)
	for q in [[Vector3(2.7, 0.19, -0.1), 0.38, 0.2], [Vector3(2.76, 0.52, -0.12), 0.28, -0.3]]: _crate(r, q[0], q[1], q[2], plank, wood)

	cyl(r, 0.19, 0.012, Vector3(0, 0.004, 0.55), iron, Vector3.ZERO, -1, 28);for i in 6: box(r, Vector3(0.26 - absf(i - 2.5) * 0.045, 0.004, 0.022), Vector3(0, 0.012, 0.55 - 0.125 + i * 0.05), blk)
	_op_table(r, H, steel, iron, wood)
	_gore(r, R)
static func _hook(p: Node3D, pos: Vector3, m: Material) -> void :
	for i in 9: var a: = -0.4 + i * 0.5;sph(p, 0.017 - i * 0.0012, pos + Vector3(sin(a) * 0.055, -0.12 - cos(a) * 0.055, 0), m)
	cyl(p, 0.012, 0.08, pos + Vector3(-0.02, -0.05, 0), m, Vector3(0, 0, 0.2), -1, 8)
static func _barrel(r: Node3D, pos: Vector3, plank: Material, iron: Material) -> void :
	solid(r, Vector3(0.5, 0.8, 0.5), pos + Vector3(0, 0.4, 0))
	var st: = SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.set_smooth_group(0); var f: = func(v: float) -> float: return 0.2 + 0.065 * sin(v * PI)
	for i in 24: for j in 8:
		var q: = [[i, j], [i + 1, j + 1], [i + 1, j], [i, j], [i, j + 1], [i + 1, j + 1]]
		for k in q: var a: float = k[0] * TAU / 24; var v: float = k[1] / 8.0;st.set_uv(Vector2(k[0] / 6.0, v));st.add_vertex(Vector3(cos(a) * f.call(v), v * 0.8, sin(a) * f.call(v)))
	st.generate_normals();add(r, st.commit(), pos, plank).material_override = plank
	cyl(r, 0.19, 0.01, pos + Vector3(0, 0.785, 0), plank);for y in [0.1, 0.27, 0.53, 0.7]: var rr: float = f.call(y / 0.8) + 0.005;cyl(r, rr, 0.035, pos + Vector3(0, y, 0), iron, Vector3.ZERO, -1, 28)
static func _crate(r: Node3D, pos: Vector3, s: float, ry: float, plank: Material, wood: Material) -> void :
	var c: = Node3D.new();c.position = pos;c.rotation.y = ry;r.add_child(c);solid(r, Vector3.ONE * s, pos);box(c, Vector3.ONE * s * 0.94, Vector3.ZERO, plank); var h: = s / 2 - 0.02
	for a in [-1, 1]: for b in [-1, 1]: box(c, Vector3(0.045, s, 0.045), Vector3(a * h, 0, b * h), wood);box(c, Vector3(s, 0.045, 0.045), Vector3(0, a * h, b * h), wood);box(c, Vector3(0.045, 0.045, s), Vector3(a * h, b * h, 0), wood)
	for a in [-1, 1]: box(c, Vector3(s * 1.25, 0.05, 0.02), Vector3(0, 0, a * h), wood, Vector3(0, 0, PI / 4))
static func _door(r: Node3D, pos: Vector3, plank: Material, iron: Material, block: Material, blk: Material) -> void :
	var d: = Node3D.new();d.position = pos;r.add_child(d);box(d, Vector3(0.95, 1.8, 0.03), Vector3(0, 0.9, 0), blk)
	for x in [-0.55, 0.55]: box(d, Vector3(0.18, 1.85, 0.16), Vector3(x, 0.92, 0.02), block)
	for i in 7: var a: = PI * i / 6.0;box(d, Vector3(0.24, 0.17, 0.17), Vector3( - cos(a) * 0.55, 1.82 + sin(a) * 0.28, 0.025), block, Vector3(0, 0, atan2(cos(a) * 0.28, sin(a) * 0.55 + 0.01) if i in [1, 2, 3, 4, 5] else 0.0))
	for i in 6: box(d, Vector3(0.148, 1.82 + 0.2 * sin(PI * (i + 0.5) / 6.0), 0.05), Vector3(-0.385 + i * 0.154, 0.91 + 0.1 * sin(PI * (i + 0.5) / 6.0), 0.04), plank)
	for y in [0.35, 1.45]: box(d, Vector3(0.88, 0.075, 0.02), Vector3(0, y, 0.075), iron);for i in 5: sph(d, 0.017, Vector3(-0.36 + i * 0.18, y, 0.09), iron)
	box(d, Vector3(0.26, 0.2, 0.03), Vector3(0, 1.66, 0.07), iron);box(d, Vector3(0.2, 0.14, 0.01), Vector3(0, 1.66, 0.088), blk);for i in 4: cyl(d, 0.008, 0.15, Vector3(-0.075 + i * 0.05, 1.66, 0.095), iron, Vector3.ZERO, -1, 8)
	tor(d, 0.055, 0.075, Vector3(0.3, 0.92, 0.1), iron, Vector3(PI / 2, 0, 0));box(d, Vector3(0.09, 0.12, 0.02), Vector3(0.3, 1.0, 0.075), iron)
static func _tools(b: Node3D, wood: Material, steel: Material, iron: Material) -> void :
	var red: = mat(Color("8e1f1a"), 0.6)

	var p: = PrismMesh.new();p.size = Vector3(0.5, 0.13, 0.008);p.left_to_right = 0.0;add(b, p, Vector3(-0.58, 0.18, 0.045), steel, Vector3(0, 0, PI));for i in 14: var t: = PrismMesh.new();t.size = Vector3(0.028, 0.022, 0.007);add(b, t, Vector3(-0.8 + i * 0.033, 0.106 + maxf(0.0, 0.0), 0.045), steel, Vector3(0, 0, PI))
	tor(b, 0.028, 0.055, Vector3(-0.29, 0.19, 0.05), wood, Vector3(PI / 2, 0, 0), Vector3(1, 1.2, 1.25))

	for s in [-1, 1]: cyl(b, 0.014, 0.26, Vector3(-0.08 + s * 0.035, 0.1, 0.05), red, Vector3(0, 0, s * 0.16), -1, 8);cyl(b, 0.018, 0.09, Vector3(-0.08 + s * 0.012, 0.27, 0.05), steel, Vector3(0, 0, - s * 0.2), 0.008, 8)
	sph(b, 0.024, Vector3(-0.08, 0.225, 0.055), steel)

	box(b, Vector3(0.2, 0.15, 0.01), Vector3(0.24, 0.22, 0.045), steel);cyl(b, 0.02, 0.18, Vector3(0.43, 0.25, 0.05), wood, Vector3(0, 0, PI / 2), -1, 10)

	cyl(b, 0.016, 0.34, Vector3(0.72, 0.08, 0.05), wood, Vector3.ZERO, -1, 10);box(b, Vector3(0.17, 0.07, 0.06), Vector3(0.72, 0.27, 0.05), iron)
	for i in 4: var h: = 0.2 - i * 0.025; var bl: = PrismMesh.new();bl.size = Vector3(0.035, h, 0.008);bl.left_to_right = 0.0;add(b, bl, Vector3(-0.72 + i * 0.14, -0.27 + 0.0, 0.045), steel, Vector3(0, 0, PI));cyl(b, 0.013, 0.1, Vector3(-0.72 + i * 0.14, -0.27 + h / 2 + 0.05, 0.05), wood, Vector3.ZERO, -1, 8)
	for i in 3: chain(b, Vector3(0.1 + i * 0.12, -0.02, 0.06), 5 + i * 2 % 3, iron)
	tor(b, 0.06, 0.08, Vector3(0.68, -0.22, 0.05), iron, Vector3(PI / 2, 0, 0));tor(b, 0.06, 0.08, Vector3(0.55, -0.24, 0.05), iron, Vector3(PI / 2, 0, 0))
	for x in [-0.6, -0.08, 0.24, 0.72]: sph(b, 0.012, Vector3(x, 0.36, 0.035), iron)
static func _rack(r: Node3D, pos: Vector3, wood: Material, iron: Material, plank: Material) -> void :

	var k: = Node3D.new();k.position = pos;r.add_child(k);solid(r, Vector3(0.75, 0.6, 1.9), pos + Vector3(0, 0.3, 0))
	for x in [-0.33, 0.33]: box(k, Vector3(0.1, 0.1, 1.9), Vector3(x, 0.52, 0), wood);for z in [-0.8, 0.8]: box(k, Vector3(0.1, 0.52, 0.1), Vector3(x, 0.26, z), wood)
	for i in 7: box(k, Vector3(0.62, 0.035, 0.15), Vector3(0, 0.575, -0.57 + i * 0.19), plank)
	for z in [-0.88, 0.88]:
		cyl(k, 0.065, 0.9, Vector3(0, 0.62, z), wood, Vector3(0, 0, PI / 2));for i in 5: tor(k, 0.062, 0.08, Vector3(-0.12 + i * 0.06, 0.62, z), mat(Color("b59a6a"), 1.0), Vector3(0, 0, PI / 2))
		for i in 4: cyl(k, 0.015, 0.5, Vector3(0.47, 0.62, z), wood, Vector3(i * PI / 4, 0, 0), -1, 8)
	for x in [-0.16, 0.16]: for z in [-0.62, 0.62]: tor(k, 0.045, 0.062, Vector3(x, 0.61, z), iron, Vector3(PI / 2, 0, 0));cyl(k, 0.008, 0.22, Vector3(x * 0.8, 0.62, z + signf(z) * 0.14), mat(Color("b59a6a"), 1.0), Vector3(PI / 2, 0, 0), -1, 6)
static func _cage(r: Node3D, pos: Vector3, iron: Material, rust: Material) -> void :
	var c: = Node3D.new();c.position = pos;r.add_child(c);solid(r, Vector3(0.85, 1.1, 0.85), pos + Vector3(0, 0.55, 0))
	for y in [0.03, 0.55, 1.1]: for i in 4: box(c, Vector3(0.86, 0.04, 0.04), Vector3(0, y, 0.41).rotated(Vector3.UP, i * PI / 2), rust, Vector3(0, i * PI / 2, 0))
	for i in 4: for j in 6: cyl(c, 0.012, 1.08, Vector3(-0.41 + j * 0.137, 0.56, 0.41).rotated(Vector3.UP, i * PI / 2), iron, Vector3.ZERO, -1, 8)
	box(c, Vector3(0.84, 0.03, 0.84), Vector3(0, 1.12, 0), rust);box(c, Vector3(0.84, 0.02, 0.84), Vector3(0, 0.02, 0), rust);box(c, Vector3(0.1, 0.13, 0.05), Vector3(-0.44, 0.6, 0.1), rust);tor(c, 0.03, 0.045, Vector3(-0.47, 0.69, 0.1), iron, Vector3(0, 0, PI / 2))
	var bone: = mat(Color("e9dfc8"), 0.8);for i in 4: var b: = Node3D.new();b.position = Vector3(-0.2 + i * 0.12, 0.06, 0.1 - i * 0.09);b.rotation.y = i * 1.3;c.add_child(b);cyl(b, 0.014, 0.18, Vector3.ZERO, bone, Vector3(0, 0, PI / 2), -1, 8);for x in [-0.09, 0.09]: for z in [-0.012, 0.012]: sph(b, 0.018, Vector3(x, 0, z), bone)
static func _op_table(r: Node3D, H: float, steel: Material, iron: Material, wood: Material) -> void :
	var tb: = Node3D.new();r.add_child(tb);tb.position = Vector3(0.7, 0, -1.3); var lea: = mat(Color("3a2218"), 0.55); var red: = Color(0.5, 0.0, 0.03, 0.95)
	box(tb, Vector3(1.5, 0.045, 0.64), Vector3(0, 0.8, 0), steel);for z in [-0.32, 0.32]: cyl(tb, 0.018, 1.5, Vector3(0, 0.835, z), steel, Vector3(0, 0, PI / 2), -1, 10)
	for x in [-0.75, 0.75]: cyl(tb, 0.018, 0.64, Vector3(x, 0.835, 0), steel, Vector3(PI / 2, 0, 0), -1, 10)
	for x in [-0.62, 0.62]:
		for z in [-0.25, 0.25]: cyl(tb, 0.022, 0.72, Vector3(x, 0.43, z), steel, Vector3.ZERO, -1, 12);tor(tb, 0.02, 0.045, Vector3(x, 0.045, z), mat(Color("1b1a1c")), Vector3(PI / 2, 0, 0));
		cyl(tb, 0.012, 0.5, Vector3(x, 0.25, 0), steel, Vector3(PI / 2, 0, 0), -1, 8)
	box(tb, Vector3(1.24, 0.015, 0.5), Vector3(0, 0.25, 0), steel)
	for x in [-0.35, 0.3]: box(tb, Vector3(0.09, 0.012, 0.67), Vector3(x, 0.829, 0), lea);for z in [-0.335, 0.335]: box(tb, Vector3(0.09, 0.16, 0.012), Vector3(x, 0.755, z), lea);box(tb, Vector3(0.11, 0.045, 0.018), Vector3(x, 0.78, z), iron)

	var tr: = Node3D.new();tr.position = Vector3(0.2, 0, 0.56);tb.add_child(tr);for y in [0.45, 0.94]: box(tr, Vector3(0.48, 0.014, 0.3), Vector3(0, y, 0), steel);for z in [-0.15, 0.15]: box(tr, Vector3(0.48, 0.03, 0.008), Vector3(0, y + 0.014, z), steel)
	for x in [-0.23, 0.23]: for z in [-0.14, 0.14]: cyl(tr, 0.01, 0.94, Vector3(x, 0.47, z), steel, Vector3.ZERO, -1, 8)
	for i in 4: box(tr, Vector3(0.012, 0.006, 0.1), Vector3(-0.17 + i * 0.07, 0.955, 0.04), steel); var bl: = PrismMesh.new();bl.size = Vector3(0.016, 0.07, 0.004);bl.left_to_right = 0.0;add(tr, bl, Vector3(-0.17 + i * 0.07, 0.955, -0.045), steel, Vector3( - PI / 2, 0, 0))
	cyl(tr, 0.05, 0.035, Vector3(0.16, 0.965, 0.03), steel, Vector3.ZERO, 0.062);cyl(tr, 0.045, 0.006, Vector3(0.16, 0.978, 0.03), mat(Color("7a0a12"), 0.15));cyl(tr, 0.03, 0.1, Vector3(-0.12, 0.51, 0), mat(Color("8c5a2a"), 0.15));cyl(tr, 0.026, 0.09, Vector3(0.02, 0.505, 0.02), mat(Color("5f9a6a"), 0.15))

	cyl(tb, 0.012, 0.55, Vector3(0, H - 0.27, 0), iron, Vector3.ZERO, -1, 8);cyl(tb, 0.3, 0.09, Vector3(0, H - 0.6, 0), mat(Color("cfd3cc"), 0.4, 0.4), Vector3.ZERO, 0.17, 32);for i in 5: var a: = i * TAU / 5;cyl(tb, 0.05, 0.015, Vector3(cos(a) * 0.17, H - 0.65, sin(a) * 0.17), mat(Color("fff2d8"), 0.3, 0.0, 3.0))
	var sl: = SpotLight3D.new();sl.position = Vector3(0, H - 0.68, 0);sl.rotation.x = - PI / 2;sl.light_color = Color("fff0dc");sl.light_energy = 5.0;sl.spot_range = 3.0;sl.spot_angle = 34.0;sl.shadow_enabled = false;tb.add_child(sl);sl.add_to_group("flicker");sl.set_meta("e", 5.0)
	for i in 4: var d: = Decal.new();d.texture_albedo = load("res://assets/tex/decals/blood_splat_%d.png" % (i % 4));d.modulate = red;d.cull_mask = 1;d.size = Vector3(0.4, 0.2, 0.4);tb.add_child(d);d.position = Vector3(randf_range(-0.6, 0.6), 0.83, randf_range(-0.2, 0.2))
static func _gore(r: Node3D, R: float) -> void :
	var red: = Color(0.48, 0.0, 0.03, 0.93)
	for i in 13:
		var d: = Decal.new();d.texture_albedo = load("res://assets/tex/decals/blood_splat_%d.png" % (i % 4)); var sz: = randf_range(0.35, 1.1);d.size = Vector3(sz, 0.2, sz);d.modulate = red;d.cull_mask = r.get_meta("lf");r.add_child(d);d.position = Vector3(randf_range(-2.5, 2.5), 0.0, randf_range(-2.5, 2.4));d.rotation.y = randf() * TAU
	for i in 6:
		var d: = Decal.new();d.texture_albedo = load("res://assets/tex/decals/blood_splat_%d.png" % (i % 4));d.modulate = red;d.cull_mask = r.get_meta("lf");d.size = Vector3(randf_range(0.4, 0.8), 0.3, randf_range(0.7, 1.3));r.add_child(d)
		if i % 2 == 0: d.position = Vector3(randf_range(-0.8, 2.3), randf_range(0.5, 1.0), - R);d.rotation = Vector3(PI / 2, 0, 0)
		else: d.position = Vector3( - R, randf_range(0.6, 1.6), randf_range(-2.0, 2.0));d.rotation = Vector3(0, 0, - PI / 2)



static func bake(main: Node3D) -> void :
	var groups: = {}
	for x in main.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = x
		if mi.mesh == null or not mi.is_visible_in_tree() or mi.get_child_count() > 0 or mi.skin != null or mi.has_meta("nobake"): continue
		var up: Node = mi; var skip: = false
		while up and up != main:
			if up is RigidBody3D or up is BoneAttachment3D or up is Skeleton3D or up.get_script() != null or up.has_meta("nobake"): skip = true
			up = up.get_parent()
		var m: Material = mi.material_override if mi.material_override else (mi.mesh.surface_get_material(0) if mi.mesh.get_surface_count() == 1 else null)
		if skip or not m is StandardMaterial3D or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or m.billboard_mode != 0 or mi.mesh.get_surface_count() != 1: continue
		if m.uv1_triplanar and m.uv1_world_triplanar: continue
		var key: = [m.albedo_color, m.albedo_texture, m.roughness, m.metallic, m.metallic_specular, m.uv1_scale, m.uv1_offset, m.emission_enabled, m.emission, m.emission_energy_multiplier, m.normal_texture, m.normal_scale, m.cull_mode, m.shading_mode, m.clearcoat_enabled, m.vertex_color_use_as_albedo, m.rim_enabled, m.emission_texture, m.uv1_triplanar, mi.layers, mi.cast_shadow]
		if not groups.has(key): groups[key] = [m, []]
		groups[key][1].append(mi)
	var inv: = main.global_transform.affine_inverse()
	for key in groups:
		var l: Array = groups[key][1]
		var tri: bool = groups[key][0].uv1_triplanar
		if l.size() < 2 and not tri: continue
		var st: = SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if tri:
			var m0: StandardMaterial3D = groups[key][0]; var sc: = m0.uv1_scale
			for mi in l:
				var a: Array = mi.mesh.surface_get_arrays(0); var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
				var ix = a[Mesh.ARRAY_INDEX]; if ix == null: ix = PackedInt32Array(range(v.size()))
				var xf: Transform3D = inv * mi.global_transform; var nb: = xf.basis.inverse().transposed()
				for q in range(0, ix.size(), 3):
					var f: Vector3 = (n[ix[q]] + n[ix[q + 1]] + n[ix[q + 2]]).abs()
					for t in 3:
						var p: Vector3 = v[ix[q + t]] * sc + m0.uv1_offset;p.y = - p.y
						st.set_uv(Vector2(p.x, p.y) if f.z >= f.x and f.z >= f.y else (Vector2(p.x, p.z) if f.y >= f.x else Vector2( - p.z, p.y)))
						st.set_normal((nb * n[ix[q + t]]).normalized());st.add_vertex(xf * v[ix[q + t]])
			st.generate_tangents();st.index()
			var m1: StandardMaterial3D = m0.duplicate();m1.uv1_triplanar = false;m1.uv1_scale = Vector3.ONE;m1.uv1_offset = Vector3.ZERO;groups[key][0] = m1
		else:
			for mi in l: st.append_from(mi.mesh, 0, inv * mi.global_transform)
		var o: = MeshInstance3D.new();o.mesh = st.commit();o.material_override = groups[key][0];o.layers = l[0].layers;o.cast_shadow = l[0].cast_shadow;main.add_child(o)
		for mi in l: mi.queue_free()
