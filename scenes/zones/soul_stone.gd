extends RefCounted
## The soul stone (docs/story.md, "The road"): a ring of violet light the hero takes from the stele
## in the Barrow Downs' stone circle and sets in the socket by the Ashen Hamlet's gate, which then
## opens. While he carries it a small one turns at his side.

const VIOLET := Color(0.66, 0.46, 1.0)


## The ring: a torus of unlit violet with a softer halo and a violet light. radius in metres.
static func ring(radius: float) -> Node3D:
	var root := Node3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius * 0.78
	torus.outer_radius = radius
	torus.rings = 24
	torus.ring_segments = 8
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = VIOLET.lightened(0.25)
	var band := MeshInstance3D.new()
	band.name = "Band"
	band.mesh = torus
	band.material_override = glow
	band.rotation.x = PI * 0.5
	root.add_child(band)
	var halo_mesh := TorusMesh.new()
	halo_mesh.inner_radius = radius * 0.6
	halo_mesh.outer_radius = radius * 1.18
	halo_mesh.rings = 24
	halo_mesh.ring_segments = 8
	var haze := StandardMaterial3D.new()
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	haze.albedo_color = Color(VIOLET, 0.22)
	var halo := MeshInstance3D.new()
	halo.name = "Halo"
	halo.mesh = halo_mesh
	halo.material_override = haze
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.rotation.x = PI * 0.5
	root.add_child(halo)
	var light := OmniLight3D.new()
	light.name = "SoulLight"
	light.light_color = VIOLET
	light.light_energy = 1.4
	light.omni_range = 4.5
	root.add_child(light)
	return root


## Floating: a slow turn and a breath up and down about base_y.
static func hover(stone: Node3D, t: float, base_y: float) -> void:
	stone.position.y = base_y + sin(t * 1.3) * 0.08
	stone.rotation.y = t * 0.7
	stone.rotation.z = sin(t * 0.5) * 0.12
