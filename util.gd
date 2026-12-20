extends RefCounted
# أدوات مشتركة: مواد، أشكال بسيطة، وتحميل موديلات .glb إن وُجدت

static func mat(col: Color, emissive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	if emissive:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 1.6
	return m

static func tex_mat(path: String, tint: Color, uv: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var t = load(path)
	if t != null:
		m.albedo_texture = t
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(uv, uv, uv)
	m.roughness = 0.95
	return m

static func box(sz: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = sz
	return b

static func sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 16
	s.rings = 8
	return s

static func cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 16
	return c

static func capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return c

static func prim(parent: Node, mesh: Mesh, pos: Vector3, col: Color, rot: Vector3 = Vector3.ZERO, emissive: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat(col, emissive)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

# ضع ملف monster.glb أو player.glb داخل مجلد models وسيُستخدم تلقائياً
static func load_model(path: String) -> Node3D:
	if ResourceLoader.exists(path):
		var ps = load(path)
		if ps is PackedScene:
			return ps.instantiate() as Node3D
	return null
