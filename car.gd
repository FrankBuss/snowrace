extends RigidBody2D

enum RaceState { WAITING, RACING, FINISHED }

const CRASH_DELAY := 1000

@export var road_path: Path2D
@export var track_sprite: Sprite2D
@export var grass_sprite: Sprite2D
@export var time_label: Label
@export var best_label: Label
@export var engine_force := 250.0
@export var steer_torque := 4000.0
@export var max_speed := 500.0
@export var slide := 0.8
@export var grass_max_speed := 200.0
@export var grass_drag := 2.0

@onready var fire: CPUParticles2D = $fire
@onready var start_sound: AudioStreamPlayer = $StartSound
@onready var crash_sound: AudioStreamPlayer = $CrashSound
@onready var finish_sound: AudioStreamPlayer = $FinishSound

var race_state := RaceState.WAITING
var race_start := 0
var last_time := 0      # ms of the finished lap
var best_time := -1     # ms, -1 = no lap yet
var restart_requested := false

var crashed := false
var crash_time := 0
var respawn_transform: Transform2D
var start_transform: Transform2D

var track_mask: BitMap
var grass_mask: BitMap


func _ready() -> void:
    start_transform = global_transform
    track_mask = _make_mask(track_sprite)
    grass_mask = _make_mask(grass_sprite)


func _process(_delta: float) -> void:
    match race_state:
        RaceState.WAITING:
            time_label.text = "Time: " + _format_time(0)
        RaceState.RACING:
            time_label.text = "Time: " + _format_time(Time.get_ticks_msec() - race_start)
        RaceState.FINISHED:
            time_label.text = "Time: " + _format_time(last_time)
    best_label.text = "Best: " + ("--" if best_time < 0 else _format_time(best_time))


func _unhandled_input(event: InputEvent) -> void:
    # Space, Enter or gamepad A: restart (done in the next physics tick)
    if event.is_action_pressed("ui_accept"):
        restart_requested = true


func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
    if restart_requested:
        restart_requested = false
        _place(state, start_transform)
        crashed = false
        fire.emitting = false
        race_state = RaceState.WAITING
        return

    # after the finish: burn and roll out until restart
    if race_state == RaceState.FINISHED:
        return

    # crashed: burn and roll out, then respawn on the path
    if crashed:
        if Time.get_ticks_msec() - crash_time > CRASH_DELAY:
            _place(state, respawn_transform)
            crashed = false
            fire.emitting = false
        return

    var pos := state.transform.origin
    var on_track := _is_on(track_sprite, track_mask, pos)
    var on_grass := not on_track and _is_on(grass_sprite, grass_mask, pos)

    # neither track nor grass: crash
    if not on_track and not on_grass:
        crash()
        return

    # get current forward and side speed
    var forward := -state.transform.y.normalized()
    var right := state.transform.x.normalized()
    var forward_speed := state.linear_velocity.dot(forward)
    var side_speed := state.linear_velocity.dot(right)

    # gas and brake/reverse, engine fades out towards top speed
    var top_speed := max_speed if on_track else grass_max_speed
    var throttle := Input.get_axis("ui_down", "ui_up")
    var power := clampf(1.0 - forward_speed * throttle / top_speed, 0.0, 1.0)
    state.apply_central_force(forward * engine_force * throttle * power)

    # steering
    var steer := Input.get_axis("ui_left", "ui_right")
    state.apply_torque(steer * steer_torque)

    # limit sliding
    state.linear_velocity = forward * forward_speed + right * side_speed * slide

    # grass slows the car down
    if on_grass:
        state.linear_velocity *= maxf(0.0, 1.0 - grass_drag * state.step)


# teleport and stop the car
func _place(state: PhysicsDirectBodyState2D, t: Transform2D) -> void:
    state.transform = t
    state.linear_velocity = Vector2.ZERO
    state.angular_velocity = 0.0


func crash() -> void:
    crashed = true
    crash_time = Time.get_ticks_msec()
    var local_pos := road_path.to_local(global_position)
    var offset := road_path.curve.get_closest_offset(local_pos)
    var t := road_path.curve.sample_baked_with_rotation(offset)
    respawn_transform = (road_path.global_transform * t).rotated_local(PI / 2)
    fire.emitting = true
    crash_sound.play()


func _on_finish_body_entered(body: Node2D) -> void:
    if body != self or crashed:
        return
    match race_state:
        RaceState.WAITING:
            race_state = RaceState.RACING
            race_start = Time.get_ticks_msec()
            start_sound.play()
        RaceState.RACING:
            race_state = RaceState.FINISHED
            fire.emitting = true
            last_time = Time.get_ticks_msec() - race_start
            if best_time < 0 or last_time < best_time:
                best_time = last_time
            finish_sound.play()


# 75250 ms -> "1:15.25"
func _format_time(ms: int) -> String:
    return "%d:%05.2f" % [floori(ms / 60000.0), (ms % 60000) / 1000.0]


# opaque pixels of the sprite's image = true
func _make_mask(sprite: Sprite2D) -> BitMap:
    var mask := BitMap.new()
    mask.create_from_image_alpha(sprite.texture.get_image())
    return mask


# check if the position is on an opaque pixel of the sprite
func _is_on(sprite: Sprite2D, mask: BitMap, world_pos: Vector2) -> bool:
    var pixel := Vector2i((sprite.to_local(world_pos) - sprite.get_rect().position).floor())
    var size := mask.get_size()
    if pixel.x < 0 or pixel.y < 0 or pixel.x >= size.x or pixel.y >= size.y:
        return false
    return mask.get_bitv(pixel)
