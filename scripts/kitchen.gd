extends Control


var main: Node
static var basket: Array = []
static var dishes: Array = []


const ST: = {
	board = ["Prkénko", "", Color("dd6666"), 0.0, Vector3(-0.25, 0, 0.25), 0.24, 0.035, 1, "slash"], 
	pot = ["Hrnec", "Polévka", Color("c8663a"), 6.0, Vector3(-0.42, 0, -0.2), 0.2, 0.13, 5, "sizzle"], 
	pan = ["Pánev", "Smažené", Color("d9a441"), 5.0, Vector3(0.0, 0, -0.2), 0.2, 0.06, 4, "sizzle"], 
	grill = ["Gril", "Špíz", Color("8a3b22"), 5.0, Vector3(0.43, 0, -0.2), 0.2, 0.1, 4, "sizzle"], 
	oven = ["Trouba", "Koláč", Color("b8743a"), 7.0, Vector3(-0.3, 0, -0.72), 0.27, 0.1, 4, "sizzle"], 
	blender = ["Mixér", "Smoothie", Color("e0607a"), 4.0, Vector3(0.3, 0, -0.68), 0.2, 0.12, 4, "grind_flesh"]}
const PLATE: = Vector3(0.3, 0, 0.25)
const BIN: = Vector3(0.56, 0, 0.02)
const PER: = 8
const ORGAN: = {"srdíčko": "srdce", "plíce": "plice1", "játra": "jatra", "ledvinka": "ledvina", "žaludek": "zaludek", "střevo": "strevo", "guts": "strevo", "oko": "oko", 
	"slezina": "slezina", "slinivka": "slinivka", "močový měchýř": "mechyr", "mozek": "mozek", "mozeček": "mozecek", "kost": "kost", "jazyk": "jazyk"}

var vp: SubViewport
var world: Node3D
var cam: Camera3D
var status: Label
var page: = 0
var page_lb: Label
var items: Array = []
var held = null
var held_off: = Vector2.ZERO
var press_at: = Vector2.ZERO
var moved: = false
var stn: = {}
var clock: = 0.0
var _busy: = false

func _ready() -> void :
	set_anchors_preset(Control.PRESET_FULL_RECT);position = Vector2.ZERO;size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sc: = SubViewportContainer.new();sc.stretch = true;sc.mouse_filter = Control.MOUSE_FILTER_IGNORE;add_child(sc);sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vp = SubViewport.new();vp.own_world_3d = true;vp.handle_input_locally = false;vp.msaa_3d = Viewport.MSAA_2X if main.gfx == 2 else Viewport.MSAA_DISABLED;vp.scaling_3d_scale = [0.7, 0.9, 1.0][main.gfx];sc.add_child(vp)
	world = Node3D.new();vp.add_child(world)
	_build_world();_build_stations();_build_ui()

	var cover: = ColorRect.new();cover.color = Color("5a3422");cover.mouse_filter = Control.MOUSE_FILTER_IGNORE;add_child(cover);cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ctw: = create_tween();ctw.tween_interval(0.2);ctw.tween_property(cover, "modulate:a", 0.0, 0.25);ctw.tween_callback(cover.queue_free)
	_fill_tray();_fill_dishes()
	_say("Chyť surovinu a přetáhni ji na prkénko nebo na plotnu" if not basket.is_empty() else "Koš je prázdný. Uřízni mu něco a hoď to do koše v místnosti.")


func _m(c: Color, r: = 0.6, me: = 0.0) -> StandardMaterial3D:
	var m: = StandardMaterial3D.new();m.albedo_color = c;m.roughness = r;m.metallic = me;return m
func _tx(t: String, sc: Vector3, c: = Color.WHITE, r: = 0.6) -> StandardMaterial3D:
	var m: = _m(c, r);m.albedo_texture = load("res://assets/tex/%s.png" % t);m.uv1_triplanar = true;m.uv1_scale = sc;return m
func _put(mesh: Mesh, m: Material, p: Vector3, par: Node3D = null, rot: = Vector3.ZERO) -> MeshInstance3D:
	var mi: = MeshInstance3D.new();mi.mesh = mesh;mi.material_override = m;mi.position = p;mi.rotation = rot;(par if par else world).add_child(mi);return mi
func _box(s: Vector3, bev: = 0.0) -> Mesh:
	var b: = BoxMesh.new();b.size = s;return b
func _cyl(a: float, b: float, h: float) -> CylinderMesh:
	var c: = CylinderMesh.new();c.top_radius = a;c.bottom_radius = b;c.height = h;c.radial_segments = 32;return c
func _tor(i: float, o: float) -> TorusMesh:
	var t: = TorusMesh.new();t.inner_radius = i;t.outer_radius = o;t.rings = 28;t.ring_segments = 8;return t
func _sph(r: float, h: = 0.0) -> SphereMesh:
	var s: = SphereMesh.new();s.radius = r;s.height = h if h > 0 else r * 2.0;s.radial_segments = 20;s.rings = 10;return s

func _build_world() -> void :
	var we: = WorldEnvironment.new(); var e: = Environment.new();e.background_mode = Environment.BG_COLOR;e.background_color = Color("5a3422")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color = Color("ffe6cc");e.ambient_light_energy = 0.62;we.environment = e;world.add_child(we)
	var sun: = DirectionalLight3D.new();sun.rotation_degrees = Vector3(-58, 28, 0);sun.light_color = Color("fff0d8");sun.light_energy = 0.85;sun.shadow_enabled = true;sun.directional_shadow_max_distance = 6.0;world.add_child(sun)
	cam = Camera3D.new();cam.fov = 51;world.add_child(cam);cam.look_at_from_position(Vector3(0, 1.98, 1.78), Vector3(0, 0.0, 0.07));cam.current = true

	_put(_box(Vector3(1.9, 0.08, 1.95)), _tx("wood", Vector3.ONE * 1.4, Color("f0c795"), 0.55), Vector3(0, -0.04, 0.08))
	_put(_box(Vector3(1.9, 0.03, 0.04)), _m(Color("8c5230")), Vector3(0, -0.015, 1.06))
	_put(_box(Vector3(2.6, 1.6, 0.06)), _tx("kitchen_tiles", Vector3.ONE * 1.6, Color("fff4e4"), 0.3), Vector3(0, 0.75, -0.96))
	_put(_box(Vector3(1.5, 0.03, 0.13)), _tx("wood", Vector3.ONE * 2.0, Color("c98a52")), Vector3(0, 0.52, -0.88))
	var i: = 0
	for c in [Color("e2643c"), Color("f2c14e"), Color("7fae5b"), Color("d9483b"), Color("5c8fb8")]:
		var x: = -0.58 + i * 0.145
		_put(_cyl(0.04, 0.045, 0.1), _m(c, 0.25), Vector3(x, 0.585, -0.88));_put(_cyl(0.043, 0.043, 0.018), _m(Color("fff3dc")), Vector3(x, 0.642, -0.88));i += 1
	for k in 2: _put(_cyl(0.075, 0.06, 0.02), _m(Color("fbf7ee"), 0.2), Vector3(0.34 + k * 0.2, 0.62, -0.905), null, Vector3(1.35, 0, 0))

	var wick: = _m(Color("fff0d4"), 0.7); var rimm: = _m(Color("e07a3a"), 0.5)
	_put(_box(Vector3(0.98, 0.02, 0.38)), wick, Vector3(0, 0.01, 0.86))
	for sx in [-1.0, 1.0]: _put(_box(Vector3(0.02, 0.045, 0.4)), rimm, Vector3(sx * 0.49, 0.022, 0.86))
	for sz in [-1.0, 1.0]: _put(_box(Vector3(1.0, 0.045, 0.02)), rimm, Vector3(0, 0.022, 0.86 + sz * 0.19))

	var por: = _m(Color("fffdf6"), 0.18)
	_put(_cyl(0.17, 0.11, 0.02), por, PLATE + Vector3(0, 0.012, 0));_put(_tor(0.155, 0.175), por, PLATE + Vector3(0, 0.022, 0));_put(_tor(0.125, 0.131), _m(Color("f08a3c")), PLATE + Vector3(0, 0.021, 0))
	_label("Talíř pro Coppera", PLATE + Vector3(0, 0.02, 0.2))

	var tin: = _m(Color("8fa0a8"), 0.35, 0.5)
	_put(_cyl(0.075, 0.058, 0.13), tin, BIN + Vector3(0, 0.065, 0));_put(_cyl(0.066, 0.066, 0.004), _m(Color("2a2320")), BIN + Vector3(0, 0.13, 0));_put(_tor(0.066, 0.08), tin, BIN + Vector3(0, 0.13, 0))
	_label("Odpad", BIN + Vector3(0, 0.0, 0.115), 22)

func _label(t: String, p: Vector3, fs: = 27) -> Label3D:
	var l: = Label3D.new();l.text = t;l.font = main.ui_font(800);l.font_size = fs * 2;l.pixel_size = 0.00068;l.modulate = Color("fff6e6");l.outline_modulate = Color("5a2a1a");l.outline_size = 18
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED;l.no_depth_test = true;l.position = p;world.add_child(l);return l

func _steam(p: Vector3, col: Color, par: Node3D) -> CPUParticles3D:
	var c: = CPUParticles3D.new();c.amount = 14;c.lifetime = 1.3;c.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE;c.emission_sphere_radius = 0.06
	c.direction = Vector3.UP;c.spread = 14;c.gravity = Vector3(0, 0.12, 0);c.initial_velocity_min = 0.1;c.initial_velocity_max = 0.22
	var cv: = Curve.new();cv.add_point(Vector2(0, 0.3));cv.add_point(Vector2(0.5, 1.0));cv.add_point(Vector2(1, 0.0));c.scale_amount_curve = cv
	var m: = _m(col);m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA;m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; var s: = _sph(0.028);s.radial_segments = 10;s.rings = 5;s.material = m;c.mesh = s
	c.position = p;c.emitting = false;par.add_child(c);return c

func _build_stations() -> void :
	var steel: = _m(Color("c9d0d4"), 0.25, 0.7); var dark: = _m(Color("3a3634"), 0.45); var red: = _m(Color("d9512f"), 0.3); var cream: = _m(Color("fff1d6"), 0.35)

	_put(_box(Vector3(0.86, 0.03, 0.42)), _m(Color("4a4442"), 0.3), Vector3(-0.21, 0.015, -0.2))
	for k in ST:
		var d: Array = ST[k]; var n: = Node3D.new();world.add_child(n);n.position = d[4]
		var o: = {items = [], t = 0.0, on = false, chops = 0, node = n, fx = null, flame = null, d = d}
		match k:
			"board":
				_put(_box(Vector3(0.46, 0.03, 0.34)), _m(Color("e8b878"), 0.6), Vector3(0, 0.015, 0), n)
				for q in 3: _put(_box(Vector3(0.43, 0.001, 0.003)), _m(Color("c98f50")), Vector3(0, 0.0305, -0.09 + q * 0.09), n)
				_put(_cyl(0.016, 0.016, 0.034), dark, Vector3(-0.2, 0.015, 0), n)
				var kn: = Node3D.new();n.add_child(kn);kn.position = Vector3(0.17, 0.045, 0.02);kn.rotation = Vector3(0, 0.12, PI / 2)
				var bl: = _put(_box(Vector3(0.05, 0.004, 0.19)), steel, Vector3(0, 0, -0.06), kn);bl.rotation = Vector3.ZERO
				_put(_box(Vector3(0.03, 0.02, 0.1)), _m(Color("7a3b22"), 0.5), Vector3(0.008, 0, 0.085), kn)
				o.knife = kn;o.kp = kn.position;o.kr = kn.rotation
			"pot":
				_ring(n, 0.13)
				var pc: = _cyl(0.145, 0.13, 0.13);pc.cap_top = false; var pr: = _m(Color("d9512f"), 0.3);pr.cull_mode = BaseMaterial3D.CULL_DISABLED;_put(pc, pr, Vector3(0, 0.1, 0), n);_put(_tor(0.135, 0.152), cream, Vector3(0, 0.165, 0), n)
				for sx in [-1.0, 1.0]: _put(_tor(0.018, 0.032), cream, Vector3(sx * 0.162, 0.14, 0), n)
				o.soup = _put(_cyl(0.134, 0.134, 0.006), _m(Color("9fc4d8"), 0.1), Vector3(0, 0.145, 0), n)
				o.spoon = Node3D.new();n.add_child(o.spoon);o.spoon.position = Vector3(0, 0.15, 0)
				_put(_cyl(0.008, 0.01, 0.26), _m(Color("b9793f")), Vector3(0.07, 0.09, 0), o.spoon, Vector3(0, 0, -0.35))
			"pan":
				_ring(n, 0.12)
				_put(_cyl(0.15, 0.125, 0.035), dark, Vector3(0, 0.055, 0), n);_put(_tor(0.14, 0.153), _m(Color("55504d"), 0.3), Vector3(0, 0.072, 0), n);_put(_cyl(0.138, 0.138, 0.003), _m(Color("e0b040"), 0.08), Vector3(0, 0.0735, 0), n)
				_put(_box(Vector3(0.035, 0.018, 0.19)), _m(Color("7a3b22")), Vector3(0.05, 0.075, 0.21), n, Vector3(0, 0.24, 0))
			"grill":
				_put(_box(Vector3(0.36, 0.07, 0.34)), _m(Color("b4402a"), 0.4), Vector3(0, 0.035, 0), n);_put(_box(Vector3(0.31, 0.006, 0.29)), _m(Color("241a18"), 0.8), Vector3(0, 0.071, 0), n)
				var coal: = _m(Color("6b2414"));coal.emission_enabled = true;coal.emission = Color("ff5a14");coal.emission_energy_multiplier = 0.25;o.coal = coal
				for q in 14: _put(_sph(0.022, 0.028), coal, Vector3(-0.12 + (q % 5) * 0.06, 0.072, -0.1 + (q / 5) * 0.09), n)
				for q in 8: _put(_cyl(0.005, 0.005, 0.32), steel, Vector3(-0.14 + q * 0.04, 0.1, 0), n, Vector3(PI / 2, 0, 0))
			"oven":
				_put(_box(Vector3(0.52, 0.03, 0.34)), cream, Vector3(0, 0.375, 0), n);_put(_box(Vector3(0.52, 0.03, 0.34)), cream, Vector3(0, 0.015, 0), n)
				for sx in [-1.0, 1.0]: _put(_box(Vector3(0.03, 0.36, 0.34)), cream, Vector3(sx * 0.245, 0.19, 0), n)
				_put(_box(Vector3(0.46, 0.33, 0.02)), _m(Color("2c211d")), Vector3(0, 0.19, -0.155), n);_put(_box(Vector3(0.46, 0.006, 0.28)), steel, Vector3(0, 0.09, 0.0), n)
				_put(_box(Vector3(0.52, 0.07, 0.02)), red, Vector3(0, 0.355, 0.172), n)
				for q in 3: _put(_cyl(0.018, 0.018, 0.02), cream, Vector3(-0.12 + q * 0.12, 0.355, 0.19), n, Vector3(PI / 2, 0, 0))
				var dr: = Node3D.new();n.add_child(dr);dr.position = Vector3(0, 0.03, 0.17);o.door = dr
				_put(_box(Vector3(0.47, 0.05, 0.02)), cream, Vector3(0, 0.025, 0), dr);_put(_box(Vector3(0.47, 0.05, 0.02)), cream, Vector3(0, 0.265, 0), dr)
				for sx in [-1.0, 1.0]: _put(_box(Vector3(0.05, 0.2, 0.02)), cream, Vector3(sx * 0.21, 0.145, 0), dr)
				var gl: = _m(Color(0.5, 0.3, 0.2, 0.3), 0.05);gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA;_put(_box(Vector3(0.38, 0.2, 0.008)), gl, Vector3(0, 0.145, 0), dr)
				_put(_cyl(0.009, 0.009, 0.3), steel, Vector3(0, 0.265, 0.03), dr, Vector3(0, 0, PI / 2));dr.rotation.x = 1.35
				var ol: = OmniLight3D.new();ol.light_color = Color("ff9a3c");ol.omni_range = 0.3;ol.light_energy = 0.0;ol.position = Vector3(0, 0.2, 0.02);n.add_child(ol);o.lamp = ol
			"blender":
				_put(_cyl(0.075, 0.095, 0.1), red, Vector3(0, 0.05, 0), n);_put(_cyl(0.02, 0.02, 0.02), cream, Vector3(0, 0.05, 0.09), n, Vector3(PI / 2, 0, 0))
				var gm: = _m(Color(0.85, 0.95, 1.0, 0.22), 0.03);gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA;gm.cull_mode = BaseMaterial3D.CULL_DISABLED
				_put(_cyl(0.1, 0.07, 0.24), gm, Vector3(0, 0.22, 0), n);_put(_tor(0.094, 0.105), cream, Vector3(0, 0.34, 0), n)
				o.blade = Node3D.new();n.add_child(o.blade);o.blade.position = Vector3(0, 0.115, 0)
				for q in 2: _put(_box(Vector3(0.1, 0.004, 0.014)), steel, Vector3.ZERO, o.blade, Vector3(0, q * PI / 2, 0.15))
				o.goo = _put(_cyl(0.088, 0.068, 0.15), _m(Color("d8405a"), 0.15), Vector3(0, 0.185, 0), n);o.goo.visible = false
		if k != "board": o.fx = _steam(Vector3(0, float(d[6]) + 0.08, 0.05), Color(1, 1, 1, 0.32) if k != "grill" else Color(0.5, 0.45, 0.42, 0.35), n)
		var bar: = ProgressBar.new();bar.show_percentage = false;bar.max_value = 1.0;bar.size = Vector2(120, 18);bar.visible = false;bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("background", main._sb(Color(0.2, 0.1, 0.06, 0.7), 9, Color("fff6e6"), 2, 0));bar.add_theme_stylebox_override("fill", main._sb(Color("ff8c42"), 9, Color(0, 0, 0, 0), 0, 0));o.bar = bar
		_label(d[0], d[4] + Vector3(0, 0.0, 0.21) if k in ["board"] else d[4] + Vector3(0, 0.005, 0.2) if k != "oven" else d[4] + Vector3(0, 0.44, 0.1))
		stn[k] = o

func _ring(n: Node3D, r: float) -> void :
	_put(_tor(r - 0.02, r), _m(Color("201c1b"), 0.4), Vector3(0, 0.032, 0), n)
	var fm: = _m(Color("5ab0ff"));fm.emission_enabled = true;fm.emission = Color("3a8cff");fm.emission_energy_multiplier = 1.6
	var g: = Node3D.new();g.name = "Flame";n.add_child(g);g.visible = false
	for q in 14: var a: = q * TAU / 14.0;_put(_cyl(0.0, 0.009, 0.03), fm, Vector3(cos(a) * (r + 0.004), 0.042, sin(a) * (r + 0.004)), g)

func _build_ui() -> void :
	for k in stn: add_child(stn[k].bar)
	var hd: = PanelContainer.new();hd.add_theme_stylebox_override("panel", main._sb(Color("fff6e6"), 30, Color("e8cfae"), 3, 10));hd.position = Vector2(18, 20);hd.mouse_filter = Control.MOUSE_FILTER_IGNORE;add_child(hd)
	var t: = Label.new();t.text = "  Kuchyně  ";t.add_theme_font_size_override("font_size", 34);t.add_theme_color_override("font_color", Color("8a4a24"));hd.add_child(t)
	var cl: Button = main._icon_btn("close", "", Vector2(84, 84));add_child(cl);cl.position = Vector2(size.x - 104, 18);cl.pressed.connect(close)
	status = Label.new();status.add_theme_font_size_override("font_size", 25);status.add_theme_color_override("font_color", Color.WHITE);status.add_theme_color_override("font_outline_color", Color("5a2a1a"));status.add_theme_constant_override("outline_size", 10)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER;status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART;status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(status);status.position = Vector2(30, 112);status.size = Vector2(size.x - 60, 70)
	for q in [[-1, "‹", 18.0], [1, "›", size.x - 98.0]]:
		var b: = Button.new();b.text = q[1];b.custom_minimum_size = Vector2(80, 72);b.add_theme_font_size_override("font_size", 44);add_child(b);b.position = Vector2(q[2], size.y - 92);b.pressed.connect(_page.bind(q[0]))
	page_lb = Label.new();page_lb.add_theme_font_size_override("font_size", 25);page_lb.add_theme_color_override("font_color", Color("fff6e6"));page_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER;page_lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(page_lb);page_lb.position = Vector2(110, size.y - 76);page_lb.size = Vector2(size.x - 220, 40)

func _say(t: String) -> void : status.text = t


func _model(d: Dictionary, sz: float) -> Node3D:
	var root: = Node3D.new(); var inner: = Node3D.new();root.add_child(inner)
	if d.st == "cut":
		var side: Color = Color("e8822c") if not ORGAN.has(d.n) and d.n != "maso" else Color("a83240")
		var face: = StandardMaterial3D.new();face.albedo_texture = load("res://assets/tex/cut_face.png");face.roughness = 0.35;face.uv1_scale = Vector3(2, 2, 1)
		for q in 5:
			var a: = q * 2.4; var p: = Vector3(cos(a) * sz * 0.24, 0.012 + q * 0.007, sin(a) * sz * 0.2); var tl: = Vector3(0.15 * sin(a), a, 0.15 * cos(a))
			_put(_cyl(sz * 0.23, sz * 0.23, sz * 0.13), _m(side, 0.6), p, inner, tl)
			var qd: = PlaneMesh.new();qd.size = Vector2.ONE * sz * 0.45; var fm: = StandardMaterial3D.new();fm.albedo_texture = face.albedo_texture;fm.roughness = 0.35;fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			var f: = _put(qd, fm, p, inner, tl);f.position += f.basis.y * (sz * 0.066)
		return root
	var parts: Array = d.get("parts", [])
	if parts.is_empty():
		var f: String = "res://assets/organs/%s.glb" % ORGAN.get(d.n, "maso")
		inner.add_child(load(f).instantiate())
	for pt in parts:
		var mi: = MeshInstance3D.new();mi.mesh = pt.mesh;mi.material_override = pt.mat;mi.transform = pt.xf;inner.add_child(mi)

	var bb: = AABB(); var first: = true
	for m in inner.find_children("*", "MeshInstance3D", true, false):
		var xf: = Transform3D.IDENTITY; var x: Node = m
		while x != inner: xf = (x as Node3D).transform * xf;x = x.get_parent()
		var b: AABB = xf * m.mesh.get_aabb();bb = b if first else bb.merge(b);first = false
	var ln: = maxf(bb.size.x, maxf(bb.size.y, bb.size.z))

	var rot: = Basis.IDENTITY
	if bb.size.y > maxf(bb.size.x, bb.size.z) * 1.15: rot = Basis(Vector3.FORWARD, PI / 2)
	var k: = sz / maxf(ln, 0.001); var hh: = (bb.size.x if rot != Basis.IDENTITY else bb.size.y) * k * 0.5
	inner.transform = Transform3D(rot * Basis.from_scale(Vector3.ONE * k), - (rot * (bb.get_center() * k)) + Vector3(0, hh, 0))
	return root

func _slot(i: int) -> Vector3: return Vector3(-0.355 + (i % 4) * 0.237, 0.022, 0.77 + (i / 4) * 0.175)
var later: = {}
func _fill_tray() -> void :
	if held and held.where == "tray": later.tray = true;return
	for it in items.duplicate():
		if it.where == "tray": it.node.queue_free();items.erase(it)
	var pages: = maxi(1, ceili(basket.size() / float(PER)));page = clampi(page, 0, pages - 1)
	for i in range(page * PER, mini(basket.size(), (page + 1) * PER)):
		var n: = _model(basket[i], 0.155);world.add_child(n);n.position = _slot(i % PER)
		items.append({node = n, data = basket[i], home = n.position, where = "tray"})
	page_lb.text = "Suroviny %d / %d" % [page + 1, pages]
func _page(d: int) -> void : page += d;main.sfx("pop", -12, 1.3);_fill_tray()

func _fill_dishes() -> void :
	if held and held.where == "dish": later.dish = true;return
	for it in items.duplicate():
		if it.where == "dish": it.node.queue_free();items.erase(it)
	for i in mini(dishes.size(), 4):
		var n: = Node3D.new();main.dish_visual(n, dishes[dishes.size() - 1 - i]);world.add_child(n);n.position = Vector3(0.33 - i * 0.22, 0.0, 0.56)
		n.scale = Vector3.ONE * 0.8
		for l in n.find_children("*", "Label3D", true, false): l.visible = false
		items.append({node = n, data = dishes[dishes.size() - 1 - i], home = n.position, where = "dish"})


func _plane(p: Vector2, y: float) -> Vector3:
	var o: = cam.project_ray_origin(p); var d: = cam.project_ray_normal(p);return o + d * ((y - o.y) / d.y)
func _scr(p: Vector3) -> Vector2: return cam.unproject_position(p)
func _pick(p: Vector2):
	var best = null; var bd: = 62.0
	for it in items:
		var ok: bool = it.where in ["tray", "dish"] or (stn.has(it.where) and not stn[it.where].on)
		if not ok: continue
		var d: = _scr(it.node.global_position + Vector3(0, 0.03, 0)).distance_to(p)
		if d < bd: bd = d;best = it
	return best
func _near(pos: Vector2, y: = 0.06) -> String:
	var best: = ""; var bd: = 1.0
	for k in ST:
		var c: = _scr(ST[k][4] + Vector3(0, ST[k][6], 0)); var r: float = c.distance_to(_scr(ST[k][4] + Vector3(ST[k][5], ST[k][6], 0)))
		var d: = pos.distance_to(c) / r
		if d < bd: bd = d;best = k
	for q in [["plate", PLATE, 0.2], ["bin", BIN + Vector3(0, 0.1, 0), 0.11]]:
		var d: = pos.distance_to(_scr(q[1])) / _scr(q[1]).distance_to(_scr(q[1] + Vector3(q[2], 0, 0)))
		if d < bd: bd = d;best = q[0]
	return best

func _gui_input(e: InputEvent) -> void :
	if _busy: return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed: _down(e.position)
		else: _up(e.position)
	elif e is InputEventMouseMotion and held: _move(e.position)
	accept_event()
func _down(p: Vector2) -> void :
	press_at = p;moved = false;held = _pick(p)
	if held and held.where in ["board"]: pass
	if held: held_off = _scr(held.node.global_position) - p
func _move(p: Vector2) -> void :
	if not held: return
	if not moved and p.distance_to(press_at) > 14.0:
		moved = true;main.sfx("squish", -14, 1.3)
		if stn.has(held.where): stn[held.where].items.erase(held);stn[held.where].chops = 0
	if moved:
		var k: = _near(p);held.node.position = _plane(p + Vector2(0, -26), 0.16)
		if held.where != "dish": held.node.rotation.y += 0.02
		if k == "oven" and stn.oven.items.size() < 4: _say("Pusť to do trouby")
func _up(p: Vector2) -> void :
	var it = held;held = null
	if it and moved: _drop(it, _near(p))
	if later.has("tray"): _fill_tray()
	if later.has("dish"): _fill_dishes()
	later.clear()
	if it and moved: return
	var k: = _near(p)
	if it and it.where == "dish": _say(it.data.n + " — přetáhni to na talíř pro Coppera");return
	if stn.has(k): _tap(k)
	elif it: _say(it.data.n.capitalize() + (" (nakrájeno)" if it.data.st == "cut" else "") + " — přetáhni na linku")

func _back(it: Dictionary) -> void :
	if it.where != "dish" and it.where != "tray": it.where = "tray";basket.append(it.data);items.erase(it);it.node.queue_free();_fill_tray();return
	create_tween().tween_property(it.node, "position", it.home, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
func _drop(it: Dictionary, k: String) -> void :
	if it.where == "dish":
		if k == "plate": _serve(it)
		elif k == "bin": dishes.erase(it.data);items.erase(it);_toss(it.node);_fill_dishes()
		else: _back(it)
		return
	if k == "bin":
		if it.where == "tray": basket.erase(it.data)
		items.erase(it);_toss(it.node);_say("Vyhozeno: " + it.data.n);main._update_basket_label();_fill_tray();return
	if not stn.has(k): _back(it);return
	var o: Dictionary = stn[k]
	if o.on or o.items.size() >= ST[k][7]: _say("%s už je plný" % ST[k][0] if not o.on else "Počkej, až se to udělá");_back(it);return
	if k == "board" and it.data.st == "cut": _say("Tohle už je nakrájené");_back(it);return
	if it.where == "tray": basket.erase(it.data)
	it.where = k;o.items.append(it);o.chops = 0
	var n: int = o.items.size() - 1; var a: = n * 2.1; var rr: = 0.0 if ST[k][7] == 1 else (0.055 if k != "oven" else 0.1)
	var tp: Vector3 = ST[k][4] + Vector3(cos(a) * rr - (0.03 if k == "board" else 0.0), ST[k][6] + (0.012 * n), sin(a) * rr * 0.8)
	var s: = {pot = 0.8, pan = 0.75, blender = 0.55, oven = 0.8, grill = 0.85, board = 1.15}[k] as float
	var tw: = create_tween().set_parallel();tw.tween_property(it.node, "position", tp, 0.22).set_ease(Tween.EASE_IN);tw.tween_property(it.node, "scale", Vector3.ONE * s, 0.2)
	main.sfx("squish", -8, 0.9 if k == "pot" else 1.1)
	_fill_tray();main._update_basket_label()
	_say({board = "Ťukej na prkénko a krájej", pot = "Přidej další, nebo ťukni na hrnec a vař", pan = "Ťukni na pánev a smaž", grill = "Ťukni na gril a griluj", oven = "Ťukni na troubu a peč", blender = "Ťukni na mixér a mixuj"}[k])
func _toss(n: Node3D) -> void :
	var tw: = create_tween();tw.tween_property(n, "position", BIN + Vector3(0, 0.22, 0), 0.14);tw.tween_property(n, "position", BIN + Vector3(0, 0.02, 0), 0.16);tw.parallel().tween_property(n, "scale", Vector3.ONE * 0.2, 0.16);tw.tween_callback(n.queue_free)
	main.sfx("thud", -10, 1.3)

func _splat(p: Vector3, col: = Color("b3121f"), n: = 10) -> void :
	var c: = CPUParticles3D.new();c.one_shot = true;c.explosiveness = 1.0;c.amount = n;c.lifetime = 0.6;c.direction = Vector3.UP;c.spread = 60;c.initial_velocity_min = 0.4;c.initial_velocity_max = 1.0;c.gravity = Vector3(0, -4, 0)
	var s: = _sph(0.009);s.radial_segments = 8;s.rings = 4;s.material = _m(col, 0.15);c.mesh = s;world.add_child(c);c.position = p;c.emitting = true
	get_tree().create_timer(1.2).timeout.connect(c.queue_free)


func _tap(k: String) -> void :
	var o: Dictionary = stn[k]
	if o.items.is_empty(): _say("%s: nejdřív sem něco přetáhni" % ST[k][0]);return
	if k == "board": _chop();return
	if not o.on:
		o.on = true;o.t = 0.0;o.fx.emitting = true;o.bar.visible = true;main.sfx(ST[k][8], -5, 1.0)
		if o.node.has_node("Flame"): o.node.get_node("Flame").visible = true
		if k == "oven": create_tween().tween_property(o.door, "rotation:x", 0.0, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)
		_say({pot = "Vaří se… ťukej a míchej, bude to rychlejší", pan = "Smaží se… ťukni a obrať to", grill = "Griluje se… ťukni a obrať to", oven = "Peče se…", blender = "Mixuje se… ťukej"}[k])
		return

	o.t += 0.08;o.kick = 1.0;main.sfx(ST[k][8], -9, randf_range(0.9, 1.3))
	if k in ["pan", "grill"]:
		for it in o.items:
			var y: float = it.node.position.y; var tw: Tween = create_tween();tw.tween_property(it.node, "position:y", y + 0.13, 0.16).set_ease(Tween.EASE_OUT);tw.parallel().tween_property(it.node, "rotation:x", it.node.rotation.x + PI * 2.0, 0.34);tw.tween_property(it.node, "position:y", y, 0.16).set_ease(Tween.EASE_IN)
	elif k == "pot": _splat(ST.pot[4] + Vector3(0, 0.17, 0), Color("c8502e"), 6)
func _chop() -> void :
	var o: Dictionary = stn.board; var it: Dictionary = o.items[0]
	o.chops += 1; var kn: Node3D = o.knife; var x: float = -0.09 + o.chops * 0.028
	if o.has("ktw") and o.ktw: o.ktw.kill()
	var tw: = create_tween();o.ktw = tw
	tw.tween_property(kn, "position", Vector3(x, 0.17, 0.03), 0.06);tw.parallel().tween_property(kn, "rotation", Vector3(-0.25, 0, PI / 2), 0.06)
	tw.tween_property(kn, "position", Vector3(x, 0.06, 0.03), 0.06).set_ease(Tween.EASE_IN)
	tw.tween_callback( func(): main.sfx("chop", -8, randf_range(1.0, 1.25));_splat(ST.board[4] + Vector3(x, 0.07, 0)))
	tw.tween_property(kn, "position", o.kp, 0.25).set_delay(0.12);tw.parallel().tween_property(kn, "rotation", o.kr, 0.25)
	it.node.scale = Vector3(1.0 + o.chops * 0.07, 1.15 - o.chops * 0.12, 1.15)
	if o.chops < 5: _say("Krájej… %d / 5" % o.chops);return
	o.chops = 0;o.items.clear();items.erase(it);it.node.queue_free();it.data.st = "cut"
	var n: = _model(it.data, 0.19);world.add_child(n);n.position = ST.board[4] + Vector3(0, 0.035, 0)
	var ni: = {node = n, data = it.data, home = n.position, where = "board"};items.append(ni);o.items.append(ni)
	_say("Nakrájeno! Přetáhni plátky na plotnu")

func _process(dt: float) -> void :
	clock += dt
	for k in stn:
		var o: Dictionary = stn[k]
		if not o.on: continue
		o.t += dt / ST[k][3];o.kick = maxf(0.0, o.get("kick", 0.0) - dt * 2.0)
		o.bar.value = o.t;o.bar.position = _scr(ST[k][4] + Vector3(0, ST[k][6] + (0.22 if k != "oven" else 0.36), 0)) - o.bar.size * 0.5
		if randf() < dt * 1.6: main.sfx(ST[k][8], -14, randf_range(0.8, 1.2))
		match k:
			"pot":
				o.spoon.rotation.y += dt * (2.0 + o.kick * 9.0);(o.soup.material_override as StandardMaterial3D).albedo_color = Color("9fc4d8").lerp(Color("b8482a"), minf(1.0, o.t * 1.3))
				for it in o.items: it.node.position = ST.pot[4] + (it.node.position - ST.pot[4]).rotated(Vector3.UP, dt * (0.8 + o.kick * 4.0));it.node.position.y = 0.105 + sin(clock * 5.0 + it.node.position.x * 40.0) * 0.008
			"pan", "grill":
				o.node.rotation.z = sin(clock * 30.0) * 0.004
				if k == "grill": o.coal.emission_energy_multiplier = 1.4 + sin(clock * 9.0) * 0.5
			"oven": o.lamp.light_energy = 0.8 + sin(clock * 6.0) * 0.12
			"blender":
				o.blade.rotation.y += dt * 40.0;o.node.rotation.z = sin(clock * 60.0) * 0.012
				if o.t > 0.35 and not o.goo.visible: o.goo.visible = true;for it in o.items: it.node.visible = false
				for it in o.items: it.node.position = ST.blender[4] + Vector3(sin(clock * 22.0 + it.node.get_instance_id() % 7) * 0.03, 0.16 + sin(clock * 17.0) * 0.03, cos(clock * 22.0) * 0.03);it.node.rotation += Vector3(9, 13, 0) * dt
		if o.t >= 1.0: _done(k)

func _done(k: String) -> void :
	var o: Dictionary = stn[k]; var d: Array = ST[k];o.on = false;o.fx.emitting = false;o.bar.visible = false;o.node.rotation.z = 0.0
	if o.node.has_node("Flame"): o.node.get_node("Flame").visible = false
	if k == "oven": create_tween().tween_property(o.door, "rotation:x", 1.35, 0.4);o.lamp.light_energy = 0.0
	if k == "grill": o.coal.emission_energy_multiplier = 0.25
	if k == "blender": o.goo.visible = false
	if k == "pot": (o.soup.material_override as StandardMaterial3D).albedo_color = Color("9fc4d8")
	var names: = []; var cut: = false
	for it in o.items:
		if not names.has(it.data.n): names.append(it.data.n)
		if it.data.st == "cut": cut = true
		items.erase(it);it.node.queue_free()
	o.items.clear()
	var dn: String = d[1] + " z: " + ", ".join(names)
	if k == "pot" and names.has("střevo"): dn = "Střevní polévka"
	if k == "pot" and names.has("kost"): dn = "Vývar z Copperových kostí"
	if k == "oven" and (names.has("kaše") or names.has("maso")): dn = "Masový koláč z Coppera"
	if k == "blender" and names.has("srdíčko"): dn = "Srdíčkový koktejl"
	if k == "pan" and names.has("oko"): dn = "Volské oko (opravdové)"
	if k == "grill" and names.has("ocásek"): dn = "Ocáskový špíz"
	dishes.append({n = dn, ingr = names, icon = k, col = d[2], cut = cut})
	main.copper.stats.cooked = true;main.sfx("pop", -2, 1.4);_splat(d[4] + Vector3(0, d[6] + 0.1, 0), Color("ffd86b"), 14)
	_fill_dishes();_say("Hotovo: %s. Přetáhni to na talíř pro Coppera." % dn)
	if later.has("dish"): return
	var nd = items[items.size() - mini(dishes.size(), 4)]; var hm: Vector3 = nd.home;nd.node.position = d[4] + Vector3(0, d[6] + 0.1, 0)
	var tw: = create_tween();tw.tween_property(nd.node, "position", (d[4] + hm) * 0.5 + Vector3(0, 0.35, 0), 0.25);tw.tween_property(nd.node, "position", hm, 0.3).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_say("Hotovo: %s. Přetáhni to na talíř pro Coppera." % dn)

func _serve(it: Dictionary) -> void :
	_busy = true;items.erase(it);dishes.erase(it.data);main.sfx("pop", -4)
	var tw: = create_tween();tw.tween_property(it.node, "position", PLATE + Vector3(0, 0.03, 0), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT);tw.parallel().tween_property(it.node, "scale", Vector3.ONE * 1.15, 0.22)
	_say("Nese se Copperovi…");tw.tween_interval(0.7)
	tw.tween_callback( func(): main.serve_dish(it.data);close())

func close() -> void :
	for k in stn:
		for it in stn[k].items: basket.append(it.data)
		stn[k].items.clear()
	get_viewport().disable_3d = false
	main._update_basket_label();main.kitchen = null
	queue_free()
