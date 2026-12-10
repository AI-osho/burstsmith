extends MeshInstance3D
## A painted light shape of a 3D effect (mask3d.gdshader). flip_v mirrors the painting (slash trails that swing
## the other way).

@export var flip_v := false:
	set(v):
		flip_v = v
		if material_override:
			material_override.set_shader_parameter("flip_v", v)
