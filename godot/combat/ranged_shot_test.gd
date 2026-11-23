extends SceneTree

const RangedProfile = preload("res://combat/ranged_profile.gd")


func _initialize() -> void:
	var failed: int = 0
	failed += _checked(_test_a_clear_line_reaches_the_range())
	failed += _checked(_test_the_first_body_on_the_line_stops_it())
	failed += _checked(_test_a_body_beside_the_line_is_missed())
	failed += _checked(_test_a_body_behind_the_shot_is_missed())
	if failed > 0:
		push_error("Ranged shot tests failed: %d" % failed)
		quit(1)
		return
	print("Ranged shot tests passed")
	quit(0)


func _test_a_clear_line_reaches_the_range() -> int:
	var shot: RangedProfile.Mark = RangedProfile.mark(Vector3.ZERO, 0.0, 8.0, PackedVector3Array(), PackedFloat32Array(), -1)
	if shot.body_index != -1 or shot.end.distance_to(Vector3(0.0, 0.0, 8.0)) > 0.0001:
		return _fail("a clear shot should end at the range")
	return 0


func _test_the_first_body_on_the_line_stops_it() -> int:
	var centers: PackedVector3Array = PackedVector3Array()
	centers.append(Vector3(0.0, 0.0, 5.0))
	centers.append(Vector3(0.0, 0.0, 2.5))
	var radii: PackedFloat32Array = PackedFloat32Array()
	radii.append(0.5)
	radii.append(0.5)
	var shot: RangedProfile.Mark = RangedProfile.mark(Vector3.ZERO, 0.0, 8.0, centers, radii, -1)
	if shot.body_index != 1 or shot.end.distance_to(Vector3(0.0, 0.0, 2.0)) > 0.0001:
		return _fail("the nearer body on the line should stop the shot")
	return 0


func _test_a_body_beside_the_line_is_missed() -> int:
	var centers: PackedVector3Array = PackedVector3Array()
	centers.append(Vector3(1.2, 0.0, 3.0))
	var radii: PackedFloat32Array = PackedFloat32Array()
	radii.append(0.5)
	var shot: RangedProfile.Mark = RangedProfile.mark(Vector3.ZERO, 0.0, 8.0, centers, radii, -1)
	if shot.body_index != -1:
		return _fail("a body off the line should be missed")
	return 0


func _test_a_body_behind_the_shot_is_missed() -> int:
	var centers: PackedVector3Array = PackedVector3Array()
	centers.append(Vector3(0.0, 0.0, -2.0))
	var radii: PackedFloat32Array = PackedFloat32Array()
	radii.append(0.5)
	var shot: RangedProfile.Mark = RangedProfile.mark(Vector3.ZERO, 0.0, 8.0, centers, radii, -1)
	if shot.body_index != -1:
		return _fail("a body behind the shot should be missed")
	return 0


func _checked(result: Variant) -> int:
	if result == 0:
		return 0
	return 1


func _fail(message: String) -> int:
	push_error(message)
	return 1
