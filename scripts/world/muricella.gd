extends RefCounted
## Muricella host for a pair of Bargibant's seahorses. Work in metres, with
## the fan in the YZ plane and the two terminal twigs along the local X axis.
const TAIL := Vector3(-.000879, -.37921, -.006776)
const STEM := Color("#c46e87")
const POLYP := Color("#e03d53")
var _mesh := SurfaceTool.new()
var _count := 0
var _rng := RandomNumberGenerator.new()


func _tube(a: Vector3, b: Vector3, r0: float, r1: float, color: Color, n := 6) -> void:
	var axis := a.direction_to(b)
	var radial := axis.cross(Vector3.UP if absf(axis.y) < .92 else Vector3.RIGHT).normalized()
	var next := _count
	_count += n*2
	_mesh.set_color(color.srgb_to_linear())
	for i in n:
		var normal := radial.rotated(axis,TAU*i/n)
		_mesh.set_normal(normal)
		_mesh.add_vertex(a + normal*r0)
		_mesh.add_vertex(b + normal*r1)
	for i in n:
		var j := next + 2*i
		var k := next + 2*((i+1)%n)
		for index: int in [j,j+1,k,k,j+1,k+1]:
			_mesh.add_index(index)


func _branch(a: Vector3, b: Vector3, radius: float) -> void:
	_tube(a,b,radius*1.2,radius*.88,STEM)
	var count := clampi(int(a.distance_to(b)/.0035),2,18)
	var dir := a.direction_to(b)
	var side := dir.cross(Vector3.RIGHT).normalized()
	for i in count:
		var bud := a.lerp(b,(i+.5)/count)
		var s := _rng.randf_range(.00092,.00141)
		var out := side.rotated(dir,i*2.4+_rng.randf_range(-.25,.25))
		var tip := bud+out*(radius+s)
		_tube(bud,tip,s*.62,s,POLYP,5)
		_tube(tip,tip+out*s,s,.00008,Color("#eb5666"),5)


func attach(group, root: Vector3, terrain: TerrainBuilder, seed_index: int) -> void:
	_rng.seed = 17484+seed_index
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fork := Vector3(-.024,-.061,0)
	var foot := Vector3(-.023,-.505,.004)
	var mid := Vector3(-.018,-.251,.023)
	_tube(foot,mid,.012,.007,Color("#8d5062"))
	_tube(mid,fork,.007,.003,STEM)
	for signum: int in [-1,1]:
		for arm in 5:
			var p := mid.lerp(fork,arm*.21)
			for j in 5:
				var q := p + Vector3(_rng.randf_range(-.004,.004),.045+.003*arm,
					signum*(.044-.006*arm-.005*j))
				_branch(p,q,.003-.00039*j)
				if j > 0:
					var twig := p+Vector3(.003,.043,signum*_rng.randf_range(.01,.031))
					_branch(p,twig,.00135)
				p = q
			_tube(p, p + Vector3.UP*.003, .00125, .00004, POLYP)
	# Two small twigs at different heights. Do not put polyps through the tails.
	var home := root + Vector3.UP*.50
	group.anchor = home
	group.spawn_anchor = home
	group.node.global_position = home
	group.roam_enabled = false
	group.resident = true
	group.tethered = true
	group.swim_radius = 0.
	group.drift_radius = 0.
	group.vertical_oscillation = 0.
	group.material.set_shader_parameter("school_swim_radius",0.)
	for i in group.count:
		var origin := Vector3.ZERO if i == 0 else Vector3(-.002,.008,.031)
		var size: float = group.instance_scales[i]
		var basis := Basis(Vector3.UP,PI if i else 0.).scaled(Vector3.ONE*size)
		var grip := origin + basis*TAIL
		var elbow := Vector3(-.022,grip.y,grip.z)
		_branch(fork,elbow,.00185)
		_tube(elbow,grip+Vector3.RIGHT*.003,.066*size,.066*size,STEM,10)
		_tube(grip+Vector3.RIGHT*.003,grip+Vector3.RIGHT*.0042,.066*size,.00005,POLYP,10)
		_branch(elbow,elbow+Vector3(-.003,.025,-.010),.00115)
		_branch(elbow,elbow+Vector3(.004,.017,.012),.00124)
		group.instance_origins[i] = origin
		group.instance_bases[i] = basis
		group.node.multimesh.set_instance_transform(i,Transform3D(basis,origin))
	var fan := MeshInstance3D.new()
	fan.name = "Muricella"
	fan.mesh = _mesh.commit()
	var skin := StandardMaterial3D.new()
	skin.vertex_color_use_as_albedo = true
	skin.roughness = .68
	skin.cull_mode = BaseMaterial3D.CULL_DISABLED
	fan.material_override = skin
	fan.visibility_range_end = 28.
	group.node.add_child(fan)
	terrain.prop_records.append({"name":"muricella","position":root,"scale":1.,
		"radius":.27,"height":.73,"center_y":.33})
