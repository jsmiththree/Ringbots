extends Node3D

const LINE_WIDTH: float = 0.03
const TRAIL_COLOR: Color = Color(1.0, 0.96, 0.82, 1.0)
const START_GAP: float = 0.55

var _starts: PackedVector3Array = PackedVector3Array()
var _ends: PackedVector3Array = PackedVector3Array()

@onready var _line: MeshInstance3D = %Line


func _ready() -> void:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	_line.mesh = ImmediateMesh.new()
	_line.material_override = material
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func set_trails(starts: PackedVector3Array, ends: PackedVector3Array) -> void:
	_starts = starts
	_ends = ends
	_redraw()


func _redraw() -> void:
	var mesh: ImmediateMesh = _line.mesh as ImmediateMesh
	mesh.clear_surfaces()
	var count: int = mini(_starts.size(), _ends.size())
	_line.visible = count > 0
	if count <= 0:
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.surface_set_color(TRAIL_COLOR)
	for index: int in count:
		var trail_start: Vector3 = _starts[index]
		var trail_end: Vector3 = _ends[index]
		trail_start.y = 0.1
		trail_end.y = 0.1
		var delta: Vector3 = trail_end - trail_start
		delta.y = 0.0
		var length: float = delta.length()
		if length < 0.001:
			continue
		var direction: Vector3 = delta / length
		if length > START_GAP:
			trail_start = trail_start + direction * START_GAP
		var side: Vector3 = Vector3(-direction.z, 0.0, direction.x) * (LINE_WIDTH * 0.5)
		var left_start: Vector3 = trail_start - side
		var right_start: Vector3 = trail_start + side
		var left_end: Vector3 = trail_end - side
		var right_end: Vector3 = trail_end + side
		mesh.surface_add_vertex(left_start)
		mesh.surface_add_vertex(right_start)
		mesh.surface_add_vertex(right_end)
		mesh.surface_add_vertex(left_start)
		mesh.surface_add_vertex(right_end)
		mesh.surface_add_vertex(left_end)
	mesh.surface_end()
