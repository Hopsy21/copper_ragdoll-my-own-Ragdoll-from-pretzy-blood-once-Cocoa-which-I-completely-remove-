extends Control
# Kuchyně: suroviny z koše -> krájení / vaření / smažení / pečení / gril / mixér -> hotové jídlo -> servírovat na talíř ve hře

var main: Node
static var basket: Array = []    # [{n: "tlapka", st: "raw"/"cut"}]
static var dishes: Array = []    # [{n: "Polévka", ingr: [...], icon: "pot", col: Color}]
var sel := {}                    # index suroviny -> true
var grid: GridContainer
var dish_row: HBoxContainer
var busy := false
var prog: ProgressBar
var status: Label
var anim_icon: TextureRect

const ICON := {"tlapka": "i_paw", "ručička": "i_hand", "prstíky": "i_paw", "nožka": "i_leg", "ouško": "i_ear", "ocásek": "i_tail",
	"střevo": "i_gut", "guts": "i_gut", "srdíčko": "i_heart", "plíce": "i_lungs", "játra": "i_organ", "ledvinka": "i_organ",
	"žaludek": "i_organ", "kaše": "i_mash", "kopie": "i_mash", "hovínko": "i_poop", "oko": "i_eye"}
# stanice: klíč, název, ikona, jídlo, barva jídla, čas
const ST := [["board", "Krájení", "board", "", Color("d66"), 0.9],
	["pot", "Vaření", "pot", "Polévka", Color("c8663a"), 1.8],
	["pan", "Smažení", "pan", "Smažené", Color("d9a441"), 1.5],
	["oven", "Pečení", "oven", "Koláč", Color("b8743a"), 2.0],
	["grill", "Gril", "grill", "Špíz", Color("8a3b22"), 1.5],
	["blender", "Mixér", "blender", "Smoothie", Color("e0607a"), 1.2]]

static func icon_of(n: String) -> String: return ICON.get(n, "i_meat")

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT); position = Vector2.ZERO; size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := TextureRect.new(); bg.texture = load("res://assets/tex/kitchen_tiles.png"); bg.stretch_mode = TextureRect.STRETCH_TILE
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; add_child(bg); bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var counter := TextureRect.new(); counter.texture = load("res://assets/tex/wood.png"); counter.stretch_mode = TextureRect.STRETCH_TILE
	counter.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; add_child(counter); counter.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE); counter.offset_top = -560
	var mc := MarginContainer.new()
	for s in ["left", "right"]: mc.add_theme_constant_override("margin_" + s, 22)
	mc.add_theme_constant_override("margin_top", 26); mc.add_theme_constant_override("margin_bottom", 26); add_child(mc); mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 14); mc.add_child(v)
	# hlavička
	var hd := HBoxContainer.new(); v.add_child(hd)
	var hi := TextureRect.new(); hi.texture = load("res://assets/ui/kitchen.png"); hi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; hi.custom_minimum_size = Vector2(64, 64); hd.add_child(hi)
	var t := Label.new(); t.text = "  Kuchyně u Coppera"; t.add_theme_font_size_override("font_size", 40); t.add_theme_color_override("font_color", Color("8a662f")); t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hd.add_child(t)
	var cl: Button = main._icon_btn("close", "", Vector2(84, 84)); cl.pressed.connect(close); hd.add_child(cl)
	# koš
	v.add_child(_title("basket", "Koš se surovinami  (ťukni = vybrat)"))
	var sc := ScrollContainer.new(); sc.custom_minimum_size.y = 330; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var pc := PanelContainer.new(); pc.add_theme_stylebox_override("panel", main._sb(Color(1, 1, 1, 0.75), 26, Color(1, 1, 1), 2, 8)); v.add_child(pc); pc.add_child(sc)
	grid = GridContainer.new(); grid.columns = 5; grid.add_theme_constant_override("h_separation", 10); grid.add_theme_constant_override("v_separation", 10); sc.add_child(grid)
	# stanice
	v.add_child(_title("pot", "Linka  (vyber suroviny a ťukni na stanici)"))
	var sg := GridContainer.new(); sg.columns = 3; sg.add_theme_constant_override("h_separation", 12); sg.add_theme_constant_override("v_separation", 12); v.add_child(sg)
	for s in ST:
		var b: Button = main._icon_btn(s[2], s[1], Vector2(212, 150)); b.add_theme_font_size_override("font_size", 22); b.add_theme_constant_override("icon_max_width", 76)
		var sb: StyleBoxFlat = main._sb(Color("fff8ee"), 26, Color("e8cfae"), 3, 10); b.add_theme_stylebox_override("normal", sb); b.add_theme_stylebox_override("hover", sb)
		b.pressed.connect(_station.bind(s)); sg.add_child(b)
	# průběh
	var ph := HBoxContainer.new(); ph.add_theme_constant_override("separation", 10); v.add_child(ph)
	anim_icon = TextureRect.new(); anim_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; anim_icon.custom_minimum_size = Vector2(56, 56); anim_icon.pivot_offset = Vector2(28, 28); ph.add_child(anim_icon)
	var pv := VBoxContainer.new(); pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ph.add_child(pv)
	status = Label.new(); status.text = "Hoď kusy Coppera do koše vedle něj…"; status.add_theme_font_size_override("font_size", 22); status.add_theme_color_override("font_color", Color.WHITE)
	status.add_theme_color_override("font_outline_color", Color("5a2a1a")); status.add_theme_constant_override("outline_size", 8); pv.add_child(status)
	prog = ProgressBar.new(); prog.show_percentage = false; prog.custom_minimum_size.y = 20; prog.max_value = 1.0
	prog.add_theme_stylebox_override("background", main._sb(Color(0, 0, 0, 0.25), 10, Color(0, 0, 0, 0), 0, 0))
	prog.add_theme_stylebox_override("fill", main._sb(Color("ff8c42"), 10, Color(0, 0, 0, 0), 0, 0)); pv.add_child(prog)
	# hotová jídla
	v.add_child(_title("plate", "Hotová jídla  (ťukni = naservírovat na talíř)", true))
	var ds := ScrollContainer.new(); ds.custom_minimum_size.y = 190; ds.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; v.add_child(ds)
	dish_row = HBoxContainer.new(); dish_row.add_theme_constant_override("separation", 12); ds.add_child(dish_row)
	var tr: Button = main._icon_btn("trash", "Vyhodit vybrané", Vector2(0, 74)); tr.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER; tr.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tr.add_theme_constant_override("icon_max_width", 44); tr.pressed.connect(_trash); v.add_child(tr)
	refresh()

func _title(ic: String, txt: String, light := false) -> HBoxContainer:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8)
	var i := TextureRect.new(); i.texture = load("res://assets/ui/%s.png" % ic); i.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; i.custom_minimum_size = Vector2(40, 40); h.add_child(i)
	var l := Label.new(); l.text = txt; l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", Color.WHITE if light else Color("6b3a2a"))
	if light: l.add_theme_color_override("font_outline_color", Color("5a2a1a")); l.add_theme_constant_override("outline_size", 8)
	h.add_child(l); return h

func refresh() -> void:
	for c in grid.get_children(): c.queue_free()
	for c in dish_row.get_children(): c.queue_free()
	for i in basket.size():
		var it: Dictionary = basket[i]
		var b: Button = main._icon_btn(icon_of(it.n), ("nakrájen. " if it.st == "cut" else "") + it.n, Vector2(124, 118))
		b.add_theme_font_size_override("font_size", 16); b.add_theme_constant_override("icon_max_width", 58); b.toggle_mode = true; b.button_pressed = sel.has(i)
		b.toggled.connect(_toggle.bind(i))
		grid.add_child(b)
	if basket.is_empty():
		var l := Label.new(); l.text = "Koš je prázdný. Uřízni mu něco a hoď to rukou do koše."; l.add_theme_font_size_override("font_size", 20); grid.add_child(l)
	for i in dishes.size():
		var d: Dictionary = dishes[i]
		var b: Button = main._icon_btn(d.icon, d.n, Vector2(170, 170)); b.add_theme_font_size_override("font_size", 15); b.add_theme_constant_override("icon_max_width", 80)
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var sb: StyleBoxFlat = main._sb(Color("fffdf6"), 85, Color("d9d2c3"), 5, 10); b.add_theme_stylebox_override("normal", sb); b.add_theme_stylebox_override("hover", sb)
		b.pressed.connect(_serve.bind(i)); dish_row.add_child(b)

func _toggle(on: bool, i: int) -> void:
	if on: sel[i] = true
	else: sel.erase(i)

func _station(s: Array) -> void:
	if busy: return
	if sel.is_empty(): status.text = "Nejdřív vyber suroviny z koše"; return
	var idx: Array = sel.keys(); idx.sort()
	var items: Array = []
	for i in idx: items.append(basket[i])
	busy = true; anim_icon.texture = load("res://assets/ui/%s.png" % s[2]); status.text = s[1] + "…"
	var snd: String = {"board": "slash", "pot": "sizzle", "pan": "sizzle", "oven": "sizzle", "grill": "sizzle", "blender": "grinder"}[s[0]]
	var tw := create_tween(); prog.value = 0
	tw.tween_property(prog, "value", 1.0, s[5])
	var n := int(s[5] / 0.3)
	var tw2 := create_tween().set_loops(n)
	tw2.tween_callback(func(): main.sfx(snd, -6, randf_range(0.9, 1.2)) if s[0] != "blender" else main.sfx("grind_flesh", -6, 1.3))
	tw2.tween_property(anim_icon, "rotation", 0.35, 0.15); tw2.tween_property(anim_icon, "rotation", -0.35, 0.15)
	await tw.finished
	tw2.kill(); anim_icon.rotation = 0
	idx.reverse()
	for i in idx: basket.remove_at(i)
	sel.clear()
	var names: Array = []
	for it in items:
		if not names.has(it.n): names.append(it.n)
	if s[0] == "board":
		for it in items:
			for k in 2: basket.append({n = it.n, st = "cut"})
		status.text = "Nakrájeno: " + ", ".join(names)
	else:
		var dn: String = s[3] + " z: " + ", ".join(names)
		if s[0] == "pot" and names.has("střevo"): dn = "Střevní polévka"
		if s[0] == "oven" and (names.has("kaše") or names.has("kopie")): dn = "Masový koláč z Coppera"
		if s[0] == "blender" and names.has("srdíčko"): dn = "Srdíčkový koktejl"
		if s[0] == "pan" and names.has("oko"): dn = "Volské oko (opravdové)"
		if s[0] == "grill" and names.has("ocásek"): dn = "Ocáskový špíz"
		dishes.append({n = dn, ingr = names, icon = s[2], col = s[4], cut = items.any(func(x): return x.st == "cut")})
		status.text = "Hotovo: " + dn
		main.copper.stats.cooked = true
	busy = false
	refresh()

func _trash() -> void:
	var idx: Array = sel.keys(); idx.sort(); idx.reverse()
	for i in idx: basket.remove_at(i)
	sel.clear(); refresh()

func _serve(i: int) -> void:
	var d: Dictionary = dishes[i]; dishes.remove_at(i)
	main.serve_dish(d)
	close()

func close() -> void:
	main.kitchen = null
	queue_free()
