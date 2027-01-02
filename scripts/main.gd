extends Node3D


const COL_FLOOR: = 1
const COL_RAG: = 4
const COL_HIT: = 8
const COL_PIECE: = 16
const L_FLOOR: = 1

var copper: Node3D
var cam: Camera3D
var tool: = "fist"
var cam_fit: = 1.0
var cam_yaw: = 0.0
var cam_pitch: = -0.18
var cam_dist: = 2.4
var cam_target: = Vector3(0, 0.6, 0)

var ui: CanvasLayer
var msg_label: Label
var bubble: Label3D
var bars: = {}
var tasks_label: RichTextLabel
var tool_btns: = {}
var sounds: = {}

static var saved_food: Array = []
var mince_count: = 0
func _revive() -> void :
	saved_food.clear()
	for rb in pieces:
		if is_instance_valid(rb) and rb.get_meta("name", "") == "kaše" and saved_food.size() < 12:
			saved_food.append(rb.global_position)
	get_tree().reload_current_scene()

func _ready() -> void :
	randomize()
	_load_save()
	( func():
		for p in saved_food: _spawn_mash(p + Vector3.UP * 0.05)
		if saved_food.size() > 0: msg("Jídlo z Coppera pořád leží tady… 🍽")
	).call_deferred()
	_build_world()
	_build_kitchen_props()
	copper = preload("res://scripts/copper.gd").new()
	copper.main = self
	add_child(copper)
	copper.said.connect(_on_said)
	_apply_gfx()
	_prewarm.call_deferred()
	_build_ui()
	fps = preload("res://scripts/fps.gd").new();fps.main = self;add_child(fps)
	tools2 = preload("res://scripts/tools2.gd").new();tools2.main = self;add_child(tools2)
	behavior = preload("res://scripts/behavior.gd").new();behavior.main = self;add_child(behavior)
	if not menu_seen: _build_menu()
	for n in ["punch", "hammer", "slash", "chop", "pistol", "shotgun", "squish", "vomit", "thud", "grab", "akm", "rocket", "explosion", "grinder", "grind_flesh", "geiger", "pop", "nom", "sizzle", "squeak", "fart", "burp", "zap", "fire", "splash", "bubbles"]:
		sounds[n] = load("res://assets/sfx/%s.wav" % n)
	_init_particles()




func _build_world() -> void :
	var env: = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("2a1a12")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.74, 0.66);env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we: = WorldEnvironment.new();we.environment = env;add_child(we)
	if room == 2: env.ambient_light_color = Color(0.62, 0.56, 0.6);env.ambient_light_energy = 0.55;env.background_color = Color("1a1212")
	var sun: = DirectionalLight3D.new();sun.rotation_degrees = Vector3(-55, 30, 0);sun.light_energy = [1.05, 1.0, 0.3, 1.0][room];sun.shadow_enabled = true
	add_child(sun)

	var fl: = StaticBody3D.new();fl.collision_layer = COL_FLOOR;fl.collision_mask = 0
	var cs: = CollisionShape3D.new(); var bx: = BoxShape3D.new();bx.size = Vector3(12, 1, 12);cs.shape = bx;cs.position.y = -0.5
	fl.add_child(cs)
	var mi: = MeshInstance3D.new(); var pm: = PlaneMesh.new();pm.size = Vector2(12, 12);mi.mesh = pm;mi.layers = L_FLOOR
	mi.material_override = preload("res://scripts/remaster.gd").tmat("flag" if room == 2 else "planks", Vector3(6, 6, 1) if room == 2 else Vector3(5, 5, 1), Color("a8a09a") if room == 2 else Color("f0d2aa"), 1.0 if room == 2 else 0.5, false, 0.9 if room == 2 else 0.55)
	fl.add_child(mi);add_child(fl)
	_build_room()

	for w in [[Vector3(0, 1, -3.2), Vector3(8, 4, 0.4)], [Vector3(0, 1, 3.2), Vector3(8, 4, 0.4)], [Vector3(-3.2, 1, 0), Vector3(0.4, 4, 8)], [Vector3(3.2, 1, 0), Vector3(0.4, 4, 8)]]:
		var wb: = StaticBody3D.new();wb.collision_layer = COL_FLOOR;wb.position = w[0]
		var wc: = CollisionShape3D.new(); var ws: = BoxShape3D.new();ws.size = w[1];wc.shape = ws;wb.add_child(wc);add_child(wb)
	cam = Camera3D.new();cam.fov = 55;cam.near = 0.02;add_child(cam);cam.current = true
	bubble = Label3D.new();bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED;bubble.font_size = 52;bubble.pixel_size = 0.0016
	bubble.modulate = C_INK;bubble.outline_size = 26;bubble.outline_modulate = C_CREAM;bubble.font = ui_font(800);bubble.width = 540;bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART;bubble.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM;bubble.line_spacing = -14;bubble.no_depth_test = true;bubble.visible = false
	add_child(bubble)


static var room: = 0
const ROOM_NAMES: = ["Chata", "", "Mučírna"]
func _build_room() -> void :
	var RM: = preload("res://scripts/remaster.gd")
	if room == 2: RM.dungeon(self, 3.2, L_FLOOR, COL_FLOOR)
	else: RM.cabin(self, 3.2, L_FLOOR, COL_FLOOR)
	RM.bake(self)




const C_CREAM: = Color("fff8ee");const C_INK: = Color("54301a");const C_OR: = Color("ff8f2b");const C_SOFT: = Color("fbe9d2")
static var _fonts: = {}
static func ui_font(w: = 600) -> Font:
	if not _fonts.has(w):
		var f: FontFile = load("res://assets/fonts/baloo_%d.woff2" % w);f.fallbacks = [load("res://assets/fonts/baloo_ext_%d.woff2" % w), load("res://assets/ui/ui_font.ttf")];_fonts[w] = f
	return _fonts[w]
func _sb(col: Color, r: = 22, border: = Color(0, 0, 0, 0), bw: = 0, shadow: = 8) -> StyleBoxFlat:
	var s: = StyleBoxFlat.new();s.bg_color = col;s.set_corner_radius_all(r);s.corner_detail = 10;s.set_content_margin_all(10)
	s.border_color = border;s.set_border_width_all(bw);s.anti_aliasing = true
	s.shadow_color = Color(0.25, 0.12, 0.04, 0.16);s.shadow_size = shadow;s.shadow_offset = Vector2(0, 3)
	return s

func _lip(col: Color, r: = 24, down: = false, shadow: = 0) -> StyleBoxFlat:
	var s: = _sb(col, r, col.darkened(0.2), 0, shadow);s.border_width_bottom = 0 if down else 5
	if down: s.expand_margin_top = -4;s.content_margin_top = 14
	return s
func _style_btn(b: Button, n: Color, p: Color, r: = 24, ink: = C_INK, ink_p: = Color.WHITE) -> void :
	b.add_theme_stylebox_override("normal", _lip(n, r));b.add_theme_stylebox_override("hover", _lip(n, r));b.add_theme_stylebox_override("pressed", _lip(p, r));b.add_theme_stylebox_override("hover_pressed", _lip(p, r))
	for c in ["font_color", "font_hover_color", "font_focus_color"]: b.add_theme_color_override(c, ink)
	for c in ["font_pressed_color", "font_hover_pressed_color"]: b.add_theme_color_override(c, ink_p)

func _icon_btn(icon: String, txt: String, sz: = Vector2(124, 140)) -> Button:
	var b: = Button.new();b.icon = load("res://assets/ui/%s.png" % icon);b.expand_icon = true
	b.text = txt;b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP;b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = sz;b.add_theme_constant_override("icon_max_width", 72)
	b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS;b.focus_mode = Control.FOCUS_NONE
	b.pivot_offset = sz / 2
	b.button_down.connect( func():
		b.self_modulate = Color(1.1, 1.0, 0.9)
		var tw: = b.create_tween();tw.tween_property(b, "scale", Vector2(0.9, 0.9), 0.06);tw.tween_property(b, "scale", Vector2(1.05, 1.05), 0.1);tw.tween_property(b, "scale", Vector2.ONE, 0.08))
	b.button_up.connect( func(): b.self_modulate = Color.WHITE)
	return b

func _build_ui() -> void :
	ui = CanvasLayer.new();add_child(ui)
	var INK: = C_INK
	var theme: = Theme.new();theme.default_font_size = 22;theme.default_font = ui_font(600)
	theme.set_stylebox("normal", "Button", _lip(C_CREAM, 24, false, 5));theme.set_stylebox("hover", "Button", _lip(C_CREAM, 24, false, 5))
	theme.set_stylebox("pressed", "Button", _lip(C_OR, 24, false, 5));theme.set_stylebox("hover_pressed", "Button", _lip(C_OR, 24, false, 5));theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_focus_color"]: theme.set_color(c, "Button", INK)
	for c in ["font_pressed_color", "font_hover_pressed_color"]: theme.set_color(c, "Button", Color.WHITE)
	theme.set_color("font_color", "Label", INK)
	var root: = Control.new();root.set_anchors_preset(Control.PRESET_FULL_RECT);root.mouse_filter = Control.MOUSE_FILTER_IGNORE;root.theme = theme
	ui.add_child(root)

	var dock: = PanelContainer.new(); var ds: = _sb(C_CREAM, 0, Color.TRANSPARENT, 0, 18);ds.corner_radius_top_left = 36;ds.corner_radius_top_right = 36;ds.content_margin_left = 14;ds.content_margin_right = 14;ds.content_margin_top = 14;ds.content_margin_bottom = 26
	dock.add_theme_stylebox_override("panel", ds);dock.set_anchors_preset(Control.PRESET_BOTTOM_WIDE);dock.offset_top = - DOCK_H;dock.offset_bottom = 0
	root.add_child(dock);ui_blocks.append(dock)
	var col: = VBoxContainer.new();col.add_theme_constant_override("separation", 10);dock.add_child(col)
	var seg: = PanelContainer.new(); var ss: = _sb(C_SOFT, 25, Color.TRANSPARENT, 0, 0);ss.set_content_margin_all(5);seg.add_theme_stylebox_override("panel", ss);seg.size_flags_horizontal = Control.SIZE_SHRINK_CENTER;col.add_child(seg)
	var tab_row: = HBoxContainer.new();tab_row.add_theme_constant_override("separation", 4);seg.add_child(tab_row)
	for ti in 2:
		var tbn: = Button.new();tbn.text = ["Items", "Torture"][ti];tbn.toggle_mode = true;tbn.focus_mode = Control.FOCUS_NONE
		tbn.custom_minimum_size = Vector2(190, 42);tbn.add_theme_font_size_override("font_size", 22);tbn.add_theme_font_override("font", ui_font(800))
		var tn: = _sb(Color(1, 1, 1, 0), 21, Color.TRANSPARENT, 0, 0); var tp: = _sb(Color("4fa8e8") if ti == 0 else Color("e5483a"), 21, Color.TRANSPARENT, 0, 4)
		for q in [tn, tp]: q.set_content_margin_all(2)
		tbn.add_theme_stylebox_override("normal", tn);tbn.add_theme_stylebox_override("hover", tn);tbn.add_theme_stylebox_override("pressed", tp);tbn.add_theme_stylebox_override("hover_pressed", tp)
		tbn.pressed.connect( func(): _show_tab(ti));tab_row.add_child(tbn);tab_btns.append(tbn)
	var cat_row: = HBoxContainer.new();cat_row.alignment = BoxContainer.ALIGNMENT_CENTER;cat_row.add_theme_constant_override("separation", 4);col.add_child(cat_row)
	var tool_row: = HBoxContainer.new();tool_row.alignment = BoxContainer.ALIGNMENT_CENTER;tool_row.custom_minimum_size.y = 132;col.add_child(tool_row)
	var names: = {grab = "Ruka", hand = "Manipulace", fist = "Pěst", slap = "Facka", kick = "Kopnutí", hammer = "Kladivo", knife = "Nůž", axe = "Sekera", grinder = "Bruska", pistol = "Pistole", shotgun = "Brokovnice", akm = "AKM", rocket = "Raketomet", acid = "Kyselina", radiation = "Radiace", pump = "Nafukovač", food = "Krmení", dynamite = "Dynamit", mincer = "Mlýnek", clone = "Kopie", blood = "Krev", injection = "Injekce", fire = "Oheň", shock = "Elektřina", bath = "Vana", flood = "Zatopit", medkit = "Ošetřit", scissors = "Nůžky", saw = "Pila", cage = "Klec", rope = "Provaz", freezer = "Mrazák", press = "Lis", roller = "Válec", microwave = "Mikrovlnka", dog = "Pes", guillotine = "Gilotina", stretch = "Natahování", clipper = "Strojek", surgery = "Operace", bag = "Sáček", dissolve = "Rozpouštědlo", scalpel = "Skalpel"}
	for ci in CATS.size():
		var cat: Array = CATS[ci]
		var grp: = HBoxContainer.new();grp.add_theme_constant_override("separation", 10);grp.visible = false;tool_row.add_child(grp);cat_groups.append(grp)
		var nt: int = cat[2].size(); var bw: float = minf(150.0, (660.0 - 8.0 * (nt - 1)) / nt)
		if nt > 4: grp.add_theme_constant_override("separation", 8)
		for k in cat[2]:
			var b: = _icon_btn(k, names[k], Vector2(bw, 132));b.toggle_mode = true;b.clip_text = true;_style_btn(b, C_SOFT, C_OR, 26);b.button_pressed = k == tool
			b.add_theme_font_size_override("font_size", 21 if bw > 120 else (17 if bw > 108 else 14));b.add_theme_constant_override("icon_max_width", int(minf(70.0, bw - 24.0)))
			b.pressed.connect( func(): _set_tool("" if tool == k else k));grp.add_child(b);tool_btns[k] = b
			tool_cat[k] = ci
		var cb: = _icon_btn(cat[1], cat[0], Vector2(92, 80));cb.toggle_mode = true
		cb.add_theme_font_size_override("font_size", 16);cb.add_theme_constant_override("icon_max_width", 38)
		var cbn: = _sb(Color(1, 1, 1, 0), 20, Color.TRANSPARENT, 0, 0); var cbp: = _sb(Color("ffdcae"), 20, Color.TRANSPARENT, 0, 0)
		for q in [cbn, cbp]: q.set_content_margin_all(4)
		cb.add_theme_stylebox_override("normal", cbn);cb.add_theme_stylebox_override("hover", cbn);cb.add_theme_stylebox_override("pressed", cbp);cb.add_theme_stylebox_override("hover_pressed", cbp)
		cb.add_theme_color_override("font_color", Color(C_INK, 0.6));cb.add_theme_color_override("font_pressed_color", Color("b04a08"));cb.add_theme_color_override("font_hover_pressed_color", Color("b04a08"))
		cb.pressed.connect( func(): _show_cat(ci));cat_row.add_child(cb);cat_btns.append(cb)
	_show_cat(tool_cat.get(tool, 0))

	var eye: = _icon_btn("eye", "", Vector2(68, 68));eye.add_theme_constant_override("icon_max_width", 46);eye.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	eye.offset_left = 14;eye.offset_right = 82;eye.offset_top = - DOCK_H - 82;eye.offset_bottom = - DOCK_H - 14;root.add_child(eye);ui_blocks.append(eye)
	eye.pressed.connect( func():
		ui_hidden = not ui_hidden
		dock.visible = not ui_hidden;side_box.visible = not ui_hidden
		for n in root.get_children():
			if n is HFlowContainer: n.visible = false
		eye.icon = load("res://assets/ui/%s.png" % ("eye_off" if ui_hidden else "eye"))
		eye.offset_top = -100.0 if ui_hidden else - DOCK_H - 82;eye.offset_bottom = eye.offset_top + 68
		if ui_hidden: _set_tool("")
		msg("UI schované – volné otáčení kamerou" if ui_hidden else ""))

	var side: = VBoxContainer.new();side.set_anchors_preset(Control.PRESET_TOP_RIGHT);side.offset_right = -14;side.offset_top = 18;side.offset_left = -88
	side.add_theme_constant_override("separation", 8);root.add_child(side);ui_blocks.append(side);side_box = side

	var more_pan: = PanelContainer.new();more_pan.add_theme_stylebox_override("panel", _sb(C_CREAM, 30, Color.TRANSPARENT, 0, 14))
	more_pan.set_anchors_preset(Control.PRESET_TOP_RIGHT);more_pan.offset_right = -102;more_pan.offset_top = 104;more_pan.offset_left = -430
	more_pan.visible = false;root.add_child(more_pan);ui_blocks.append(more_pan)
	var more: = GridContainer.new();more.columns = 3;more.add_theme_constant_override("h_separation", 10);more.add_theme_constant_override("v_separation", 10);more_pan.add_child(more)
	var heal: = _icon_btn("heal", "", Vector2(88, 88));heal.pressed.connect(_revive);side.add_child(heal)
	var wb: = _icon_btn("walk", "", Vector2(110, 110));wb.toggle_mode = true;wb.button_pressed = true;more.add_child(wb)
	wb.toggled.connect( func(on): copper.walk_on = on;msg("Chodí" if on else "Stojí"))
	var vb: = _icon_btn("voice", "", Vector2(110, 110));vb.toggle_mode = true;vb.button_pressed = true;more.add_child(vb)
	vb.toggled.connect( func(on): copper.voice_on = on;vb.icon = load("res://assets/ui/%s.png" % ("voice" if on else "mute"));copper.stop_voice())
	var mb: = Button.new();mb.text = "Muž";mb.toggle_mode = true;mb.button_pressed = male_on;mb.custom_minimum_size = Vector2(88, 88);mb.focus_mode = Control.FOCUS_NONE;mb.add_theme_font_size_override("font_size", 24);more.add_child(mb)
	mb.toggled.connect( func(on): male_on = on;mb.text = "Muž" if on else "Muž ✕";msg("Hlas Muže zapnutý" if on else "Hlas Muže vypnutý");_save())
	var mk: = _icon_btn("medkit", "", Vector2(88, 88));more.add_child(mk)
	mk.pressed.connect( func(): _set_tool("medkit");msg("Ošetřování: klepni na ránu"))
	var kb: = _icon_btn("kitchen", "", Vector2(88, 88));more.add_child(kb)
	kb.pressed.connect(open_kitchen)
	var fb: = _icon_btn("player", "", Vector2(88, 88));side.add_child(fb)
	_style_btn(fb, Color("7cc3f5"), Color("4fa8e8"), 24)
	fb.pressed.connect( func(): fps.enter())
	var mo: = _icon_btn("more", "", Vector2(88, 88));mo.add_theme_color_override("icon_normal_color", C_INK);mo.add_theme_color_override("icon_hover_color", C_INK);mo.toggle_mode = true;side.add_child(mo)
	mo.toggled.connect( func(on): more_pan.visible = on)
	var cb: = _icon_btn("camera", "", Vector2(88, 88));more.add_child(cb);cb.pressed.connect(take_photo)
	var tb: = _icon_btn("tasks", "", Vector2(110, 110));tb.toggle_mode = true;more.add_child(tb)

	for ch in more.get_children(): ch.custom_minimum_size = Vector2(98, 92);_style_btn(ch, C_SOFT, C_OR, 24)
	var cmdb: = _icon_btn("cmd", "", Vector2(88, 88));cmdb.toggle_mode = true;side.add_child(cmdb)
	var cmd_bar: = HFlowContainer.new();cmd_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE);cmd_bar.offset_left = 16;cmd_bar.offset_right = -16;cmd_bar.offset_left = 96;cmd_bar.offset_top = - DOCK_H - 290;cmd_bar.offset_bottom = - DOCK_H - 96
	cmd_bar.alignment = FlowContainer.ALIGNMENT_CENTER;cmd_bar.add_theme_constant_override("h_separation", 8);cmd_bar.add_theme_constant_override("v_separation", 8)
	cmd_bar.visible = false;root.add_child(cmd_bar);ui_blocks.append(cmd_bar)
	for cm in [["lie", "Lehni"], ["sit", "Sedni"], ["come", "Ke mně"], ["stand", "Vstaň"], ["stay", "Zůstaň"], ["table", "Na stůl"], ["zap", "⚡ Jiskry"], ["rip", "Vyrvi si to"]]:
		var bb: = Button.new();bb.text = cm[1];bb.custom_minimum_size = Vector2(140, 54);bb.focus_mode = Control.FOCUS_NONE
		bb.add_theme_font_size_override("font_size", 21); var kk: String = cm[0]
		bb.pressed.connect( func(): if copper: copper.command(kk))
		cmd_bar.add_child(bb)
	for sbn in side.get_children(): sbn.custom_minimum_size = Vector2(74, 74);sbn.add_theme_constant_override("icon_max_width", 48)
	cmdb.toggled.connect( func(on): cmd_bar.visible = on)

	var psy: = PanelContainer.new(); var pst: = _sb(Color(C_CREAM, 0.94), 36, Color.TRANSPARENT, 0, 8);pst.set_content_margin_all(7);pst.content_margin_left = 10;pst.content_margin_right = 10;psy.add_theme_stylebox_override("panel", pst)
	psy.position = Vector2(14, 18);psy.mouse_filter = Control.MOUSE_FILTER_IGNORE;root.add_child(psy)
	var prow: = HBoxContainer.new();prow.add_theme_constant_override("separation", 5);psy.add_child(prow)
	for k in [["pain", Color("ef3b57")], ["fear", Color("ff9f45")], ["nausea", Color("55b86f")], ["hunger", Color("f0a21c")], ["thirst", Color("3da5ee")], ["tired", Color("8177c9")], ["toilet", Color("d9b32a")]]:
		var rg: = preload("res://scripts/ring.gd").new();rg.max_value = 100;rg.col = k[1];rg.tex = load("res://assets/ui/%s.png" % k[0]);prow.add_child(rg);bars[k[0]] = rg

	var tl: = Button.new();tl.flat = true;tl.focus_mode = Control.FOCUS_NONE;tl.set_anchors_preset(Control.PRESET_FULL_RECT);bars.toilet.add_child(tl)
	for sn in ["normal", "hover", "pressed", "focus"]: tl.add_theme_stylebox_override(sn, StyleBoxEmpty.new())
	tl.pressed.connect( func(): if copper: copper.go_toilet())

	tasks_label = RichTextLabel.new();tasks_label.bbcode_enabled = true;tasks_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tasks_label.offset_right = -102;tasks_label.offset_top = 104;tasks_label.offset_left = -494;tasks_label.offset_bottom = 620
	tasks_label.add_theme_font_size_override("normal_font_size", 19);tasks_label.add_theme_color_override("default_color", INK)
	tasks_label.mouse_filter = Control.MOUSE_FILTER_IGNORE;tasks_label.visible = false
	var bg: = _sb(C_CREAM, 28, Color.TRANSPARENT, 0, 14);bg.set_content_margin_all(18)
	tasks_label.add_theme_stylebox_override("normal", bg);root.add_child(tasks_label)
	tb.toggled.connect( func(on): tasks_label.visible = on)

	msg_label = Label.new();msg_label.position = Vector2(14, 108)
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER;msg_label.add_theme_font_size_override("font_size", 25);msg_label.add_theme_color_override("font_color", Color.WHITE)
	var mst: = _sb(Color(0.24, 0.12, 0.06, 0.86), 26, Color.TRANSPARENT, 0, 6);mst.content_margin_left = 24;mst.content_margin_right = 24;mst.content_margin_top = 5;mst.content_margin_bottom = 5
	msg_label.add_theme_stylebox_override("normal", mst);msg_label.modulate.a = 0;msg_label.mouse_filter = Control.MOUSE_FILTER_IGNORE;root.add_child(msg_label)

const DOCK_H: = 326.0

const CATS: = [
	["Ruce", "grab", ["grab", "hand", "clipper"], 0], 
	["Jídlo", "food", ["food", "blood", "clone"], 0], 
	["Péče", "medkit", ["medkit", "surgery", "scalpel"], 0], 
	["Bití", "fist", ["fist", "slap", "kick", "hammer", "stretch"], 1], 
	["Ostré", "knife", ["knife", "scissors", "axe", "saw", "grinder"], 1], 
	["Zbraně", "akm", ["pistol", "shotgun", "akm", "rocket", "dynamite"], 1], 
	["Chemie", "acid", ["acid", "radiation", "pump", "injection", "dissolve"], 1], 
	["Živly", "fire", ["fire", "shock", "bath", "flood"], 1], 
	["Stroje", "press", ["press", "roller", "microwave", "freezer", "mincer", "guillotine"], 1], 
	["Pouta", "cage", ["cage", "rope", "bag", "dog"], 1], 
]
var cat_groups: Array[HBoxContainer] = []
var cat_btns: Array[Button] = []
var tool_cat: = {}
var bar_tab: = 0
var tab_btns: Array = []
func _show_tab(t: int) -> void :
	bar_tab = t
	for i in tab_btns.size(): tab_btns[i].button_pressed = i == t
	for i in cat_btns.size(): cat_btns[i].visible = CATS[i][3] == t
	for i in CATS.size():
		if CATS[i][3] == t: _show_cat(i);break
func _show_cat(ci: int) -> void :
	bar_tab = CATS[ci][3]
	for i in tab_btns.size(): tab_btns[i].button_pressed = i == bar_tab
	for i in cat_btns.size(): cat_btns[i].visible = CATS[i][3] == bar_tab
	for i in cat_groups.size():
		cat_groups[i].visible = i == ci
		cat_btns[i].button_pressed = i == ci

func _set_tool(k: String) -> void :
	tool = k
	if k == "": msg("Žádný nástroj – táhni prstem a otáčej kamerou")
	if copper and copper.has_method("react_tool"): copper.react_tool(k)
	for b in tool_btns: tool_btns[b].button_pressed = b == k
	if k != "" and tool_cat.has(k) and cat_groups.size() > 0 and not cat_groups[tool_cat[k]].visible: _show_cat(tool_cat[k])

var _msg_tw: Tween

const MSG_M: = [["Teče jí", "Teče mu"], ["Točí se jí", "Točí se mu"], ["Omdlela", "Omdlel"], ["Došlo jí", "Došlo mu"], ["jedla", "jedl"], ["snědla", "snědl"], ["vypila", "vypil"], 
	["Zemřela", "Zemřel"], ["Zakopla", "Zakopl"], ["Odpadlo jí", "Odpadlo mu"], ["Říhla", "Říhl"], ["Spolkla", "Spolkl"], ["zraněné", "zraněného"], ["začíná jíst", "začíná jíst"], 
	["Usmažila", "Usmažil"], ["Zabil ji", "Zabil ho"], ["Uhořela", "Uhořel"], ["Shořela", "Shořel"], ["Utopila", "Utopil"], ["Vytrhla", "Vytrhl"], ["Snědla", "Snědl"], 
	["Spadla", "Spadl"], ["Brečí a jde", "Brečí a jde"], ["ji ", "ho "], ["jí ", "mu "], ["zabila", "zabil"], ["Zmrzla", "Zmrzl"], ["Usnula", "Usnul"], ["Probudila", "Probudil"], ["zvracela", "zvracel"], ["Nafoukla", "Nafoukl"], ["praskla", "praskl"], ["Vyhladověla", "Vyhladověl"], ["Počůrala", "Počůral"]]
func msg(t: String) -> void :
	if t == "": return
	if copper and copper.COPPER: t = copper._boyify(t)
	if copper and copper.COPPER:
		for pr in MSG_M: t = t.replace(pr[0], pr[1])
	msg_label.add_theme_font_size_override("font_size", 25 if t.length() < 46 else 19); if t.length() > 36:
		var cut: = t.find(" ", t.length() / 2 - 2)
		if cut > 0: t = t.substr(0, cut) + "\n" + t.substr(cut + 1)
	msg_label.text = t;msg_label.reset_size();msg_label.position = Vector2(maxf(92.0, (get_viewport().get_visible_rect().size.x - msg_label.size.x) / 2.0), 108.0 if fps and fps.active else get_viewport().get_visible_rect().size.y - DOCK_H - msg_label.size.y - 16.0);msg_label.modulate.a = 1
	if _msg_tw: _msg_tw.kill()
	_msg_tw = create_tween();_msg_tw.tween_interval(1.4);_msg_tw.tween_property(msg_label, "modulate:a", 0.0, 0.4)

var bubble_t: = 0.0
func _on_said(txt: String) -> void :
	bubble.text = txt;bubble.visible = true;bubble_t = 0.6 + txt.length() * 0.06

func sfx(n: String, vol: = 0.0, pitch: = 1.0) -> void :
	var p: = AudioStreamPlayer.new();p.stream = sounds[n];p.volume_db = vol;p.pitch_scale = pitch * randf_range(0.9, 1.1)
	add_child(p);p.play();p.finished.connect(p.queue_free)




var TASKS: = [
	["Dej mu monokl", "mono"], ["Udeř do břicha, až zvrací", "vomit"], ["Kladivem do hlavy (motá se)", "dizzy"], 
	["Udělej řezné rány", "cuts"], ["Rozsekni břicho (vnitřnosti)", "guts"], ["Uřízni ucho", "cut_ear"], ["Usekni ruku", "cut_arm"], ["Usekni jen část končetiny", "partial"], 
	["Ať kulhá", "limped"], ["Ať se plazí po zemi", "crawled"], ["Ať omdlí bolestí", "fainted"], ["Shoď ho na zem", "fell_down"], 
	["Chyť ho a hoď s ním", "thrown"], ["Rozdrť utrženou část", "crushed"], ["Rozbreč ho", "cried"], 
	["Zastřel ho do srdce", "heartshot"], ["Rozstřílej ho z AKM", "akm"], ["Odpal ho raketometem", "rocket"], 
	["Uřízni končetinu bruskou", "grinder_sever"], ["Ozař ho radiací", "irradiated"], 
	["Polij ho kyselinou", "acid"], ["Dej mu sníst dynamit", "dynamite"], ["Ať sní vlastní vnitřnosti", "ate_self"], 
	["Umel ho v mlýnku", "minced"], ["Rozbij mu nos", "nosebleed"], ["Kopni ho", "kicked"], ["Přecpi ho, až mu praskne bříško", "food_burst"], ["Zabij kopii", "clone_killed"], ["Rozemel kopii", "clone_minced"], ["Nakrm ho kopií", "ate_clone"], ["Uvař z něj jídlo", "cooked"], ["Nech se zabít od Coppera", "killed_player"], ["Dej mu injekci", "injected"], ["Ať zesílený zabije kopii", "rage_kill"], ["Ať kopii i sní", "rage_ate"], ["Zapal ho", "burned"], ["Dej mu vypít krev", "drank_blood"], ["Ať sní hovínko nebo zvratky", "ate_gross"], ["Fackou ho donuť uklidit pusou", "slap_forced"], ["Ať zuřivý sní hovínko", "rage_poop"], ["Ať shoří na uhel", "burned_down"], ["Zabij ho proudem", "electrocuted"], ["Utop ho ve vaně", "drowned"], ["Zatop celý pokoj", "flooded"], ["Zraněné dej injekci – sní se", "self_eaten"], ["Usmaž ho v elektrické vodě", "fried"], ["Dej mu ochutnat jídlo", "tasted"], ["Přecpi ho, až bude shitting", "pooped"], ["Ať si říhne", "burped"], ["Ať se počůrá", "peed"], ["Vyfoť ho", "photo"], ["Ostříhej ho dohola", "bald"], ["Rozřež ho pilou napůl", "sawn"], ["Zavři ho do klece", "caged"], ["Svaž ho provazem", "tied"], ["Zmraz ho v mrazáku", "frozen"], ["Rozbij zmrzlou na kousky", "shattered"], ["Rozplácni ho na placku", "flattened"], ["Dej ho do mikrovlnky", "microwaved"], ["Ať ho sežere pes", "dog_ate"], ["Usekni mu hlavu gilotinou", "guillotined"], ["Ohol ho strojkem dohola", "shaved"], ["Vyndej mu při operaci 3 orgány", "surgeon"], ["Utrhni mu něco natahováním", "torn"], ["Nech ho vyhladovět", "starving"], ["Ať jde spát do postele", "slept"], ["Vzbuď ho", "woken"], ["Ať prosí na kolenou", "begged"], ["Ošetři ho", "treated"], ["Přecpi ho jídlem", "overfed"], ["Nafoukni ho, až praskne", "popped"], ["Trefa do hlavy", "headshot"], ["Brokovnicí ustřel končetinu", "shot_sever"], 
]
var done: = {}
func _check_tasks() -> void :
	var s: Dictionary = copper.stats
	var txt: = "[b]Úkoly[/b]\n"
	for tk in TASKS:
		var val = s.get(tk[1], false)
		var ok: bool = (val is bool and val) or ((val is int or val is float) and val > 0)
		if done.has(tk[1]): ok = true
		if ok and not done.has(tk[1]): done[tk[1]] = true;msg("" + tk[0]);_save()
		txt += ("[color=#4a9a58][s]%s[/s][/color]\n" if ok else "%s\n") % tk[0]
	tasks_label.text = txt




var touches: = {}
var down_pos: = Vector2.ZERO
var down_time: = 0
var moved: = false
var pinch_d: = 0.0
var held_piece: RigidBody3D = null
var grab_plane: = Plane()
var grab_off: = Vector3.ZERO
var held_char: = false

var ui_blocks: Array[Control] = []
func _over_ui(pos: Vector2) -> bool:
	for c in ui_blocks:
		if c.is_visible_in_tree() and c.get_global_rect().has_point(pos): return true
	return false

var fps: Node
var tools2: Node
var behavior: Node

var finger_p: = Vector2.ZERO; var finger_t: = 0.0; var finger_v: = 0.0; var _fdown: = false
const HURT_TOOLS: = ["fist", "slap", "kick", "hammer", "knife", "scissors", "axe", "saw", "grinder", "scalpel", "stretch", "shock", "fire", "injection"]
func finger_world(head: Vector3) -> Vector3:
	var d: = maxf(0.3, (head - cam.global_position).dot( - cam.global_basis.z) - 0.45)
	return cam.project_position(finger_p, d)
func noise(p: Vector3, s: = 1.0) -> void :
	if copper: copper.hear(p, s)
	for c in clones: if is_instance_valid(c): c.hear(p, s)
func _input(e: InputEvent) -> void :
	if menu != null or not (e is InputEventScreenTouch or e is InputEventScreenDrag) or e.index != 0: return
	finger_p = e.position
	if e is InputEventScreenDrag: finger_t = 1.6;finger_v = maxf(finger_v, e.velocity.length());return
	_fdown = e.pressed;finger_t = 1.6
	if e.pressed and copper and tool in HURT_TOOLS and not _over_ui(e.position):
		var h: Vector3 = copper.bone_xf(copper.BN.head).origin
		if not cam.is_position_behind(h) and cam.unproject_position(h).distance_to(e.position) < 190.0: copper.startle()
	if e.pressed and tool == "" and not _over_ui(e.position) and not (fps and fps.active):

		var o: = cam.project_ray_origin(e.position); var d: = cam.project_ray_normal(e.position); var k: = 9.0
		for ax in 3:
			var lo: float = [-2.9, 0.0, -2.9][ax]; var hi: float = [2.9, 2.6, 2.9][ax]
			if absf(d[ax]) > 0.001: k = minf(k, ((hi if d[ax] > 0 else lo) - o[ax]) / d[ax])
		var hit: = _ray(e.position, 0.0, COL_HIT | COL_RAG)
		if hit.is_empty() or not (hit.collider.has_meta("bone") or hit.collider is PhysicalBone3D): sfx("thud", -16, 2.2);noise(hit.position if not hit.is_empty() else o + d * maxf(k, 0.2), 1.0)
func _unhandled_input(e: InputEvent) -> void :
	if fps and fps.active:
		if e is InputEventScreenTouch and _over_ui(e.position): return
		fps.handle(e);return
	if e is InputEventScreenTouch and _over_ui(e.position):
		if not e.pressed: touches.erase(e.index)
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			touches[e.index] = e.position
			if touches.size() == 1:
				down_pos = e.position;down_time = Time.get_ticks_msec();moved = false
				if tool == "grab" or tool == "hand":
					if copper: copper.hand_mode = tool == "hand"
					_try_grab(e.position)
				if tool == "grab" or tool in HOLD_TOOLS: male(tool)
				if tool in HOLD_TOOLS: holding = true;hold_pos = e.position;akm_t = 0.0
			elif touches.size() == 2:
				var p: Array = touches.values();pinch_d = p[0].distance_to(p[1])
		else:
			touches.erase(e.index)
			if holding:
				holding = false;_stop_grinder();tools2.stretch_end();

				if tool in ["knife", "scalpel"] and not moved and Time.get_ticks_msec() - down_time < 350:
					var keep: = tool
					var near_hole: = false
					if copper and copper.belly_hole:
						var hr2: = _ray(e.position, 0.0, COL_HIT | COL_RAG)
						near_hole = not hr2.is_empty() and hr2.position.distance_to(copper.belly_hole.global_position) < 0.16
					if tool == "scalpel" and not near_hole: tool = "knife"
					_use_tool(e.position);tool = keep
				return
			if held_piece or held_char or held_rope != null:
				var tap: bool = not moved and Time.get_ticks_msec() - down_time < 350
				_release_grab()
				if tap and tool == "hand" and copper: copper.hand_tap()
				return
			if touches.is_empty() and not moved and Time.get_ticks_msec() - down_time < 400 and tool != "grab" and tool != "hand":
				_use_tool(e.position)
	elif e is InputEventScreenDrag:
		touches[e.index] = e.position
		if e.position.distance_to(down_pos) > 12: moved = true
		if held_piece or held_char or held_rope != null: _drag_grab(e.position);return
		if holding and touches.size() == 1: hold_pos = e.position;return
		if touches.size() == 1 and moved and tool != "hand":
			cam_yaw -= e.relative.x * 0.008;cam_pitch = clamp(cam_pitch - e.relative.y * 0.006, -1.2, 0.25)
		elif touches.size() == 2:
			var p: Array = touches.values(); var d: float = p[0].distance_to(p[1])
			if pinch_d > 0: cam_dist = clamp(cam_dist * pinch_d / d, 0.8, 5.0)
			pinch_d = d
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: cam_dist = max(0.8, cam_dist * 0.9)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: cam_dist = min(5.0, cam_dist * 1.1)

func _ray(pos: Vector2, dir_jitter: = 0.0, mask: = COL_HIT | COL_PIECE) -> Dictionary:
	var from: = cam.project_ray_origin(pos)
	var dir: = cam.project_ray_normal(pos)
	if dir_jitter > 0: dir = (dir + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * dir_jitter).normalized()
	var q: = PhysicsRayQueryParameters3D.create(from, from + dir * 20.0, mask)
	var r: = get_world_3d().direct_space_state.intersect_ray(q)
	if not r.is_empty(): r["dir"] = dir
	return r

func _use_tool(pos: Vector2) -> void :
	if tool == "": return
	if tool in ["pistol", "shotgun", "rocket"]: noise(cam.global_position, 1.6)
	if tool != "slap" and not tool in HOLD_TOOLS: male(tool)
	if tools2.try_shatter(pos): return

	if copper and copper.belly_hole and tool == "food":
		var fr: = _ray(pos, 0.0, COL_HIT | COL_RAG)
		if not fr.is_empty() and fr.position.distance_to(copper.belly_hole.global_position) < 0.16:
			copper.eat_own_organ();return
	if copper and copper.belly_hole and tool in ["grab", "stretch", "scalpel"]:
		var hr: = _ray(pos, 0.0, COL_HIT | COL_RAG)
		if not hr.is_empty() and hr.position.distance_to(copper.belly_hole.global_position) < 0.16:
			copper.spread_belly();return
	if behavior.tap_bed(pos): return
	if tool == "dissolve":
		var dr: = _ray(pos, 0.0, COL_HIT | COL_RAG)
		if not dr.is_empty():
			var dch: Node = _who(dr.collider)
			if dch and dch.has_method("start_dissolve"): dch.start_dissolve();_check_tasks()
		return
	if tool in ["scissors", "cage", "rope", "freezer", "press", "roller", "microwave", "dog", "guillotine", "surgery", "bag"]: tools2.tap(tool, pos);_check_tasks();return
	if tool == "rocket": _fire_rocket(pos);return
	if tool == "radiation": _place_barrel(pos);return
	if tool == "food": _throw_food(pos);return
	if tool == "dynamite": _throw_food(pos, true);return
	if tool == "mincer": _place_mincer(pos);return
	if tool == "clone": _spawn_clone(pos);return
	if tool == "bath": _place_tub(pos);return
	if tool == "flood": _toggle_flood();return
	if tool == "blood": _spawn_blood_glass();return
	if tool == "slap": _slap(pos);return
	if tool == "kick": _kick(pos);return
	if tool == "injection":
		var ri: = _ray(pos, 0.0, COL_HIT | COL_RAG)
		if not ri.is_empty() and (ri.collider.has_meta("bone") or ri.collider is PhysicalBone3D):
			_who(ri.collider).inject();sfx("squeak", -4, 1.4);spray(ri.position, ri.normal, 3, "blood", 0.5, 0.008);_check_tasks()
		return
	if tool == "medkit": _treat(pos);return
	var n: = 9 if tool == "shotgun" else 1
	match tool:
		"pistol": sfx("pistol", 2);_flash()
		"shotgun": sfx("shotgun", 4);_flash()
	var hit_any: = false
	for i in n:
		var r: = _ray(pos, 0.09 if n > 1 else 0.0)
		if r.is_empty(): continue
		hit_any = true
		var power: = 0.45 if n > 1 else 1.0
		var c: Object = r.collider
		if c.has_meta("clone"): _hit_clone(c, r.position, r.dir, power)
		elif c.has_meta("piece"): _hit_piece(c, r.position, r.dir, power)
		elif c.has_meta("stump"): _who(c).hit_stump(c, r.position, r.dir)
		elif c.has_meta("bone"): _who(c).hit(c.get_meta("bone"), r.position, r.normal, r.dir, tool, power)
	if hit_any:
		match tool:
			"fist": sfx("punch")
			"hammer": sfx("hammer")
			"knife": sfx("slash")
			"axe": sfx("chop", 0, 1.2)
	_check_tasks()

func _flash() -> void :
	var f: = ColorRect.new();f.color = Color(1, 1, 0.85, 0.45);f.set_anchors_preset(Control.PRESET_FULL_RECT);f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(f); var tw: = create_tween();tw.tween_property(f, "color:a", 0.0, 0.08);tw.tween_callback(f.queue_free)

var held_rope = null
var gut_talk_t: = 0.0
func _try_grab(pos: Vector2) -> void :

	var best: = 45.0; var br = null; var bi: = 0
	for rp in ropes:
		var pts: PackedVector3Array = rp.pts
		for i in pts.size():
			if cam.is_position_behind(pts[i]): continue
			var d: = cam.unproject_position(pts[i]).distance_to(pos)
			if d < best: best = d;br = rp;bi = i
	if br != null:
		held_rope = br;br.hold = bi;br.target = br.pts[bi]
		grab_plane = Plane( - cam.global_basis.z, br.pts[bi]);sfx("squish", -4)
		return
	if tool == "grab" and copper and copper.belly_hole:
		var org: RigidBody3D = copper.pull_organ(pos)
		if org:
			grab_plane = Plane( - cam.global_basis.z, org.global_position);sfx("grab")
			held_piece = org;grab_off = Vector3.ZERO;tools2.organ_out(org);return
	var r: = _ray(pos, 0.0, COL_HIT | COL_PIECE | COL_RAG)
	if r.is_empty() or r.collider.collision_layer == COL_FLOOR:

		var bpd: Decal = null; var pdd: = 55.0
		for pd in puddles:
			if not is_instance_valid(pd) or cam.is_position_behind(pd.global_position): continue
			var d0: = cam.unproject_position(pd.global_position).distance_to(pos)
			if d0 < pdd: pdd = d0;bpd = pd
		if bpd:
			var bowl: = _spawn_scoop(bpd.global_position, bpd.get_meta("kind", "blood"))
			puddles.erase(bpd);bpd.queue_free()
			grab_plane = Plane( - cam.global_basis.z, bowl.global_position);sfx("squish", -4, 1.3)
			held_piece = bowl;grab_off = Vector3.ZERO
			msg("Nabráno – dej jí to k puse");return
	if (r.is_empty() or not (r.collider.has_meta("bone") or r.collider is PhysicalBone3D)) and tool == "hand" and copper and not copper.minced:

		var bb: = -1; var bdist: = 170.0; var bpos: = Vector3.ZERO
		for k in copper.BN:
			var bn: int = copper.BN[k]
			if bn < 0 or copper.is_severed(bn): continue
			var wp: Vector3 = copper.bone_xf(bn).origin
			if cam.is_position_behind(wp): continue
			var dd: = cam.unproject_position(wp).distance_to(pos)
			if dd < bdist: bdist = dd;bb = bn;bpos = wp
		if bb >= 0:
			grab_plane = Plane( - cam.global_basis.z, bpos);sfx("grab")
			held_who = copper;held_char = true;copper.grab_start(bb, bpos)
			return
	if r.is_empty():

		var bd: = 90.0; var bp: RigidBody3D = null
		for rb in pieces:
			if not is_instance_valid(rb) or cam.is_position_behind(rb.global_position): continue
			var d: = cam.unproject_position(rb.global_position).distance_to(pos)
			if d < bd: bd = d;bp = rb
		if bp:
			grab_plane = Plane( - cam.global_basis.z, bp.global_position);sfx("grab")
			held_piece = bp;grab_off = Vector3.ZERO
			if bp.has_meta("in_body"): tools2.organ_out(bp)
			return
		return
	var c: Object = r.collider
	grab_plane = Plane( - cam.global_basis.z, r.position)
	sfx("grab")
	if c.has_meta("piece"):
		held_piece = c;grab_off = held_piece.global_position - r.position
		if c.has_meta("in_body"): tools2.organ_out(c)
	elif c.has_meta("bone") or c is PhysicalBone3D:
		held_who = _who(c)
		var b: int = c.get_meta("bone") if c.has_meta("bone") else held_who.sk.find_bone(c.bone_name)
		held_char = true;held_who.grab_start(b, r.position)

func _drag_grab(pos: Vector2) -> void :
	var from: = cam.project_ray_origin(pos); var dir: = cam.project_ray_normal(pos)
	var p = grab_plane.intersects_ray(from, dir)
	if p == null: return
	p.y = max(p.y, 0.05)
	if held_rope != null:
		held_rope.target = p
		return
	if held_piece:
		held_piece.set_meta("target", p + grab_off)
	elif held_char:
		held_who.grab_target = p

func _release_grab() -> void :
	if held_rope != null: held_rope.erase("hold");held_rope.erase("target");held_rope = null
	if held_piece: held_piece.remove_meta("target");held_piece = null
	if held_char: held_char = false; if is_instance_valid(held_who): held_who.grab_end()




var pieces: Array[RigidBody3D] = []
var flesh_mat: StandardMaterial3D
var stump_tex: Texture2D


var cut_mat: StandardMaterial3D
var _cut_mesh: ArrayMesh
func _cut_face() -> ArrayMesh:
	if _cut_mesh: return _cut_mesh
	var v: = PackedVector3Array(); var n: = PackedVector3Array(); var u: = PackedVector2Array(); var ix: = PackedInt32Array(); var K: = 36

	var R: = [[0.0, 0.1, 0.0, 0.0], [0.25, 0.1, 0.25, 0.05], [0.6, 0.075, 0.6, 0.15], [0.9, 0.03, 0.9, 0.35], [1.0, -0.05, 0.97, 0.9], [0.9, -0.16, 0.985, 1.0], [0.6, -0.4, 0.99, 1.0]]
	for q in R:
		for k in K + 1:
			var a: = k * TAU / K; var d: = Vector3(cos(a), 0, sin(a))
			v.append(d * q[0] + Vector3.UP * q[1]);n.append((d * q[3] + Vector3.UP * (1.0 - q[3] * 0.9)).normalized());u.append(Vector2(0.5, 0.5) + Vector2(d.x, d.z) * 0.5 * q[2])
	for q in R.size() - 1:
		for k in K:
			var b: int = q * (K + 1) + k; var c: int = b + K + 1
			ix.append_array([b, b + 1, c, b + 1, c + 1, c])
	var ar: = [];ar.resize(Mesh.ARRAY_MAX);ar[Mesh.ARRAY_VERTEX] = v;ar[Mesh.ARRAY_NORMAL] = n;ar[Mesh.ARRAY_TEX_UV] = u;ar[Mesh.ARRAY_INDEX] = ix
	_cut_mesh = ArrayMesh.new();_cut_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar)
	cut_mat = StandardMaterial3D.new();cut_mat.albedo_texture = load("res://assets/tex/cut_face.png");cut_mat.roughness = 0.35;cut_mat.emission_enabled = true;cut_mat.emission_texture = cut_mat.albedo_texture;cut_mat.emission_energy_multiplier = 0.18;cut_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _cut_mesh
func make_stump(r: float, face: = false) -> StaticBody3D:
	var sb: = StaticBody3D.new();sb.collision_layer = COL_HIT;sb.collision_mask = 0;sb.set_meta("stump", true)
	if face:
		var mi: = MeshInstance3D.new();mi.mesh = _cut_face();mi.material_override = cut_mat;mi.scale = Vector3.ONE * r;mi.rotation.y = randf() * TAU;sb.add_child(mi)
	var cs: = CollisionShape3D.new(); var sh: = CylinderShape3D.new();sh.radius = r * 1.1;sh.height = r * 0.6;cs.shape = sh;sb.add_child(cs)
	return sb

static func cut_seat(vx: PackedVector3Array, joint: Vector3, ax: Vector3, r: float) -> float:
	var best: = -1000000000.0
	for p in vx:
		var d: = p - joint; var h: = d.dot(ax)
		if h < r * 2.5 and (d - ax * h).length() < r * 0.75: best = maxf(best, h)
	return clampf(best, - r, r * 2.0) if best > -100000000.0 else 0.0

var meat_mats: = []
var kost_mesh: Mesh
const ORGAN_SH: = preload("res://scripts/organ.gdshader")
func _meat_mat(i: int) -> ShaderMaterial:
	if meat_mats.is_empty():
		for col in [Color("9a1424"), Color("c23848"), Color("7a0c18")]:
			var m: = ShaderMaterial.new();m.shader = ORGAN_SH;m.set_shader_parameter("albedo", col);m.set_shader_parameter("vein", 0.2);m.set_shader_parameter("marble", 0.85)
			meat_mats.append(m)
	return meat_mats[i % 3]

var bone_mat: StandardMaterial3D
func _bone_mat() -> StandardMaterial3D:
	if not bone_mat:
		bone_mat = StandardMaterial3D.new();bone_mat.albedo_color = Color("efe6cf");bone_mat.roughness = 0.45
	return bone_mat

func _flesh() -> StandardMaterial3D:
	if not flesh_mat:
		flesh_mat = StandardMaterial3D.new();flesh_mat.albedo_color = Color("8f0c1a");flesh_mat.roughness = 0.12
		flesh_mat.clearcoat_enabled = true;flesh_mat.clearcoat = 1.0;flesh_mat.clearcoat_roughness = 0.1
		flesh_mat.rim_enabled = true;flesh_mat.rim = 0.4;flesh_mat.rim_tint = 0.8
	return flesh_mat

func _stump_tex() -> Texture2D:
	if not stump_tex: stump_tex = load("res://assets/tex/decals/stump.png")
	return stump_tex

var piece_cut_mat: ShaderMaterial
func spawn_piece(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, idx: PackedInt32Array, m: Material, joint: Vector3, out: Vector3, r: float, pname: String, pcaps: = [], cut_c: = Vector3.INF) -> void :
	var cen: = Vector3.ZERO
	for p in v: cen += p
	cen /= v.size()
	var lv: = PackedVector3Array()
	for p in v: lv.append(p - cen)
	var arr: = [];arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = lv;arr[Mesh.ARRAY_NORMAL] = n;arr[Mesh.ARRAY_TEX_UV] = uv;arr[Mesh.ARRAY_INDEX] = idx
	var am: = ArrayMesh.new();am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var rb: = RigidBody3D.new();rb.collision_layer = COL_PIECE;rb.collision_mask = COL_FLOOR | COL_PIECE
	rb.set_meta("piece", true);rb.set_meta("hp", 3.0);rb.set_meta("name", pname)
	rb.mass = clamp(v.size() * 0.004, 0.08, 3.0);rb.linear_damp = 0.2;rb.angular_damp = 0.5
	rb.contact_monitor = true;rb.max_contacts_reported = 2
	var mi: = MeshInstance3D.new();mi.mesh = am;mi.material_override = m;mi.layers = 2;rb.add_child(mi)

	var hull: = PackedVector3Array(); var step: int = max(1, lv.size() / 60)
	for i in range(0, lv.size(), step): hull.append(lv[i])
	var cs: = CollisionShape3D.new(); var sh: = ConvexPolygonShape3D.new();sh.points = hull;cs.shape = sh;rb.add_child(cs)
	add_child(rb);rb.global_position = cen

	for pc in pcaps:
		var pv: = PackedVector3Array()
		for p in pc[0]: pv.append(p - cen)
		var pa: = [];pa.resize(Mesh.ARRAY_MAX);pa[Mesh.ARRAY_VERTEX] = pv;pa[Mesh.ARRAY_NORMAL] = pc[1];pa[Mesh.ARRAY_TEX_UV] = pc[2];pa[Mesh.ARRAY_TEX_UV2] = pc[3];pa[Mesh.ARRAY_INDEX] = pc[4]
		var pm: = ArrayMesh.new();pm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pa)
		if not piece_cut_mat:
			piece_cut_mat = copper._cut_smat().duplicate()
			for k in ["melt", "wound_n", "infl_n", "shave_n", "clip_on", "char_amt", "freeze_amt", "rad_on", "burn_on"]: piece_cut_mat.set_shader_parameter(k, 0)
			piece_cut_mat.set_shader_parameter("hole_c", Vector4.ZERO)
		var pmi: = MeshInstance3D.new();pmi.mesh = pm;pmi.material_override = piece_cut_mat;pmi.layers = 2;rb.add_child(pmi)
	var cap: = make_stump(r, pcaps.is_empty());cap.collision_layer = 0;rb.add_child(cap)
	var along: = (cen - joint).normalized()
	cap.global_position = joint - along * (cut_seat(v, joint, - along, r) - r * 0.12); if along.length() > 0.1: cap.global_basis = Basis(Quaternion(Vector3.UP, - along))
	if cut_c != Vector3.INF and not pcaps.is_empty(): cap.global_position = cut_c
	rb.linear_velocity = out * 2.0 + Vector3.UP * 2.0
	rb.angular_velocity = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 8.0
	rb.set_meta("bleed", 7.0);rb.set_meta("cap", cap)
	pieces.append(rb)

func _hit_piece(rb: RigidBody3D, at: Vector3, dir: Vector3, power: float) -> void :
	var dmg: float = {hammer = 1.5, fist = 0.5, shotgun = 0.8, pistol = 0.5, axe = 1.0, knife = 0.3}.get(tool, 0.5) * (1.6 if power < 1.0 else 1.0)
	var hp: float = rb.get_meta("hp") - dmg;rb.set_meta("hp", hp)
	if hp <= 0.0: crush(rb, at);return
	rb.apply_impulse(dir * 1.5 * power + Vector3.UP * 0.8 * power, at - rb.global_position)
	spray(at, - dir, 10, "blood", 2.0)
	sfx("squish", -4)


func melt_remains(c: Vector3) -> void :
	var lump: = _lumpy_mesh()
	var ks = load("res://assets/organs/kost.glb").instantiate(); var km: Mesh = ks.find_children("*", "MeshInstance3D", true, false)[0].mesh;ks.free()
	for i in 24:
		var rb: = RigidBody3D.new();rb.collision_layer = COL_PIECE;rb.collision_mask = COL_FLOOR | COL_PIECE;rb.set_meta("piece", true);rb.set_meta("gib", true);rb.set_meta("hp", 1.0)
		rb.mass = 0.1;rb.linear_damp = 1.5;rb.angular_damp = 3.0
		var bone: = i >= 17 and i < 22; var eye: = i >= 22; var s: = randf_range(0.035, 0.075) if not bone else randf_range(0.05, 0.085)
		var cs: = CollisionShape3D.new(); var sh: = SphereShape3D.new();sh.radius = s * (0.55 if not bone else 0.3) if not eye else 0.03;cs.shape = sh;rb.add_child(cs)
		if eye: rb.add_child(copper.make_eyeball(0.036));rb.set_meta("name", "oko")
		else:
			var mi: = MeshInstance3D.new();mi.mesh = km if bone else lump;mi.material_override = _bone_mat() if bone else _flesh()
			mi.scale = Vector3.ONE * s if bone else Vector3(s * 1.3, s * 0.42, s * 1.05);rb.add_child(mi);rb.set_meta("name", "kost" if bone else "rozpuštěné maso")
		add_child(rb); var a: = randf() * TAU; var d: = sqrt(randf()) * 0.26
		rb.global_position = c + Vector3(cos(a) * d, 0.08 + randf() * 0.12, sin(a) * d);rb.rotation = Vector3(randf() * 0.5, randf() * TAU, randf_range(1.2, 1.9) if bone else randf() * 0.5)
		pieces.append(rb)
const GIB_COLORS: = [Color("a01020"), Color("d06070"), Color("8a4a28"), Color("f0e8d8")]
func crush(rb: RigidBody3D, at: Vector3) -> void :
	var gib: bool = rb.has_meta("gib")
	pieces.erase(rb);rb.queue_free()
	if not gib:
		for i in randi_range(12, 18):
			var g: = RigidBody3D.new();g.collision_layer = COL_PIECE;g.collision_mask = COL_FLOOR | COL_PIECE;g.set_meta("piece", true);g.set_meta("gib", true);g.set_meta("hp", 0.5)
			var s: = randf_range(0.012, 0.035)
			var mi: = MeshInstance3D.new(); var sm: = SphereMesh.new() if randf() < 0.5 else BoxMesh.new()
			if sm is SphereMesh: sm.radius = s;sm.height = s * randf_range(1.2, 2.0);sm.radial_segments = 6;sm.rings = 3
			else: sm.size = Vector3(s, s * 0.7, s * 1.4) * 1.6
			var gm: = StandardMaterial3D.new();gm.albedo_color = GIB_COLORS[0 if randf() < 0.5 else randi() % 4];gm.roughness = 0.4
			mi.mesh = sm;mi.material_override = gm;g.add_child(mi)
			var cs: = CollisionShape3D.new(); var sh: = SphereShape3D.new();sh.radius = s * 0.9;cs.shape = sh;g.add_child(cs)
			g.mass = 0.03
			add_child(g);g.global_position = at + Vector3(0, 0.05, 0)
			g.linear_velocity = Vector3(randf_range(-2, 2), randf_range(1.5, 4), randf_range(-2, 2));g.angular_velocity = Vector3(randf(), randf(), randf()) * 10.0
			pieces.append(g)
	spray(at, Vector3.UP, 8 if gib else 45, "blood", 3.5, 0.02)
	puddle(at, "blood", 0.15 if gib else 0.6)
	sfx("squish", 2); if not gib: sfx("thud")
	copper.stats.crushed = true
	if not gib: msg("Rozdrceno!")
	while pieces.size() > 140:
		var o: RigidBody3D = pieces.pop_front();o.queue_free()




var parts: = []
var mm: Dictionary = {}
const MAXP: = 200
const PCOL: = {mince = [Color("e0607a"), Color("c8405a"), Color("f08a9a")], acid = [Color("c8ff2a"), Color("9bea1a"), Color("e4ff6a")], spark = [Color("fff2a0"), Color("ffc23a"), Color("ff8a1a")], smoke = [Color("5a5a5a"), Color("777777"), Color("3c3c3c")], fire = [Color("ffb12e"), Color("ff6a10"), Color("ffe070")], rad = [Color("7dff4a"), Color("b6ff6a")], blood = [Color("8a0010"), Color("5c0008"), Color("b0101c")], fur = [Color("a8622e"), Color("8a4e22"), Color("c07a40")], vomit = [Color("9cbf3a"), Color("b8b040"), Color("7fa832")], chunk = [Color("c9a24a"), Color("a7782f"), Color("d6c27a")], flesh = [Color("d8505e"), Color("b02838"), Color("ee8a90"), Color("8e1626")], tear = [Color("bfe6ff")], pee = [Color("f2d23a"), Color("e8c020"), Color("fbe46a")]}
func _init_particles() -> void :
	for kind in ["blood", "vomit", "chunk", "flesh", "tear", "spark", "smoke", "fire", "rad", "acid", "mince", "pee", "fur"]:
		var mmi: = MultiMeshInstance3D.new(); var m: = MultiMesh.new();m.transform_format = MultiMesh.TRANSFORM_3D;m.use_colors = true
		m.instance_count = MAXP;m.visible_instance_count = 0
		if kind == "mince":
			var ms: = SphereMesh.new();ms.radius = 1;ms.height = 1.4;ms.radial_segments = 6;ms.rings = 3;m.mesh = ms
		elif kind == "flesh":
			m.mesh = _lumpy_mesh()
		elif kind == "chunk":
			var bm: = BoxMesh.new();bm.size = Vector3(1.6, 1.0, 1.3);m.mesh = bm
		else:
			var sm: = SphereMesh.new();sm.radius = 1;sm.height = 2;sm.radial_segments = 8;sm.rings = 4;m.mesh = sm
		var mt: = StandardMaterial3D.new();mt.vertex_color_use_as_albedo = true;mt.vertex_color_is_srgb = true
		mt.roughness = 0.5 if kind == "chunk" else (0.38 if kind == "flesh" else 0.08);mt.metallic_specular = 0.9
		if kind == "flesh": mt.rim_enabled = true;mt.rim = 0.3
		if kind != "chunk" and kind != "flesh": mt.clearcoat_enabled = true;mt.clearcoat = 1.0;mt.clearcoat_roughness = 0.05
		if kind in ["tear", "pee"]: mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA;mt.albedo_color.a = 0.7
		if kind == "acid": mt.emission_enabled = true;mt.emission = Color("9bea1a");mt.emission_energy_multiplier = 0.6
		if kind in ["spark", "fire", "rad"]: mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED;mt.clearcoat_enabled = false
		if kind == "smoke": mt.roughness = 1.0;mt.clearcoat_enabled = false;mt.metallic_specular = 0.0;mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA;mt.albedo_color.a = 0.45
		mmi.multimesh = m;mmi.material_override = mt;mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(mmi)
		mm[kind] = m


func _lumpy_mesh() -> ArrayMesh:
	var sm: = SphereMesh.new();sm.radius = 1;sm.height = 1.5;sm.radial_segments = 10;sm.rings = 6
	var a: Array = sm.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in v.size():
		var q: = v[i]
		var n: = 1.0 + 0.22 * sin(q.x * 5.1 + 1.3) * sin(q.y * 4.3 + 0.7) + 0.14 * sin(q.z * 7.7 + q.x * 3.0)
		v[i] = q * n
	a[Mesh.ARRAY_VERTEX] = v;a[Mesh.ARRAY_NORMAL] = null
	var st: = SurfaceTool.new(); var am: = ArrayMesh.new();am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	st.create_from(am, 0);st.generate_normals();return st.commit()

func spray(pos: Vector3, dir: Vector3, n: int, kind: String, speed: = 2.5, size: = 0.018) -> void :
	var cols: Array = PCOL[kind]
	for i in n:
		if parts.size() >= MAXP * 3: parts.pop_front()
		var v: = dir * speed * randf_range(0.4, 1.4) + Vector3(randf() - 0.5, randf() * 0.8, randf() - 0.5) * speed * 0.6
		var c: Color = cols[randi() % cols.size()].lerp(cols[0], randf() * 0.5)
		var life: = {spark = 0.5, smoke = 2.2, fire = 0.45, rad = 2.5, flesh = 9.0}.get(kind, 3.0) as float
		parts.append({p = pos, v = v, k = kind, s = size * randf_range(0.5, 1.5) * (0.5 if kind == "flesh" else 1.0), life = life * randf_range(0.7, 1.2), c = c, g = false, rot = randf() * TAU})

var puddles: Array[Decal] = []
var puddle_tex: = {}
func puddle(pos: Vector3, kind: String, s: float, vel: = Vector3.ZERO) -> void :
	var name: = "vomit_puddle" if kind in ["vomit", "chunk"] else "blood_splat_%d" % randi_range(0, 3)
	if not puddle_tex.has(name): puddle_tex[name] = load("res://assets/tex/decals/%s.png" % name)
	var d: = Decal.new();d.texture_albedo = puddle_tex[name];d.cull_mask = L_FLOOR
	var h: = Vector2(vel.x, vel.z); var stretch: float = 1.0 + minf(h.length() * 0.35, 1.8)
	var full: = Vector3(s * stretch, 0.1, s)
	d.size = full * 0.25;d.albedo_mix = 1.0
	d.modulate = Color(randf_range(0.7, 1.0), randf_range(0.8, 1.0), randf_range(0.8, 1.0)) if kind == "blood" else Color(1, 1, 1, 0.9)
	add_child(d);d.global_position = Vector3(pos.x, 0.0, pos.z);d.set_meta("kind", "vomit" if kind in ["vomit", "chunk"] else "blood")
	d.rotation.y = - h.angle() if h.length() > 0.2 else randf() * TAU

	var tw: = create_tween();tw.tween_property(d, "size", full, 0.25 + s * 4.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	puddles.append(d)
	_trim_puddles()


func _vanish(rb: RigidBody3D) -> void :
	rb.collision_layer = 0;rb.collision_mask = 0;rb.freeze = true
	var tw: = create_tween()
	for c in rb.get_children():
		if c is Node3D and not c is CollisionShape3D: tw.parallel().tween_property(c, "scale", Vector3.ZERO, 0.25)
	tw.tween_callback(rb.queue_free)


func _trim_puddles() -> void :
	while puddles.size() > 48:
		var k: = 0
		for i in puddles.size() - 1:
			if is_instance_valid(puddles[i]) and puddles[i].get_meta("kind", "") != "pee": k = i;break
		var o = puddles[k];puddles.remove_at(k)
		if is_instance_valid(o): o.queue_free()

func puddle_pee(pos: Vector3) -> Decal:
	var name: = "pee_splat_%d" % randi_range(0, 3)
	if not puddle_tex.has(name): puddle_tex[name] = load("res://assets/tex/decals/%s.png" % name)
	var d: = Decal.new();d.texture_albedo = puddle_tex[name];d.cull_mask = L_FLOOR
	d.size = Vector3(0.05, 0.1, 0.05);d.albedo_mix = 1.0;d.modulate = Color(1.0, 1.0, 1.0, 0.8)
	add_child(d);d.global_position = Vector3(pos.x, 0.0, pos.z);d.rotation.y = randf() * TAU;d.set_meta("kind", "pee")
	puddles.append(d)
	_trim_puddles()
	return d

func _physics_process(dt: float) -> void :
	_physics_process_rockets(dt);_physics_process_radiation(dt);_physics_process_ropes(dt);_physics_process_mincer(dt);_eat_pieces(dt);_process_clones(dt);_process_basket();_process_autoeat(dt);_process_rage(dt);_process_water(dt)
	ropes = ropes.filter( func(x): return x.pts.size() >= 2)

	var counts: = {blood = 0, vomit = 0, chunk = 0, flesh = 0, tear = 0, spark = 0, smoke = 0, fire = 0, rad = 0, acid = 0, mince = 0, pee = 0, fur = 0}
	var keep: = []
	for p in parts:
		p.life -= dt
		if p.life <= 0: continue
		if p.k in ["smoke", "rad", "fire"]:
			p.v *= 0.96;p.v.y += (0.6 if p.k == "smoke" else 0.25) * dt;p.p += p.v * dt
			if p.k != "rad": p.s = minf(p.s * (1.0 + dt * (0.5 if p.k == "smoke" else -1.2)), 0.09)
		elif not p.g:
			p.v.y -= 9.8 * dt;p.p += p.v * dt
			if p.p.y <= 0.0:
				if p.k in ["tear", "spark", "pee"]: continue
				if p.k == "acid":
					if randf() < 0.15: puddle(p.p, "vomit", randf_range(0.04, 0.08))
					continue
				if p.k == "fur":
					p.g = true;p.p.y = 0.005;p.life = 25.0;p.v = Vector3.ZERO
				elif p.k == "chunk" or p.k == "mince" or p.k == "flesh":

					p.g = true;p.p.y = p.s * 0.4;p.life = 12.0 if p.k == "chunk" else 40.0; if p.k == "flesh": p.p.y = p.s * 0.6;p.v = Vector3.ZERO
					if randf() < 0.3: puddle(p.p, "vomit" if p.k == "chunk" else "blood", randf_range(0.08, 0.16))
				else:
					var big: float = 0.12 if p.k == "vomit" else 0.3
					if randf() < big: puddle(p.p, p.k, randf_range(0.05, 0.14) * (2.2 if p.k == "vomit" else 1.0), p.v if p.k == "blood" else Vector3.ZERO)
					continue
		keep.append(p)
		var m: MultiMesh = mm[p.k]; var c: int = counts[p.k]
		if c < MAXP:
			var bs: Basis
			if p.g: bs = Basis(Vector3.UP, p.rot) * Basis.from_scale(Vector3(p.s, p.s * (0.8 if p.k == "flesh" else 0.5), p.s))
			elif p.k == "chunk" or p.k == "flesh": bs = Basis(Vector3(1, 0.3, 0.2).normalized(), p.life * 9.0 + p.rot) * Basis.from_scale(Vector3.ONE * p.s)
			else:
				var sp: float = p.v.length()
				if sp > 0.4:
					var z: Vector3 = p.v / sp
					var up: = Vector3.RIGHT if absf(z.y) > 0.95 else Vector3.UP
					bs = Basis.looking_at(z, up) * Basis.from_scale(Vector3(p.s, p.s, p.s * (1.0 + min(sp * 0.35, 2.5))) * Vector3(0.85, 0.85, 1.0))
				else: bs = Basis.from_scale(Vector3.ONE * p.s)
			m.set_instance_transform(c, Transform3D(bs, p.p));m.set_instance_color(c, p.c);counts[p.k] = c + 1
	parts = keep
	for k in mm: mm[k].visible_instance_count = counts[k]

	for rb in pieces:
		if not is_instance_valid(rb): continue
		if rb.has_meta("target"):
			rb.linear_velocity = ((rb.get_meta("target") as Vector3 - rb.global_position) * 14.0).limit_length(12.0)
			rb.angular_velocity *= 0.9
		elif rb.has_meta("bleed") and rb.get_meta("bleed") > 0:
			rb.set_meta("bleed", rb.get_meta("bleed") - dt)
			var cap: Node3D = rb.get_meta("cap") if rb.has_meta("cap") else rb
			var cp: Vector3 = cap.global_position if is_instance_valid(cap) else rb.global_position
			if randf() < 14.0 * dt: spray(cp, cap.global_basis.y * 0.3 if is_instance_valid(cap) else Vector3.ZERO, 1, "blood", 0.6, 0.011)

			if cp.y < 0.12 and rb.linear_velocity.length() > 0.25 and randf() < 20.0 * dt: puddle(cp, "blood", randf_range(0.04, 0.08), rb.linear_velocity * 3.0)
	pieces = pieces.filter( func(x): return is_instance_valid(x))

	while pieces.size() > 70:
		var old: RigidBody3D = pieces.pop_front()
		if old == held_piece or old.has_meta("ingr"): pieces.append(old);break
		old.queue_free()

func _gut_talk(dt: float) -> void :

	if copper == null or copper.S.dead or copper.S.faintT > 0: return
	var p = null; var rope: = false
	if held_rope != null and held_rope.get("kind", "") == "guts" and held_rope.has("target"): p = held_rope.target;rope = true
	elif held_piece and is_instance_valid(held_piece):
		var nm: String = str(held_piece.get_meta("name", ""))
		var ingr: Array = held_piece.get_meta("ingr", [])
		if held_piece.has_meta("organ") or nm in ["střevo", "žaludek", "játra", "ledvina", "ledvinka", "srdce", "srdíčko", "plíce", "guts"] or "střevo" in ingr: p = held_piece.global_position
	var c = copper
	if p == null:
		gut_talk_t = minf(gut_talk_t, 0.6)
		c.gut_dodge_w = lerpf(c.gut_dodge_w, 0.0, 1.0 - exp(-5.0 * dt))
		return
	if rope: c.S.pain = minf(110.0, c.S.pain + 6.0 * dt)
	var hp: Vector3 = c.sk.global_transform * c.sk.get_bone_global_pose(c.BN.head).origin
	gut_talk_t -= dt
	var dist: float = p.distance_to(hp)
	if dist < 0.7:
		var strength: float = smoothstep(0.7, 0.18, dist)
		c.gut_threat_pos = p
		c.gut_dodge_w = lerpf(c.gut_dodge_w, maxf(strength, 0.55), 1.0 - exp(-10.0 * dt))
		c.S.fear = 100.0;c.S.cryT = maxf(c.S.cryT, 5.0);c.guard_t = maxf(c.guard_t, 1.2)
		c.S.nausea = minf(100.0, c.S.nausea + 10.0 * dt)
		if gut_talk_t <= 0: gut_talk_t = 3.0;c.say("face", true);sfx("squeak", -6, 1.3)
	else:
		c.gut_dodge_w = lerpf(c.gut_dodge_w, 0.0, 1.0 - exp(-5.0 * dt))
		c.S.cryT = maxf(c.S.cryT, 3.0)
		if gut_talk_t <= 0:
			gut_talk_t = 4.5;c.say(["gut", "gut", "bcry", "bfear"][randi() % 4], true)
			if randf() < 0.2: male_line("mh", [4])
func _process(dt: float) -> void :
	_auto_quality(dt)
	finger_t = 1.0 if _fdown else finger_t - dt;finger_v = lerpf(finger_v, 0.0, 1.0 - exp(-8.0 * dt))
	_gut_talk(dt);_ambient_noise(dt)
	if fps and fps.active:
		fps.process(dt)
		_process_flood(dt)
		bars.pain.value = copper.S.pain;bars.fear.value = copper.S.fear;bars.nausea.value = copper.S.nausea;bars.hunger.value = copper.hunger;bars.thirst.value = copper.thirst;bars.tired.value = copper.tired;bars.toilet.value = maxf(copper.need_pee, copper.need_poop)
		bubble_t -= dt;bubble.visible = bubble_t > 0
		if bubble.visible: bubble.global_position = copper.head_point(copper.mouth_local) + Vector3(0, 0.55, 0)
		_process_weapons(dt);_process_hearts(dt)
		return

	var target: Vector3 = copper.hips_pos() if copper.S.ragdoll else copper.global_position + Vector3(0, 0.55, 0)
	if copper.has_meta("surgery"): target = copper.bone_xf(copper.BN.spine).origin + Vector3(0, 0.12, 0)
	target.y = max(target.y, 0.25)
	if not target.is_finite(): target = cam_target
	target = Vector3(clamp(target.x, -2.8, 2.8), clamp(target.y, 0.2, 1.6), clamp(target.z, -2.8, 2.8))
	cam_target = cam_target.lerp(target, min(1.0, 3.0 * dt))
	var off: = Vector3(0, 0, cam_dist).rotated(Vector3.RIGHT, cam_pitch).rotated(Vector3.UP, cam_yaw)

	var kk: = 1.0
	for ax in [0, 2]:
		if absf(cam_target[ax] + off[ax]) > 2.62 and absf(off[ax]) > 0.01: kk = minf(kk, maxf(0.15, (signf(off[ax]) * 2.62 - cam_target[ax]) / off[ax]))
	if cam_target.y + off.y > 2.45: kk = minf(kk, maxf(0.15, (2.45 - cam_target.y) / off.y))
	cam_fit = lerpf(cam_fit, kk, 1.0 - exp(-10.0 * dt)) if kk > cam_fit else kk
	cam.global_position = cam_target + off * cam_fit
	cam.global_position.y = max(cam.global_position.y, 0.08)
	cam.look_at(cam_target)

	bars.pain.value = copper.S.pain;bars.fear.value = copper.S.fear;bars.nausea.value = copper.S.nausea;bars.hunger.value = copper.hunger;bars.thirst.value = copper.thirst;bars.tired.value = copper.tired;bars.toilet.value = maxf(copper.need_pee, copper.need_poop)

	bubble_t -= dt
	bubble.visible = bubble_t > 0 and menu == null
	if bubble.visible: bubble.global_position = copper.head_point(copper.mouth_local) + Vector3(0, 0.55, 0)
	if Engine.get_process_frames() % 20 == 0: _check_tasks()
	_process_flood(dt)
	_process_weapons(dt);_process_hearts(dt)




const HOLD_TOOLS: = ["knife", "akm", "grinder", "acid", "pump", "fire", "shock", "saw", "stretch", "clipper", "scalpel"]
var holding: = false
var hold_pos: = Vector2.ZERO
var akm_t: = 0.0
var akm_shots: = 0
var grind_t: = 0.0
var grind: = {}
var grinder_player: AudioStreamPlayer
var shake: = 0.0


var amb_t: = 9.0
func _ambient_noise(dt: float) -> void :
	if menu != null or not copper or copper.sleeping: return
	amb_t -= dt
	if amb_t > 0: return
	amb_t = randf_range(12.0, 24.0)
	if room == 2: sfx("pop", -20, 0.5);noise(Vector3(randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 0.5)), 0.6)
	else: sfx("pop", -17, 2.4);noise(Vector3(1.45, 0.4, -2.6), 0.6)
func _process_weapons(dt: float) -> void :
	if shake > 0:
		shake -= dt;cam.global_position += Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * shake * 0.06
	if not holding: return
	if tool == "akm":
		akm_t -= dt
		if akm_t <= 0: akm_t = 0.095;_fire_akm(hold_pos)
	elif tool == "grinder":
		_grind(hold_pos, dt)
	elif tool == "acid":
		_acid(hold_pos, dt)
	elif tool == "pump":
		_pump(hold_pos, dt)
	elif tool == "fire":
		_fire(hold_pos, dt)
	elif tool == "shock":
		_shock(hold_pos, dt)
	elif tool == "saw":
		tools2.saw(hold_pos, dt)
	elif tool == "stretch":
		tools2.stretch(hold_pos, dt)
	elif tool == "clipper":
		tools2.clip(hold_pos, dt)
	elif tool == "scalpel" or tool == "knife":
		tools2.scalpel(hold_pos, dt, tool == "knife")

func _hit_ray(r: Dictionary, t: String, power: float) -> void :
	var c: Object = r.collider
	if c.has_meta("piece"): _hit_piece(c, r.position, r.dir, power)
	elif c.has_meta("stump"): _who(c).hit_stump(c, r.position, r.dir)
	elif c.has_meta("bone"): _who(c).hit(c.get_meta("bone"), r.position, r.normal, r.dir, t, power)

func _fire_akm(pos: Vector2) -> void :
	sfx("akm", 0, randf_range(0.95, 1.08));shake = 0.12
	if randi() % 3 == 0: _flash()
	var r: = _ray(pos + Vector2(randf() - 0.5, randf() - 0.5) * 30.0, 0.02)
	if r.is_empty(): return
	akm_shots += 1
	if akm_shots >= 15: copper.stats.akm = true
	_hit_ray(r, "pistol", 0.75)
	spray(r.position, - r.dir, 3, "spark", 2.0, 0.005)
	_check_tasks()


func _stop_grinder() -> void :
	if grinder_player: grinder_player.stop()
	grind.clear()

func _grind(pos: Vector2, dt: float) -> void :
	if not grinder_player:
		grinder_player = AudioStreamPlayer.new(); var st: AudioStreamWAV = sounds["grinder"]
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD;st.loop_end = int(st.get_length() * st.mix_rate)
		grinder_player.stream = st;grinder_player.volume_db = -4;add_child(grinder_player)
	if not grinder_player.playing: grinder_player.play()
	var r: = _ray(pos)
	if r.is_empty():
		grinder_player.pitch_scale = 1.0;return
	grinder_player.pitch_scale = 0.82
	var c: Object = r.collider
	spray(r.position, - r.dir + Vector3.UP * 0.3, 4, "spark", 2.8, 0.005)
	if randf() < 0.6: spray(r.position, - r.dir, 2, "blood", 1.8, 0.01)
	grind_t -= dt
	var tick: bool = grind_t <= 0
	if tick: grind_t = 0.22;sfx("grind_flesh", -2)
	var key = c.get_instance_id()
	grind[key] = grind.get(key, 0.0) + dt
	if c.has_meta("piece"):
		if grind[key] > 0.6: grind.erase(key);crush(c, r.position)
	elif c.has_meta("stump"):
		if tick: _who(c).hit_stump(c, r.position, r.dir)
	elif c.has_meta("bone"):
		var b: int = c.get_meta("bone"); var w: Node = _who(c)
		if tick: b = w.real_bone(b, r.position);w.hit(b, r.position, r.normal, r.dir, "knife", 0.7)
		var limb: String = w.limb_of(b)
		if limb != "" and limb != "head" and grind[key] > 1.1:
			grind.erase(key)
			if not w.is_severed(b): copper.stats.grinder_sever = true;w.sever(b)
		elif (b == w.BN.hips or b == w.BN.spine) and tick and grind[key] > 0.6:
			w._belly_cut(r.position, r.normal, 1)
	_check_tasks()


func _fire_rocket(pos: Vector2) -> void :
	sfx("rocket", 2)
	var from: = cam.project_ray_origin(pos); var dir: = cam.project_ray_normal(pos)
	var rk: = Node3D.new();add_child(rk)
	var body: = MeshInstance3D.new(); var cm: = CylinderMesh.new();cm.top_radius = 0.0;cm.bottom_radius = 0.035;cm.height = 0.12
	var bm: = StandardMaterial3D.new();bm.albedo_color = Color("c33");body.mesh = cm;body.material_override = bm;body.rotation_degrees.x = -90;rk.add_child(body)
	var tail: = MeshInstance3D.new(); var tm: = CylinderMesh.new();tm.top_radius = 0.035;tm.bottom_radius = 0.035;tm.height = 0.18
	var tmm: = StandardMaterial3D.new();tmm.albedo_color = Color("4f6b3a");tail.mesh = tm;tail.material_override = tmm;tail.rotation_degrees.x = -90;tail.position.z = 0.15;rk.add_child(tail)
	var lt: = OmniLight3D.new();lt.light_color = Color("ffa040");lt.light_energy = 2.0;lt.omni_range = 1.2;lt.position.z = 0.25;rk.add_child(lt)
	rk.global_position = from + dir * 0.3 + Vector3(0, -0.12, 0)
	rk.look_at(rk.global_position + dir, Vector3.UP)
	rk.set_meta("v", dir * 9.0);rk.set_meta("life", 3.0)
	rockets.append(rk)

var rockets: Array[Node3D] = []
func _physics_process_rockets(dt: float) -> void :
	for rk in rockets.duplicate():
		if not is_instance_valid(rk): rockets.erase(rk);continue
		var v: Vector3 = rk.get_meta("v");v += v.normalized() * 14.0 * dt
		rk.set_meta("v", v);rk.set_meta("life", rk.get_meta("life") - dt)
		var a: Vector3 = rk.global_position; var b: Vector3 = a + v * dt
		var q: = PhysicsRayQueryParameters3D.create(a, b, COL_FLOOR | COL_HIT | COL_PIECE)
		var hit: = get_world_3d().direct_space_state.intersect_ray(q)
		spray(a - v.normalized() * 0.2, - v.normalized() * 0.3, 2, "smoke", 0.4, 0.03)
		spray(a - v.normalized() * 0.22, - v.normalized(), 1, "fire", 1.0, 0.025)
		if not hit.is_empty() or b.y < 0.0 or rk.get_meta("life") <= 0:
			var at: Vector3 = hit.position if not hit.is_empty() else b
			rockets.erase(rk);rk.queue_free();explode(at)
		else: rk.global_position = b

func explode(at: Vector3) -> void :
	sfx("explosion", 6);shake = 0.9;_flash();_flash();slowmo(1.6, 0.2)
	copper.stats.rocket = true

	var fb: = MeshInstance3D.new(); var sm: = SphereMesh.new();sm.radius = 0.3;sm.height = 0.6;fb.mesh = sm
	var fm: = StandardMaterial3D.new();fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED;fm.albedo_color = Color(1, 0.6, 0.15, 0.9);fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fb.material_override = fm;add_child(fb);fb.global_position = at;fb.scale = Vector3.ONE * 0.1
	var tw: = create_tween();tw.set_parallel();tw.tween_property(fb, "scale", Vector3.ONE * 1.3, 0.25).set_ease(Tween.EASE_OUT);tw.tween_property(fm, "albedo_color", Color(0.4, 0.1, 0.0, 0.0), 0.45)
	tw.chain().tween_callback(fb.queue_free)
	var lt: = OmniLight3D.new();lt.light_color = Color("ff9a3a");lt.light_energy = 8.0;lt.omni_range = 4.0;add_child(lt);lt.global_position = at + Vector3.UP * 0.2
	var tl: = create_tween();tl.tween_property(lt, "light_energy", 0.0, 0.6);tl.tween_callback(lt.queue_free)
	spray(at, Vector3.UP, 40, "fire", 3.0, 0.04);spray(at, Vector3.UP, 20, "smoke", 1.2, 0.05);spray(at, Vector3.UP, 30, "spark", 6.0, 0.006)
	var sc: = Decal.new();sc.texture_albedo = load("res://assets/tex/decals/blood_splat_0.png");sc.modulate = Color(0.05, 0.04, 0.03);sc.cull_mask = L_FLOOR
	sc.size = Vector3(1.2, 0.2, 1.2);add_child(sc);sc.global_position = Vector3(at.x, 0, at.z)

	for rb in pieces:
		if not is_instance_valid(rb): continue
		var d: float = rb.global_position.distance_to(at)
		if d < 0.5 and randf() < 0.6: crush.call_deferred(rb, rb.global_position)
		elif d < 2.0: rb.apply_central_impulse((rb.global_position - at).normalized() * (3.0 - d) * rb.mass * 3.0 + Vector3.UP * rb.mass * 2.0)

	var hd: float = copper.hips_pos().distance_to(at)
	if hd > 2.2: return
	var close: float = 1.0 - hd / 2.2
	for k in ["armR", "armL", "legR", "legL", "earR", "earL", "tail"]:
		var lb: int = copper.LIMB_ROOTS[k]
		if copper.is_severed(lb): continue
		var bp: Vector3 = copper.bone_xf(lb).origin
		if bp.distance_to(at) < 0.55 and randf() < 0.45 + close * 0.5:
			var chain: = [lb]; var cur: = lb
			while copper.sk.get_bone_children(cur).size() > 0: cur = copper.sk.get_bone_children(cur)[0];chain.append(cur)
			copper.sever(chain[randi() % max(1, chain.size() - 1)])
	if not copper.S.ragdoll and not copper.S.dead: copper.knock(4.0)
	for b in copper.pbone:
		var pb: PhysicalBone3D = copper.pbone[b]
		if pb.collision_layer == 0: continue
		var dirv: Vector3 = (pb.global_position - at);dirv.y = max(dirv.y, 0.25)
		var inside: float = 0.35 if hd < 0.3 else 1.0
		pb.apply_central_impulse((dirv.normalized() * close * 3.5 * pb.mass + Vector3.UP * close * 2.0 * pb.mass) * inside)
	spray(copper.hips_pos(), Vector3.UP, int(60 * close), "blood", 3.0, 0.02)
	copper.S.pain = 110.0;copper.S.fear = 100.0
	for i in int(close * 6): copper.add_decal(copper.BN.hips if i % 2 == 0 else copper.BN.chest, copper.hips_pos() + Vector3(randf() - 0.5, randf(), randf() - 0.5) * 0.2, Vector3(randf() - 0.5, 0.5, randf() - 0.5), "bruise_%d" % randi_range(0, 3), 0.12)
	if hd < 0.45 and not copper.S.dead and copper.S.dyingT <= 0: copper.S.dyingT = 1.2;msg("Rozmetaná výbuchem!")
	else: msg("BUM!")
	_check_tasks()


var barrels: Array[RigidBody3D] = []
var geiger_t: = 0.0
func _place_barrel(pos: Vector2) -> void :
	var r: = _ray(pos, 0.0, COL_FLOOR | COL_HIT | COL_PIECE)
	var at: Vector3 = r.position if not r.is_empty() else cam.project_ray_origin(pos) + cam.project_ray_normal(pos) * 1.5
	var rb: = RigidBody3D.new();rb.collision_layer = COL_PIECE;rb.collision_mask = COL_FLOOR | COL_PIECE
	rb.set_meta("piece", true);rb.set_meta("hp", 999.0);rb.set_meta("barrel", true);rb.set_meta("name", "sud");rb.mass = 2.0
	var mi: = MeshInstance3D.new(); var cm: = CylinderMesh.new();cm.top_radius = 0.09;cm.bottom_radius = 0.09;cm.height = 0.26;mi.mesh = cm
	var mm: = StandardMaterial3D.new();mm.albedo_color = Color("e8c300");mm.metallic = 0.5;mm.roughness = 0.4;mi.material_override = mm;rb.add_child(mi)
	var lbl: = MeshInstance3D.new(); var qm: = QuadMesh.new();qm.size = Vector2(0.12, 0.12);lbl.mesh = qm
	var lm: = StandardMaterial3D.new();lm.albedo_texture = load("res://assets/ui/radiation.png");lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	lbl.material_override = lm;lbl.position = Vector3(0, 0, 0.092);rb.add_child(lbl)
	var top: = MeshInstance3D.new(); var tc: = CylinderMesh.new();tc.top_radius = 0.075;tc.bottom_radius = 0.075;tc.height = 0.01;top.mesh = tc
	var gm: = StandardMaterial3D.new();gm.albedo_color = Color("6dff3a");gm.emission_enabled = true;gm.emission = Color("6dff3a");gm.emission_energy_multiplier = 3.0
	top.material_override = gm;top.position.y = 0.131;rb.add_child(top)
	var lt: = OmniLight3D.new();lt.light_color = Color("7dff4a");lt.light_energy = 1.6;lt.omni_range = 1.4;lt.position.y = 0.25;rb.add_child(lt)
	var cs: = CollisionShape3D.new(); var sh: = CylinderShape3D.new();sh.radius = 0.09;sh.height = 0.26;cs.shape = sh;rb.add_child(cs)
	add_child(rb);rb.global_position = at + Vector3.UP * 0.35
	pieces.append(rb);barrels.append(rb)
	while barrels.size() > 3:
		var o: RigidBody3D = barrels.pop_front()
		if is_instance_valid(o): pieces.erase(o);o.queue_free()
	sfx("thud");msg("Radioaktivní sud!")

func _physics_process_radiation(dt: float) -> void :
	barrels = barrels.filter( func(x): return is_instance_valid(x))
	var dose: = 0.0
	for b in barrels:
		if randf() < 6.0 * dt: spray(b.global_position + Vector3.UP * 0.14, Vector3.UP * 0.2, 1, "rad", 0.3, 0.008)
		var d: float = max(0.15, b.global_position.distance_to(copper.hips_pos()))
		dose += 2.2 / (d * d)
	if dose > 0.05 and not copper.S.dead: copper.irradiate(dose * dt)
	var rate: float = clamp(dose * 4.0 + copper.S.get("rad", 0.0) * 0.05, 0.0, 40.0)
	geiger_t -= dt
	if rate > 0.3 and geiger_t <= 0: geiger_t = randf() * 2.0 / rate;sfx("geiger", -6, randf_range(0.8, 1.3))



var acid_snd_t: = 0.0
func _acid(pos: Vector2, dt: float) -> void :
	var r: = _ray(pos, 0.0, COL_FLOOR | COL_HIT | COL_PIECE)
	var target: Vector3 = r.position if not r.is_empty() else cam.project_ray_origin(pos) + cam.project_ray_normal(pos) * 1.5

	spray(target + Vector3(0, 0.45, 0) + Vector3(randf() - 0.5, 0, randf() - 0.5) * 0.02, Vector3.DOWN, 3, "acid", 0.6, 0.008)
	if r.is_empty(): return
	acid_snd_t -= dt
	var c: Object = r.collider
	if c.has_meta("bone") or c.has_meta("piece") or c.has_meta("stump"):
		if randf() < dt * 12.0: spray(r.position, Vector3.UP, 1, "smoke", 0.4, 0.02)
		if acid_snd_t <= 0: acid_snd_t = 0.45;sfx("sizzle", -2)
	if c.has_meta("bone"): _who(c).acid(c.get_meta("bone"), r.position, r.normal, dt)
	elif c.has_meta("piece") and not c.has_meta("barrel"):
		var rb: RigidBody3D = c
		for ch in rb.get_children():
			if ch is Node3D: ch.scale *= 1.0 - dt * 0.5
		if rb.get_child(0) is Node3D and (rb.get_child(0) as Node3D).scale.x < 0.35:
			pieces.erase(rb);rb.queue_free();spray(r.position, Vector3.UP, 8, "smoke", 0.5, 0.03)
	_check_tasks()


var pump_snd_t: = 0.0
func _pump(pos: Vector2, dt: float) -> void :
	var r: = _ray(pos)
	if r.is_empty(): return
	var c: Object = r.collider
	if not c.has_meta("bone"): return
	pump_snd_t -= dt
	if pump_snd_t <= 0: pump_snd_t = 0.28;sfx("squeak", -4, randf_range(0.9, 1.3))
	_who(c).pump(c.get_meta("bone"), r.position, dt)
	_check_tasks()


func _fpart(par: Node3D, mesh: Mesh, col: Color, pos: = Vector3.ZERO, rough: = 0.6) -> MeshInstance3D:
	var mi: = MeshInstance3D.new();mi.mesh = mesh;mi.position = pos
	var mt: = StandardMaterial3D.new();mt.albedo_color = col;mt.roughness = rough;mi.material_override = mt;par.add_child(mi);return mi
func _fsphere(r: float) -> SphereMesh:
	var q: = SphereMesh.new();q.radius = r;q.height = r * 2.0;q.radial_segments = 16;q.rings = 8;return q
func _fcyl(r1: float, r2: float, h: float) -> CylinderMesh:
	var q: = CylinderMesh.new();q.top_radius = r1;q.bottom_radius = r2;q.height = h;q.radial_segments = 20;return q
func _fbox(x: float, y: float, z: float) -> BoxMesh:
	var q: = BoxMesh.new();q.size = Vector3(x, y, z);return q
func _food_model(f: Node3D) -> void :
	match randi() % 5:
		0:
			for l in [[0.0, 0.018, "f3cf8e"], [0.0145, 0.011, "ffb3c7"], [0.029, 0.018, "f3cf8e"], [0.043, 0.01, "fff4f7"]]:
				var pm: = PrismMesh.new();pm.size = Vector3(0.075, 0.085, l[1])
				var mi: = _fpart(f, pm, Color(l[2]), Vector3(0, l[0] - 0.02, 0));mi.rotation.x = PI / 2
			_fpart(f, _fsphere(0.013), Color("e01f3d"), Vector3(0, 0.036, -0.018), 0.3);_fpart(f, _fcyl(0.007, 0.002, 0.005), Color("3f9b45"), Vector3(0, 0.049, -0.018))
		1:
			_fpart(f, _fbox(0.09, 0.012, 0.06), Color("4e2611"), Vector3.ZERO, 0.35)
			for x in 3: for z in 2: _fpart(f, _fbox(0.024, 0.009, 0.024), Color("6b3719"), Vector3(-0.029 + x * 0.029, 0.009, -0.0145 + z * 0.029), 0.3)
		2:
			var d: = Node3D.new();d.rotation.x = 1.1;f.add_child(d)
			var t1: = TorusMesh.new();t1.inner_radius = 0.014;t1.outer_radius = 0.046;_fpart(d, t1, Color("d99a52"))
			var t2: = TorusMesh.new();t2.inner_radius = 0.016;t2.outer_radius = 0.045; var ic: = _fpart(d, t2, Color("ff8fb8"), Vector3(0, 0.005, 0), 0.25);ic.scale.y = 0.85
			for i in 10:
				var an: = i * TAU / 10.0
				var sp: = _fpart(d, _fbox(0.009, 0.003, 0.003), [Color("fff27a"), Color("7ad7ff"), Color("ffffff")][i % 3], Vector3(cos(an) * 0.031, 0.0185, sin(an) * 0.031));sp.rotation.y = i * 1.7
		3:
			_fpart(f, _fsphere(0.03), Color("e3263f"), Vector3(0, 0.008, 0), 0.3);_fpart(f, _fcyl(0.0285, 0.006, 0.042), Color("e3263f"), Vector3(0, -0.017, 0), 0.3)
			for i in 5:
				var lf: = _fpart(f, _fbox(0.022, 0.003, 0.009), Color("3f9b45"), Vector3(cos(i * TAU / 5) * 0.012, 0.037, sin(i * TAU / 5) * 0.012));lf.rotation.y = - i * TAU / 5
			for i in 12:
				var a2: = i * 2.4;_fpart(f, _fsphere(0.0022), Color("ffe08a"), Vector3(cos(a2) * 0.029, 0.012 - (i % 4) * 0.006, sin(a2) * 0.029))
		4:
			var k: = Node3D.new();k.rotation.x = 1.2;f.add_child(k)
			_fpart(k, _fcyl(0.04, 0.043, 0.014), Color("d8a05a"), Vector3.ZERO, 0.9)
			for i in 8: _fpart(k, _fsphere(0.0065), Color("4a2410"), Vector3(cos(i * 2.4) * 0.031 * sqrt((i + 0.5) / 8.0), 0.007, sin(i * 2.4) * 0.031 * sqrt((i + 0.5) / 8.0)), 0.4)
func _throw_food(_pos: Vector2, dyn: = false) -> void :
	var f: = MeshInstance3D.new()
	if dyn:
		var dm: = CylinderMesh.new();dm.top_radius = 0.014;dm.bottom_radius = 0.014;dm.height = 0.09;f.mesh = dm
		var dmm: = StandardMaterial3D.new();dmm.albedo_color = Color("d0262c");f.material_override = dmm
		var fuse: = MeshInstance3D.new(); var fm: = CylinderMesh.new();fm.top_radius = 0.002;fm.bottom_radius = 0.002;fm.height = 0.03;fuse.mesh = fm
		fuse.position.y = 0.06;f.add_child(fuse)
	else: _food_model(f)
	add_child(f)
	var from: = cam.global_position + cam.global_basis * Vector3(0.1, -0.15, -0.3)
	f.global_position = from

	var paws: bool = not dyn and copper.can_hold() and not (copper.belly_hole and randf() < 0.45)
	var tw: = create_tween();tw.set_parallel()
	tw.tween_method( func(t: float): if is_instance_valid(f): f.global_position = from.lerp(copper.paw_point() if paws else copper.mouth_world(), t) + Vector3.UP * sin(t * PI) * 0.15;f.rotation.y = t * 6.0, 0.0, 1.0, 0.4)
	tw.chain().tween_callback( func():
		if paws and copper.can_hold():
			var who = copper
			who.hold_eat(f, false, func(): who.feed(true);_check_tasks())
			return
		f.queue_free()
		if dyn: copper.eat_dynamite()
		else: copper.feed()
		_check_tasks())





var outline_mat: ShaderMaterial
func _outline() -> ShaderMaterial:
	if not outline_mat:
		var sh: = Shader.new()
		sh.code = "shader_type spatial;\nrender_mode unshaded, cull_front;\nvoid vertex() { VERTEX += NORMAL * 0.0045; }\nvoid fragment() { ALBEDO = vec3(0.12, 0.0, 0.04); }\n"
		outline_mat = ShaderMaterial.new();outline_mat.shader = sh
	return outline_mat

func _gut_mat(col: Color) -> StandardMaterial3D:
	var m: = StandardMaterial3D.new();m.albedo_color = col;m.roughness = 0.25
	m.rim_enabled = true;m.rim = 0.5;m.rim_tint = 0.3
	m.next_pass = _outline()
	return m

var ropes: Array = []
const GUT_L: = 0.05
const GUT_R: = 0.021
func spawn_guts(anchor_parent: Node3D, point: Vector3, out_dir: Vector3, count: = 14) -> void :
	var r: Dictionary = spawn_rope(anchor_parent, point, out_dir, count, GUT_L, GUT_R, [_gut_mat(Color("f28aa6")), _gut_mat(Color("e46f93"))], null)
	r.kind = "guts"
	spray(point, out_dir, 35, "blood", 2.0, 0.016)
	sfx("squish", 3)

func spawn_rope(anchor_parent: Node3D, point: Vector3, out_dir: Vector3, count: int, L: float, R: float, mats: Array, end_node: Node3D) -> Dictionary:
	var anchor: = Node3D.new();anchor_parent.add_child(anchor);anchor.global_position = point
	var pts: = PackedVector3Array(); var prv: = PackedVector3Array(); var segs: Array = []
	var pos: = point; var d: = out_dir.normalized()
	for i in count + 1:
		pts.append(pos);prv.append(pos - d * 0.03 - Vector3(0, 0.01, 0))
		pos += d * L
		d = (d + Vector3(randf() - 0.5, -0.3, randf() - 0.5) * 0.8).normalized()
	for i in count:
		var mi: = MeshInstance3D.new(); var cm: = CapsuleMesh.new();cm.radius = R;cm.height = L + R * 2.0;cm.radial_segments = 10;cm.rings = 3
		mi.mesh = cm;mi.material_override = mats[i % mats.size()];add_child(mi);segs.append(mi)
	if end_node: add_child(end_node)
	var r: = {anchor = anchor, pts = pts, prv = prv, segs = segs, bleed = 6.0, L = L, R = R, end = end_node}
	ropes.append(r)
	return r

func _physics_process_ropes(dt: float) -> void :
	var g: = Vector3(0, -9.8, 0) * dt * dt
	for r in ropes:
		var pts: PackedVector3Array = r.pts; var prv: PackedVector3Array = r.prv
		var n: = pts.size()
		for i in n:
			var cur: = pts[i]; var vel: = ((cur - prv[i]) * 0.985).limit_length(0.12)
			prv[i] = cur;pts[i] = cur + vel + g
		var hi: int = r.get("hold", -1)
		if hi >= n: hi = n - 1
		for it in 10:
			if is_instance_valid(r.anchor): pts[0] = r.anchor.global_position
			if hi >= 0: pts[hi] = pts[hi].lerp(r.target, 0.5);prv[hi] = pts[hi]
			for i in n - 1:
				var dv: = pts[i + 1] - pts[i]; var l: = dv.length()
				if l < 1e-06: continue
				var corr: Vector3 = dv * (1.0 - r.L / l) * 0.5
				if i == 0 and is_instance_valid(r.anchor): pts[i + 1] -= corr * 2.0
				else: pts[i] += corr;pts[i + 1] -= corr

			for i in range(0, n - 2):
				var j: = i + 2
				var dv2: = pts[j] - pts[i]; var l2: = dv2.length()
				if l2 < r.R * 2.2 and l2 > 1e-06:
					var c2: Vector3 = dv2 * (1.0 - r.R * 2.2 / l2) * 0.5
					pts[i] += c2;pts[j] -= c2
			for i in n:
				var fr: float = r.R if not (r.end and i == n - 1) else r.get("end_r", 0.03)
				if pts[i].y < fr:
					pts[i].y = fr

					prv[i].x = lerpf(prv[i].x, pts[i].x, 0.3);prv[i].z = lerpf(prv[i].z, pts[i].z, 0.3);prv[i].y = pts[i].y

		if hi >= 0 and is_instance_valid(r.anchor) and r.anchor.global_position.distance_to(r.target) > r.L * (hi + 1) * 1.5 + 0.1:
			r.anchor.queue_free();spray(pts[0], Vector3.UP, 25, "blood", 2.0, 0.014);sfx("squish", 3);msg("Utrženo!")
			if not copper.S.dead: copper.S.pain = 110.0;copper.say("pain", true)

		var mouth: Vector3 = copper.mouth_world()
		if hi >= 0 and not copper.S.dead and pts[hi].distance_to(mouth) < 0.12 and r.segs.size() > 0:
			r.eat = r.get("eat", 0.0) - dt
			if r.eat <= 0:
				r.eat = 0.35
				var si: int = clampi(hi, 0, r.segs.size() - 1)
				r.segs[si].queue_free();r.segs.remove_at(si);pts.remove_at(hi);prv.remove_at(hi)
				r.hold = clampi(hi, 0, pts.size() - 1)
				copper.eat_bite("guts")

		if mincer and is_instance_valid(mincer) and r.segs.size() > 0:
			var hp: Vector3 = mincer.get_meta("hopper")
			var li: = pts.size() - 1
			if Vector2(pts[li].x - hp.x, pts[li].z - hp.z).length() < 0.13 and pts[li].y < hp.y + 0.1:
				r.segs[r.segs.size() - 1].queue_free();r.segs.remove_at(r.segs.size() - 1);pts.remove_at(li);prv.remove_at(li);_mince_out(1)
		r.pts = pts;r.prv = prv
		if pts.size() < 2:
			for sg in r.segs: sg.queue_free()
			r.segs.clear()
		for i in r.segs.size():
			var mi: MeshInstance3D = r.segs[i]
			var a: = pts[i]; var b: = pts[i + 1]; var dd: = b - a
			mi.global_position = (a + b) * 0.5
			if dd.length() > 0.0001:
				var up: = Vector3.FORWARD if absf(dd.normalized().y) > 0.95 else Vector3.UP
				mi.global_basis = Basis.looking_at(dd.normalized(), up) * Basis(Vector3.RIGHT, PI * 0.5)
		if r.end and is_instance_valid(r.end):
			r.end.global_position = pts[n - 1]
			var dl: = pts[n - 1] - pts[n - 2]
			if dl.length() > 0.0001: r.end.look_at(pts[n - 1] - dl, Vector3.UP if absf(dl.normalized().y) < 0.95 else Vector3.FORWARD)
		r.bleed -= dt
		if r.bleed > 0 and randf() < 6.0 * dt: spray(pts[randi() % n], Vector3.ZERO, 1, "blood", 0.3, 0.01)


const ORGANS: = {
	stomach = {col = Color("f2a07a"), size = Vector3(0.09, 0.06, 0.06), name = "žaludek"}, 
	liver = {col = Color("8e1f2a"), size = Vector3(0.12, 0.045, 0.08), name = "játra"}, 
	kidney = {col = Color("a8323c"), size = Vector3(0.045, 0.06, 0.035), name = "ledvina"}, 
	heart = {col = Color("e0203a"), size = Vector3(0.06, 0.07, 0.055), name = "srdce"}, 
	lung = {col = Color("ff9fb4"), size = Vector3(0.06, 0.1, 0.05), name = "plíce"}, 
	spleen = {col = Color("6a1030"), size = Vector3(0.04, 0.07, 0.03), name = "slezina"}, 
	pancreas = {col = Color("e7b08f"), size = Vector3(0.09, 0.03, 0.03), name = "slinivka"}, 
	bladder = {col = Color("e9c06a"), size = Vector3(0.05, 0.07, 0.05), name = "měchýř"}, 
}
var hearts: Array[RigidBody3D] = []
func spawn_organ(kind: String, at: Vector3, vel: Vector3) -> RigidBody3D:
	var o: Dictionary = ORGANS[kind]
	var rb: = RigidBody3D.new();rb.collision_layer = COL_PIECE;rb.collision_mask = COL_FLOOR | COL_PIECE
	rb.set_meta("piece", true);rb.set_meta("hp", 2.0);rb.set_meta("name", o.name);rb.set_meta("organ", kind)
	rb.mass = 0.12;rb.linear_damp = 0.4;rb.angular_damp = 1.0;rb.gravity_scale = 1.4
	var mi: = MeshInstance3D.new(); var sm: = SphereMesh.new();sm.radius = 0.5;sm.height = 1.0;sm.radial_segments = 14;sm.rings = 8
	mi.mesh = sm;mi.scale = o.size;mi.material_override = _gut_mat(o.col)
	var gp: = "res://assets/organs/%s.glb" % {stomach = "zaludek", liver = "jatra", kidney = "ledvina", heart = "srdce", lung = "plice1", spleen = "slezina", pancreas = "slinivka", bladder = "mechyr"}[kind]
	var real: = ResourceLoader.exists(gp)
	if real:
		var ks = load(gp).instantiate();mi.mesh = ks.find_children("*", "MeshInstance3D", true, false)[0].mesh;ks.free()
		var ab: = mi.mesh.get_aabb().size;mi.scale = Vector3.ONE * (maxf(o.size.x, maxf(o.size.y, o.size.z)) / maxf(ab.x, maxf(ab.y, ab.z)))
		var om: = ShaderMaterial.new();om.shader = ORGAN_SH;om.set_shader_parameter("albedo", o.col);om.set_shader_parameter("vein", 0.1);om.set_shader_parameter("use_vcol", 1.0);mi.material_override = om
	if kind == "heart" and not real:

		for sx in [-1, 1]:
			var lobe: = MeshInstance3D.new(); var lm: = SphereMesh.new();lm.radius = 0.5;lm.height = 1.0;lobe.mesh = lm
			lobe.scale = Vector3(0.04, 0.04, 0.045);lobe.position = Vector3(0.016 * sx, 0.025, 0);lobe.material_override = mi.material_override;rb.add_child(lobe)
		mi.scale = Vector3(0.05, 0.06, 0.045);mi.position.y = -0.008
	if kind == "kidney": mi.rotation_degrees.z = 20
	rb.add_child(mi)
	var cs: = CollisionShape3D.new(); var sh: = SphereShape3D.new();sh.radius = max(o.size.x, o.size.y) * 0.45;cs.shape = sh;rb.add_child(cs)
	add_child(rb);rb.global_position = at
	rb.linear_velocity = vel;rb.angular_velocity = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 6.0
	rb.set_meta("bleed", 2.5)
	pieces.append(rb)
	if kind == "heart": hearts.append(rb);rb.set_meta("beat", 12.0 if not copper.S.dead else 0.0)
	return rb

func spill_organs(at: Vector3, out: Vector3, chest: bool) -> void :
	var kinds: = ["heart", "lung", "lung"] if chest else ["stomach", "liver", "kidney", "kidney"]
	for k in kinds:
		var v: = out.normalized() * randf_range(1.0, 2.0) + Vector3(randf() - 0.5, randf_range(0.3, 1.2), randf() - 0.5)
		spawn_organ(k, at + out.normalized() * 0.05 + Vector3(randf() - 0.5, 0, randf() - 0.5) * 0.05, v)

func _process_hearts(dt: float) -> void :
	for h in hearts.duplicate():
		if not is_instance_valid(h): hearts.erase(h);continue
		var b: float = h.get_meta("beat") - dt
		h.set_meta("beat", b)
		var k: = 1.0
		if b > 0:
			var ph: float = fmod(Time.get_ticks_msec() * 0.0022, 1.0)
			k = 1.0 + (0.22 if ph < 0.12 else (0.1 if ph > 0.2 and ph < 0.3 else 0.0)) * min(1.0, b / 4.0)
			if ph < 0.03 and randf() < 0.5: spray(h.global_position, Vector3.UP, 2, "blood", 1.2, 0.01)
		for ch in h.get_children():
			if ch is MeshInstance3D: ch.set_meta("s0", ch.get_meta("s0", ch.scale));ch.scale = ch.get_meta("s0") * k



var eat_t: = 0.0
func _eat_pieces(dt: float) -> void :
	if not held_piece or not is_instance_valid(held_piece) or copper.S.dead or held_piece.has_meta("barrel"): return
	if held_piece.global_position.distance_to(copper.mouth_world()) > 0.14: return
	eat_t -= dt
	if eat_t > 0: return
	eat_t = 0.35
	if _bite(held_piece):
		var hp: = held_piece;_release_grab();pieces.erase(hp);hp.queue_free()


func _bite(rb: RigidBody3D) -> bool:
	for ch in rb.get_children():
		if ch is Node3D and not ch is CollisionShape3D and not ch is Label3D: ch.scale *= 0.8
	var nm: String = rb.get_meta("name", "kus")
	nm = {"celá ruka": "ručička", "předloktí": "ručička", "ruka": "tlapka", "prsty": "prstíky", "celá noha": "nožka", "lýtko": "nožka", 
		"chodidlo": "tlapka", "celé ucho": "ouško", "půlka ucha": "ouško", "konec ucha": "ouško", "špička ucha": "ouško", "ocas": "ocásek", 
		"střevo": "střevo", "žaludek": "žaludek", "játra": "játra", "ledvina": "ledvinka", "rozpuštěné maso": "maso", "srdce": "srdíčko", "plíce": "plíce", "kaše": "kopie", "kopie": "kopie"}.get(nm, nm)
	var bites: int = rb.get_meta("bites", 0)
	if rb.has_meta("ingr"):
		var ing: Array = rb.get_meta("ingr")
		copper.stats.tasted = true
		if bites == 0:
			copper._speak("Mňam!", "idle", "n_yum");sfx("nom");msg("Ochutnává: " + rb.get_meta("name", ""));eat_t = 1.4
		else: copper.eat_bite(ing[randi() % ing.size()], bites == 1)
	else: copper.eat_bite(nm, bites == 0)
	rb.set_meta("bites", bites + 1)
	return bites + 1 >= 5


var food_rb: RigidBody3D
var food_cd: = 3.0
var food_bite_t: = 0.0
var food_stuck: = 0.0
func _process_autoeat(dt: float) -> void :
	var c: = copper
	var eating: bool = food_rb != null and is_instance_valid(food_rb) and food_rb.get_meta("bites", 0) > 0
	var ok: bool = not c.S.dead and not c.S.ragdoll and not c.S.held and c.S.faintT <= 0 and not c.minced and c.walk_on and c.rage_t <= 0\
	and not c.chase_on and c.blind() < 2 and (eating or (c.S.fear < 60 and c.S.pain < 70 and c.S.nausea < 97))
	if food_rb and ( not is_instance_valid(food_rb) or food_rb == held_piece): food_rb = null
	if not ok:
		c.food_on = false
		if food_rb and is_instance_valid(food_rb) and food_rb.has_meta("target"): food_rb.remove_meta("target")
		food_rb = null;return
	if not food_rb:
		food_cd -= dt
		if food_cd > 0: c.food_on = false;return
		var best: = 99.0
		for rb in pieces:
			if not is_instance_valid(rb) or rb == held_piece: continue
			if rb.get_meta("name", "") == "kaše" or rb.has_meta("ingr"):
				var d: float = rb.global_position.distance_to(c.global_position)
				if d < best: best = d;food_rb = rb
		if not food_rb: c.food_on = false;food_cd = 2.0;return
		msg("Copper si jde pro jídlo…");food_stuck = 0.0

	var fp: Vector3 = food_rb.global_position
	if fp.x < -2.4 or fp.x > 2.4 or fp.z < -2.4 or fp.z > 1.9:
		food_rb.global_position = Vector3(clamp(fp.x, -2.2, 2.2), max(fp.y, 0.1), clamp(fp.z, -2.2, 1.7));food_rb.linear_velocity = Vector3.ZERO
	c.food_on = true;c.food_pos = food_rb.global_position * Vector3(1, 0, 1)
	var dxz: = Vector2(food_rb.global_position.x - c.global_position.x, food_rb.global_position.z - c.global_position.z).length()
	food_stuck += dt
	if food_stuck > 12.0:
		if food_rb.has_meta("target"): food_rb.remove_meta("target")
		food_rb = null;c.food_on = false;food_cd = 5.0;return
	if dxz > 0.5 and food_rb.has_meta("target"): food_rb.remove_meta("target")
	if dxz < 0.42:

		c.paw_hold_t = 0.3
		food_rb.set_meta("target", c.paw_point())
		if food_rb.global_position.distance_to(c.mouth_world()) < 0.2 or (c.paw_raise > 0.75 and food_rb.global_position.distance_to(c.paw_point()) < 0.12):
			food_bite_t -= dt
			if food_bite_t <= 0:
				food_bite_t = 1.0;food_stuck = 0.0
				if _bite(food_rb):
					pieces.erase(food_rb);food_rb.queue_free();food_rb = null;food_cd = 6.0;c.food_on = false
					msg("Dojedla… a je jí zle")
					get_tree().create_timer(1.3).timeout.connect( func(): if not c.S.dead and c.S.vomitT <= 0: c.S.nausea = 100.0;c.vomit())


var mincer: StaticBody3D
var mince_snd: AudioStreamPlayer
var mince_active: = 0.0
func _place_mincer(pos: Vector2) -> void :
	var r: = _ray(pos, 0.0, COL_FLOOR)
	var at: Vector3 = r.position if not r.is_empty() else cam.project_ray_origin(pos) + cam.project_ray_normal(pos) * 1.5
	at.y = 0.0
	if mincer and is_instance_valid(mincer): mincer.queue_free()
	var mb: = StaticBody3D.new();mb.collision_layer = COL_FLOOR;mb.collision_mask = 0
	var steel: = StandardMaterial3D.new();steel.albedo_color = Color("aab3bb");steel.metallic = 0.8;steel.roughness = 0.3
	var dark: = StandardMaterial3D.new();dark.albedo_color = Color("5e666e");dark.metallic = 0.6;dark.roughness = 0.4
	var parts_def: = [
		[BoxMesh, Vector3(0.36, 0.05, 0.26), Vector3(0, 0.025, 0), dark], 
		[CylinderMesh, Vector3(0.05, 0.2, 0.05), Vector3(0, 0.15, 0), dark], 
	]
	for pd in parts_def:
		var mi: = MeshInstance3D.new(); var me = pd[0].new()
		if me is BoxMesh: me.size = pd[1]
		else: me.top_radius = pd[1].x;me.bottom_radius = pd[1].x;me.height = pd[1].y
		mi.mesh = me;mi.material_override = pd[3];mi.position = pd[2];mb.add_child(mi)
	var body: = MeshInstance3D.new(); var bc: = CylinderMesh.new();bc.top_radius = 0.075;bc.bottom_radius = 0.075;bc.height = 0.3;body.mesh = bc
	body.material_override = steel;body.rotation_degrees.z = 90;body.position = Vector3(0, 0.3, 0);mb.add_child(body)
	var funnel: = MeshInstance3D.new(); var fc: = CylinderMesh.new();fc.top_radius = 0.17;fc.bottom_radius = 0.06;fc.height = 0.18;funnel.mesh = fc
	funnel.material_override = steel;funnel.position = Vector3(-0.02, 0.45, 0);mb.add_child(funnel)
	var nozzle: = MeshInstance3D.new(); var nc: = CylinderMesh.new();nc.top_radius = 0.06;nc.bottom_radius = 0.06;nc.height = 0.02;nozzle.mesh = nc
	nozzle.material_override = dark;nozzle.rotation_degrees.z = 90;nozzle.position = Vector3(0.16, 0.3, 0);mb.add_child(nozzle)
	var crank: = Node3D.new();crank.position = Vector3(-0.16, 0.3, 0);mb.add_child(crank)
	var arm: = MeshInstance3D.new(); var am: = BoxMesh.new();am.size = Vector3(0.02, 0.16, 0.02);arm.mesh = am;arm.material_override = dark;arm.position.y = 0.08;crank.add_child(arm)
	var knob: = MeshInstance3D.new(); var km: = SphereMesh.new();km.radius = 0.025;km.height = 0.05;knob.mesh = km
	var red: = StandardMaterial3D.new();red.albedo_color = Color("c33");knob.material_override = red;knob.position = Vector3(-0.03, 0.16, 0);crank.add_child(knob)
	var cs: = CollisionShape3D.new(); var sh: = BoxShape3D.new();sh.size = Vector3(0.36, 0.3, 0.2);cs.shape = sh;cs.position.y = 0.15;mb.add_child(cs)
	add_child(mb);mb.global_position = at
	mb.set_meta("hopper", at + Vector3(-0.02, 0.5, 0));mb.set_meta("nozzle", at + Vector3(0.19, 0.3, 0));mb.set_meta("crank", crank)
	mincer = mb
	sfx("thud");msg("Mlýnek na maso – hoď do něj kusy nebo celého Coppera")

func _mince_out(n: int) -> void :
	if not mincer or not is_instance_valid(mincer): return
	var nz: Vector3 = mincer.get_meta("nozzle")
	spray(nz, Vector3(1, -0.3, 0), 3 * n, "mince", 0.9, 0.016)
	if randf() < 0.5: spray(nz, Vector3(1, -0.5, 0), 2, "blood", 0.8, 0.01)
	mince_active = 0.6

func _physics_process_mincer(dt: float) -> void :
	if not mincer or not is_instance_valid(mincer): return
	var hp: Vector3 = mincer.get_meta("hopper")
	for rb in pieces.duplicate():
		if not is_instance_valid(rb) or rb.has_meta("barrel") or rb == held_piece: continue
		var d: = Vector2(rb.global_position.x - hp.x, rb.global_position.z - hp.z).length()
		if rb.has_meta("clone"):
			if d < 0.3 and rb.global_position.y < hp.y + 0.5:
				_mince_clone(rb, hp, dt)
			continue
		if d < 0.16 and rb.global_position.y < hp.y + 0.15 and rb.global_position.y > hp.y - 0.25:
			pieces.erase(rb);rb.queue_free();_mince_out(4);sfx("squish", 0, 0.8);copper.stats.minced = true
			if rb.get_meta("name", "") != "kaše":
				mince_count += 1
				if mince_count % 3 == 0: _spawn_mash(mincer.get_meta("nozzle") + Vector3(0.14, -0.15, randf_range(-0.08, 0.08)));msg("Hotová porce kaše z Coppera")

	for ch in [copper] + clones:
		if not is_instance_valid(ch) or ch.minced: continue
		var cp: Vector3 = ch.hips_pos()
		if Vector2(cp.x - hp.x, cp.z - hp.z).length() < 0.25 and cp.y < hp.y + 0.3:
			if held_char and held_who == ch: _release_grab()
			if ch.mince_step(hp, dt):
				_mince_out(12);puddle(mincer.get_meta("nozzle"), "blood", 0.5)
				for i in 3: _spawn_mash(mincer.get_meta("nozzle") + Vector3(0.14 + i * 0.1, -0.15, randf_range(-0.1, 0.1)))
				if ch.is_clone: copper.stats.clone_minced = true;msg("Z kopie jsou 3 porce kaše – nakrm s nimi Coppera…")
				else: msg("Z Coppera jsou 3 porce kaše. Oživ ho a nakrm ho…")
			else: _mince_out(1)
	if mince_active > 0:
		mince_active -= dt
		(mincer.get_meta("crank") as Node3D).rotate_x(dt * 14.0)
		if not mince_snd:
			mince_snd = AudioStreamPlayer.new(); var st: AudioStreamWAV = sounds["grinder"]
			st.loop_mode = AudioStreamWAV.LOOP_FORWARD;st.loop_end = int(st.get_length() * st.mix_rate)
			mince_snd.stream = st;mince_snd.pitch_scale = 0.55;mince_snd.volume_db = -6;add_child(mince_snd)
		if not mince_snd.playing: mince_snd.play()
	elif mince_snd and mince_snd.playing: mince_snd.stop()


func _treat(pos: Vector2) -> void :

	for rp in ropes:
		for p in rp.pts:
			if cam.unproject_position(p).distance_to(pos) < 40.0:
				for sg in rp.segs: sg.queue_free()
				rp.segs.clear();rp.pts = PackedVector3Array()
				if is_instance_valid(rp.anchor):
					var bw: Dictionary = copper.belly_wound
					if not bw.is_empty() and is_instance_valid(bw.node):
						var wp: Vector3 = bw.node.global_transform * bw.local
						copper.treat(copper.BN.hips, wp, (wp - copper.bone_xf(copper.BN.hips).origin).normalized())
				msg("Střeva zpátky a obvázat");sfx("squish", -4);return
	var r: = _ray(pos)
	if r.is_empty(): return
	var c: Object = r.collider
	sfx("grab")
	if c.has_meta("stump") and c.has_meta("char"): _who(c).treat_stump(c)
	elif c.has_meta("bone"): _who(c).treat(c.get_meta("bone"), r.position, r.normal)
	_check_tasks()


var clones: Array = []
const MAX_CLONES: = 20
const BANDAGE_CHANCE: = 0.25
const CLEANER_CHANCE: = 0.35
var held_who: Node
func _who(c: Object) -> Node:
	var n: Node = c as Node
	while n != null:
		if n.get_script() == copper.get_script(): return n
		n = n.get_parent()
	return copper

func _spawn_clone(pos: Vector2) -> void :
	clones = clones.filter( func(x): return is_instance_valid(x))
	while clones.size() >= MAX_CLONES:
		var old: Node = clones.pop_front();old.queue_free()
	var r: = _ray(pos, 0.0, COL_FLOOR)
	var at: Vector3 = r.position if not r.is_empty() else Vector3(0.5, 0, 0.2)
	at.y = 0.0
	var flat: Vector3 = copper.hips_pos() * Vector3(1, 0, 1)
	if at.distance_to(flat) < 0.5 or at.distance_to(cam.global_position * Vector3(1, 0, 1)) < 0.9:
		at = flat + cam.global_basis.x * Vector3(1, 0, 1) * 0.6
	var cl: Node3D = copper.get_script().new()
	cl.main = self;cl.is_clone = true
	cl.set_meta("cleaner", randf() < CLEANER_CHANCE)
	cl.position = at
	add_child(cl);clones.append(cl)
	cl.look_at(Vector3(cam.global_position.x, 0, cam.global_position.z), Vector3.UP, true)
	sfx("pop", -4);msg("Kopie Coppera! Zabij, rozemel a nakrm s ní Coppera…")
	if not copper.S.dead: copper._speak("Co to bylo?!", "scared", "n_what");copper.S.fear = max(copper.S.fear, 60.0)

func _copy_state(o) -> String:
	if o.S.dead: return "dead"
	if o.guts_out > 0 or o.belly_hole != null: return "guts"
	if o.get_meta("acid_hit_t", 0.0) > 0.0: return "acid"
	if o.get_meta("dog_attack_t", 0.0) > 0.0: return "dog"
	if o.S.pain > 50.0 or o.wounds.size() > 0 or o.bleeders.size() > 0 or o.belly_cuts > 0 or o.stumps.size() > 0: return "hurt"
	if o.S.knockT > 0.3 or o.S.fell or (o.S.ragdoll and not o.S.held): return "fall"
	if o.S.cryT > 0.8: return "cry"
	if o.poop_t > 0.0 or o.pee_t > 0.0: return "wc"
	return ""

# Sdílená bolest: každá zbraň / újma, kterou zažije jeden Copper, bolí
# úplně všechny ostatní. Sleduje se nárůst S.pain, takže to pokryje všechny
# zdroje (hit(), kyselina, oheň, proud, pes, mlýnek, natahovani...) bez ohledu
# na to, kde bolest nastavují. Přidaná bolest se rovnou zapíše do prev_pain
# příjemce, takže se dál nešíří a nevzniká nekonečná smyčka.
func _shared_pain(chars: Array, dt: float) -> void :
	var hurt: Array = []
	for ch in chars:
		if not ch.has_meta("prev_pain"):
			ch.set_meta("prev_pain", ch.S.pain);continue
		var delta: float = ch.S.pain - ch.get_meta("prev_pain")
		ch.set_meta("prev_pain", ch.S.pain)
		if delta > 0.05 and not ch.S.dead:
			hurt.append([ch, delta])
	for pair in hurt:
		_apply_shared_pain(chars, pair[0], pair[1], dt)

# Okamžité sdílení z hit(): funguje i když je bolest zdroje už na maximu
# a nárůst by jinak nebyl vidět. Spotřebuje nárůst zdroje, aby ho
# _shared_pain příští snímek neposlal podruhé.
func _share_pain_amount(src, delta: float) -> void :
	if delta <= 0.05 or src.S.dead: return
	src.set_meta("prev_pain", src.S.pain)
	var chars: Array = []
	for ch in [copper] + clones:
		if is_instance_valid(ch) and not ch.minced: chars.append(ch)
	if chars.size() < 2: return
	_apply_shared_pain(chars, src, delta, 0.016)

func _apply_shared_pain(chars: Array, src, delta: float, dt: float) -> void :
	for ob in chars:
		if ob == src or ob.S.dead: continue
		ob.S.pain = minf(110.0, ob.S.pain + delta)
		ob.set_meta("prev_pain", ob.S.pain)
		ob.S.fear = minf(100.0, ob.S.fear + delta * 0.6)
		ob.S.hitT = maxf(ob.S.hitT, 0.3)
		ob.flinch_t = maxf(ob.flinch_t, 0.4)
		if delta > 4.0:
			ob.S.cryT = maxf(ob.S.cryT, minf(6.0, delta * 0.25))
			ob.S.walkPause = maxf(ob.S.walkPause, 1.5)
		var cd: float = maxf(0.0, ob.get_meta("shared_cd", 0.0) - dt)
		if delta > 4.0 and cd <= 0.0 and not ob.S.ragdoll:
			ob.set_meta("shared_cd", 3.0)
			ob.pain_sound()
			ob._speak("Au! To bolí i mě!", "pain")
		else:
			ob.set_meta("shared_cd", cd)
		if ob.S.pain >= 100.0 and ob.S.faintT <= 0.0 and ob.S.dyingT <= 0.0 and not ob.S.ragdoll:
			ob.S.faintT = 5.0;ob.stats.fainted = true
			msg("Sdílená bolest ho složila!")
			ob.say("faint", true);ob.ragdoll_on()

# Kopie nesmí chodit skrz sebe: těla se vzájemně odtlačují na minimální
# vzdálenost. Ležící / ragdoll / mrtvý Copper se neposouvá, uhne ten, kdo chodí.
func _separate_coppers(chars: Array) -> void :
	var min_d: = 0.42
	for i in chars.size():
		for j in range(i + 1, chars.size()):
			var a = chars[i];var b = chars[j]
			var pa: Vector3 = a.global_position;var pb: Vector3 = b.global_position
			var diff: Vector3 = pb - pa;diff.y = 0.0
			var d: float = diff.length()
			if d >= min_d: continue
			var dir: Vector3 = diff / d if d > 0.001 else Vector3.RIGHT.rotated(Vector3.UP, float(i * 2 + j))
			var push: float = min_d - d
			var a_free: bool = not a.S.ragdoll and not a.S.dead and not a.S.held
			var b_free: bool = not b.S.ragdoll and not b.S.dead and not b.S.held
			if a_free and b_free:
				a.global_position -= dir * push * 0.5
				b.global_position += dir * push * 0.5
			elif a_free:
				a.global_position -= dir * push
			elif b_free:
				b.global_position += dir * push
			for ch in [a, b]:
				ch.global_position.x = clampf(ch.global_position.x, -2.5, 2.5)
				ch.global_position.z = clampf(ch.global_position.z, -2.5, 2.0)


# Nepořádek na zemi po Copperovi: louže (čůránky/zvratky/krev) a kusy
# (hovínko/zvratky). Část Copperů (CLEANER_CHANCE) ho uklidí, ostatní
# reagují znechuceně a couvá od něj.
func _nearest_mess(ob) -> Array:
	var best: Node3D = null;var best_d: = 2.6;var best_kind: = "";var is_pud: = false
	for pd in puddles:
		if not is_instance_valid(pd) or pd.has_meta("drunk"): continue
		var d: float = ob.hips_pos().distance_to(pd.global_position)
		if d < best_d: best_d = d;best = pd;best_kind = pd.get_meta("kind", "blood");is_pud = true
	for rb in pieces:
		if not is_instance_valid(rb) or rb == held_piece or rb.has_meta("barrel") or rb.has_meta("clone"): continue
		var nm: String = rb.get_meta("name", "")
		if nm not in ["hovínko", "zvratky"]: continue
		if rb.global_position.y > 0.4: continue
		var d2: float = ob.hips_pos().distance_to(rb.global_position)
		if d2 < best_d: best_d = d2;best = rb;best_kind = nm;is_pud = false
	if best == null: return []
	return [best, best_d, best_kind, is_pud]

func _react_mess(ob, dt: float) -> bool:
	var m: Array = _nearest_mess(ob)
	if m.is_empty(): return false
	var target: Node3D = m[0];var d: float = m[1];var kind: String = m[2];var is_pud: bool = m[3]
	var tp: Vector3 = target.global_position
	if not ob.has_meta("cleaner"): ob.set_meta("cleaner", randf() < CLEANER_CHANCE)
	var cleaner: bool = ob.get_meta("cleaner", false)
	ob.noise_p = tp + Vector3.UP * 0.1;ob.noise_t = maxf(ob.noise_t, 1.0)
	var key: String = "mess:%d" % target.get_instance_id()
	var cd: float = ob.get_meta("react_cd", 0.0)
	if cleaner:
		# Uklízeč jde k nepořádku a uklidí ho (shýbá se jako při jedení ze země).
		ob.set_meta("comfort_t", 2.5);ob.set_meta("comforting", true)
		if d > 0.55:
			ob.chase_on = true;ob.chase = Vector3(tp.x, 0, tp.z)
		else:
			ob.chase_on = false;ob.eat_floor_t = maxf(ob.eat_floor_t, 0.9)
			var ct: float = ob.get_meta("clean_t", 0.0) + dt;ob.set_meta("clean_t", ct)
			if is_pud:
				var pd: Decal = target
				pd.size *= maxf(0.0, 1.0 - dt * 1.8)
				if pd.size.x < 0.06:
					pd.set_meta("drunk", true);puddles.erase(pd);pd.queue_free();ob.set_meta("clean_t", 0.0)
					msg("Kopie uklidila nepořádek ze země…")
			elif ct > 1.2:
				pieces.erase(target);_vanish(target as RigidBody3D);ob.set_meta("clean_t", 0.0)
				msg("Kopie uklidila nepořádek ze země…")
		if cd <= 0.0 or ob.get_meta("react_key", "") != key:
			ob.set_meta("react_key", key);ob.set_meta("react_cd", 8.0)
			ob._speak("Počkej, uklidím to…", "idle")
	else:
		# Ostatní: znechucení, dívá se pryč a couvá.
		ob.S.fear = maxf(ob.S.fear, 35.0)
		var away: Vector3 = ob.hips_pos() - tp;away.y = 0
		if away.length() < 0.01: away = Vector3.RIGHT
		ob.noise_p = ob.hips_pos() + away.normalized() * 2.0 + Vector3.UP * 0.25;ob.noise_t = maxf(ob.noise_t, 1.0)
		if d < 1.1:
			ob.set_meta("comfort_t", 1.5);ob.set_meta("comforting", true)
			ob.chase_on = true;ob.chase = ob.global_position + away.normalized() * 0.8
		if cd <= 0.0 or ob.get_meta("react_key", "") != key:
			ob.set_meta("react_key", key);ob.set_meta("react_cd", 8.0);ob.S.blinkT = 0.16
			ob._speak("Fuj! Co to je na zemi?!", "scared")
			msg("Kopie reaguje na nepořádek na zemi…")
	return true

func _process_clones(dt: float = 0.016) -> void :
	for cl in clones:
		if is_instance_valid(cl) and cl.S.dead and not cl.has_meta("counted"):
			cl.set_meta("counted", true);copper.stats.clone_killed = true;msg("Kopie je mrtvá…")
	# Kopie reagují na sebe navzájem (i originál na kopii a kopie na originál).
	var chars: Array = []
	for ch in [copper] + clones:
		if is_instance_valid(ch) and not ch.minced: chars.append(ch)
	if chars.size() < 2: return
	_shared_pain(chars, dt)
	_separate_coppers(chars)
	for ob in chars:
		var cd: float = maxf(0.0, ob.get_meta("react_cd", 0.0) - dt);ob.set_meta("react_cd", cd)
		ob.set_meta("acid_hit_t", maxf(0.0, ob.get_meta("acid_hit_t", 0.0) - dt))
		ob.set_meta("dog_attack_t", maxf(0.0, ob.get_meta("dog_attack_t", 0.0) - dt))
		var comfort_t: float = maxf(0.0, ob.get_meta("comfort_t", 0.0) - dt);ob.set_meta("comfort_t", comfort_t)
		if comfort_t <= 0.0 and ob.rage_t <= 0.0 and ob.get_meta("comforting", false):
			ob.set_meta("comforting", false);ob.chase_on = false
		if ob.S.dead or ob.rage_t > 0.0 or ob.S.held or ob.S.ragdoll or ob.S.faintT > 0.0: continue
		# Nejbližší jiný Copper v dosahu, který se mu právě něco děje.
		var best = null;var best_state: = "";var best_d: = 2.6
		for o in chars:
			if o == ob: continue
			var st: String = _copy_state(o)
			if st == "": continue
			var d: float = ob.hips_pos().distance_to(o.hips_pos())
			if d < best_d: best_d = d;best = o;best_state = st
		if best == null:
			# Reakce na nepořádek na zemi (louže, hovínko, zvratky).
			if _react_mess(ob, dt): continue
			# Nikdo poblíž nemá střeva venku: úhyb před nimi odezní
			# (u originálu jen když mu hráč zrovna nedrží střeva před obličejem).
			if ob.is_clone or (held_rope == null and held_piece == null):
				ob.gut_dodge_w = lerpf(ob.gut_dodge_w, 0.0, 1.0 - exp(-5.0 * dt))
			continue
		var tp: Vector3 = best.hips_pos()
		# Dívá se na něj (oči i hlava přes attention/noise).
		ob.noise_p = tp + Vector3.UP * 0.25;ob.noise_t = maxf(ob.noise_t, 1.2)
		# Průběžné reakce každý snímek.
		if best_state == "guts":
			ob.gut_threat_pos = tp
			ob.gut_dodge_w = lerpf(ob.gut_dodge_w, 0.85, 1.0 - exp(-8.0 * dt))
			ob.guard_t = maxf(ob.guard_t, 1.0);ob.S.fear = maxf(ob.S.fear, 85.0)
		elif best_state in ["cry", "fall"] and best_d > 0.55:
			# Jde k němu utěšit / pomoct mu vstát.
			ob.set_meta("comfort_t", 2.5);ob.set_meta("comforting", true)
			ob.chase_on = true;ob.chase = Vector3(tp.x, 0, tp.z)
		if best_state == "wc":
			# Dívá se pryč a couvá od něj, je mu to trapné / smrdí to.
			var away: Vector3 = ob.hips_pos() - tp;away.y = 0
			if away.length() < 0.01: away = Vector3.RIGHT
			ob.noise_p = ob.hips_pos() + away.normalized() * 2.0 + Vector3.UP * 0.25;ob.noise_t = maxf(ob.noise_t, 1.2)
			if best_d < 1.1:
				ob.set_meta("comfort_t", 1.5);ob.set_meta("comforting", true)
				ob.chase_on = true;ob.chase = ob.global_position + away.normalized() * 0.8
			ob.happy_t = maxf(ob.happy_t, 0.4)
		elif best_state == "acid":
			# Brání kopii: dívá se na hráče/kameru, kryje se a jde ke kopii.
			ob.noise_p = cam.global_position;ob.noise_t = maxf(ob.noise_t, 1.2)
			ob.guard_t = maxf(ob.guard_t, 1.2);ob.S.fear = maxf(ob.S.fear, 80.0)
			if best_d > 0.55:
				ob.set_meta("comfort_t", 2.5);ob.set_meta("comforting", true)
				ob.chase_on = true;ob.chase = Vector3(tp.x, 0, tp.z)
		elif best_state == "dog":
			# Žene psa pryč od kopie a chrání ji.
			var dogpos: Vector3 = best.get_meta("dog_pos", tp)
			ob.noise_p = dogpos + Vector3.UP * 0.3;ob.noise_t = maxf(ob.noise_t, 1.2)
			ob.guard_t = maxf(ob.guard_t, 1.2);ob.S.fear = maxf(ob.S.fear, 75.0)
			ob.set_meta("comfort_t", 2.5);ob.set_meta("comforting", true)
			ob.chase_on = true;ob.chase = Vector3(dogpos.x, 0, dogpos.z)
			if ob.hips_pos().distance_to(dogpos) < 1.6 and tools2.dog:
				tools2.dog_scare_t = maxf(tools2.dog_scare_t, 2.5)
		if best_state == "cry" and best_d <= 0.85:
			# Už je u něj: utěšuje, pláč i strach pomalu ustupují.
			best.S.cryT = maxf(0.0, best.S.cryT - dt * 0.6)
			best.S.fear = maxf(0.0, best.S.fear - dt * 8.0)
			ob.happy_t = maxf(ob.happy_t, 0.5)
		if best_state == "hurt":
			# Zraněný Copper: kopie jsou vyděšené, jdou k němu a utěšují ho.
			ob.S.fear = maxf(ob.S.fear, 70.0);ob.guard_t = maxf(ob.guard_t, 1.0)
			var hkey: String = "hurt:%d" % best.get_instance_id()
			if ob.get_meta("bandage_key", "") != hkey:
				ob.set_meta("bandage_key", hkey)
				# Jen menší procento kopií mu dá na zranění obvaz.
				ob.set_meta("will_bandage", randf() < ob.get_meta("bandage_chance", BANDAGE_CHANCE))
			if best_d > 0.55:
				ob.set_meta("comfort_t", 2.5);ob.set_meta("comforting", true)
				ob.chase_on = true;ob.chase = Vector3(tp.x, 0, tp.z)
			else:
				# U něj: utěšuje, strach i pláč zraněného ustupují.
				best.S.cryT = maxf(0.0, best.S.cryT - dt * 0.8)
				best.S.fear = maxf(0.0, best.S.fear - dt * 10.0)
				ob.happy_t = maxf(ob.happy_t, 0.5)
				if ob.get_meta("will_bandage", false) and ob.get_meta("bandage_cd", 0.0) <= 0.0:
					ob.set_meta("bandage_cd", 20.0);ob.set_meta("will_bandage", false)
					var wp: Vector3 = best.hips_pos();var wb: int = best.BN.hips
					if best.wounds.size() > 0 and is_instance_valid(best.wounds[0].a):
						wp = best.wounds[0].a.global_position;wb = best.wounds[0].bone
					ob.eat_floor_t = maxf(ob.eat_floor_t, 0.6)
					best.treat(wb, wp, (wp - best.hips_pos()).normalized() if wp.distance_to(best.hips_pos()) > 0.01 else Vector3.FORWARD)
					ob._speak("Tady máš obvaz… bude to dobrý.", "idle")
					msg("Kopie dala zraněnému obvaz…")
		ob.set_meta("bandage_cd", maxf(0.0, ob.get_meta("bandage_cd", 0.0) - dt))
		# Jednorázová reakce (hláška, leknutí) s cooldownem na stejný stav.
		var key: String = "%d:%s" % [best.get_instance_id(), best_state]
		if cd > 0.0 and ob.get_meta("react_key", "") == key: continue
		ob.set_meta("react_key", key)
		match best_state:
			"fall":
				ob.set_meta("react_cd", 6.0);ob.startle_t = 0.45;ob.S.blinkT = 0.16
				ob.S.fear = maxf(ob.S.fear, 55.0)
				ob._speak("Pozor! Jsi v pořádku?!", "scared", "n_what")
				msg("Kopie se lekla pádu druhé kopie…")
			"cry":
				ob.set_meta("react_cd", 7.0)
				ob._speak("Neplač… mám tě rád, jsem tady s tebou.", "idle")
				msg("Kopie utěšuje plačící kopii…")
			"guts":
				ob.set_meta("react_cd", 7.0);ob.startle_t = 0.45
				ob.S.fear = 100.0;ob.S.cryT = maxf(ob.S.cryT, 5.0)
				ob._speak("Ne! Tvoje střeva… bojím se!", "scared")
				msg("Kopie uhýbá před střevy druhé kopie…")
			"hurt":
				ob.set_meta("react_cd", 7.0)
				ob.S.fear = maxf(ob.S.fear, 75.0);ob.S.cryT = maxf(ob.S.cryT, 2.5);ob.startle_t = 0.45
				ob._speak("Au… to bolí i mě! Neboj se, jsem tady…", "scared")
				msg("Kopie je vyděšená a utěšuje zraněnou kopii…")
			"wc":
				ob.set_meta("react_cd", 8.0);ob.S.blinkT = 0.16
				ob._speak("Fuj… promiň, nedívám se! Hihi…", "idle")
				msg("Kopie se odvrací, druhá je na WC…")
			"acid":
				ob.set_meta("react_cd", 6.0);ob.startle_t = 0.45
				ob.S.fear = maxf(ob.S.fear, 85.0);ob.S.cryT = maxf(ob.S.cryT, 2.0)
				ob._speak("Přestaň! Nepolívaj ho kyselinou, prosím!", "scared", "n_help")
				msg("Kopie brání druhou před kyselinou…")
			"dog":
				ob.set_meta("react_cd", 6.0);ob.startle_t = 0.45
				ob.S.fear = maxf(ob.S.fear, 80.0)
				ob._speak("Kšá! Nech ho být, pejsku, běž pryč!", "scared", "n_help")
				msg("Kopie žene psa pryč od druhé kopie…")
			"dead":
				ob.set_meta("react_cd", 14.0);ob.startle_t = 0.5
				ob.S.fear = 100.0;ob.S.cryT = maxf(ob.S.cryT, 6.0)
				ob._speak("Néé! Pomoc! On… on se nehýbe…", "scared", "n_help")
				msg("Kopie pláče nad mrtvou kopií…")

func _hit_clone(rb: RigidBody3D, at: Vector3, dir: Vector3, power: float) -> void :
	var dmg: float = {hammer = 2.0, fist = 0.6, shotgun = 1.0, pistol = 1.4, axe = 2.0, knife = 0.8, akm = 0.7, grinder = 0.5}.get(tool, 1.0) * power
	spray(at, - dir + Vector3.UP * 0.3, 10, "blood", 2.0, 0.014);sfx("squish", -4)
	var hp: float = rb.get_meta("chp") - dmg;rb.set_meta("chp", hp)
	if rb.has_meta("dead"):
		rb.apply_impulse(dir * 2.0 * power, at - rb.global_position);return
	var snd: = AudioStreamPlayer3D.new();snd.stream = load("res://assets/voice/co_hit%d.ogg" % randi_range(0, 4));snd.pitch_scale = 0.92
	rb.add_child(snd);snd.play();snd.finished.connect(snd.queue_free)
	if hp <= 0.0: _kill_clone(rb, dir)
	else: rb.apply_impulse(dir * 0.8, at - rb.global_position)

func _kill_clone(rb: RigidBody3D, dir: Vector3) -> void :
	rb.set_meta("dead", true);rb.lock_rotation = false
	rb.apply_impulse(Vector3(dir.x, 0, dir.z).normalized() * 3.0, Vector3.UP * 0.25)
	puddle(rb.global_position * Vector3(1, 0, 1) + Vector3.UP * 0.005, "blood", 0.35)
	copper.stats.clone_killed = true;msg("Kopie je mrtvá…")
	if not copper.S.dead:
		copper.S.fear = 100.0;copper.S.cryT = 6.0
		copper._speak("Néé! Pomoc!", "scared", "n_help")

func _mince_clone(rb: RigidBody3D, hp: Vector3, dt: float) -> void :
	if not rb.has_meta("dead"): _kill_clone(rb, Vector3.DOWN)
	if rb == held_piece: _release_grab()
	rb.freeze = true;rb.collision_layer = 0
	var k: float = rb.get_meta("mince", 0.0) + dt / 3.5;rb.set_meta("mince", k)
	rb.global_position = rb.global_position.lerp(hp + Vector3.DOWN * 0.1 * k, 0.1)
	rb.scale = Vector3.ONE * max(0.05, 1.0 - k)
	rb.rotate_y(dt * 3.0)
	if randf() < 0.5: _mince_out(1)
	if randf() < 3.0 * dt: sfx("grind_flesh", -6, randf_range(0.8, 1.1))
	if k >= 1.0:
		pieces.erase(rb);rb.queue_free();_mince_out(10)
		puddle(mincer.get_meta("nozzle") * Vector3(1, 0, 1) + Vector3(0.12, 0.005, 0), "blood", 0.3)
		_spawn_mash(mincer.get_meta("nozzle") + Vector3(0.12, -0.15, 0))
		copper.stats.clone_minced = true;msg("Z kopie je kaše – přibliž kaši Copperovi k puse")

func _spawn_mash(at: Vector3) -> void :
	var rb: = RigidBody3D.new();rb.collision_layer = COL_PIECE;rb.collision_mask = COL_FLOOR | COL_PIECE
	rb.set_meta("piece", true);rb.set_meta("name", "kaše");rb.set_meta("hp", 999.0);rb.mass = 0.5;rb.angular_damp = 3.0
	var dm: = StandardMaterial3D.new();dm.albedo_color = Color("6a4a3a");dm.roughness = 0.6
	var plate: = MeshInstance3D.new(); var pc: = CylinderMesh.new();pc.top_radius = 0.09;pc.bottom_radius = 0.07;pc.height = 0.03;plate.mesh = pc;plate.material_override = dm;rb.add_child(plate)
	var mm: = StandardMaterial3D.new();mm.albedo_color = Color("c25a6a");mm.roughness = 0.45
	for i in 9:
		var b: = MeshInstance3D.new(); var sm: = SphereMesh.new();sm.radius = randf_range(0.025, 0.04);sm.height = sm.radius * 1.5;b.mesh = sm
		b.material_override = mm;b.position = Vector3(randf_range(-0.05, 0.05), 0.025 + randf() * 0.025, randf_range(-0.05, 0.05));rb.add_child(b)
	var fur: = StandardMaterial3D.new();fur.albedo_color = Color("f3d9b5")
	for i in 3:
		var f: = MeshInstance3D.new(); var fm: = SphereMesh.new();fm.radius = 0.012;fm.height = 0.02;f.mesh = fm;f.material_override = fur
		f.position = Vector3(randf_range(-0.05, 0.05), 0.05, randf_range(-0.05, 0.05));rb.add_child(f)
	var cs: = CollisionShape3D.new(); var cy: = CylinderShape3D.new();cy.radius = 0.09;cy.height = 0.07;cs.shape = cy;cs.position.y = 0.02;rb.add_child(cs)
	add_child(rb);rb.global_position = at
	pieces.append(rb)

func spawn_poop(at: Vector3, back: Vector3) -> void :
	var rb: = RigidBody3D.new();rb.collision_layer = COL_PIECE;rb.collision_mask = COL_FLOOR | COL_PIECE
	rb.set_meta("piece", true);rb.set_meta("name", "hovínko");rb.set_meta("hp", 1.0);rb.set_meta("gib", true)
	rb.mass = 0.2;rb.angular_damp = 4.0;rb.linear_damp = 1.0
	var m: = StandardMaterial3D.new();m.albedo_color = Color("7a4a22");m.roughness = 0.35
	var y: = 0.0
	for i in 3:
		var s: = MeshInstance3D.new(); var tm: = TorusMesh.new(); var r: float = 0.034 - i * 0.009
		tm.inner_radius = r * 0.35;tm.outer_radius = r;s.mesh = tm;s.material_override = m;s.position.y = y;y += r * 0.55;rb.add_child(s)
	var tip: = MeshInstance3D.new(); var sm: = SphereMesh.new();sm.radius = 0.012;sm.height = 0.03;tip.mesh = sm;tip.material_override = m;tip.position.y = y;rb.add_child(tip)
	var cs: = CollisionShape3D.new(); var cy: = CylinderShape3D.new();cy.radius = 0.035;cy.height = 0.04;cs.shape = cy;cs.position.y = 0.015;rb.add_child(cs)
	add_child(rb);rb.global_position = at
	rb.linear_velocity = back * 0.4 + Vector3.DOWN * 0.3
	sfx("pop", 2, randf_range(0.75, 1.05))
	pieces.append(rb)
	if pieces.size() > 60: var old = pieces.pop_front(); if is_instance_valid(old): old.queue_free()


var kitchen: Control
var basket_pos: = Vector3(-1.6, 0, 1.35)
var table_pos: = Vector3(1.6, 0, 1.3)
var basket_label: Label3D
func open_kitchen() -> void :
	if kitchen: return
	if held_piece or held_char or held_rope != null: _release_grab()
	kitchen = preload("res://scripts/kitchen.gd").new();kitchen.main = self
	kitchen.theme = (ui.get_child(0) as Control).theme
	ui.add_child(kitchen);ui_blocks.append(kitchen)
	get_viewport().disable_3d = true
	sfx("pop", -6)

func _build_kitchen_props() -> void :
	var wick: = StandardMaterial3D.new();wick.albedo_color = Color("c9955a");wick.roughness = 0.9
	var bk: = StaticBody3D.new();bk.collision_layer = COL_FLOOR;add_child(bk);bk.position = basket_pos
	for i in 5:
		var ring: = MeshInstance3D.new(); var tm: = TorusMesh.new();tm.rings = 24;tm.ring_segments = 6;tm.inner_radius = 0.15 + i * 0.008;tm.outer_radius = 0.17 + i * 0.008
		ring.mesh = tm;ring.material_override = wick;ring.position.y = 0.02 + i * 0.045;bk.add_child(ring)
	var bot: = MeshInstance3D.new(); var cm: = CylinderMesh.new();cm.top_radius = 0.16;cm.bottom_radius = 0.15;cm.height = 0.02;bot.mesh = cm;bot.material_override = wick;bk.add_child(bot)
	var cs: = CollisionShape3D.new(); var cyl: = CylinderShape3D.new();cyl.radius = 0.16;cyl.height = 0.03;cs.shape = cyl;bk.add_child(cs)
	basket_label = Label3D.new();basket_label.text = "Koš (0)";basket_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED;basket_label.font_size = 40;basket_label.pixel_size = 0.0018
	basket_label.modulate = C_INK;basket_label.outline_modulate = C_CREAM;basket_label.font = ui_font(800);basket_label.outline_size = 14;basket_label.position.y = 0.36;bk.add_child(basket_label)

	var wood: = StandardMaterial3D.new();wood.albedo_texture = load("res://assets/tex/wood.png");wood.roughness = 0.7
	var tb: = StaticBody3D.new();tb.collision_layer = COL_FLOOR;add_child(tb);tb.position = table_pos
	var top: = MeshInstance3D.new(); var tc: = CylinderMesh.new();tc.top_radius = 0.22;tc.bottom_radius = 0.22;tc.height = 0.03;top.mesh = tc;top.material_override = wood;top.position.y = 0.3;tb.add_child(top)
	var leg: = MeshInstance3D.new(); var lc: = CylinderMesh.new();lc.top_radius = 0.03;lc.bottom_radius = 0.06;lc.height = 0.3;leg.mesh = lc;leg.material_override = wood;leg.position.y = 0.15;tb.add_child(leg)
	var cs2: = CollisionShape3D.new(); var c2: = CylinderShape3D.new();c2.radius = 0.22;c2.height = 0.315;cs2.shape = c2;cs2.position.y = 0.157;tb.add_child(cs2)
	var lb: = Label3D.new();lb.text = "Pro Coppera";lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED;lb.font_size = 36;lb.pixel_size = 0.0018
	lb.modulate = C_INK;lb.outline_modulate = C_CREAM;lb.font = ui_font(800);lb.outline_size = 14;lb.position.y = 0.62;tb.add_child(lb)
	_update_basket_label.call_deferred()

func _update_basket_label() -> void :
	basket_label.text = "Koš (%d)" % preload("res://scripts/kitchen.gd").basket.size()

func cute_name(nm: String) -> String:
	return {"celá ruka": "ručička", "předloktí": "ručička", "ruka": "tlapka", "prsty": "prstíky", "celá noha": "nožka", "lýtko": "nožka", 
		"chodidlo": "tlapka", "celé ucho": "ouško", "půlka ucha": "ouško", "konec ucha": "ouško", "špička ucha": "ouško", "ocas": "ocásek", 
		"ledvina": "ledvinka", "srdce": "srdíčko", "oční bulva": "oko", "kopie": "kaše"}.get(nm, nm)


func piece_parts(rb: Node3D) -> Array:
	var out: = []; var inv: = rb.global_transform.affine_inverse()
	for m in rb.find_children("*", "MeshInstance3D", true, false):
		if m.mesh and m.is_visible_in_tree(): out.append({mesh = m.mesh, mat = m.material_override, xf = inv * m.global_transform})
	return out

func _process_basket() -> void :
	var K = preload("res://scripts/kitchen.gd")
	for rb in pieces.duplicate():
		if not is_instance_valid(rb) or rb == held_piece or rb.has_meta("barrel") or rb.has_meta("clone") or rb.has_meta("ingr"): continue
		var p: Vector3 = rb.global_position
		if Vector2(p.x - basket_pos.x, p.z - basket_pos.z).length() < 0.17 and p.y < 0.45:
			var nm: String = cute_name(rb.get_meta("name", "maso"))
			K.basket.append({n = nm, st = "raw", parts = piece_parts(rb)})
			pieces.erase(rb);rb.queue_free();sfx("squish", -6, 1.2);msg("Do koše: " + nm)
			_update_basket_label()

func dish_visual(par: Node3D, d: Dictionary) -> void :
	var pm: = StandardMaterial3D.new();pm.albedo_color = Color("fbfaf5");pm.roughness = 0.2
	var plate: = MeshInstance3D.new(); var pc: = CylinderMesh.new();pc.top_radius = 0.11;pc.bottom_radius = 0.07;pc.height = 0.02;plate.mesh = pc;plate.material_override = pm;par.add_child(plate)
	var rim: = MeshInstance3D.new(); var rt: = TorusMesh.new();rt.inner_radius = 0.1;rt.outer_radius = 0.115;rim.mesh = rt;rim.material_override = pm;rim.position.y = 0.01;par.add_child(rim)
	var fm: = StandardMaterial3D.new();fm.albedo_color = d.col;fm.roughness = 0.4
	match d.icon:
		"pot", "blender":
			var bowl: = MeshInstance3D.new(); var bm: = CylinderMesh.new();bm.top_radius = 0.075;bm.bottom_radius = 0.05;bm.height = 0.05;bowl.mesh = bm
			var bw: = StandardMaterial3D.new();bw.albedo_color = Color("f4e1c1");bowl.material_override = bw;bowl.position.y = 0.035;par.add_child(bowl)
			var soup: = MeshInstance3D.new(); var sm: = CylinderMesh.new();sm.top_radius = 0.068;sm.bottom_radius = 0.068;sm.height = 0.005;soup.mesh = sm;soup.material_override = fm;soup.position.y = 0.058;par.add_child(soup)
		"oven":
			var pie: = MeshInstance3D.new(); var cm2: = CylinderMesh.new();cm2.top_radius = 0.08;cm2.bottom_radius = 0.085;cm2.height = 0.04;pie.mesh = cm2;pie.material_override = fm;pie.position.y = 0.03;par.add_child(pie)
		"grill":
			var stick: = MeshInstance3D.new(); var sk: = CylinderMesh.new();sk.top_radius = 0.003;sk.bottom_radius = 0.003;sk.height = 0.2;stick.mesh = sk;stick.rotation_degrees.z = 90;stick.position.y = 0.04;par.add_child(stick)
	for i in (6 if d.icon != "oven" else 3):
		var b: = MeshInstance3D.new(); var sp: = SphereMesh.new();sp.radius = randf_range(0.018, 0.03);sp.height = sp.radius * 1.4;b.mesh = sp;b.material_override = fm
		b.position = Vector3(randf_range(-0.06, 0.06), 0.03 + (0.04 if d.icon in ["pot", "oven"] else 0.0), randf_range(-0.05, 0.05))
		if d.icon == "grill": b.position = Vector3(-0.07 + i * 0.028, 0.04, 0)
		par.add_child(b)
	var lb: = Label3D.new();lb.text = d.n;lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED;lb.font_size = 28;lb.pixel_size = 0.0015;lb.position.y = 0.15
	lb.modulate = C_INK;lb.outline_modulate = C_CREAM;lb.font = ui_font(800);lb.outline_size = 10;par.add_child(lb)

func serve_dish(d: Dictionary) -> void :
	var rb: = RigidBody3D.new();rb.collision_layer = COL_PIECE;rb.collision_mask = COL_FLOOR | COL_PIECE
	rb.set_meta("piece", true);rb.set_meta("name", d.n);rb.set_meta("ingr", d.ingr);rb.set_meta("hp", 999.0)
	rb.mass = 0.5;rb.angular_damp = 4.0;rb.linear_damp = 1.0
	dish_visual(rb, d)
	var cs: = CollisionShape3D.new(); var cy: = CylinderShape3D.new();cy.radius = 0.11;cy.height = 0.04;cs.shape = cy;cs.position.y = 0.02;rb.add_child(cs)
	add_child(rb);rb.global_position = table_pos + Vector3(0, 0.34, 0)
	pieces.append(rb)
	msg("Naservírováno! Vezmi talíř rukou a dej ho Copperovi k puse")


static var menu_seen: = false
var menu: Control
func _pick_room(i: int) -> void :
	if (room == 2) == (i == 1): return
	room = 2 if i == 1 else 0;_save();get_tree().reload_current_scene()
func _build_menu() -> void :
	menu = Control.new();menu.mouse_filter = Control.MOUSE_FILTER_STOP;menu.theme = (ui.get_child(0) as Control).theme
	ui.add_child(menu);menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);ui_blocks.append(menu)

	var gr: = Gradient.new();gr.colors = PackedColorArray([Color(0.2, 0.08, 0.03, 0.72), Color(0.2, 0.08, 0.03, 0.0)]); var gt: = GradientTexture2D.new();gt.gradient = gr;gt.fill_from = Vector2.ZERO;gt.fill_to = Vector2(0, 1)
	var bg: = TextureRect.new();bg.texture = gt;bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE;bg.mouse_filter = Control.MOUSE_FILTER_IGNORE;menu.add_child(bg);bg.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE);bg.offset_bottom = 420
	var logo: = Control.new();menu.add_child(logo);logo.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE);logo.offset_top = 46;logo.offset_bottom = 266;logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for li in [["COPPER", 128, C_OR, 0.0, Color.WHITE, 26], ["RAGDOLL", 58, Color.WHITE, 128.0, Color("8a2f0c"), 18]]:
		var lb: = Label.new();lb.text = li[0];lb.add_theme_font_override("font", ui_font(800));lb.add_theme_font_size_override("font_size", li[1]);lb.add_theme_color_override("font_color", li[2])
		lb.add_theme_color_override("font_outline_color", li[4]);lb.add_theme_constant_override("outline_size", li[5]);lb.add_theme_color_override("font_shadow_color", Color(0.25, 0.08, 0.02, 0.55));lb.add_theme_constant_override("shadow_offset_y", 7);lb.add_theme_constant_override("shadow_outline_size", li[5])
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER;logo.add_child(lb);lb.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE);lb.offset_top = li[3]
	var sheet: = PanelContainer.new(); var st: = _sb(C_CREAM, 0, Color.TRANSPARENT, 0, 20);st.corner_radius_top_left = 40;st.corner_radius_top_right = 40;st.content_margin_left = 26;st.content_margin_right = 26;st.content_margin_top = 26;st.content_margin_bottom = 20;sheet.add_theme_stylebox_override("panel", st)
	menu.add_child(sheet);sheet.anchor_top = 1.0;sheet.anchor_bottom = 1.0;sheet.anchor_right = 1.0;sheet.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var v: = VBoxContainer.new();v.add_theme_constant_override("separation", 16);sheet.add_child(v)
	var play: = Button.new();play.text = "HRÁT";play.custom_minimum_size.y = 104;play.focus_mode = Control.FOCUS_NONE;play.add_theme_font_override("font", ui_font(800));play.add_theme_font_size_override("font_size", 50);_style_btn(play, C_OR, Color("e87412"), 34, Color.WHITE);play.pressed.connect(_close_menu);v.add_child(play)
	var row: = HBoxContainer.new();row.add_theme_constant_override("separation", 12);v.add_child(row)
	for it in [["player", "Za hráče", func(): _close_menu();fps.enter()], ["kitchen", "Kuchyně", func(): _close_menu();open_kitchen()], ["tasks", "Úkoly", func(): _close_menu();tasks_label.visible = true], ["gallery", "Galerie", func(): open_gallery()]]:
		var b: = _icon_btn(it[0], it[1], Vector2(0, 124));b.size_flags_horizontal = Control.SIZE_EXPAND_FILL;b.add_theme_font_size_override("font_size", 21);b.add_theme_constant_override("icon_max_width", 58);_style_btn(b, C_SOFT, C_OR, 26);b.pressed.connect(it[2]);row.add_child(b)
	var set_row: = func(label: String, opts: Array, get_i: Callable, set_i: Callable) -> void :
		var h: = HBoxContainer.new();h.add_theme_constant_override("separation", 12);v.add_child(h); var l: = Label.new();l.text = label;l.custom_minimum_size.x = 132;l.add_theme_font_size_override("font_size", 23);h.add_child(l)
		var sg: = PanelContainer.new(); var ss: = _sb(C_SOFT, 24, Color.TRANSPARENT, 0, 0);ss.set_content_margin_all(4);sg.add_theme_stylebox_override("panel", ss);sg.size_flags_horizontal = Control.SIZE_EXPAND_FILL;h.add_child(sg); var sh: = HBoxContainer.new();sh.add_theme_constant_override("separation", 4);sg.add_child(sh); var bs: Array = []
		for i in opts.size():
			var b: = Button.new();b.text = opts[i];b.toggle_mode = true;b.focus_mode = Control.FOCUS_NONE;b.size_flags_horizontal = Control.SIZE_EXPAND_FILL;b.custom_minimum_size.y = 42;b.add_theme_font_size_override("font_size", 21);b.button_pressed = i == get_i.call();bs.append(b);sh.add_child(b)
			var n: = _sb(Color(1, 1, 1, 0), 20, Color.TRANSPARENT, 0, 0); var p: = _sb(C_OR, 20, Color.TRANSPARENT, 0, 3);for q in [n, p]: q.set_content_margin_all(2)
			b.add_theme_stylebox_override("normal", n);b.add_theme_stylebox_override("hover", n);b.add_theme_stylebox_override("pressed", p);b.add_theme_stylebox_override("hover_pressed", p)
			b.pressed.connect( func():
				for j in bs.size(): bs[j].button_pressed = j == i
				set_i.call(i))
	set_row.call("Místnost", ["Chata", "Mučírna"], func(): return 1 if room == 2 else 0, _pick_room)
	set_row.call("Grafika", GFX_NAMES, func(): return gfx, func(i: int): gfx = i;_apply_gfx();_save())
	set_row.call("Hlas", ["Zapnutý", "Vypnutý"], func(): return 0 if copper.voice_on else 1, func(i: int): copper.voice_on = i == 0;copper.stop_voice())
	var cr: = Label.new();cr.text = "Model Copper: 457R4L_xX (Sketchfab, CC BY 4.0) · hlasy: ElevenLabs · písmo: Baloo 2 (OFL)\nCopper pochází z Pretty Blood od LittleCuteCorpse · neoficiální fanouškovská hra";cr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER;cr.add_theme_font_size_override("font_size", 14);cr.add_theme_color_override("font_color", Color(C_INK, 0.55));v.add_child(cr)
	logo.pivot_offset = Vector2(360, 100);logo.scale = Vector2(0.8, 0.8);logo.modulate.a = 0.0; var tw: = logo.create_tween().set_parallel();tw.tween_property(logo, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT);tw.tween_property(logo, "modulate:a", 1.0, 0.25)
	copper.walk_on = false;(ui.get_child(0) as Control).visible = false

func _close_menu() -> void :
	menu_seen = true;copper.walk_on = true;(ui.get_child(0) as Control).visible = true
	if not menu: return
	ui_blocks.erase(menu); var m: = menu;menu = null
	var tw: = create_tween();tw.tween_property(m, "modulate:a", 0.0, 0.25);tw.tween_callback(m.queue_free)
	sfx("pop", -6)


func _process_rage(dt: float) -> void :
	for fc in [copper] + clones:
		if not is_instance_valid(fc) or fc.rage_t > 0: continue
		var ft: float = fc.get_meta("forced", 0.0)
		if ft <= 0: continue
		if fc.S.dead or fc.minced: fc.set_meta("forced", 0.0);fc.chase_on = false;continue
		fc.set_meta("forced", ft - dt)
		if ft - dt <= 0: fc.chase_on = false;continue
		if fc.S.ragdoll: continue
		_rage_snack(fc, dt, true)
	for ch in [copper] + clones:
		if not is_instance_valid(ch) or ch.rage_t <= 0 or ch.S.dead or ch.S.ragdoll: continue
		var best: Node = null; var bd: = 99.0
		for o in [copper] + clones:
			if o == ch or not is_instance_valid(o) or o.S.dead or o.minced: continue
			var d: float = o.hips_pos().distance_to(ch.hips_pos())
			if d < bd: bd = d;best = o
		ch.rage_target = best
		if best == null:
			_rage_eat(ch, dt);continue
		var tp: Vector3 = best.hips_pos() if best.S.ragdoll else best.global_position
		ch.chase_on = true;ch.chase = tp
		var dxz: = Vector2(tp.x - ch.global_position.x, tp.z - ch.global_position.z).length()
		var cd: float = ch.get_meta("atk", 0.0) - dt;ch.set_meta("atk", cd)
		if dxz < 0.6 and cd <= 0:
			ch.set_meta("atk", 0.7)
			ch.kick(ch.BN.armR if randf() < 0.5 else ch.BN.armL, 8.0);ch.kick(ch.BN.spine, 3.0)
			var pt: Vector3 = best.bone_xf(best.BN.chest).origin
			var dir: Vector3 = (pt - ch.hips_pos()).normalized()
			var old: = tool;tool = "hammer"
			best.hit(best.BN.chest if randf() < 0.6 else best.BN.head, pt, - dir, dir, "hammer", 1.3)
			tool = old;sfx("hammer", -2, 0.9)
			var n: int = best.get_meta("rage_hits", 0) + 1;best.set_meta("rage_hits", n)
			if n >= 6 and not best.S.dead:
				best.S.dead = true;best.ragdoll_on()
				for b in best.pbone: best.pbone[b].linear_velocity = dir * 3.0 + Vector3.UP * 1.5
				copper.stats.rage_kill = true
				msg("Zesílený Copper zabil kopii!" if best.is_clone else "Kopie zabila Coppera!")
				ch.chase_on = false
			if randf() < 0.3: ch._speak("Hej! Nech toho!", "hit", "hit3")


const EAT_ORDER: = ["handL", "handR", "foreL", "foreR", "footL", "footR", "shinL", "shinR", "earL", "earR", "tail", "armL", "armR", "legL", "legR", "head"]
func _rage_eat(ch: Node, dt: float) -> void :
	var corpse: Node = null; var bd: = 99.0
	for o in [copper] + clones:
		if o == ch or not is_instance_valid(o) or not o.S.dead or o.minced or not o.visible: continue
		var d: float = o.hips_pos().distance_to(ch.hips_pos())
		if d < bd: bd = d;corpse = o
	if corpse == null: _rage_snack(ch, dt);return
	var cp: Vector3 = corpse.hips_pos()
	ch.chase_on = true;ch.chase = cp
	ch.rage_t = max(ch.rage_t, 2.5)
	if Vector2(cp.x - ch.global_position.x, cp.z - ch.global_position.z).length() > 0.5: return
	var t0: float = ch.get_meta("bite_t", 0.0) - dt;ch.set_meta("bite_t", t0)
	if t0 > 0: return
	ch.set_meta("bite_t", 0.8)
	sfx("nom", 0, randf_range(0.7, 0.9));sfx("squish", -4, 0.8)
	ch.kick(ch.BN.head, 6.0);ch.talking = 0.4
	spray(cp + Vector3.UP * 0.1, Vector3.UP, 14, "blood", 1.6, 0.014);spray(cp, Vector3.UP, 4, "chunk", 1.2, 0.012)
	if randf() < 0.15: ch._speak("Mňam!", "idle", "n_yum")
	for k in EAT_ORDER:
		if corpse.BN.has(k) and corpse.BN[k] >= 0 and not corpse.is_severed(corpse.BN[k]):
			var n0: = pieces.size()
			corpse.sever(corpse.BN[k])

			while pieces.size() > n0:
				var p: RigidBody3D = pieces.pop_back(); if is_instance_valid(p): p.queue_free()
			return

	puddle(cp * Vector3(1, 0, 1) + Vector3.UP * 0.005, "blood", 0.6)
	spray(cp, Vector3.UP, 30, "blood", 2.0, 0.018)
	corpse.minced = true;corpse.visible = false
	for b in corpse.pbone: corpse.pbone[b].collision_layer = 0;corpse.pbone[b].collision_mask = 0
	for h in corpse.hitbox.values(): h.collision_layer = 0
	if not ch.is_clone: ch.set_meta("ate_copy", true)
	copper.stats.rage_ate = true
	msg("Snědl kopii celou…" if corpse.is_clone else "Kopie snědla Coppera…")
	ch.chase_on = false


const COL_WATER: = 32
var tub: StaticBody3D
var water_mi: MeshInstance3D
var tub_size: = Vector3(1.2, 0.4, 0.8)
var water_shock_t: = 0.0
var zap_t: = 0.0
var fire_snd_t: = 0.0

func _place_tub(pos: Vector2) -> void :
	var r: = _ray(pos, 0.0, COL_FLOOR)
	var at: Vector3 = r.position if not r.is_empty() else Vector3(0.6, 0, 0.6)
	at.y = 0.0
	at.x = clamp(at.x, -2.6, 2.6);at.z = clamp(at.z, -2.6, 2.4)
	if tub and is_instance_valid(tub): tub.queue_free()
	tub = StaticBody3D.new();tub.collision_layer = COL_FLOOR;tub.collision_mask = 0
	var en: = StandardMaterial3D.new();en.albedo_color = Color("f7f9fb");en.roughness = 0.15;en.clearcoat_enabled = true
	var L: = tub_size.x; var W: = tub_size.z; var H: = tub_size.y; var th: = 0.045
	for b in [[Vector3(0, th / 2, 0), Vector3(L, th, W)], [Vector3(0, H / 2, - W / 2), Vector3(L, H, th)], [Vector3(0, H / 2, W / 2), Vector3(L, H, th)], 
			[Vector3( - L / 2, H / 2, 0), Vector3(th, H, W)], [Vector3(L / 2, H / 2, 0), Vector3(th, H, W)]]:
		var mi: = MeshInstance3D.new(); var bm: = BoxMesh.new();bm.size = b[1];mi.mesh = bm;mi.material_override = en;mi.position = b[0];tub.add_child(mi)
		var cs: = CollisionShape3D.new(); var sh: = BoxShape3D.new();sh.size = b[1];cs.shape = sh;cs.position = b[0];tub.add_child(cs)

	var gold: = StandardMaterial3D.new();gold.albedo_color = Color("e8c25a");gold.metallic = 0.9;gold.roughness = 0.25
	var tap: = MeshInstance3D.new(); var tm: = CylinderMesh.new();tm.top_radius = 0.015;tm.bottom_radius = 0.015;tm.height = 0.2;tap.mesh = tm;tap.material_override = gold
	tap.position = Vector3( - L / 2 + 0.03, H + 0.08, 0);tub.add_child(tap)

	water_mi = MeshInstance3D.new(); var wm: = BoxMesh.new();wm.size = Vector3(L - th * 2, H * 0.72, W - th * 2);water_mi.mesh = wm
	var wmat: = StandardMaterial3D.new();wmat.albedo_color = Color(0.45, 0.75, 1.0, 0.45);wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.roughness = 0.05;wmat.metallic_specular = 0.9;wmat.cull_mode = BaseMaterial3D.CULL_DISABLED;water_mi.material_override = wmat
	water_mi.position = Vector3(0, th + H * 0.36, 0);tub.add_child(water_mi)
	var wb: = StaticBody3D.new();wb.collision_layer = COL_WATER;wb.collision_mask = 0;wb.set_meta("water", true)
	var wcs: = CollisionShape3D.new(); var wsh: = BoxShape3D.new();wsh.size = wm.size;wcs.shape = wsh;wb.add_child(wcs);wb.position = water_mi.position;tub.add_child(wb)
	add_child(tub);tub.global_position = at
	tub.look_at(at + Vector3(cam.global_basis.x.x, 0, cam.global_basis.x.z), Vector3.UP)
	sfx("splash");msg("Vana s vodou – hoď ji do ní rukou")

func _water_level() -> float:
	return tub.global_position.y + 0.045 + tub_size.y * 0.72

func _in_tub(p: Vector3) -> bool:
	if not tub or not is_instance_valid(tub): return false
	var l: Vector3 = tub.global_transform.affine_inverse() * p
	return absf(l.x) < tub_size.x / 2 and absf(l.z) < tub_size.z / 2 and l.y < tub_size.y * 0.72 + 0.12 and l.y > -0.05

func _process_water(dt: float) -> void :
	water_shock_t -= dt
	var has_tub: bool = tub != null and is_instance_valid(tub)
	for ch in [copper] + clones:
		if not is_instance_valid(ch): continue
		var was: bool = ch.in_water
		var in_tub: bool = has_tub and ch.S.ragdoll and _in_tub(ch.hips_pos())
		var in_flood: bool = flood_level > 0.12 and ch.hips_pos().y < flood_level
		ch.in_water = in_tub or in_flood
		ch.flood = flood_level
		ch.water_level = flood_level if in_flood else (_water_level() if has_tub else 0.0)
		if ch.in_water and not was:
			sfx("splash");spray(ch.hips_pos(), Vector3.UP, 20, "tear", 1.6, 0.014);ch.stats.bathed = true
		if ch.in_water and water_shock_t > 0: ch.shock(dt, 3.0)
	if has_tub and water_shock_t > 0:
		var wl: = _water_level()
		for i in 3:
			var l: = Vector3(randf_range(-0.4, 0.4) * tub_size.x, 0, randf_range(-0.4, 0.4) * tub_size.z)
			var p: Vector3 = tub.global_transform * l;p.y = wl
			spray(p, Vector3.UP, 1, "spark", 1.5, 0.005)
		(water_mi.material_override as StandardMaterial3D).emission_enabled = true
		(water_mi.material_override as StandardMaterial3D).emission = Color(0.5, 0.8, 1.0) * (0.5 + 0.5 * randf())
	elif has_tub: (water_mi.material_override as StandardMaterial3D).emission_enabled = false

func _fire(pos: Vector2, dt: float) -> void :
	var r: = _ray(pos, 0.0, COL_FLOOR | COL_HIT | COL_PIECE | COL_RAG)
	var target: Vector3 = r.position if not r.is_empty() else cam.project_ray_origin(pos) + cam.project_ray_normal(pos) * 1.5

	var src: Vector3 = target + (cam.global_position - target).normalized() * 0.25 + Vector3.DOWN * 0.05
	spray(src, (target - src).normalized(), 3, "fire", 1.6, 0.03)
	fire_snd_t -= dt
	if fire_snd_t <= 0: fire_snd_t = 0.9;sfx("fire", -6)
	if r.is_empty(): return
	var c: Object = r.collider
	if c.has_meta("bone") or c is PhysicalBone3D:
		var w: Node = _who(c)
		var e: float = w.get_meta("fire_exp", 0.0) + dt;w.set_meta("fire_exp", e)
		if e > 0.5: w.ignite();w.set_meta("fire_exp", 0.0)
	elif c.has_meta("piece") and not c.has_meta("barrel"):
		var rb: RigidBody3D = c
		for ch in rb.get_children():
			if ch is MeshInstance3D and ch.material_override is BaseMaterial3D:
				var m: BaseMaterial3D = ch.material_override.duplicate() if not ch.has_meta("burnt") else ch.material_override
				m.albedo_color = m.albedo_color.lerp(Color(0.1, 0.06, 0.04), dt * 0.8);ch.material_override = m;ch.set_meta("burnt", true)
		if randf() < dt * 6.0: spray(r.position, Vector3.UP, 1, "smoke", 0.4, 0.03)
	_check_tasks()

func _shock(pos: Vector2, dt: float) -> void :
	var r: = _ray(pos, 0.0, COL_FLOOR | COL_HIT | COL_PIECE | COL_RAG | COL_WATER)
	if r.is_empty(): return
	zap_t -= dt
	if zap_t <= 0: zap_t = 0.45;sfx("zap", -4, randf_range(0.9, 1.1))

	var src: Vector3 = r.position + (cam.global_position - r.position).normalized() * 0.3 + Vector3.UP * 0.05
	for i in 4:
		var t: = randf()
		spray(src.lerp(r.position, t) + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.03, Vector3.ZERO, 1, "spark", 0.3, 0.006)
	spray(r.position, r.normal, 3, "spark", 2.5, 0.005)
	var c: Object = r.collider
	if c.has_meta("water") or (flood_level > 0.15 and r.position.y < flood_level + 0.05): water_shock_t = 0.2
	elif c.has_meta("bone") or c is PhysicalBone3D:
		var w: Node = _who(c)
		w.shock(dt, 3.0 if w.in_water else 1.0)
		if w.in_water: water_shock_t = 0.2
	_check_tasks()


func _rage_snack(ch: Node, dt: float, forced: = false) -> void :
	var best: Node3D = null; var bd: = 99.0; var is_pud: = false
	for rb in pieces:
		if not is_instance_valid(rb) or rb == held_piece or rb.has_meta("barrel"): continue
		var d: float = rb.global_position.distance_to(ch.global_position)
		if d < bd: bd = d;best = rb
	if best == null:
		for pd in puddles:
			if not is_instance_valid(pd) or pd.has_meta("drunk"): continue
			var d2: float = pd.global_position.distance_to(ch.global_position)
			if d2 < bd: bd = d2;best = pd;is_pud = true
	if best == null:
		ch.chase_on = false
		if forced: ch.set_meta("forced", 0.0);msg("Všechno uklidila pusou…");ch.S.cryT = 6.0
		return
	var bp: Vector3 = best.global_position
	ch.chase_on = true;ch.chase = Vector3(bp.x, 0, bp.z)
	if Vector2(bp.x - ch.global_position.x, bp.z - ch.global_position.z).length() > 0.6: return
	var t0: float = ch.get_meta("bite_t", 0.0) - dt;ch.set_meta("bite_t", t0)
	if t0 > 0: return
	ch.eat_floor_t = 0.9
	if is_pud: ch.thirst = maxf(0.0, ch.thirst - 10.0);ch.need_pee = minf(100.0, ch.need_pee + 4.0)
	else: ch.hunger = maxf(0.0, ch.hunger - 9.0)
	ch.set_meta("bite_t", 0.7)
	if not is_pud and not forced: ch.rage_t = max(ch.rage_t, 1.5)
	if forced: ch.S.cryT = 4.0;copper.stats.ate_gross = true
	ch.kick(ch.BN.head, 7.0);ch.kick(ch.BN.spine, 3.0);ch.talking = 0.3
	if is_pud:
		var pd: Decal = best
		sfx("squish", -6, 1.4);sfx("nom", -4, 0.6)
		pd.size *= 0.6
		if pd.size.x < 0.06: pd.set_meta("drunk", true);puddles.erase(pd);pd.queue_free()
		if pd.get_meta("kind", "blood") == "pee":
			ch.set_meta("ate_poop", true);copper.stats.ate_gross = true; if randf() < 0.3: msg("Chlemtá čůránky z podlahy…")
		elif pd.get_meta("kind", "blood") == "vomit":
			ch.set_meta("ate_poop", true); if randf() < 0.3: msg("Chlemtá zvratky z podlahy…")
		else:
			ch.set_meta("drank", true);copper.stats.drank_blood = true
			if randf() < 0.2: msg("Chlemtá krev z podlahy…")
		return
	var rb2: RigidBody3D = best
	var nm0: String = rb2.get_meta("name", "")
	rb2.set_meta("target", ch.mouth_world() + ch.global_basis.z * 0.04)
	sfx("nom", 0, randf_range(0.7, 0.9));sfx("squish", -8, 0.7)
	spray(ch.mouth_world(), Vector3.UP, 4, "chunk" if nm0 == "hovínko" else "blood", 0.8, 0.008 if nm0 == "hovínko" else 0.01)
	for c in rb2.get_children():
		if c is Node3D and not c is CollisionShape3D and not c is Label3D: (c as Node3D).scale *= 0.7
	var nm: String = rb2.get_meta("name", "")
	var n: int = rb2.get_meta("bites", 0) + 1;rb2.set_meta("bites", n)
	if n >= 3:
		if nm == "hovínko" and not forced: ch.set_meta("ate_poop", true);copper.stats.rage_poop = true;msg("Zuřivá Copper sežrala hovínko!")
		elif nm == "hovínko": msg("Snědla hovínko ze země…")
		else: ch.set_meta("ate_parts", true)
		pieces.erase(rb2);_vanish(rb2)
		if forced:
			if randf() < 0.5: ch._speak("Fuj… to je hnusný…", "idle", "c_fuj") if randf() < 0.5 else ch._speak("Fuj! Bleee…", "idle")
			if randf() < 0.1: ch.vomit()
			return
		if randf() < 0.3: ch._speak("Mňam!", "idle", "n_yum")


const SAVE: = "user://copper_save.cfg"
static var gfx: = 1
func _load_save() -> void :
	var cf: = ConfigFile.new()
	if cf.load(SAVE) == OK:
		done = cf.get_value("p", "done", {});gfx = cf.get_value("p", "gfx", 1);room = cf.get_value("p", "room", room)
		if room != 0 and room != 2: room = 0
		male_on = cf.get_value("p", "male_on", true)
	_apply_gfx()
func _save() -> void :
	var cf: = ConfigFile.new();cf.set_value("p", "done", done);cf.set_value("p", "gfx", gfx);cf.set_value("p", "room", room)
	cf.set_value("p", "male_on", male_on);cf.save(SAVE)
const GFX_NAMES: = ["Nízká", "Střední", "Vysoká"]
var auto_q: = 0; var _aq_t: = -5.0; var _aq_n: = 0
func _apply_gfx() -> void :
	var vp: = get_viewport();auto_q = 0;_aq_t = -3.0;_aq_n = 0;_gfx_level()
	vp.msaa_3d = Viewport.MSAA_2X if gfx == 2 else Viewport.MSAA_DISABLED
	Engine.max_fps = 30 if gfx == 0 else 60
func _gfx_level() -> void :
	get_viewport().scaling_3d_scale = maxf(0.45, [0.6, 0.8, 1.0][gfx] * [1.0, 0.82, 0.68, 0.58][auto_q])
	for n in get_children():
		if n is DirectionalLight3D: (n as DirectionalLight3D).shadow_enabled = gfx > 0 and auto_q < 2
func _auto_quality(dt: float) -> void :
	if auto_q >= 3 or kitchen or Engine.time_scale < 0.99 or DisplayServer.get_name() == "headless" or OS.has_feature("movie"): return
	_aq_t += dt; if _aq_t > 0.0: _aq_n += 1
	if _aq_t < 2.0: return
	var fps_now: = _aq_n / _aq_t;_aq_t = 0.0;_aq_n = 0
	if fps_now < (25.0 if gfx == 0 else 48.0): auto_q += 1;_aq_t = -1.0;_gfx_level()


func _prewarm() -> void :
	var p: = copper.global_position + Vector3(0, 0.5, 0.3)
	for k in PCOL: if mm.has(k): spray(p, Vector3.ZERO, 1, k, 0.0, 0.0004)
	var h: = Node3D.new();add_child(h);h.global_position = p;h.scale = Vector3.ONE * 0.0005
	var a: = [];a.resize(Mesh.ARRAY_MAX);a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP]);a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK]);a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
	var am: = ArrayMesh.new();am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a);a[Mesh.ARRAY_TEX_UV2] = a[Mesh.ARRAY_TEX_UV]
	var am2: = ArrayMesh.new();am2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	for q in [[am, copper.mat], [am2, copper._cut_smat()], [_lumpy_mesh(), _flesh()], [_lumpy_mesh(), _meat_mat(0)], [_lumpy_mesh(), _bone_mat()], [am, _meat_mat(1)]]:
		var mi: = MeshInstance3D.new();mi.mesh = q[0];mi.material_override = q[1];h.add_child(mi)
	get_tree().create_timer(0.6).timeout.connect(h.queue_free)


var slowmo_busy: = false
func slowmo(dur: = 1.4, scale: = 0.25) -> void :
	if slowmo_busy: return
	slowmo_busy = true;Engine.time_scale = scale
	var vg: = ColorRect.new();vg.color = Color(0, 0, 0, 0.0);vg.set_anchors_preset(Control.PRESET_FULL_RECT);vg.mouse_filter = Control.MOUSE_FILTER_IGNORE;ui.add_child(vg)
	vg.color.a = 0.22
	get_tree().create_timer(dur, true, false, true).timeout.connect( func(): Engine.time_scale = 1.0;slowmo_busy = false;vg.queue_free())


func _photo_dir() -> String:
	var d: = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if d != "":
		d += "/Copper"
		if DirAccess.make_dir_recursive_absolute(d) == OK or DirAccess.dir_exists_absolute(d): return d
	DirAccess.make_dir_recursive_absolute("user://photos");return "user://photos"
func take_photo() -> void :
	ui.visible = false
	await RenderingServer.frame_post_draw
	var img: = get_viewport().get_texture().get_image()
	ui.visible = true
	var name: = "copper_%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
	var path: = _photo_dir() + "/" + name
	var err: = img.save_png(path)
	if err != OK: DirAccess.make_dir_recursive_absolute("user://photos");path = "user://photos/" + name;img.save_png(path)
	DirAccess.make_dir_recursive_absolute("user://photos")
	if not path.begins_with("user://"): img.save_png("user://photos/" + name)
	sfx("squeak", -6, 2.0);_flash();msg("📸 Fotka uložena")
	copper.stats.photo = true;_check_tasks()
func open_gallery() -> void :
	var g: = Control.new();ui.add_child(g);g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);ui_blocks.append(g)
	var bg: = ColorRect.new();bg.color = C_CREAM;g.add_child(bg);g.theme = (ui.get_child(0) as Control).theme;bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sc: = ScrollContainer.new();g.add_child(sc);sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);sc.offset_top = 130;sc.offset_left = 20;sc.offset_right = -20;sc.offset_bottom = -20
	var gr: = GridContainer.new();gr.columns = 2;gr.add_theme_constant_override("h_separation", 12);gr.add_theme_constant_override("v_separation", 12);sc.add_child(gr)
	var t: = Label.new();t.text = "Galerie fotek";t.add_theme_font_override("font", ui_font(800));t.add_theme_font_size_override("font_size", 44);t.position = Vector2(30, 28);g.add_child(t)
	var x: = _icon_btn("close", "", Vector2(84, 84));g.add_child(x);x.set_anchors_preset(Control.PRESET_TOP_RIGHT);x.position = Vector2(get_viewport().get_visible_rect().size.x - 120, 16)
	x.pressed.connect( func(): ui_blocks.erase(g);g.queue_free())
	var files: Array = []
	var da: = DirAccess.open("user://photos")
	if da:
		for f in da.get_files(): if f.ends_with(".png"): files.append(f)
	files.sort();files.reverse()
	if files.is_empty():
		var e: = Label.new();e.text = "Zatím žádné fotky.\nVyfoť Coppera tlačítkem s foťákem.";e.add_theme_font_size_override("font_size", 30);gr.add_child(e)
	var w: float = (get_viewport().get_visible_rect().size.x - 60) / 2.0
	for f in files.slice(0, 40):
		var img: = Image.load_from_file("user://photos/" + f)
		if img == null: continue
		img.resize(int(w), int(w * img.get_height() / img.get_width()))
		var tr: = TextureRect.new();tr.texture = ImageTexture.create_from_image(img);gr.add_child(tr)


const MALE: = {grab = [0], fist = [1, 2], hammer = [3], knife = [4, 5], axe = [4, 5], grinder = [5, 4], pistol = [6, 7], shotgun = [6, 7], akm = [6, 7], rocket = [8], dynamite = [8], acid = [9], radiation = [9], pump = [10], injection = [11], food = [12, 13], mincer = [14], clone = [15], blood = [16], fire = [17], shock = [18], bath = [19], flood = [19], medkit = [20], pee = [21, 22, 25], poop = [23, 24, 25], scissors = [26], saw = [27], cage = [28], rope = [29], freezer = [30], press = [31], roller = [31], microwave = [32], dog = [33], guillotine = [34, 37], stretch = [35, 37], torn = [36], clipper = [26], surgery = [38], scalpel = [39, 42], organ = [41, 40]}
var male_cd: = 0
var male_on: = true

func male_line(prefix: String, idx: Array) -> void :
	var now: = Time.get_ticks_msec()
	if now < male_cd or not male_on: return
	male_cd = now + 5000
	var clip: = "%s%d" % [prefix, idx[randi() % idx.size()]]
	var wait: float = 0.4
	if copper: wait = maxf(0.4, copper.talk_until - now / 1000.0 + 0.3)
	var txt: String = {"mh0": "„Pojď. Půjdeš se mnou.“", "mh1": "„Nevzpírej se mi.“", "mh2": "„Tohle je za to zlobení.“", "mh3": "„Hodnej kluk.“", "mh4": "„Copak? Nelíbí se ti, co máš uvnitř?“"}.get(clip, "")
	get_tree().create_timer(wait).timeout.connect( func(): _male_play(clip);msg(txt))
var ui_hidden: = false
var side_box: Control
func male(k: String, force: = false) -> void :
	if not male_on or not MALE.has(k): return
	var now: = Time.get_ticks_msec()
	if not force and (now < male_cd or (slap_voice and is_instance_valid(slap_voice) and slap_voice.playing)): return
	male_cd = now + 3500
	var arr: Array = MALE[k]
	_male_play("m%d" % arr[randi() % arr.size()])
func _male_play(clip: String) -> void :
	if not male_on: return
	if slap_voice and is_instance_valid(slap_voice): slap_voice.stop();slap_voice.queue_free()
	slap_voice = AudioStreamPlayer.new();slap_voice.stream = load("res://assets/voice/%s.ogg" % clip);slap_voice.volume_db = 3
	add_child(slap_voice);slap_voice.play()
	if copper and cam: noise(cam.global_position, 1.0)


var slap_voice: AudioStreamPlayer

var _kick_cd: = 0.0
func _boot() -> Node3D:
	var n: = Node3D.new(); var RM: = preload("res://scripts/remaster.gd")
	var lea: = RM.mat(Color("7a4526"), 0.55); var sole: = RM.mat(Color("2c211c"), 0.9); var jean: = RM.mat(Color("35507e"), 0.95); var lace: = RM.mat(Color("f2d9a8"), 0.8)
	RM.box(n, Vector3(0.115, 0.03, 0.29), Vector3(0, -0.045, 0.125), sole);RM.box(n, Vector3(0.12, 0.05, 0.08), Vector3(0, -0.055, 0.235), sole)
	RM.sph(n, 0.062, Vector3(0, 0.0, 0.055), lea, Vector3(0.95, 0.85, 1.15));RM.box(n, Vector3(0.105, 0.075, 0.17), Vector3(0, 0.0, 0.15), lea)
	RM.cyl(n, 0.056, 0.16, Vector3(0, 0.055, 0.25), lea, Vector3(1.0, 0, 0));RM.cyl(n, 0.06, 0.8, Vector3(0, 0.12, 0.68), jean, Vector3(1.45, 0, 0), 0.09)
	for i in 3: RM.box(n, Vector3(0.09, 0.008, 0.014), Vector3(0, 0.045 + i * 0.022, 0.125 + i * 0.022), lace, Vector3(0.6, 0, 0))
	return n
func _kick(pos: Vector2) -> void :
	var now: = Time.get_ticks_msec() / 1000.0
	if now < _kick_cd: return
	var r: = _ray(pos, 0.0, COL_HIT | COL_RAG | COL_PIECE)
	if r.is_empty(): return
	_kick_cd = now + 0.4
	var d: Vector3 = Vector3(r.dir.x, r.dir.y * 0.3, r.dir.z).normalized(); var p: Vector3 = r.position
	var bt: = _boot();add_child(bt); var side: = d.cross(Vector3.UP).normalized()
	bt.look_at_from_position(p - d * 0.8 + side * 0.4 - Vector3.UP * 0.4, p);bt.scale = Vector3.ONE * 0.85
	var tw: = create_tween();tw.tween_property(bt, "global_position", p - d * 0.01, 0.13).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback( func():
		sfx("punch", 3, 0.75);sfx("thud", -2, 0.9)
		var c = r.collider
		if not is_instance_valid(c): return
		if c.has_meta("clone"): _hit_clone(c, p, r.dir, 1.0)
		elif c.has_meta("piece") and c is RigidBody3D: c.apply_central_impulse((d + Vector3.UP * 0.5) * 2.2 * c.mass)
		elif c.has_meta("bone") or c is PhysicalBone3D:
			var ch: Node = _who(c)
			ch.kicked(c.get_meta("bone") if c.has_meta("bone") else (c as PhysicalBone3D).get_bone_id(), p, r.normal, d)
		_check_tasks())
	tw.tween_interval(0.08);tw.tween_property(bt, "global_position", p - d * 1.0 + side * 0.5 - Vector3.UP * 0.6, 0.2);tw.tween_callback(bt.queue_free)


func spill_mash(at: Vector3, dir: Vector3, solid: = true) -> void :
	spray(at, dir, 3, "chunk", 0.8, 0.014);spray(at, dir, 2, "vomit", 0.7, 0.014)
	if not solid: return
	var rb: = RigidBody3D.new();rb.collision_layer = COL_PIECE;rb.collision_mask = COL_FLOOR | COL_PIECE
	rb.set_meta("piece", true);rb.set_meta("name", "rozmělněné jídlo");rb.set_meta("hp", 1.0);rb.set_meta("gib", true);rb.mass = 0.15;rb.angular_damp = 6.0;rb.linear_damp = 1.0
	var cols: = [Color("b98a4a"), Color("a8794a"), Color("d8b070"), Color("c4574a"), Color("8fa04a")]
	for i in 5:
		var s: = MeshInstance3D.new();s.mesh = _mash_mesh(); var k: = randf_range(0.011, 0.021);s.scale = Vector3(k, k * 0.8, k)
		s.position = Vector3(randf_range(-0.018, 0.018), randf_range(-0.004, 0.01), randf_range(-0.018, 0.018));s.rotation.y = randf() * TAU
		var m: = StandardMaterial3D.new();m.albedo_color = cols[0 if i < 2 else randi() % cols.size()];m.roughness = 0.3;s.material_override = m;rb.add_child(s)
	var cs: = CollisionShape3D.new(); var sh: = SphereShape3D.new();sh.radius = 0.018;cs.shape = sh;rb.add_child(cs)
	add_child(rb);rb.global_position = at;rb.linear_velocity = dir * randf_range(0.4, 1.0) + Vector3(randf() - 0.5, 0, randf() - 0.5) * 0.4
	pieces.append(rb)
	if pieces.size() > 60: var old = pieces.pop_front(); if is_instance_valid(old): old.queue_free()
var _mash_m: Mesh
func _mash_mesh() -> Mesh:
	if _mash_m == null: _mash_m = _lumpy_mesh()
	return _mash_m

func _slap(pos: Vector2) -> void :
	var r: = _ray(pos, 0.0, COL_HIT | COL_RAG)
	if r.is_empty() or not (r.collider.has_meta("bone") or r.collider is PhysicalBone3D): return
	var ch: Node = _who(r.collider)
	if ch == null or ch.S.dead: return
	var b = r.collider.get_meta("bone") if r.collider.has_meta("bone") else ch.BN.head
	var old: = tool;tool = "fist"
	ch.hit(b, r.position, r.normal, r.dir, "fist", 0.3)
	tool = old
	ch.kick(ch.BN.head, 6.0)
	sfx("punch", 2, 1.8);_flash()
	var again: bool = ch.get_meta("forced", 0.0) > 0
	var mess: = 0
	for rb in pieces:
		if is_instance_valid(rb) and rb != held_piece and not rb.has_meta("barrel"): mess += 1
	for pd in puddles:
		if is_instance_valid(pd) and not pd.has_meta("drunk"): mess += 1
	var clip: = ("slap%d" % (5 if randf() < 0.5 else 4)) if again else ("slap%d" % randi_range(0, 3))
	_male_play(clip);male_cd = Time.get_ticks_msec() + 3500
	ch.S.cryT = 6.0
	var reply: Array = [["Au! Proč mě biješ?!", "c_slap0"], ["Promiň, promiň! Já to sním…", "c_slap1"], ["Prosím, už ne… udělám to…", "c_slap2"]][randi() % 3]
	get_tree().create_timer(slap_voice.stream.get_length() + 0.2).timeout.connect( func(): if is_instance_valid(ch) and not ch.S.dead: ch._speak(reply[0], "pain", reply[1]))
	if mess == 0: msg("Na zemi nic není – nejdřív ať něco udělá");return
	ch.set_meta("forced", 25.0);copper.stats.slap_forced = true
	msg("Brečí a jde to sníst ze země…")
	_check_tasks()


func _spawn_blood_glass() -> void :
	var rb: = RigidBody3D.new();rb.collision_layer = COL_PIECE;rb.collision_mask = COL_FLOOR | COL_PIECE
	rb.set_meta("piece", true);rb.set_meta("name", "krev");rb.set_meta("hp", 999.0);rb.mass = 0.3;rb.angular_damp = 4.0
	var gm: = StandardMaterial3D.new();gm.albedo_color = Color(0.85, 0.92, 1.0, 0.35);gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA;gm.roughness = 0.05
	var g: = MeshInstance3D.new(); var cm: = CylinderMesh.new();cm.top_radius = 0.045;cm.bottom_radius = 0.035;cm.height = 0.12;g.mesh = cm;g.material_override = gm;g.position.y = 0.06;rb.add_child(g)
	var bm: = StandardMaterial3D.new();bm.albedo_color = Color("8a0010");bm.roughness = 0.2
	var b: = MeshInstance3D.new(); var bc: = CylinderMesh.new();bc.top_radius = 0.04;bc.bottom_radius = 0.034;bc.height = 0.09;b.mesh = bc;b.material_override = bm;b.position.y = 0.05;rb.add_child(b)
	var cs: = CollisionShape3D.new(); var cy: = CylinderShape3D.new();cy.radius = 0.045;cy.height = 0.12;cs.shape = cy;cs.position.y = 0.06;rb.add_child(cs)
	add_child(rb);rb.global_position = table_pos + Vector3(randf_range(-0.08, 0.08), 0.36, randf_range(-0.08, 0.08))
	pieces.append(rb)
	sfx("splash", -10, 1.6);msg("Sklenička krve na stolku – přines ji Copperovi k puse")


var flood_level: = 0.0
var flooding: = 0
var flood_mi: MeshInstance3D
var flood_snd: AudioStreamPlayer
var under_tint: ColorRect
const ROOM_H: = 2.4
func _toggle_flood() -> void :
	flooding = -1 if flooding == 1 or flood_level >= ROOM_H - 0.05 else 1
	msg("Pouštím vodu… pokoj se plní" if flooding == 1 else "Vypouštím vodu")
	sfx("splash")
	if not flood_mi:
		flood_mi = MeshInstance3D.new(); var bm: = BoxMesh.new();bm.size = Vector3(6.38, 1, 6.38);flood_mi.mesh = bm
		var wm: = StandardMaterial3D.new();wm.albedo_color = Color(0.3, 0.6, 0.95, 0.38);wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wm.roughness = 0.05;wm.metallic_specular = 0.9;wm.cull_mode = BaseMaterial3D.CULL_DISABLED;flood_mi.material_override = wm
		flood_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(flood_mi)
		under_tint = ColorRect.new();under_tint.color = Color(0.1, 0.35, 0.7, 0.35);under_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE;under_tint.visible = false
		ui.add_child(under_tint);under_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);ui.move_child(under_tint, 0)
		flood_snd = AudioStreamPlayer.new(); var st: AudioStreamWAV = load("res://assets/sfx/fire.wav")
		flood_snd.stream = st;flood_snd.pitch_scale = 0.45;flood_snd.volume_db = -8;add_child(flood_snd)

func _process_flood(dt: float) -> void :
	if not flood_mi: return
	if flooding != 0:
		flood_level = clamp(flood_level + flooding * dt * 0.065, 0.0, ROOM_H)
		if (flooding == 1 and flood_level >= ROOM_H) or (flooding == -1 and flood_level <= 0.0): flooding = 0
		if flooding != 0 and not flood_snd.playing: flood_snd.play()
		if flooding == 1 and randf() < dt * 8.0: spray(Vector3(-3.0, 2.2, randf_range(-1, 1)), Vector3(1, -0.5, 0), 3, "tear", 2.0, 0.02)
	elif flood_snd.playing: flood_snd.stop()
	if flood_level >= ROOM_H - 0.05: copper.stats.flooded = true
	flood_mi.visible = flood_level > 0.005
	flood_mi.scale.y = max(flood_level, 0.001);flood_mi.position.y = flood_level / 2
	under_tint.visible = cam.global_position.y < flood_level

func _spawn_scoop(at: Vector3, kind: String) -> RigidBody3D:
	var rb: = RigidBody3D.new();rb.collision_layer = COL_PIECE;rb.collision_mask = COL_FLOOR | COL_PIECE
	rb.set_meta("piece", true);rb.set_meta("name", "zvratky" if kind == "vomit" else "krev");rb.set_meta("hp", 999.0);rb.mass = 0.2;rb.angular_damp = 5.0
	var wm: = StandardMaterial3D.new();wm.albedo_color = Color("f2f2f2");wm.roughness = 0.3
	var b: = MeshInstance3D.new(); var cm: = CylinderMesh.new();cm.top_radius = 0.06;cm.bottom_radius = 0.035;cm.height = 0.04;b.mesh = cm;b.material_override = wm;b.position.y = 0.02;rb.add_child(b)
	var fm: = StandardMaterial3D.new();fm.albedo_color = Color("b5b040") if kind == "vomit" else Color("8a0010");fm.roughness = 0.2
	var f: = MeshInstance3D.new(); var fc: = CylinderMesh.new();fc.top_radius = 0.055;fc.bottom_radius = 0.055;fc.height = 0.005;f.mesh = fc;f.material_override = fm;f.position.y = 0.038;rb.add_child(f)
	var cs: = CollisionShape3D.new(); var cy: = CylinderShape3D.new();cy.radius = 0.06;cy.height = 0.04;cs.shape = cy;cs.position.y = 0.02;rb.add_child(cs)
	add_child(rb);rb.global_position = at + Vector3.UP * 0.05
	pieces.append(rb)
	return rb
