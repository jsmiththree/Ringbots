extends Node3D

const Clock = preload("res://combat/combat_clock.gd")
const Order = preload("res://combat/combat_order.gd")
const MoveProfile = preload("res://combat/move_profile.gd")
const MoveInput = preload("res://combat/move_input.gd")
const ActionKind = preload("res://combat/action_kind.gd")
const TouchProfile = preload("res://combat/touch_profile.gd")
const TouchInput = preload("res://combat/touch_input.gd")
const RangedProfile = preload("res://combat/ranged_profile.gd")
const RangedInput = preload("res://combat/ranged_input.gd")
const ReactionInput = preload("res://combat/reaction_input.gd")
const PushbackProfile = preload("res://combat/pushback_profile.gd")
const GRID: Texture2D = preload("res://assets/textures/debug_grid.png")
const PLAY_PAUSE: Texture2D = preload("res://assets/sprites/play_pause.png")
const ARROWS: Texture2D = preload("res://assets/sprites/left_right_arrows.png")
const Aim = preload("res://scenes/move_aim.gd")
const AttackAim = preload("res://scenes/attack_aim.gd")
const ShotTrail = preload("res://scenes/shot_trail.gd")
const CameraRig = preload("res://scenes/camera_controller.gd")
const AwaitRing = preload("res://scenes/await_ring.gd")
const STATE_FRAME: int = 32
const SAME_CENTERING_DEGREES: float = 0.01
const FLOOR_SIZE: float = 16.0
const SPAWN_RADIUS: float = 6.0
const SPAWN_GAP: float = 0.3
const ARROW_HOVER: Color = Color(0.5, 0.5, 0.5)
const ARROW_PRESSED: Color = Color(0.0, 0.0, 0.0)
const GHOST_HOLD_FRAMES: int = 40

var _clock: Clock
var _fighters: Array = []
var _menu_step: String = ""
var _pause_icon: AtlasTexture
var _play_icon: AtlasTexture
var _framed_id: int = -1
var _lead_id: int = -1
var _layout_seed: int = 0
var _preview_clock: Clock
var _ghost_on: bool = false
var _ghost_window: int = 0
var _ghost_frame: int = 0
var _ghost_bodies: Array = []
var _ghost_meshes: Dictionary = {}
var _shot_ends: Dictionary = {}

@onready var _state: TextureRect = %Icon
@onready var _choice: Label = %Choice
@onready var _options: HBoxContainer = %Options
@onready var _aim: Aim = %MoveAim
@onready var _attack_aim: AttackAim = %AttackAim
@onready var _shot_trail: ShotTrail = %ShotTrail
@onready var _camera: CameraRig = %CameraController
@onready var _await_ring: AwaitRing = %AwaitRing
@onready var _previous_bot: TextureButton = %PreviousBot
@onready var _next_bot: TextureButton = %NextBot


func _ready() -> void:
	_pause_icon = _sheet_frame(PLAY_PAUSE, STATE_FRAME)
	_play_icon = _sheet_frame(PLAY_PAUSE, 0)
	_previous_bot.texture_normal = _sheet_frame(ARROWS, 0)
	_next_bot.texture_normal = _sheet_frame(ARROWS, STATE_FRAME)
	_previous_bot.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_next_bot.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_previous_bot.pressed.connect(_cycle_lead.bind(-1))
	_next_bot.pressed.connect(_cycle_lead.bind(1))
	_bind_arrow(_previous_bot)
	_bind_arrow(_next_bot)
	_aim.destination_chosen.connect(_hold_move)
	_attack_aim.direction_chosen.connect(_hold_touch)
	_add_room()
	_clock = Clock.new()
	var roster: Array = []
	roster.append(_add_fighter("P1", Vector3(0.0, 0.5, 0.0), Color(0.25, 0.75, 1.0), true))
	roster.append(_add_fighter("P2", Vector3(0.0, 0.5, 0.0), Color(0.72, 0.42, 0.95), true))
	roster.append(_add_fighter("Sandbag", Vector3(0.0, 0.5, 0.0), Color.WHITE, false))
	roster.append(_add_fighter("Sandbag 2", Vector3(0.0, 0.5, 0.0), Color.WHITE, false))
	_scatter(roster)
	for fighter: Fighter in roster:
		_fighters.append(fighter)
	_lead_id = roster[0].id
	_refresh_view()


func _bind_arrow(button: TextureButton) -> void:
	button.mouse_entered.connect(_arrow_hover.bind(button, true))
	button.mouse_exited.connect(_arrow_hover.bind(button, false))
	button.button_down.connect(_arrow_press.bind(button, true))
	button.button_up.connect(_arrow_press.bind(button, false))


func _arrow_hover(button: TextureButton, inside: bool) -> void:
	if button.button_pressed:
		return
	button.self_modulate = ARROW_HOVER if inside else Color.WHITE


func _arrow_press(button: TextureButton, down: bool) -> void:
	if down:
		button.self_modulate = ARROW_PRESSED
		return
	button.self_modulate = ARROW_HOVER if button.is_hovered() else Color.WHITE


func _lead() -> Fighter:
	return _fighter_by_id(_lead_id)


func _sync_lead() -> void:
	var ids: Array = _clock.waiting_ids()
	if ids.is_empty():
		return
	if ids.has(_lead_id):
		return
	_lead_id = int(ids[0])


func _cycle_lead(step: int) -> void:
	var ids: Array = _clock.waiting_ids()
	if ids.is_empty():
		return
	var index: int = ids.find(_lead_id)
	if index < 0:
		index = 0
	else:
		index = posmod(index + step, ids.size())
	var next_id: int = int(ids[index])
	if next_id == _lead_id:
		return
	var previous: Fighter = _lead()
	if previous != null:
		previous.part = ""
		previous.aiming = false
		previous.aiming_touch = false
		previous.aiming_ranged = false
		previous.holding = false
	_lead_id = next_id
	_refresh_view()


func _physics_process(_delta: float) -> void:
	if not _clock.is_paused():
		_stop_preview()
		_step_moves()
		_clock.tick(1)
	elif _ghost_on:
		_advance_ghosts()
	_sync_lead()
	_refresh_view()


func _choose_move() -> void:
	var fighter: Fighter = _lead()
	if fighter == null or _clock.phase_of(fighter.id) != Clock.Phase.WAITING:
		return
	fighter.part = "legs"
	fighter.holding = false
	_begin_aim()
	_refresh_view()


func _choose_ranged(part_name: String) -> void:
	var fighter: Fighter = _lead()
	if fighter == null or _clock.phase_of(fighter.id) != Clock.Phase.WAITING:
		return
	fighter.part = part_name
	fighter.holding = false
	fighter.aiming = false
	fighter.aiming_touch = false
	_begin_ranged(fighter)
	_refresh_view()


func _choose_touch(part_name: String) -> void:
	var fighter: Fighter = _lead()
	if fighter == null or _clock.phase_of(fighter.id) != Clock.Phase.WAITING:
		return
	fighter.part = part_name
	fighter.holding = false
	_begin_touch(fighter)
	_refresh_view()


func _begin_aim() -> void:
	var fighter: Fighter = _lead()
	if fighter.part != "legs":
		return
	if _clock.phase_of(fighter.id) != Clock.Phase.WAITING:
		return
	fighter.aiming = true


func _cancel_aim() -> void:
	var fighter: Fighter = _lead()
	if fighter == null:
		return
	fighter.aiming = false
	fighter.aiming_touch = false
	fighter.aiming_ranged = false
	fighter.holding = false
	_refresh_view()


func _hold_move(point: Vector3) -> void:
	var fighter: Fighter = _lead()
	if fighter == null or not fighter.aiming:
		return
	if _clock.phase_of(fighter.id) != Clock.Phase.WAITING:
		return
	fighter.held_point = point
	fighter.holding = true
	_refresh_view()


func _hold_touch(yaw: float) -> void:
	var fighter: Fighter = _lead()
	if fighter == null or (not fighter.aiming_touch and not fighter.aiming_ranged):
		return
	if _clock.phase_of(fighter.id) != Clock.Phase.WAITING:
		return
	fighter.held_yaw = yaw
	fighter.holding = true
	_refresh_view()


func _release_hold() -> void:
	var fighter: Fighter = _lead()
	if fighter == null:
		return
	fighter.holding = false
	_refresh_view()


func _lock_in() -> void:
	var fighter: Fighter = _lead()
	if fighter == null or not fighter.holding:
		return
	if fighter.aiming:
		_confirm_move(fighter.held_point)
	elif fighter.aiming_touch:
		_confirm_touch(fighter.held_yaw)
	elif fighter.aiming_ranged:
		_confirm_ranged(fighter.held_yaw)


func _confirm_move(point: Vector3) -> void:
	var fighter: Fighter = _lead()
	if not fighter.aiming:
		return
	if _clock.phase_of(fighter.id) != Clock.Phase.WAITING:
		return
	var flat_start: Vector3 = fighter.base_position
	flat_start.y = 0.0
	var flat_end: Vector3 = point
	flat_end.y = 0.0
	var offset: Vector3 = flat_end - flat_start
	var distance: float = offset.length()
	if distance < 0.05:
		return
	var profile: MoveProfile = fighter.move_profile
	var step_length: float = profile.meters_per_frame()
	if step_length <= 0.0:
		return
	var aim_yaw: float = rad_to_deg(atan2(offset.x, offset.z))
	var turn: float = MoveProfile.shortest_yaw(fighter.yaw_degrees, aim_yaw)
	var limit: float = profile.reach_at(turn)
	if limit < 0.05:
		return
	if distance > limit:
		offset = offset * (limit / distance)
		distance = limit
		flat_end = flat_start + offset
	flat_end = _clear_of_fighters(fighter, flat_start, flat_end)
	offset = flat_end - flat_start
	distance = offset.length()
	if distance < 0.05:
		return
	var input: MoveInput = MoveInput.new()
	input.kind = ActionKind.Kind.MOVE
	input.part = fighter.part
	input.destination = Vector3(flat_end.x, 0.0, flat_end.z)
	_submit_move(fighter, input)
	_refresh_view()


func _submit_move(fighter: Fighter, input: MoveInput) -> void:
	var profile: MoveProfile = fighter.move_profile
	if profile == null:
		return
	var step_length: float = profile.meters_per_frame()
	if step_length <= 0.0:
		return
	var flat_start: Vector3 = fighter.base_position
	flat_start.y = 0.0
	var flat_end: Vector3 = input.destination
	flat_end.y = 0.0
	var offset: Vector3 = flat_end - flat_start
	var distance: float = offset.length()
	if distance < 0.05:
		return
	var aim_yaw: float = rad_to_deg(atan2(offset.x, offset.z))
	var turn: float = MoveProfile.shortest_yaw(fighter.yaw_degrees, aim_yaw)
	var turning: int = profile.turn_frames(turn)
	var travel_frames: int = ceili(distance / step_length)
	if travel_frames <= 0:
		return
	var label: String = "%s move" % input.part
	var order: Order = Order.new(turning, travel_frames, 0, input)
	if not _clock.submit_order(fighter.id, order):
		return
	fighter.preview_origin = flat_start
	fighter.action_label = label
	fighter.part = ""
	fighter.aiming = false
	fighter.aiming_touch = false
	fighter.aiming_ranged = false
	fighter.holding = false


func _begin_touch(fighter: Fighter) -> void:
	if fighter.part != "left arm":
		return
	if _clock.phase_of(fighter.id) != Clock.Phase.WAITING:
		return
	var touch: TouchProfile = fighter.left_touch
	if touch == null:
		return
	fighter.swing = touch
	fighter.aiming_touch = true
	fighter.aiming_ranged = false


func _begin_ranged(fighter: Fighter) -> void:
	if fighter.part != "right arm":
		return
	if _clock.phase_of(fighter.id) != Clock.Phase.WAITING:
		return
	if fighter.shot_profile == null:
		return
	fighter.shot = fighter.shot_profile
	fighter.aiming_ranged = true
	fighter.aiming_touch = false


func _confirm_touch(aim_yaw: float) -> void:
	var fighter: Fighter = _lead()
	if not fighter.aiming_touch or fighter.swing == null or fighter.move_profile == null:
		return
	if _clock.phase_of(fighter.id) != Clock.Phase.WAITING:
		return
	var touch: TouchProfile = fighter.swing
	var arc: float = TouchProfile.turn_arc_degrees(touch.startup_frames, fighter.move_profile.turn_degrees_per_frame)
	var yaw: float = TouchProfile.clamp_aim_yaw(fighter.yaw_degrees, aim_yaw, arc)
	var input: TouchInput = TouchInput.new()
	input.kind = ActionKind.Kind.TOUCH
	input.part = fighter.part
	input.aim_yaw = yaw
	_submit_touch(fighter, input)


func _submit_touch(fighter: Fighter, input: TouchInput) -> void:
	var touch: TouchProfile = _touch_profile(fighter, input.part)
	if touch == null or fighter.move_profile == null:
		return
	var label: String = "%s punch" % input.part
	var order: Order = Order.new(touch.startup_frames, touch.active_frames, touch.wind_down_frames, input, Callable(self, "_touch_opened"))
	if not _clock.submit_order(fighter.id, order):
		return
	var origin: Vector3 = fighter.base_position
	origin.y = 0.0
	fighter.preview_origin = origin
	fighter.aiming_touch = false
	fighter.aiming_ranged = false
	fighter.action_label = label
	fighter.part = ""
	fighter.holding = false


func _touch_opened(combat_clock: Clock, participant_id: int) -> Variant:
	var attacker: Fighter = _fighter_by_id(participant_id)
	var input: TouchInput = _touch_input_from(combat_clock.payload_of(participant_id))
	if attacker == null or input == null:
		return null
	var touch: TouchProfile = _touch_profile(attacker, input.part)
	if touch == null:
		return null
	var target: Fighter = _select_touch_target(attacker, touch, input.aim_yaw)
	if target != null:
		_start_pushback(combat_clock, attacker, target, touch.pushback_strength)
	return null


func _confirm_ranged(aim_yaw: float) -> void:
	var fighter: Fighter = _lead()
	if not fighter.aiming_ranged or fighter.shot == null or fighter.move_profile == null:
		return
	if _clock.phase_of(fighter.id) != Clock.Phase.WAITING:
		return
	var shot: RangedProfile = fighter.shot
	var arc: float = TouchProfile.turn_arc_degrees(shot.startup_frames, fighter.move_profile.turn_degrees_per_frame)
	var yaw: float = TouchProfile.clamp_aim_yaw(fighter.yaw_degrees, aim_yaw, arc)
	var input: RangedInput = RangedInput.new()
	input.kind = ActionKind.Kind.RANGED
	input.part = fighter.part
	input.aim_yaw = yaw
	_submit_ranged(fighter, input)


func _submit_ranged(fighter: Fighter, input: RangedInput) -> void:
	var shot: RangedProfile = _shot_profile(fighter, input.part)
	if shot == null or fighter.move_profile == null:
		return
	var label: String = "%s shoot" % input.part
	var order: Order = Order.new(shot.startup_frames, shot.active_frames, shot.wind_down_frames, input, Callable(self, "_ranged_opened"))
	if not _clock.submit_order(fighter.id, order):
		return
	var origin: Vector3 = fighter.base_position
	origin.y = 0.0
	fighter.preview_origin = origin
	fighter.aiming_touch = false
	fighter.aiming_ranged = false
	fighter.action_label = label
	fighter.part = ""
	fighter.holding = false


func _ranged_opened(combat_clock: Clock, participant_id: int) -> Variant:
	if combat_clock != _clock:
		return null
	var attacker: Fighter = _fighter_by_id(participant_id)
	var input: RangedInput = _ranged_input_from(combat_clock.payload_of(participant_id))
	if attacker == null or input == null:
		return null
	var shot: RangedProfile = _shot_profile(attacker, input.part)
	if shot == null:
		return null
	var centers: PackedVector3Array = PackedVector3Array()
	var radii: PackedFloat32Array = PackedFloat32Array()
	var skip: int = -1
	for index: int in _fighters.size():
		var other: Fighter = _fighters[index]
		var center: Vector3 = other.base_position
		center.y = 0.0
		centers.append(center)
		radii.append(other.body_radius)
		if other == attacker:
			skip = index
	var shot_mark: RangedProfile.Mark = RangedProfile.mark(attacker.base_position, input.aim_yaw, shot.range_meters, centers, radii, skip)
	_shot_ends[participant_id] = shot_mark.end
	return null


func _ranged_input_from(value: Variant) -> RangedInput:
	if value == null or not (value is RefCounted):
		return null
	if (value as RefCounted).get_script() != RangedInput:
		return null
	return value as RangedInput


func _shot_profile(fighter: Fighter, part_name: String) -> RangedProfile:
	if part_name == "right arm":
		return fighter.shot_profile
	return null


func _touch_input_from(value: Variant) -> TouchInput:
	if value == null or not (value is RefCounted):
		return null
	if (value as RefCounted).get_script() != TouchInput:
		return null
	return value as TouchInput


func _touch_profile(fighter: Fighter, part_name: String) -> TouchProfile:
	if part_name == "left arm":
		return fighter.left_touch
	if part_name == "right arm":
		return fighter.right_touch
	return null


func _select_touch_target(attacker: Fighter, touch: TouchProfile, aim_yaw: float) -> Fighter:
	var chosen: Fighter = null
	var chosen_off: float = 0.0
	var chosen_distance: float = 0.0
	for other: Fighter in _fighters:
		if other == attacker:
			continue
		if not _in_touch_scope(attacker, other, touch, aim_yaw):
			continue
		var off_center: float = _body_off_center(attacker, other, aim_yaw)
		var gap: float = _flat_offset(attacker, other).length()
		var nearer_center: bool = chosen == null or off_center < chosen_off - SAME_CENTERING_DEGREES
		var same_center: bool = chosen != null and absf(off_center - chosen_off) <= SAME_CENTERING_DEGREES
		if nearer_center or (same_center and gap < chosen_distance):
			chosen = other
			chosen_off = off_center
			chosen_distance = gap
	return chosen


func _in_touch_scope(attacker: Fighter, target: Fighter, touch: TouchProfile, facing_degrees: float) -> bool:
	var distance: float = _flat_offset(attacker, target).length()
	if distance > touch.range_meters + target.body_radius:
		return false
	return _body_off_center(attacker, target, facing_degrees) <= touch.scope_degrees


func _center_meets_body(attacker: Fighter, target: Fighter, touch: TouchProfile, aim_yaw: float) -> bool:
	var distance: float = _flat_offset(attacker, target).length()
	if distance > touch.range_meters + target.body_radius:
		return false
	return _body_off_center(attacker, target, aim_yaw) <= SAME_CENTERING_DEGREES


func _body_off_center(attacker: Fighter, target: Fighter, aim_yaw: float) -> float:
	return _off_center(attacker.base_position, target.base_position, target.body_radius, aim_yaw)


func _off_center(from_point: Vector3, to_point: Vector3, target_radius: float, aim_yaw: float) -> float:
	var offset: Vector3 = to_point - from_point
	offset.y = 0.0
	var distance: float = offset.length()
	if distance <= target_radius or distance < 0.001:
		return 0.0
	var toward: float = rad_to_deg(atan2(offset.x, offset.z))
	var center_off: float = absf(MoveProfile.shortest_yaw(aim_yaw, toward))
	var seen: float = rad_to_deg(asin(clampf(target_radius / distance, 0.0, 1.0)))
	return maxf(0.0, center_off - seen)


func _flat_offset(attacker: Fighter, target: Fighter) -> Vector3:
	var offset: Vector3 = target.base_position - attacker.base_position
	offset.y = 0.0
	return offset


func _start_pushback(combat_clock: Clock, attacker: Fighter, target: Fighter, strength: float) -> void:
	var profile: PushbackProfile = target.pushback_profile
	if profile == null or strength <= 0.0 or profile.meters_per_strength <= 0.0 or profile.meters_per_frame <= 0.0:
		return
	var push_meters: float = strength * profile.meters_per_strength
	var away: Vector3 = target.base_position - attacker.base_position
	away.y = 0.0
	if away.length_squared() < 0.0001:
		var yaw: float = deg_to_rad(attacker.yaw_degrees)
		away = Vector3(sin(yaw), 0.0, cos(yaw))
	else:
		away = away.normalized()
	var frames: int = ceili(push_meters / profile.meters_per_frame)
	if frames <= 0:
		return
	var input: ReactionInput = ReactionInput.new()
	input.kind = ActionKind.Kind.REACTION
	input.destination = target.base_position + away * push_meters
	var order: Order = Order.new(0, frames, profile.wind_down_frames, input)
	if not combat_clock.submit_order(target.id, order):
		return
	target.action_label = "pushback"
	target.part = ""
	target.aiming = false
	target.aiming_touch = false


func _fighter_by_id(participant_id: int) -> Fighter:
	for fighter: Fighter in _fighters:
		if fighter.id == participant_id:
			return fighter
	return null


func _move_input_from(value: Variant) -> MoveInput:
	if value == null or not (value is RefCounted):
		return null
	if (value as RefCounted).get_script() != MoveInput:
		return null
	return value as MoveInput


func _reaction_input_from(value: Variant) -> ReactionInput:
	if value == null or not (value is RefCounted):
		return null
	if (value as RefCounted).get_script() != ReactionInput:
		return null
	return value as ReactionInput


func _step_moves() -> void:
	for fighter: Fighter in _fighters:
		var phase: int = _clock.phase_of(fighter.id)
		var payload: Variant = _clock.payload_of(fighter.id)
		var move_input: MoveInput = _move_input_from(payload)
		if move_input != null and fighter.move_profile != null:
			if phase == Clock.Phase.STU:
				_step_turn(fighter, _heading_toward(fighter, move_input.destination), fighter.move_profile.turn_degrees_per_frame)
			elif phase == Clock.Phase.ADR:
				_step_slide(fighter, move_input.destination, fighter.move_profile.meters_per_frame(), true)
			continue
		var touch_input: TouchInput = _touch_input_from(payload)
		if touch_input != null and fighter.move_profile != null and phase == Clock.Phase.STU:
			_step_turn(fighter, touch_input.aim_yaw, fighter.move_profile.turn_degrees_per_frame)
			continue
		var ranged_input: RangedInput = _ranged_input_from(payload)
		if ranged_input != null and fighter.move_profile != null and phase == Clock.Phase.STU:
			_step_turn(fighter, ranged_input.aim_yaw, fighter.move_profile.turn_degrees_per_frame)
			continue
		var reaction: ReactionInput = _reaction_input_from(payload)
		if reaction != null and fighter.pushback_profile != null and phase == Clock.Phase.ADR:
			_share_push(fighter, reaction)
			_step_slide(fighter, reaction.destination, fighter.pushback_profile.meters_per_frame, false)


func _heading_toward(fighter: Fighter, destination: Vector3) -> float:
	var offset: Vector3 = destination - fighter.base_position
	offset.y = 0.0
	if offset.length() < 0.001:
		return fighter.yaw_degrees
	return rad_to_deg(atan2(offset.x, offset.z))


func _step_turn(fighter: Fighter, aim_yaw: float, degrees_per_frame: float) -> void:
	if _clock.time_left(fighter.id) <= 0:
		return
	var remaining_yaw: float = MoveProfile.shortest_yaw(fighter.yaw_degrees, aim_yaw)
	if absf(remaining_yaw) <= degrees_per_frame:
		fighter.yaw_degrees = aim_yaw
		return
	if remaining_yaw > 0.0:
		fighter.yaw_degrees += degrees_per_frame
	else:
		fighter.yaw_degrees -= degrees_per_frame
	fighter.yaw_degrees = wrapf(fighter.yaw_degrees, -180.0, 180.0)


func _step_slide(fighter: Fighter, destination: Vector3, meters_per_frame: float, face_travel: bool) -> void:
	var next: Vector3 = fighter.base_position
	var end_point: Vector3 = Vector3(destination.x, next.y, destination.z)
	var offset: Vector3 = end_point - next
	offset.y = 0.0
	var distance: float = offset.length()
	if distance < 0.001 or meters_per_frame <= 0.0:
		return
	var heading: float = rad_to_deg(atan2(offset.x, offset.z))
	var step_to: Vector3 = _slide_target(next, destination, meters_per_frame)
	fighter.base_position = _clear_bodies(fighter, next, step_to)
	if face_travel:
		fighter.yaw_degrees = heading


func _refresh_view() -> void:
	for fighter: Fighter in _fighters:
		var shown: Vector3 = fighter.base_position
		var phase: int = _clock.phase_of(fighter.id)
		var active_frames: int = _clock.active_of(fighter.id)
		if phase == Clock.Phase.ADR and _touch_input_from(_clock.payload_of(fighter.id)) != null and active_frames > 0:
			var remaining: float = float(_clock.time_left(fighter.id))
			var along: float = 1.0 - remaining / float(active_frames)
			var yaw: float = deg_to_rad(fighter.yaw_degrees)
			shown += Vector3(sin(yaw), 0.0, cos(yaw)) * sin(along * PI) * 0.6
		fighter.mesh.position = shown
		fighter.mesh.rotation_degrees = Vector3(0.0, fighter.yaw_degrees, 0.0)
		fighter.label.text = "%s  %s" % [fighter.who, _fighter_line(fighter, phase)]
	var lead: Fighter = _lead()
	var lead_phase: int = _clock.phase_of(lead.id)
	var aiming: bool = lead.aiming and lead_phase == Clock.Phase.WAITING
	var aiming_touch: bool = lead.aiming_touch and lead_phase == Clock.Phase.WAITING and lead.swing != null and lead.move_profile != null
	var aiming_shot: bool = lead.aiming_ranged and lead_phase == Clock.Phase.WAITING and lead.shot != null and lead.move_profile != null
	_aim.set_active(aiming and not lead.holding)
	_aim.set_hold(aiming and lead.holding, lead.held_point)
	var held_attack_visible: bool = lead.holding and not _attack_preview_spent(lead.id)
	_attack_aim.set_active((aiming_touch or aiming_shot) and not lead.holding)
	_attack_aim.set_hold((aiming_touch or aiming_shot) and held_attack_visible, lead.held_yaw)
	var targeted: Fighter = null
	var full_intent: bool = false
	if aiming_touch:
		var attack_origin: Vector3 = lead.base_position
		attack_origin.y = 0.0
		var arc: float = TouchProfile.turn_arc_degrees(lead.swing.startup_frames, lead.move_profile.turn_degrees_per_frame)
		_attack_aim.set_attack(attack_origin, lead.yaw_degrees, lead.swing.range_meters, arc, lead.swing.scope_degrees)
		targeted = _select_touch_target(lead, lead.swing, _attack_aim.aim_yaw())
		if targeted != null:
			full_intent = _center_meets_body(lead, targeted, lead.swing, _attack_aim.aim_yaw())
	elif aiming_shot:
		var shot_origin: Vector3 = lead.base_position
		shot_origin.y = 0.0
		var shot_arc: float = TouchProfile.turn_arc_degrees(lead.shot.startup_frames, lead.move_profile.turn_degrees_per_frame)
		_attack_aim.set_attack(shot_origin, lead.yaw_degrees, lead.shot.range_meters, shot_arc, lead.shot.scope_degrees)
		var shot_centers: PackedVector3Array = PackedVector3Array()
		var shot_radii: PackedFloat32Array = PackedFloat32Array()
		var shot_skip: int = -1
		for index: int in _fighters.size():
			var other: Fighter = _fighters[index]
			var shot_center: Vector3 = other.base_position
			shot_center.y = 0.0
			shot_centers.append(shot_center)
			shot_radii.append(other.body_radius)
			if other == lead:
				shot_skip = index
		var shot_mark: RangedProfile.Mark = RangedProfile.mark(shot_origin, _attack_aim.aim_yaw(), lead.shot.range_meters, shot_centers, shot_radii, shot_skip)
		if shot_mark.body_index >= 0:
			targeted = _fighters[shot_mark.body_index]
			full_intent = true
	if targeted == null:
		_attack_aim.set_target(Vector3.ZERO, 0.0, false)
	else:
		var ring_center: Vector3 = targeted.base_position
		ring_center.y = 0.0
		var ring_radius: float = targeted.body_radius * sqrt(2.0) + 0.06
		_attack_aim.set_target(ring_center, ring_radius, full_intent)
	if aiming:
		var origin: Vector3 = lead.base_position
		origin.y = 0.0
		var blocked_centers: PackedVector3Array = PackedVector3Array()
		var blocked_radii: PackedFloat32Array = PackedFloat32Array()
		for other: Fighter in _fighters:
			if other == lead:
				continue
			var blocked_center: Vector3 = other.base_position
			blocked_center.y = 0.0
			blocked_centers.append(blocked_center)
			blocked_radii.append(lead.body_radius + other.body_radius)
		_aim.set_move(origin, lead.yaw_degrees, lead.move_profile, blocked_centers, blocked_radii)
	_sync_previews()
	_sync_shot_trails()
	if _clock.is_paused():
		_state.texture = _pause_icon
	else:
		_state.texture = _play_icon
	_refresh_menu()
	_mark_waiting()
	_frame_waiting()


func _sheet_frame(sheet: Texture2D, at_x: int) -> AtlasTexture:
	var icon: AtlasTexture = AtlasTexture.new()
	icon.atlas = sheet
	icon.region = Rect2(at_x, 0, STATE_FRAME, STATE_FRAME)
	return icon


func _refresh_menu() -> void:
	var fighter: Fighter = _lead()
	var phase: int = _clock.phase_of(fighter.id)
	var step: String = "busy"
	if phase == Clock.Phase.WAITING and fighter.holding and (fighter.aiming or fighter.aiming_touch or fighter.aiming_ranged):
		step = "lock"
	elif phase == Clock.Phase.WAITING and fighter.aiming_ranged:
		step = "ranged"
	elif phase == Clock.Phase.WAITING and fighter.aiming_touch:
		step = "touch"
	elif phase == Clock.Phase.WAITING and fighter.aiming:
		step = "aim"
	elif phase == Clock.Phase.WAITING:
		step = "actions"
	if step != "lock":
		_stop_preview()
	if step == _menu_step:
		return
	_menu_step = step
	_clear_buttons()
	if step == "actions":
		_choice.text = ""
		_add_section("Head")
		var left_arm: VBoxContainer = _add_section("Left arm")
		_add_section_button(left_arm, "Punch", _choose_touch.bind("left arm"))
		var right_arm: VBoxContainer = _add_section("Right arm")
		_add_section_button(right_arm, "Shoot", _choose_ranged.bind("right arm"))
		var legs: VBoxContainer = _add_section("Legs")
		_add_section_button(legs, "Move", _choose_move)
		return
	if step == "aim":
		_choice.text = "Move"
		_add_button("Back", _cancel_aim)
		return
	if step == "touch":
		_choice.text = "Punch"
		_add_button("Back", _cancel_aim)
		return
	if step == "ranged":
		_choice.text = "Shoot"
		_add_button("Back", _cancel_aim)
		return
	if step == "lock":
		var lock_name: String = "Move"
		if fighter.aiming_ranged:
			lock_name = "Shoot"
		elif fighter.aiming_touch:
			lock_name = "Punch"
		_choice.text = lock_name
		_add_button("Preview", _toggle_preview)
		_add_button("Lock in", _lock_in)
		_add_button("Back", _release_hold)
		return
	_choice.text = fighter.action_label


func _mark_waiting() -> void:
	var waiting: Fighter = _lead()
	if _menu_step == "aim" or _menu_step == "touch" or _menu_step == "ranged" or _menu_step == "lock" or waiting == null:
		_await_ring.set_ring(Vector3.ZERO, 0.0)
		return
	if _clock.phase_of(waiting.id) != Clock.Phase.WAITING:
		_await_ring.set_ring(Vector3.ZERO, 0.0)
		return
	var ring_center: Vector3 = waiting.base_position
	ring_center.y = 0.0
	_await_ring.set_ring(ring_center, waiting.body_radius * sqrt(2.0) + 0.06)


func _frame_waiting() -> void:
	var ids: Array = _clock.waiting_ids()
	if ids.is_empty():
		_framed_id = -1
		return
	if _lead_id == _framed_id:
		return
	var waiting: Fighter = _lead()
	if waiting == null:
		return
	_framed_id = _lead_id
	_camera.frame_at(waiting.mesh.global_position)


func _scatter(roster: Array) -> void:
	var entropy: RandomNumberGenerator = RandomNumberGenerator.new()
	entropy.randomize()
	_layout_seed = entropy.randi()
	var roll: RandomNumberGenerator = RandomNumberGenerator.new()
	roll.seed = _layout_seed
	var placed: Array = []
	for fighter: Fighter in roster:
		var spot: Vector2 = _open_spot(roll, placed, fighter.body_radius)
		fighter.base_position = Vector3(spot.x, 0.5, spot.y)
		fighter.yaw_degrees = roll.randf_range(-180.0, 180.0)
		fighter.mesh.position = fighter.base_position
		fighter.mesh.rotation_degrees = Vector3(0.0, fighter.yaw_degrees, 0.0)
		placed.append(fighter)


func _open_spot(roll: RandomNumberGenerator, placed: Array, body_radius: float) -> Vector2:
	var spot: Vector2 = Vector2.ZERO
	var attempt: int = 0
	while attempt < 24:
		var angle: float = roll.randf() * TAU
		var distance: float = sqrt(roll.randf()) * SPAWN_RADIUS
		spot = Vector2(sin(angle), cos(angle)) * distance
		var clear: bool = true
		for other: Fighter in placed:
			var other_spot: Vector2 = Vector2(other.base_position.x, other.base_position.z)
			if other_spot.distance_to(spot) < body_radius + other.body_radius + SPAWN_GAP:
				clear = false
				break
		if clear:
			return spot
		attempt += 1
	return spot


func _sync_previews() -> void:
	var move_from: PackedVector3Array = PackedVector3Array()
	var move_to: PackedVector3Array = PackedVector3Array()
	var attack_from: PackedVector3Array = PackedVector3Array()
	var attack_yaws: PackedFloat32Array = PackedFloat32Array()
	var attack_ranges: PackedFloat32Array = PackedFloat32Array()
	var attack_scopes: PackedFloat32Array = PackedFloat32Array()
	for fighter: Fighter in _fighters:
		if _clock.phase_of(fighter.id) == Clock.Phase.WAITING:
			continue
		var move_input: MoveInput = _move_input_from(_clock.payload_of(fighter.id))
		if move_input != null:
			var origin: Vector3 = fighter.preview_origin
			origin.y = 0.0
			var destination: Vector3 = move_input.destination
			destination.y = 0.0
			move_from.append(origin)
			move_to.append(destination)
			continue
		var touch_input: TouchInput = _touch_input_from(_clock.payload_of(fighter.id))
		if touch_input != null:
			var touch: TouchProfile = _touch_profile(fighter, touch_input.part)
			if touch == null or _attack_mark_hidden(fighter):
				continue
			var attack_origin: Vector3 = fighter.preview_origin
			attack_origin.y = 0.0
			attack_from.append(attack_origin)
			attack_yaws.append(touch_input.aim_yaw)
			attack_ranges.append(touch.range_meters)
			attack_scopes.append(touch.scope_degrees)
			continue
		var ranged_input: RangedInput = _ranged_input_from(_clock.payload_of(fighter.id))
		if ranged_input == null:
			continue
		var shot: RangedProfile = _shot_profile(fighter, ranged_input.part)
		if shot == null or _attack_mark_hidden(fighter):
			continue
		var shot_origin: Vector3 = fighter.preview_origin
		shot_origin.y = 0.0
		attack_from.append(shot_origin)
		attack_yaws.append(ranged_input.aim_yaw)
		attack_ranges.append(shot.range_meters)
		attack_scopes.append(shot.scope_degrees)
	_aim.set_committed(move_from, move_to)
	_attack_aim.set_committed(attack_from, attack_yaws, attack_ranges, attack_scopes)


func _attack_mark_hidden(fighter: Fighter) -> bool:
	var phase: int = _clock.phase_of(fighter.id)
	if phase == Clock.Phase.ADR or phase == Clock.Phase.WND:
		return true
	return _attack_preview_spent(fighter.id)


func _attack_preview_spent(fighter_id: int) -> bool:
	if not _ghost_on:
		return false
	for body: GhostBody in _ghost_bodies:
		if body.fighter_id == fighter_id:
			return body.attack_mark_spent
	return false


func _spend_attack_mark(body: GhostBody) -> void:
	if _preview_clock == null or _preview_clock.phase_of(body.clock_id) == Clock.Phase.STU:
		return
	var payload: Variant = _preview_clock.payload_of(body.clock_id)
	if _touch_input_from(payload) == null and _ranged_input_from(payload) == null:
		return
	body.attack_mark_spent = true


func _sync_shot_trails() -> void:
	var starts: PackedVector3Array = PackedVector3Array()
	var ends: PackedVector3Array = PackedVector3Array()
	var stale: Array = []
	for fighter: Fighter in _fighters:
		var phase: int = _clock.phase_of(fighter.id)
		var input: RangedInput = _ranged_input_from(_clock.payload_of(fighter.id))
		if phase != Clock.Phase.ADR or input == null or not _shot_ends.has(fighter.id):
			if _shot_ends.has(fighter.id):
				stale.append(fighter.id)
			continue
		var trail_start: Vector3 = fighter.base_position
		trail_start.y = 0.0
		starts.append(trail_start)
		ends.append(_shot_ends[fighter.id] as Vector3)
	for fighter_id: int in stale:
		_shot_ends.erase(fighter_id)
	if _ghost_on and _preview_clock != null:
		for body: GhostBody in _ghost_bodies:
			if not body.show_trail:
				continue
			if _preview_clock.phase_of(body.clock_id) != Clock.Phase.ADR:
				continue
			if _ranged_input_from(_preview_clock.payload_of(body.clock_id)) == null:
				continue
			var ghost_start: Vector3 = body.position
			ghost_start.y = 0.0
			starts.append(ghost_start)
			ends.append(body.trail_end)
	_shot_trail.set_trails(starts, ends)


func _add_section(title: String) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_BEGIN
	column.add_theme_constant_override("separation", 4)
	var label: Label = Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(label)
	_options.add_child(column)
	return column


func _add_section_button(column: VBoxContainer, title: String, on_pressed: Callable) -> void:
	var button: Button = Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(120, 36)
	button.pressed.connect(on_pressed)
	column.add_child(button)


func _add_button(title: String, on_pressed: Callable) -> void:
	var button: Button = Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(120, 36)
	button.pressed.connect(on_pressed)
	_options.add_child(button)


func _clear_buttons() -> void:
	for child: Node in _options.get_children():
		_options.remove_child(child)
		child.queue_free()


func _fighter_line(fighter: Fighter, phase: int) -> String:
	var phase_name: String = _phase_name(phase)
	if phase == Clock.Phase.WAITING:
		return "waiting"
	return "%s  %s  %d" % [fighter.action_label, phase_name, _clock.time_left(fighter.id)]


func _phase_name(phase: int) -> String:
	match phase:
		Clock.Phase.WAITING:
			return "waiting"
		Clock.Phase.STU:
			return "start-up"
		Clock.Phase.ADR:
			return "active"
		Clock.Phase.WND:
			return "wind-down"
		_:
			return "unknown"


func _add_room() -> void:
	var world: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.015, 0.018)
	world.environment = env
	add_child(world)
	_add_surface("Floor", PlaneMesh.new(), Vector3(0, 0, 0), Vector3(0, 0, 0), Vector2(FLOOR_SIZE, FLOOR_SIZE), Color(0.4, 0.4, 0.4), true)


func _add_surface(node_name: String, mesh: PrimitiveMesh, at: Vector3, surface_euler: Vector3, size: Vector2, color: Color, tiled: bool) -> void:
	if mesh is PlaneMesh:
		(mesh as PlaneMesh).size = size
	elif mesh is QuadMesh:
		(mesh as QuadMesh).size = size
	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = node_name
	body.mesh = mesh
	body.position = at
	body.rotation_degrees = surface_euler
	var tiles: Vector2 = Vector2.ONE
	if tiled:
		tiles = size
	body.material_override = _grid_material(color, tiles, tiled)
	add_child(body)


func _clear_of_fighters(mover: Fighter, start: Vector3, end: Vector3) -> Vector3:
	var kept: Vector3 = end
	for other: Fighter in _fighters:
		if other == mover:
			continue
		var center: Vector3 = other.base_position
		center.y = 0.0
		var clearance: float = mover.body_radius + other.body_radius
		kept = Aim.stop_outside(start, kept, center, clearance, Aim.MARKER_RADIUS)
	return kept


func _slide_target(from: Vector3, destination: Vector3, meters_per_frame: float) -> Vector3:
	var end_point: Vector3 = Vector3(destination.x, from.y, destination.z)
	var offset: Vector3 = end_point - from
	offset.y = 0.0
	var distance: float = offset.length()
	if distance < 0.001 or distance <= meters_per_frame:
		return end_point
	var stepped: Vector3 = from + offset / distance * meters_per_frame
	stepped.y = from.y
	return stepped


func _share_push(pusher: Fighter, reaction: ReactionInput) -> void:
	var step_to: Vector3 = _slide_target(pusher.base_position, reaction.destination, pusher.pushback_profile.meters_per_frame)
	var blocker: Fighter = _first_blocker(pusher, pusher.base_position, step_to)
	if blocker == null:
		return
	var remaining: Vector3 = reaction.destination - pusher.base_position
	remaining.y = 0.0
	var between: Vector3 = blocker.base_position - pusher.base_position
	between.y = 0.0
	var normal: Vector3 = between
	if normal.length() < 0.0001:
		normal = remaining
	if normal.length() < 0.0001:
		return
	normal = normal.normalized()
	var pusher_into: float = remaining.dot(normal)
	if pusher_into <= 0.0001:
		return
	if not _can_take_push(blocker):
		return
	var blocker_into: float = _push_remaining(blocker, normal)
	if pusher_into <= blocker_into + 0.0001:
		return
	var shared: float = (pusher_into + blocker_into) * 0.5
	var revised: Vector3 = reaction.destination + normal * (shared - pusher_into)
	if not _give_push(blocker, normal * (shared - blocker_into)):
		return
	reaction.destination = revised


func _can_take_push(receiver: Fighter) -> bool:
	if receiver.pushback_profile == null or receiver.pushback_profile.meters_per_frame <= 0.0:
		return false
	if _clock.phase_of(receiver.id) == Clock.Phase.WAITING:
		return true
	return _reaction_input_from(_clock.payload_of(receiver.id)) != null


func _push_remaining(receiver: Fighter, normal: Vector3) -> float:
	var reaction: ReactionInput = _reaction_input_from(_clock.payload_of(receiver.id))
	if reaction == null:
		return 0.0
	var left: Vector3 = reaction.destination - receiver.base_position
	left.y = 0.0
	return left.dot(normal)


func _give_push(receiver: Fighter, added: Vector3) -> bool:
	added.y = 0.0
	if added.length() < 0.0001:
		return true
	var profile: PushbackProfile = receiver.pushback_profile
	var existing: ReactionInput = _reaction_input_from(_clock.payload_of(receiver.id))
	if existing != null:
		var revised: Vector3 = existing.destination + added
		revised.y = existing.destination.y
		existing.destination = revised
		var left: Vector3 = existing.destination - receiver.base_position
		left.y = 0.0
		_clock.extend_active(receiver.id, ceili(left.length() / profile.meters_per_frame))
		receiver.action_label = "pushback"
		return true
	if _clock.phase_of(receiver.id) != Clock.Phase.WAITING:
		return false
	var distance: float = added.length()
	var frames: int = ceili(distance / profile.meters_per_frame)
	if frames <= 0:
		return false
	var input: ReactionInput = ReactionInput.new()
	input.kind = ActionKind.Kind.REACTION
	input.destination = receiver.base_position + added
	var order: Order = Order.new(0, frames, profile.wind_down_frames, input)
	if not _clock.submit_order(receiver.id, order):
		return false
	receiver.action_label = "pushback"
	receiver.part = ""
	receiver.aiming = false
	receiver.aiming_touch = false
	return true


func _first_blocker(mover: Fighter, start: Vector3, end: Vector3) -> Fighter:
	var chosen: Fighter = null
	var nearest: float = start.distance_to(end)
	for other: Fighter in _fighters:
		if other == mover:
			continue
		var center: Vector3 = other.base_position
		center.y = 0.0
		var stopped: Vector3 = Aim.stop_before(start, end, center, mover.body_radius + other.body_radius)
		var span: float = start.distance_to(stopped)
		if span < nearest - 0.0001:
			nearest = span
			chosen = other
	return chosen


func _clear_bodies(mover: Fighter, start: Vector3, end: Vector3) -> Vector3:
	var kept: Vector3 = end
	for other: Fighter in _fighters:
		if other == mover:
			continue
		var center: Vector3 = other.base_position
		center.y = 0.0
		kept = Aim.stop_before(start, kept, center, mover.body_radius + other.body_radius)
	return kept


func _add_fighter(who: String, at: Vector3, color: Color, holds_time: bool) -> Fighter:
	var body: Node3D = Node3D.new()
	body.name = who
	body.position = at
	var material: StandardMaterial3D = _grid_material(color, Vector2.ONE, false)
	_add_cube_face(body, "Front", Vector3(0, 0, 0.5), Vector3(0, 0, 0), material)
	_add_cube_face(body, "Back", Vector3(0, 0, -0.5), Vector3(0, 180, 0), material)
	_add_cube_face(body, "Right", Vector3(0.5, 0, 0), Vector3(0, 90, 0), material)
	_add_cube_face(body, "Left", Vector3(-0.5, 0, 0), Vector3(0, -90, 0), material)
	_add_cube_face(body, "Top", Vector3(0, 0.5, 0), Vector3(-90, 0, 0), material)
	_add_cube_face(body, "Bottom", Vector3(0, -0.5, 0), Vector3(90, 0, 0), material)
	var label: Label3D = Label3D.new()
	label.position = Vector3(0, 0.85, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.002
	label.font_size = 8
	label.outline_size = 2
	label.modulate = Color.WHITE
	body.add_child(label)
	add_child(body)
	var fighter: Fighter = Fighter.new()
	fighter.who = who
	fighter.id = _clock.add_participant(holds_time)
	fighter.mesh = body
	fighter.label = label
	fighter.base_position = at
	fighter.move_profile = MoveProfile.new()
	fighter.left_touch = TouchProfile.new()
	fighter.right_touch = TouchProfile.new()
	fighter.shot_profile = RangedProfile.new()
	fighter.pushback_profile = PushbackProfile.new()
	return fighter


func _add_cube_face(body: Node3D, face_name: String, at: Vector3, surface_euler: Vector3, material: Material) -> void:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	var face: MeshInstance3D = MeshInstance3D.new()
	face.name = face_name
	face.mesh = quad
	face.position = at
	face.rotation_degrees = surface_euler
	face.material_override = material
	body.add_child(face)


func _grid_material(color: Color, tiles: Vector2, tiled: bool) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_texture = GRID
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.uv1_scale = Vector3(tiles.x, tiles.y, 1)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.set_flag(BaseMaterial3D.FLAG_USE_TEXTURE_REPEAT, tiled)
	return material


func _toggle_preview() -> void:
	if _ghost_on:
		_stop_preview()
		return
	var window: int = _selected_window()
	if window <= 0:
		return
	if not _arm_preview():
		return
	_ghost_window = window
	_ghost_frame = 0
	_ghost_on = true


func _stop_preview() -> void:
	if not _ghost_on and _ghost_meshes.is_empty() and _ghost_bodies.is_empty():
		return
	_ghost_on = false
	_ghost_window = 0
	_ghost_frame = 0
	_clear_preview_sim()


func _advance_ghosts() -> void:
	if _menu_step != "lock":
		_stop_preview()
		return
	if _ghost_frame >= _ghost_window + GHOST_HOLD_FRAMES:
		if not _arm_preview():
			_stop_preview()
			return
		_ghost_frame = 0
	if _ghost_frame < _ghost_window:
		_preview_step()
	_ghost_frame += 1
	_show_ghosts()


func _selected_window() -> int:
	var fighter: Fighter = _lead()
	if fighter == null or not fighter.holding:
		return 0
	if fighter.aiming:
		var aimed: MoveAim = _aimed_move(fighter, fighter.held_point)
		if not aimed.accepted:
			return 0
		return aimed.startup + aimed.travel
	if fighter.aiming_touch and fighter.swing != null:
		return fighter.swing.startup_frames + fighter.swing.active_frames + fighter.swing.wind_down_frames
	if fighter.aiming_ranged and fighter.shot != null:
		return fighter.shot.startup_frames + fighter.shot.active_frames + fighter.shot.wind_down_frames
	return 0


func _aimed_move(fighter: Fighter, point: Vector3) -> MoveAim:
	var aimed: MoveAim = MoveAim.new()
	var profile: MoveProfile = fighter.move_profile
	if profile == null:
		return aimed
	var step_length: float = profile.meters_per_frame()
	if step_length <= 0.0:
		return aimed
	var flat_start: Vector3 = fighter.base_position
	flat_start.y = 0.0
	var flat_end: Vector3 = point
	flat_end.y = 0.0
	var offset: Vector3 = flat_end - flat_start
	var distance: float = offset.length()
	if distance < 0.05:
		return aimed
	var aim_yaw: float = rad_to_deg(atan2(offset.x, offset.z))
	var turn: float = MoveProfile.shortest_yaw(fighter.yaw_degrees, aim_yaw)
	var limit: float = profile.reach_at(turn)
	if limit < 0.05:
		return aimed
	if distance > limit:
		offset = offset * (limit / distance)
		flat_end = flat_start + offset
	flat_end = _clear_of_fighters(fighter, flat_start, flat_end)
	offset = flat_end - flat_start
	distance = offset.length()
	if distance < 0.05:
		return aimed
	aim_yaw = rad_to_deg(atan2(offset.x, offset.z))
	turn = MoveProfile.shortest_yaw(fighter.yaw_degrees, aim_yaw)
	var travel: int = ceili(distance / step_length)
	if travel <= 0:
		return aimed
	aimed.accepted = true
	aimed.destination = Vector3(flat_end.x, 0.0, flat_end.z)
	aimed.startup = profile.turn_frames(turn)
	aimed.travel = travel
	return aimed


func _arm_preview() -> bool:
	_clear_preview_sim()
	_preview_clock = Clock.new()
	var armed: int = 0
	for fighter: Fighter in _fighters:
		var body: GhostBody = GhostBody.new()
		body.fighter_id = fighter.id
		body.clock_id = _preview_clock.add_participant(false)
		body.position = fighter.base_position
		body.yaw = fighter.yaw_degrees
		body.body_radius = fighter.body_radius
		_ghost_bodies.append(body)
		if _place_preview_order(body, fighter):
			_ensure_ghost_mesh(body)
			_spend_attack_mark(body)
			armed += 1
	return armed > 0


func _place_preview_order(body: GhostBody, fighter: Fighter) -> bool:
	if fighter == _lead() and fighter.holding:
		var selected: Order = _preview_selection_order(fighter)
		if selected == null:
			return false
		return _preview_clock.submit_order(body.clock_id, selected)
	if _clock.phase_of(fighter.id) == Clock.Phase.WAITING:
		return false
	var copied: Order = _copied_preview_order(fighter)
	if copied == null:
		return false
	return _preview_clock.adopt_order(body.clock_id, copied, _clock.phase_of(fighter.id), _clock.time_left(fighter.id))


func _preview_selection_order(fighter: Fighter) -> Order:
	if fighter.aiming and fighter.move_profile != null:
		var aimed: MoveAim = _aimed_move(fighter, fighter.held_point)
		if not aimed.accepted:
			return null
		var move_input: MoveInput = MoveInput.new()
		move_input.kind = ActionKind.Kind.MOVE
		move_input.part = fighter.part
		move_input.destination = aimed.destination
		return Order.new(aimed.startup, aimed.travel, 0, move_input)
	if fighter.aiming_touch and fighter.swing != null and fighter.move_profile != null:
		var touch: TouchProfile = fighter.swing
		var arc: float = TouchProfile.turn_arc_degrees(touch.startup_frames, fighter.move_profile.turn_degrees_per_frame)
		var touch_input: TouchInput = TouchInput.new()
		touch_input.kind = ActionKind.Kind.TOUCH
		touch_input.part = fighter.part
		touch_input.aim_yaw = TouchProfile.clamp_aim_yaw(fighter.yaw_degrees, fighter.held_yaw, arc)
		return Order.new(touch.startup_frames, touch.active_frames, touch.wind_down_frames, touch_input, Callable(self, "_preview_touch_opened"))
	if fighter.aiming_ranged and fighter.shot != null and fighter.move_profile != null:
		var shot: RangedProfile = fighter.shot
		var shot_arc: float = TouchProfile.turn_arc_degrees(shot.startup_frames, fighter.move_profile.turn_degrees_per_frame)
		var ranged_input: RangedInput = RangedInput.new()
		ranged_input.kind = ActionKind.Kind.RANGED
		ranged_input.part = fighter.part
		ranged_input.aim_yaw = TouchProfile.clamp_aim_yaw(fighter.yaw_degrees, fighter.held_yaw, shot_arc)
		return Order.new(shot.startup_frames, shot.active_frames, shot.wind_down_frames, ranged_input, Callable(self, "_preview_ranged_opened"))
	return null


func _copied_preview_order(fighter: Fighter) -> Order:
	var payload: Variant = _clock.payload_of(fighter.id)
	var active_frames: int = _clock.active_of(fighter.id)
	var wind_down: int = _clock.wind_down_of(fighter.id)
	var move_input: MoveInput = _move_input_from(payload)
	if move_input != null:
		var move_copy: MoveInput = MoveInput.new()
		move_copy.kind = move_input.kind
		move_copy.part = move_input.part
		move_copy.destination = move_input.destination
		return Order.new(0, active_frames, wind_down, move_copy)
	var touch_input: TouchInput = _touch_input_from(payload)
	if touch_input != null:
		var touch_copy: TouchInput = TouchInput.new()
		touch_copy.kind = touch_input.kind
		touch_copy.part = touch_input.part
		touch_copy.aim_yaw = touch_input.aim_yaw
		return Order.new(0, active_frames, wind_down, touch_copy, Callable(self, "_preview_touch_opened"))
	var ranged_input: RangedInput = _ranged_input_from(payload)
	if ranged_input != null:
		var ranged_copy: RangedInput = RangedInput.new()
		ranged_copy.kind = ranged_input.kind
		ranged_copy.part = ranged_input.part
		ranged_copy.aim_yaw = ranged_input.aim_yaw
		return Order.new(0, active_frames, wind_down, ranged_copy, Callable(self, "_preview_ranged_opened"))
	var reaction: ReactionInput = _reaction_input_from(payload)
	if reaction != null:
		var reaction_copy: ReactionInput = ReactionInput.new()
		reaction_copy.kind = reaction.kind
		reaction_copy.destination = reaction.destination
		return Order.new(0, active_frames, wind_down, reaction_copy)
	return null


func _clear_preview_sim() -> void:
	_preview_clock = null
	_ghost_bodies = []
	for node: Variant in _ghost_meshes.values():
		if node is Node3D:
			var mesh: Node3D = node as Node3D
			mesh.visible = false
			mesh.queue_free()
	_ghost_meshes.clear()


func _preview_step() -> void:
	for body: GhostBody in _ghost_bodies:
		_preview_motion(body)
	if _preview_clock != null:
		_preview_clock.tick(1)


func _preview_motion(body: GhostBody) -> void:
	var fighter: Fighter = _fighter_by_id(body.fighter_id)
	if fighter == null or _preview_clock == null:
		return
	var phase: int = _preview_clock.phase_of(body.clock_id)
	var payload: Variant = _preview_clock.payload_of(body.clock_id)
	var move_input: MoveInput = _move_input_from(payload)
	if move_input != null and fighter.move_profile != null:
		if phase == Clock.Phase.STU:
			_preview_turn(body, _preview_heading(body, move_input.destination), fighter.move_profile.turn_degrees_per_frame)
		elif phase == Clock.Phase.ADR:
			_preview_slide(body, move_input.destination, fighter.move_profile.meters_per_frame(), true)
		return
	var touch_input: TouchInput = _touch_input_from(payload)
	if touch_input != null and fighter.move_profile != null and phase == Clock.Phase.STU:
		_preview_turn(body, touch_input.aim_yaw, fighter.move_profile.turn_degrees_per_frame)
		return
	var ranged_input: RangedInput = _ranged_input_from(payload)
	if ranged_input != null and fighter.move_profile != null and phase == Clock.Phase.STU:
		_preview_turn(body, ranged_input.aim_yaw, fighter.move_profile.turn_degrees_per_frame)
		return
	var reaction: ReactionInput = _reaction_input_from(payload)
	if reaction != null and fighter.pushback_profile != null and phase == Clock.Phase.ADR:
		_preview_share(body, reaction)
		_preview_slide(body, reaction.destination, fighter.pushback_profile.meters_per_frame, false)


func _preview_turn(body: GhostBody, aim_yaw: float, degrees_per_frame: float) -> void:
	if _preview_clock.time_left(body.clock_id) <= 0 or degrees_per_frame <= 0.0:
		return
	var remaining_yaw: float = MoveProfile.shortest_yaw(body.yaw, aim_yaw)
	if absf(remaining_yaw) <= degrees_per_frame:
		body.yaw = aim_yaw
		return
	if remaining_yaw > 0.0:
		body.yaw += degrees_per_frame
	else:
		body.yaw -= degrees_per_frame
	body.yaw = wrapf(body.yaw, -180.0, 180.0)


func _preview_heading(body: GhostBody, destination: Vector3) -> float:
	var offset: Vector3 = destination - body.position
	offset.y = 0.0
	if offset.length() < 0.001:
		return body.yaw
	return rad_to_deg(atan2(offset.x, offset.z))


func _preview_slide(body: GhostBody, destination: Vector3, meters_per_frame: float, face_travel: bool) -> void:
	var end_point: Vector3 = Vector3(destination.x, body.position.y, destination.z)
	var offset: Vector3 = end_point - body.position
	offset.y = 0.0
	var distance: float = offset.length()
	if distance < 0.001 or meters_per_frame <= 0.0:
		return
	var heading: float = rad_to_deg(atan2(offset.x, offset.z))
	var step_to: Vector3 = _slide_target(body.position, destination, meters_per_frame)
	body.position = _preview_clear(body, body.position, step_to)
	if face_travel:
		body.yaw = heading


func _preview_clear(mover: GhostBody, start: Vector3, end: Vector3) -> Vector3:
	var kept: Vector3 = end
	for other: GhostBody in _ghost_bodies:
		if other == mover:
			continue
		var center: Vector3 = other.position
		center.y = 0.0
		kept = Aim.stop_before(start, kept, center, mover.body_radius + other.body_radius)
	return kept


func _preview_share(body: GhostBody, reaction: ReactionInput) -> void:
	var fighter: Fighter = _fighter_by_id(body.fighter_id)
	if fighter == null or fighter.pushback_profile == null:
		return
	var step_to: Vector3 = _slide_target(body.position, reaction.destination, fighter.pushback_profile.meters_per_frame)
	var blocker: GhostBody = _preview_first_blocker(body, body.position, step_to)
	if blocker == null:
		return
	var remaining: Vector3 = reaction.destination - body.position
	remaining.y = 0.0
	var between: Vector3 = blocker.position - body.position
	between.y = 0.0
	var normal: Vector3 = between
	if normal.length() < 0.0001:
		normal = remaining
	if normal.length() < 0.0001:
		return
	normal = normal.normalized()
	var pusher_into: float = remaining.dot(normal)
	if pusher_into <= 0.0001:
		return
	if not _preview_can_take(blocker):
		return
	var blocker_into: float = _preview_push_remaining(blocker, normal)
	if pusher_into <= blocker_into + 0.0001:
		return
	var shared: float = (pusher_into + blocker_into) * 0.5
	var revised: Vector3 = reaction.destination + normal * (shared - pusher_into)
	if not _preview_give(blocker, normal * (shared - blocker_into)):
		return
	reaction.destination = revised


func _preview_first_blocker(mover: GhostBody, start: Vector3, end: Vector3) -> GhostBody:
	var chosen: GhostBody = null
	var nearest: float = start.distance_to(end)
	for other: GhostBody in _ghost_bodies:
		if other == mover:
			continue
		var center: Vector3 = other.position
		center.y = 0.0
		var stopped: Vector3 = Aim.stop_before(start, end, center, mover.body_radius + other.body_radius)
		var span: float = start.distance_to(stopped)
		if span < nearest - 0.0001:
			nearest = span
			chosen = other
	return chosen


func _preview_can_take(receiver: GhostBody) -> bool:
	var fighter: Fighter = _fighter_by_id(receiver.fighter_id)
	if fighter == null or fighter.pushback_profile == null or fighter.pushback_profile.meters_per_frame <= 0.0:
		return false
	if _preview_clock.phase_of(receiver.clock_id) == Clock.Phase.WAITING:
		return true
	return _reaction_input_from(_preview_clock.payload_of(receiver.clock_id)) != null


func _preview_push_remaining(receiver: GhostBody, normal: Vector3) -> float:
	var reaction: ReactionInput = _reaction_input_from(_preview_clock.payload_of(receiver.clock_id))
	if reaction == null:
		return 0.0
	var left: Vector3 = reaction.destination - receiver.position
	left.y = 0.0
	return left.dot(normal)


func _preview_give(receiver: GhostBody, added: Vector3) -> bool:
	added.y = 0.0
	if added.length() < 0.0001:
		return true
	var fighter: Fighter = _fighter_by_id(receiver.fighter_id)
	if fighter == null or fighter.pushback_profile == null:
		return false
	var profile: PushbackProfile = fighter.pushback_profile
	var existing: ReactionInput = _reaction_input_from(_preview_clock.payload_of(receiver.clock_id))
	if existing != null:
		var revised: Vector3 = existing.destination + added
		revised.y = existing.destination.y
		existing.destination = revised
		var left: Vector3 = existing.destination - receiver.position
		left.y = 0.0
		_preview_clock.extend_active(receiver.clock_id, ceili(left.length() / profile.meters_per_frame))
		_ensure_ghost_mesh(receiver)
		return true
	if _preview_clock.phase_of(receiver.clock_id) != Clock.Phase.WAITING:
		return false
	var distance: float = added.length()
	var frames: int = ceili(distance / profile.meters_per_frame)
	if frames <= 0:
		return false
	var input: ReactionInput = ReactionInput.new()
	input.kind = ActionKind.Kind.REACTION
	input.destination = receiver.position + added
	var order: Order = Order.new(0, frames, profile.wind_down_frames, input)
	if not _preview_clock.submit_order(receiver.clock_id, order):
		return false
	_ensure_ghost_mesh(receiver)
	return true


func _preview_touch_opened(preview_clock: Clock, clock_id: int) -> Variant:
	if preview_clock != _preview_clock:
		return null
	var attacker: GhostBody = _ghost_body_by_clock(clock_id)
	if attacker == null:
		return null
	var fighter: Fighter = _fighter_by_id(attacker.fighter_id)
	var input: TouchInput = _touch_input_from(preview_clock.payload_of(clock_id))
	if fighter == null or input == null:
		return null
	var touch: TouchProfile = _touch_profile(fighter, input.part)
	if touch == null:
		return null
	var target: GhostBody = _preview_touch_target(attacker, touch, input.aim_yaw)
	if target != null:
		_preview_start_pushback(attacker, target, touch.pushback_strength)
	attacker.attack_mark_spent = true
	return null


func _preview_ranged_opened(preview_clock: Clock, clock_id: int) -> Variant:
	if preview_clock != _preview_clock:
		return null
	var attacker: GhostBody = _ghost_body_by_clock(clock_id)
	if attacker == null:
		return null
	var fighter: Fighter = _fighter_by_id(attacker.fighter_id)
	var input: RangedInput = _ranged_input_from(preview_clock.payload_of(clock_id))
	if fighter == null or input == null:
		return null
	var shot: RangedProfile = _shot_profile(fighter, input.part)
	if shot == null:
		return null
	var centers: PackedVector3Array = PackedVector3Array()
	var radii: PackedFloat32Array = PackedFloat32Array()
	var skip: int = -1
	for index: int in _ghost_bodies.size():
		var other: GhostBody = _ghost_bodies[index]
		var center: Vector3 = other.position
		center.y = 0.0
		centers.append(center)
		radii.append(other.body_radius)
		if other == attacker:
			skip = index
	var shot_mark: RangedProfile.Mark = RangedProfile.mark(attacker.position, input.aim_yaw, shot.range_meters, centers, radii, skip)
	attacker.trail_end = shot_mark.end
	attacker.show_trail = true
	attacker.attack_mark_spent = true
	return null


func _preview_touch_target(attacker: GhostBody, touch: TouchProfile, aim_yaw: float) -> GhostBody:
	var chosen: GhostBody = null
	var chosen_off: float = 0.0
	var chosen_distance: float = 0.0
	for other: GhostBody in _ghost_bodies:
		if other == attacker:
			continue
		var gap: float = _flat_between(attacker.position, other.position).length()
		if gap > touch.range_meters + other.body_radius:
			continue
		var off_center: float = _off_center(attacker.position, other.position, other.body_radius, aim_yaw)
		if off_center > touch.scope_degrees:
			continue
		var nearer_center: bool = chosen == null or off_center < chosen_off - SAME_CENTERING_DEGREES
		var same_center: bool = chosen != null and absf(off_center - chosen_off) <= SAME_CENTERING_DEGREES
		if nearer_center or (same_center and gap < chosen_distance):
			chosen = other
			chosen_off = off_center
			chosen_distance = gap
	return chosen


func _flat_between(from_point: Vector3, to_point: Vector3) -> Vector3:
	var offset: Vector3 = to_point - from_point
	offset.y = 0.0
	return offset


func _preview_start_pushback(attacker: GhostBody, target: GhostBody, strength: float) -> void:
	var fighter: Fighter = _fighter_by_id(target.fighter_id)
	if fighter == null:
		return
	var profile: PushbackProfile = fighter.pushback_profile
	if profile == null or strength <= 0.0 or profile.meters_per_strength <= 0.0 or profile.meters_per_frame <= 0.0:
		return
	var push_meters: float = strength * profile.meters_per_strength
	var away: Vector3 = _flat_between(attacker.position, target.position)
	if away.length_squared() < 0.0001:
		var yaw: float = deg_to_rad(attacker.yaw)
		away = Vector3(sin(yaw), 0.0, cos(yaw))
	else:
		away = away.normalized()
	var frames: int = ceili(push_meters / profile.meters_per_frame)
	if frames <= 0:
		return
	var input: ReactionInput = ReactionInput.new()
	input.kind = ActionKind.Kind.REACTION
	input.destination = target.position + away * push_meters
	var order: Order = Order.new(0, frames, profile.wind_down_frames, input)
	if not _preview_clock.submit_order(target.clock_id, order):
		return
	_ensure_ghost_mesh(target)


func _ghost_body_by_clock(clock_id: int) -> GhostBody:
	for body: GhostBody in _ghost_bodies:
		if body.clock_id == clock_id:
			return body
	return null


func _ensure_ghost_mesh(body: GhostBody) -> void:
	if _ghost_meshes.has(body.fighter_id):
		return
	var fighter: Fighter = _fighter_by_id(body.fighter_id)
	if fighter == null:
		return
	_ghost_meshes[body.fighter_id] = _add_ghost_body(fighter)


func _show_ghosts() -> void:
	for body: GhostBody in _ghost_bodies:
		var mesh: Node3D = _ghost_meshes.get(body.fighter_id, null) as Node3D
		if mesh == null:
			continue
		mesh.position = _preview_shown(body)
		mesh.rotation_degrees = Vector3(0.0, body.yaw, 0.0)


func _preview_shown(body: GhostBody) -> Vector3:
	var shown: Vector3 = body.position
	if _preview_clock == null:
		return shown
	var phase: int = _preview_clock.phase_of(body.clock_id)
	var active_frames: int = _preview_clock.active_of(body.clock_id)
	if phase == Clock.Phase.ADR and _touch_input_from(_preview_clock.payload_of(body.clock_id)) != null and active_frames > 0:
		var remaining: float = float(_preview_clock.time_left(body.clock_id))
		var along: float = 1.0 - remaining / float(active_frames)
		var yaw: float = deg_to_rad(body.yaw)
		shown += Vector3(sin(yaw), 0.0, cos(yaw)) * sin(along * PI) * 0.6
	return shown




func _add_ghost_body(fighter: Fighter) -> Node3D:
	var body: Node3D = Node3D.new()
	body.name = "Ghost%s" % fighter.id
	var material: StandardMaterial3D = _ghost_material(_body_color(fighter))
	_add_cube_face(body, "Front", Vector3(0, 0, 0.5), Vector3(0, 0, 0), material)
	_add_cube_face(body, "Back", Vector3(0, 0, -0.5), Vector3(0, 180, 0), material)
	_add_cube_face(body, "Right", Vector3(0.5, 0, 0), Vector3(0, 90, 0), material)
	_add_cube_face(body, "Left", Vector3(-0.5, 0, 0), Vector3(0, -90, 0), material)
	_add_cube_face(body, "Top", Vector3(0, 0.5, 0), Vector3(-90, 0, 0), material)
	_add_cube_face(body, "Bottom", Vector3(0, -0.5, 0), Vector3(90, 0, 0), material)
	add_child(body)
	return body


func _body_color(fighter: Fighter) -> Color:
	var front: MeshInstance3D = fighter.mesh.get_node_or_null("Front") as MeshInstance3D
	if front != null and front.material_override is StandardMaterial3D:
		return (front.material_override as StandardMaterial3D).albedo_color
	return Color.WHITE


func _ghost_material(color: Color) -> StandardMaterial3D:
	var faded: Color = color
	faded.a = 0.4
	var material: StandardMaterial3D = _grid_material(faded, Vector2.ONE, false)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


class MoveAim extends RefCounted:
	var accepted: bool = false
	var destination: Vector3 = Vector3.ZERO
	var startup: int = 0
	var travel: int = 0


class GhostBody extends RefCounted:
	var fighter_id: int = 0
	var clock_id: int = 0
	var position: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	var body_radius: float = 0.5
	var trail_end: Vector3 = Vector3.ZERO
	var show_trail: bool = false
	var attack_mark_spent: bool = false


class Fighter extends RefCounted:
	var who: String = ""
	var id: int = 0
	var mesh: Node3D
	var label: Label3D
	var yaw_degrees: float = 0.0
	var base_position: Vector3 = Vector3.ZERO
	var part: String = ""
	var aiming: bool = false
	var aiming_touch: bool = false
	var aiming_ranged: bool = false
	var holding: bool = false
	var held_point: Vector3 = Vector3.ZERO
	var held_yaw: float = 0.0
	var preview_origin: Vector3 = Vector3.ZERO
	var action_label: String = ""
	var move_profile: MoveProfile
	var left_touch: TouchProfile
	var right_touch: TouchProfile
	var shot_profile: RangedProfile
	var swing: TouchProfile
	var shot: RangedProfile
	var pushback_profile: PushbackProfile
	var body_radius: float = 0.5
