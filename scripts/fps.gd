extends Node
# Režim z pohledu hráče (first person): chůze po mapě, pěst, braní věcí. Copper se může bránit.

var main: Node
var active := false
var player: CharacterBody3D
var yaw := 0.0
var pitch := -0.15
var hp := 100.0
var dead_t := 0.0
var hud: Control
var hp_bar: ProgressBar
var red: ColorRect
var dead_lbl: Label
var fist_img: TextureRect
var grab_btn: Button
var feed_btn: Button
var feeding := false
var thrown: Array = []
var joy_base: Panel
var joy_knob: Panel
var joy_id := -1
var joy_vec := Vector2.ZERO
var look_id := -1
var punch_t := 0.0
var attack_cd := 0.0
var anger := 0.0
var held: RigidBody3D
var held_char := false
const EYE := 0.95
const SPAWN := Vector3(0, 0, 1.7)

func enter() -> void:
	if active: return
	active = true
	main._release_grab()
	player = CharacterBody3D.new(); player.collision_layer = 0; player.collision_mask = main.COL_FLOOR
	var cs := CollisionShape3D.new(); var cap := CapsuleShape3D.new(); cap.radius = 0.2; cap.height = 1.0; cs.shape = cap; cs.position.y = 0.5; player.add_child(cs)
	main.add_child(player)
	_spawn()
	(main.ui.get_child(0) as Control).visible = false
	_build_hud()
	main.copper.walk_on = true
	main.msg("")

func exit() -> void:
	if not active: return
	active = false
	_drop()
	main.copper.chase_on = false
	player.queue_free(); hud.queue_free()
	main.ui_blocks.erase(hud)
	(main.ui.get_child(0) as Control).visible = true
	main.cam.fov = 55

func _spawn() -> void:
	player.global_position = SPAWN
	var to: Vector3 = main.copper.global_position - SPAWN
	yaw = atan2(-to.x, -to.z); pitch = -0.25
	hp = 100.0; dead_t = 0.0

func _build_hud() -> void:
	hud = Control.new(); hud.theme = (main.ui.get_child(0) as Control).theme
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.ui.add_child(hud); hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	red = ColorRect.new(); red.color = Color(0.8, 0, 0, 0); red.mouse_filter = Control.MOUSE_FILTER_IGNORE; hud.add_child(red); red.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# zaměřovač
	var ch := Label.new(); ch.text = "+"; ch.add_theme_font_size_override("font_size", 46); ch.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	ch.add_theme_color_override("font_outline_color", Color.BLACK); ch.add_theme_constant_override("outline_size", 6)
	hud.add_child(ch); ch.set_anchors_and_offsets_preset(Control.PRESET_CENTER); ch.position -= Vector2(14, 30)
	# pěst ve výhledu
	fist_img = TextureRect.new(); fist_img.texture = load("res://assets/ui/fist.png"); fist_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fist_img.custom_minimum_size = Vector2(240, 240); fist_img.size = Vector2(240, 240); fist_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fist_img.flip_h = true; fist_img.position = Vector2(300, 790); hud.add_child(fist_img)
	# životy
	var hp_box := PanelContainer.new(); hp_box.add_theme_stylebox_override("panel", main._sb(Color(1, 1, 1, 0.7), 22, Color(1, 1, 1), 2, 8))
	hp_box.position = Vector2(16, 16); hud.add_child(hp_box)
	var hb := HBoxContainer.new(); hp_box.add_child(hb)
	var hl := Label.new(); hl.text = "Ty "; hl.add_theme_font_size_override("font_size", 26); hb.add_child(hl)
	hp_bar = ProgressBar.new(); hp_bar.custom_minimum_size = Vector2(240, 26); hp_bar.show_percentage = false; hp_bar.value = 100
	hp_bar.add_theme_stylebox_override("fill", main._sb(Color("ff4d6d"), 12, Color(0, 0, 0, 0), 0, 0))
	hp_bar.add_theme_stylebox_override("background", main._sb(Color(0, 0, 0, 0.2), 12, Color(0, 0, 0, 0), 0, 0)); hb.add_child(hp_bar)
	# joystick
	joy_base = Panel.new(); joy_base.add_theme_stylebox_override("panel", main._sb(Color(1, 1, 1, 0.25), 110, Color(1, 1, 1, 0.7), 4, 0))
	joy_base.size = Vector2(220, 220); joy_base.position = Vector2(40, 1000); joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE; hud.add_child(joy_base)
	joy_knob = Panel.new(); joy_knob.add_theme_stylebox_override("panel", main._sb(Color(1, 1, 1, 0.8), 50, Color("ffc15f"), 4, 6))
	joy_knob.size = Vector2(100, 100); joy_knob.position = Vector2(60, 60); joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE; joy_base.add_child(joy_knob)
	# tlačítka
	var pb: Button = main._icon_btn("fist", "Pěst", Vector2(170, 170)); pb.position = Vector2(536, 1060); pb.add_theme_constant_override("icon_max_width", 96)
	var ps: StyleBoxFlat = main._sb(Color("ffc15f"), 85, Color("ffedd1"), 4, 12); pb.add_theme_stylebox_override("normal", ps); pb.add_theme_stylebox_override("hover", ps)
	pb.add_theme_color_override("font_color", Color.WHITE); pb.pressed.connect(punch); hud.add_child(pb)
	grab_btn = main._icon_btn("grab", "Vzít", Vector2(140, 140)); grab_btn.position = Vector2(380, 1110); grab_btn.size = Vector2(130, 130); grab_btn.pressed.connect(grab_toggle); hud.add_child(grab_btn)
	var ex: Button = main._icon_btn("close", "Konec", Vector2(110, 110)); ex.position = Vector2(594, 16); ex.add_theme_font_size_override("font_size", 16); ex.pressed.connect(exit); hud.add_child(ex)
	feed_btn = main._icon_btn("food", "Dát sníst", Vector2(140, 140)); feed_btn.position = Vector2(220, 1110); feed_btn.size = Vector2(150, 130); feed_btn.add_theme_font_size_override("font_size", 18)
	feed_btn.pressed.connect(func(): feeding = not feeding); feed_btn.visible = false; hud.add_child(feed_btn)
	for b in [pb, grab_btn, ex, hp_box, feed_btn]: main.ui_blocks.append(b)
	dead_lbl = Label.new(); dead_lbl.text = "Copper tě zabil…\nOživuješ se"; dead_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dead_lbl.add_theme_font_size_override("font_size", 56); dead_lbl.add_theme_color_override("font_color", Color.WHITE)
	dead_lbl.add_theme_color_override("font_outline_color", Color("600")); dead_lbl.add_theme_constant_override("outline_size", 16)
	dead_lbl.visible = false; hud.add_child(dead_lbl); dead_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER); dead_lbl.position -= Vector2(260, 80); dead_lbl.size.x = 520

# ---------- vstup ----------
func handle(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			if e.position.x < 360 and e.position.y > 700 and joy_id < 0: joy_id = e.index; _joy(e.position)
			elif look_id < 0: look_id = e.index
		else:
			if e.index == joy_id: joy_id = -1; joy_vec = Vector2.ZERO; joy_knob.position = Vector2(60, 60)
			if e.index == look_id: look_id = -1
	elif e is InputEventScreenDrag:
		if e.index == joy_id: _joy(e.position)
		elif e.index == look_id:
			yaw -= e.relative.x * 0.006; pitch = clamp(pitch - e.relative.y * 0.005, -1.3, 1.2)

func _joy(p: Vector2) -> void:
	var c := joy_base.position + joy_base.size / 2
	var d := (p - c).limit_length(90.0)
	joy_vec = d / 90.0
	joy_knob.position = Vector2(60, 60) + d

# ---------- akce ----------
func _ray(dist: float, mask: int) -> Dictionary:
	var from: Vector3 = main.cam.global_position; var dir: Vector3 = -main.cam.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * dist, mask)
	var r: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(q)
	if not r.is_empty(): r["dir"] = dir
	return r

func punch() -> void:
	if dead_t > 0 or punch_t > 0: return
	punch_t = 0.3; main.male("fist")
	var tw := main.create_tween(); tw.tween_property(fist_img, "position", Vector2(250, 640), 0.08); tw.tween_property(fist_img, "position", Vector2(300, 790), 0.18)
	var r := _ray(1.1, main.COL_HIT | main.COL_PIECE)
	if r.is_empty(): main.sfx("thud", -14, 1.6); return
	var c: Object = r.collider
	var old: String = main.tool; main.tool = "fist"
	if c.has_meta("piece"): main._hit_piece(c, r.position, r.dir, 1.0)
	elif c.has_meta("stump"): main._who(c).hit_stump(c, r.position, r.dir)
	elif c.has_meta("bone"):
		var w: Node = main._who(c)
		w.hit(c.get_meta("bone"), r.position, r.normal, r.dir, "fist", 1.0)
		if w == main.copper: anger = 9.0
	main.tool = old
	main.sfx("punch")
	main._check_tasks()

func grab_toggle() -> void:
	main.male("grab")
	if held or held_char: _drop(true); return
	var r := _ray(1.6, main.COL_HIT | main.COL_PIECE | main.COL_RAG)
	var c: Object = null
	if not r.is_empty(): c = r.collider
	var prefer_piece: bool = c != null and not c.has_meta("piece")
	if c == null or prefer_piece or not (c.has_meta("piece") or c.has_meta("bone") or c is PhysicalBone3D):
		# nejbližší věc před hráčem (ať se to dobře bere)
		var best := 1.8; var fwd: Vector3 = -main.cam.global_basis.z
		for rb in main.pieces:
			if not is_instance_valid(rb): continue
			var to: Vector3 = rb.global_position - main.cam.global_position
			if to.length() < best and to.normalized().dot(fwd) > 0.3: best = to.length(); c = rb; prefer_piece = false
	if c == null: return
	main.sfx("grab")
	if c.has_meta("piece"):
		held = c; held.set_meta("target", _hold_point())
		main.held_piece = held   # aby šlo dát k puse (krmení)
	else:
		var w: Node = main._who(c)
		var b: int = c.get_meta("bone") if c.has_meta("bone") else w.sk.find_bone(c.bone_name)
		main.held_who = w; main.held_char = true; held_char = true
		w.grab_start(b, _hold_point())
	grab_btn.text = "Hodit"

func _drop(throw := false) -> void:
	var fwd: Vector3 = -main.cam.global_basis.z
	if held and is_instance_valid(held):
		held.remove_meta("target")
		if throw:
			held.linear_velocity = fwd * 4.0 + Vector3.UP
			held.set_meta("tt", Time.get_ticks_msec() / 1000.0 + 2.0); thrown.append(held)
		feeding = false
		if main.held_piece == held: main.held_piece = null
	held = null
	if held_char:
		held_char = false
		var w: Node = main.held_who
		if is_instance_valid(w):
			if throw:
				for b in w.pbone: w.pbone[b].linear_velocity = fwd * 3.0 + Vector3.UP
			w.grab_end()
		main.held_char = false
	if grab_btn: grab_btn.text = "Vzít"

func _hold_point() -> Vector3:
	return main.cam.global_position - main.cam.global_basis.z * 0.55 + Vector3.DOWN * 0.15

func hurt(dmg: float) -> void:
	if dead_t > 0: return
	hp -= dmg
	red.color.a = 0.45; main.sfx("punch", -2, 0.8)
	yaw += randf_range(-0.12, 0.12); pitch += 0.08
	if hp <= 0:
		hp = 0; dead_t = 2.5; dead_lbl.visible = true; _drop()
		main.copper.chase_on = false; anger = 0.0
		main.copper.stats.killed_player = true

# ---------- smyčka ----------
func process(dt: float) -> void:
	if not active: return
	punch_t -= dt
	red.color.a = max(red.color.a - dt * 0.8, 0.5 if dead_t > 0 else (0.25 * (1.0 - hp / 100.0) if hp < 40 else 0.0))
	hp_bar.value = hp
	if dead_t > 0:
		dead_t -= dt
		pitch = lerp(pitch, -1.2, dt * 2.0)
		if dead_t <= 0: _spawn(); dead_lbl.visible = false
	else:
		hp = min(100.0, hp + dt * 2.0)
		var f := Vector3(-sin(yaw), 0, -cos(yaw)); var rgt := Vector3(cos(yaw), 0, -sin(yaw))
		var mv := (f * -joy_vec.y + rgt * joy_vec.x) * 1.7
		var kb := Vector3.ZERO
		if Input.is_key_pressed(KEY_W): kb += f
		if Input.is_key_pressed(KEY_S): kb -= f
		if Input.is_key_pressed(KEY_A): kb -= rgt
		if Input.is_key_pressed(KEY_D): kb += rgt
		mv += kb.normalized() * 1.7
		player.velocity = Vector3(mv.x, player.velocity.y - 9.8 * dt, mv.z)
		player.move_and_slide()
		if player.is_on_floor(): player.velocity.y = 0
		var cc: Vector3 = main.copper.global_position if not main.copper.S.ragdoll else main.copper.hips_pos()
		var dv := Vector2(player.global_position.x - cc.x, player.global_position.z - cc.z)
		if dv.length() < 0.38 and not main.copper.minced:
			dv = dv.normalized() * 0.38 if dv.length() > 0.01 else Vector2(0, 0.38)
			player.global_position.x = cc.x + dv.x; player.global_position.z = cc.z + dv.y
		player.global_position.x = clamp(player.global_position.x, -2.9, 2.9); player.global_position.z = clamp(player.global_position.z, -2.9, 2.9)
	var bob: float = sin(Time.get_ticks_msec() * 0.012) * 0.015 * min(1.0, player.velocity.length())
	main.cam.fov = 70
	main.cam.global_position = player.global_position + Vector3(0, EYE + bob if dead_t <= 0 else 0.25, 0)
	main.cam.global_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var cc = main.copper
	var near: bool = held != null and is_instance_valid(held) and cc and not cc.S.dead and cc.mouth_world().distance_to(main.cam.global_position) < 1.6
	if feed_btn: feed_btn.visible = near
	if not near: feeding = false
	if held and is_instance_valid(held): held.set_meta("target", cc.mouth_world() if feeding else _hold_point())
	# hozené věci, které ho trefí
	for t in thrown.duplicate():
		if not is_instance_valid(t) or t.get_meta("tt", 0.0) < Time.get_ticks_msec() / 1000.0: thrown.erase(t); continue
		if cc and not cc.S.dead and t.global_position.distance_to(cc.bone_xf(cc.BN.chest).origin) < 0.32:
			thrown.erase(t)
			var nm: String = t.get_meta("name", "")
			if nm in ["hovínko", "zvratky", "kaše"]:
				cc.S.nausea = minf(100.0, cc.S.nausea + 45.0); cc.S.cryT = maxf(cc.S.cryT, 4.0)
				cc._speak("Fuj! Bleee…", "vomit", "vomit0"); main.msg("Hodil jsi to po něm – je mu zle")
			else:
				cc.S.pain = minf(110.0, cc.S.pain + 10.0); cc.say("hit", true); main.msg("Trefa!")
			main.sfx("squish", -4)
	if held_char and is_instance_valid(main.held_who): main.held_who.grab_target = _hold_point()
	_copper_ai(dt)

func _copper_ai(dt: float) -> void:
	var c: Node = main.copper
	anger = max(0.0, anger - dt)
	if c.rage_t > 0 and c.rage_target != null: return
	var can: bool = not c.S.dead and not c.S.ragdoll and c.S.faintT <= 0 and not c.minced and dead_t <= 0 and c.blind() < 2 and not c.S.held
	# když ji bolí a bojí se, brání se – jde po hráči
	c.chase_on = can and (anger > 0 or c.S.pain > 70 or c.rage_t > 0)
	if not c.chase_on: return
	c.chase = player.global_position
	attack_cd -= dt
	var d: float = Vector2(c.global_position.x - player.global_position.x, c.global_position.z - player.global_position.z).length()
	if d < 0.75 and attack_cd <= 0:
		var rage: bool = c.rage_t > 0
		attack_cd = 0.7 if rage else 1.3
		c.kick(c.BN.armR, 6.0); c.kick(c.BN.spine, 2.0)
		hurt(randf_range(10.0, 18.0) * (2.0 if rage else 1.0))
		# útočné (ne bolestivé) hlášky
		if randf() < 0.5:
			var L: Array = [["Hej! Nech toho!", "hit3"], ["Nech mě být!", "scared2"], ["Pusť mě!", "grab0"]]
			var pk: Array = L[randi() % L.size()]
			c._speak(pk[0], "hit", pk[1])
