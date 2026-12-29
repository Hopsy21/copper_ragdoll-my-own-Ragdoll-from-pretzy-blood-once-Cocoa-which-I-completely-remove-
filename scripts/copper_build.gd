extends RefCounted
## Převede Coppera (tuhé díly) na skinnutý model s vlastní kostrou,
## takže na něj fungují všechny mechaniky z copper.gd.

# vlastní natočení kostí (osa Y míří podél kosti)
const Q_UP := Quaternion(0, 0, 0, 1)
const Q_R := Quaternion(0, 0, 0.7071068, 0.7071068)
const Q_L := Quaternion(0, 0, -0.7071068, 0.7071068)
const Q_DOWN := Quaternion(0, 0, 1, 0)
const Q_BACK := Quaternion(-0.7071068, 0, 0, 0.7071068)
static func bone_q(k: String) -> Quaternion:
	if k == "tail": return Q_BACK
	for p in ["leg", "shin", "foot", "toe"]: if k.begins_with(p): return Q_DOWN
	for p in ["arm", "fore", "hand", "fing"]: if k.begins_with(p): return Q_R if k.ends_with("R") else Q_L
	return Q_UP
# klidový směr končetin (T-póza)
const LIMB_DIR := {armR = Vector3(-1, 0, 0), armL = Vector3(1, 0, 0), legR = Vector3(0.05, -0.99875, 0), legL = Vector3(-0.05, -0.99875, 0)}
const PARENT := {
	hips = "", spine = "hips", chest = "spine", head = "chest", tail = "hips",
	armR = "chest", foreR = "armR", handR = "foreR", fingR = "handR",
	armL = "chest", foreL = "armL", handL = "foreL", fingL = "handL",
	legR = "hips", shinR = "legR", footR = "shinR", toeR = "footR",
	legL = "hips", shinL = "legL", footL = "shinL", toeL = "footL",
	earR = "head", ear2R = "earR", ear3R = "ear2R", ear4R = "ear3R",
	earL = "head", ear2L = "earL", ear3L = "ear2L", ear4L = "ear3L",
}
const ORDER := ["hips", "spine", "chest", "head", "tail", "armR", "foreR", "handR", "fingR", "armL", "foreL", "handL", "fingL",
	"legR", "shinR", "footR", "toeR", "legL", "shinL", "footL", "toeL", "earR", "ear2R", "ear3R", "ear4R", "earL", "ear2L", "ear3L", "ear4L"]
# díl modelu -> řetěz kostí (pozice podél dílu 0..1)
const CHAINS := {
	"LeftUpperArm": [["armL", "foreL", "handL", "fingL"], [0.0, 0.38, 0.72, 0.9]],
	"RightUpperArm": [["armR", "foreR", "handR", "fingR"], [0.0, 0.38, 0.72, 0.9]],
	"LeftUpperLeg": [["legL", "shinL", "footL", "toeL"], [0.0, 0.42, 0.78, 0.92]],
	"RightUpperLeg": [["legR", "shinR", "footR", "toeR"], [0.0, 0.42, 0.78, 0.92]],
	"LeftEar": [["earL", "ear2L", "ear3L", "ear4L"], [0.0, 0.3, 0.56, 0.8]],
	"RightEar": [["earR", "ear2R", "ear3R", "ear4R"], [0.0, 0.3, 0.56, 0.8]],
}

# vrací {model, foot, eyes:[a,b], mouth, face_c, face_b, face_w}
static func build(host: Node3D, target_h: float) -> Dictionary:
	# 2) Copper díly ve společném prostoru
	var cp: Node3D = load("res://assets/oc/copper.glb").instantiate(); host.add_child(cp)
	var inv := cp.global_transform.affine_inverse()
	var parts := {}   # jméno uzlu -> {xf, mesh, node_xf}
	var lo := INF; var hi := -INF
	for mi in cp.find_children("Mesh_*", "MeshInstance3D", true, false):
		var nd: Node3D = mi.get_parent()
		var xf: Transform3D = inv * mi.global_transform
		parts[String(nd.name)] = {xf = xf, mi = mi, node = inv * nd.global_transform}
		var ab: AABB = xf * mi.get_aabb()
		lo = minf(lo, ab.position.y); hi = maxf(hi, ab.end.y)
	var sc: float = target_h / maxf(hi - lo, 0.01)
	var S := Transform3D(Basis.from_scale(Vector3.ONE * sc), Vector3(0, -lo * sc, 0))
	var pos := {}
	var nodes := {}
	for nd in cp.find_children("*", "Node3D", true, false): nodes[String(nd.name)] = inv * nd.global_transform
	var P := func(nm: String) -> Vector3: return (S * nodes[nm]).origin
	pos.hips = P.call("LowerTorso") + Vector3(0, 0.02, 0)
	pos.spine = P.call("UpperTorso")
	var hp: Vector3 = P.call("Head")
	pos.chest = pos.spine.lerp(hp, 0.62)
	pos.head = hp
	pos.tail = P.call("Tail")
	# řetězy podle nejvzdálenějšího vrcholu
	var chain_dir := {}
	var align := {}
	for nm in CHAINS:
		if not parts.has(nm): continue
		var o: Vector3 = P.call(nm)
		var mi: MeshInstance3D = parts[nm].mi
		var xf: Transform3D = S * parts[nm].xf
		var far := o; var fd := 0.0
		var vx: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0, vx.size(), 7):
			var w: Vector3 = xf * vx[i]
			if w.distance_to(o) > fd: fd = w.distance_to(o); far = w
		# ruce a nohy natočit do výchozí T-pózy (procedurální animace s ní počítá)
		var ch0: Array = CHAINS[nm][0]
		if not nm.ends_with("Ear") and LIMB_DIR.has(ch0[0]):
			var cd: Vector3 = LIMB_DIR[ch0[0]]; var md: Vector3 = (far - o).normalized()
			var rb := Basis(Quaternion(md, cd)) if md.dot(cd) > -0.999 else Basis.IDENTITY
			align[nm] = [o, rb]; far = o + rb * (far - o)
		chain_dir[nm] = [o, far]
		var ch: Array = CHAINS[nm]
		for j in ch[0].size(): pos[ch[0][j]] = o.lerp(far, ch[1][j])
	# 3) kostra
	var sk := Skeleton3D.new(); sk.name = "Skeleton3D"
	var root := Node3D.new(); root.name = "copper_rig"; root.add_child(sk)
	sk.add_bone("root")
	var idx := {}; var grest := {"": Transform3D.IDENTITY}
	for k in ORDER:
		var i := sk.get_bone_count(); sk.add_bone(k); idx[k] = i
		var par: String = PARENT[k]
		sk.set_bone_parent(i, idx[par] if par != "" else 0)
		var g := Transform3D(Basis(bone_q(k)), pos[k]); grest[k] = g
		var pg: Transform3D = grest[par]
		var lr: Transform3D = pg.affine_inverse() * g
		sk.set_bone_rest(i, lr); sk.set_bone_pose(i, lr)
	var skin := Skin.new()
	for i in sk.get_bone_count():
		skin.add_bind(i, sk.get_bone_global_rest(i).affine_inverse())
	# 4) skinnuté meshe
	var head_tex: Texture2D = load("res://assets/oc/copper_head_clean.png")
	for nm in parts:
		if nm.begins_with("Face"): continue
		var mi: MeshInstance3D = parts[nm].mi
		if String(mi.name).begins_with("Face_"): continue
		var xf: Transform3D = S * parts[nm].xf
		var nb := xf.basis.inverse().transposed()
		var am := ArrayMesh.new()
		for si in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var vx: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var bones := PackedInt32Array(); bones.resize(vx.size() * 4)
			var wts := PackedFloat32Array(); wts.resize(vx.size() * 4)
			for v in vx.size():
				var w: Vector3 = xf * vx[v]
				var nv: Vector3 = (nb * nn[v]).normalized() if nn.size() > v else Vector3.UP
				if align.has(nm): w = align[nm][0] + align[nm][1] * (w - align[nm][0]); nv = align[nm][1] * nv
				vx[v] = w
				if nn.size() > v: nn[v] = nv
				var b0 := 0; var b1 := 0; var w1 := 0.0
				if CHAINS.has(nm):
					var ch: Array = CHAINS[nm]; var cd: Array = chain_dir[nm]
					var axis: Vector3 = cd[1] - cd[0]; var t: float = clampf((w - cd[0]).dot(axis) / maxf(axis.length_squared(), 1e-6), 0.0, 1.0)
					var j := 0
					while j + 1 < ch[1].size() and t >= ch[1][j + 1]: j += 1
					b0 = idx[ch[0][j]]
					if j + 1 < ch[1].size():
						var f: float = (t - ch[1][j]) / (ch[1][j + 1] - ch[1][j])
						w1 = clampf((f - 0.75) / 0.25, 0.0, 1.0) * 0.5; b1 = idx[ch[0][j + 1]]
				elif nm in ["Head", "LeftCheekFluff", "RightCheekFluff"]: b0 = idx.head
				elif nm == "Tail": b0 = idx.tail
				elif nm == "LowerTorso": b0 = idx.hips
				elif nm == "UpperTorso":
					b0 = idx.spine if w.y < pos.chest.y - 0.02 else idx.chest
					if w.y < pos.spine.y: b0 = idx.hips if w.y < pos.spine.y - 0.04 else idx.spine
				else: b0 = idx.hips
				bones[v * 4] = b0; wts[v * 4] = 1.0 - w1
				bones[v * 4 + 1] = b1; wts[v * 4 + 1] = w1
			arr[Mesh.ARRAY_VERTEX] = vx; arr[Mesh.ARRAY_NORMAL] = nn
			arr[Mesh.ARRAY_TANGENT] = null
			arr[Mesh.ARRAY_BONES] = bones; arr[Mesh.ARRAY_WEIGHTS] = wts
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var mt: Material = mi.get_active_material(si)
			if nm == "Head" and mt is StandardMaterial3D: mt = mt.duplicate(); mt.albedo_texture = head_tex
			am.surface_set_material(si, mt)
		var out := MeshInstance3D.new(); out.name = "Mesh_" + nm; out.mesh = am; out.skin = skin
		sk.add_child(out); out.skeleton = NodePath("..")
	cp.free()
	# 5) obličej: stejné místo jako na hlavě
	var up := Vector3.UP; var fw := Vector3.BACK; var rt := Vector3.RIGHT
	var fc: Vector3 = hp + up * 0.19 * sc + fw * 0.2 * sc
	var eyes := [fc + rt * 0.1 * sc - up * 0.09 * sc - fw * 0.02 * sc, fc - rt * 0.1 * sc - up * 0.09 * sc - fw * 0.02 * sc]
	var mouth: Vector3 = fc - up * 0.227 * sc - fw * 0.04 * sc
	return {model = root, sk = sk, eyes = eyes, mouth = mouth, face_c = hp + up * 0.19 * sc + fw * 0.2 * sc, face_w = 0.5 * sc, sc = sc}
