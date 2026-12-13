extends RigidBody2D

@export var road_path: Path2D
@export var track_sprite: Sprite2D
@export var grass_sprite: Sprite2D
@export var engine_force := 250.0
@export var steer_torque := 4000.0
@export var max_speed := 500.0
@export var slide := 0.8
@export var grass_max_speed := 200.0
@export var grass_drag := 2.0

var track_mask: BitMap
var grass_mask: BitMap


func _ready() -> void:
    track_mask = _make_mask(track_sprite)
    grass_mask = _make_mask(grass_sprite)


func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
    var pos := state.transform.origin
    var on_track := _is_on(track_sprite, track_mask, pos)
    var on_grass := not on_track and _is_on(grass_sprite, grass_mask, pos)

    # neither track nor grass: crash, back to the closest point on the path
    if not on_track and not on_grass:
        _respawn(state)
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


func _respawn(state: PhysicsDirectBodyState2D) -> void:
    var local_pos := road_path.to_local(state.transform.origin)
    var offset := road_path.curve.get_closest_offset(local_pos)
    var t := road_path.curve.sample_baked_with_rotation(offset)
    state.transform = (road_path.global_transform * t).rotated_local(PI / 2)
    state.linear_velocity = Vector2.ZERO
    state.angular_velocity = 0.0


# opaque pixels of the sprite's image = true
func _make_mask(sprite: Sprite2D) -> BitMap:
    var mask := BitMap.new()
    mask.create_from_image_alpha(sprite.texture.get_image())
    return mask


# check if the sprite is on an opaque pixel of the mask
func _is_on(sprite: Sprite2D, mask: BitMap, world_pos: Vector2) -> bool:
    var pixel := Vector2i((sprite.to_local(world_pos) - sprite.get_rect().position).floor())
    var size := mask.get_size()
    if pixel.x < 0 or pixel.y < 0 or pixel.x >= size.x or pixel.y >= size.y:
        return false
    return mask.get_bitv(pixel)
