extends RigidBody2D

@export var road_path: Path2D
@export var engine_force := 250.0
@export var steer_torque := 4000.0
@export var max_speed := 500.0
@export var slide := 0.8

var crashed := false

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
    # reset to closest position on path after leaving the road
    if crashed:
        var local_pos := road_path.to_local(state.transform.origin)
        var offset := road_path.curve.get_closest_offset(local_pos)
        var t := road_path.curve.sample_baked_with_rotation(offset)
        state.transform = (road_path.global_transform * t).rotated_local(PI / 2)
        state.linear_velocity = Vector2.ZERO
        state.angular_velocity = 0.0
        crashed = false
        return

    var forward := -state.transform.y.normalized()
    var right := state.transform.x.normalized()
    var forward_speed := state.linear_velocity.dot(forward)
    var side_speed := state.linear_velocity.dot(right)

    # gas and brake/reverse, engine fades out towards max speed
    var throttle := Input.get_axis("ui_down", "ui_up")
    var power := clampf(1.0 - forward_speed * throttle / max_speed, 0.0, 1.0)
    state.apply_central_force(forward * engine_force * throttle * power)

    # steering
    var steer := Input.get_axis("ui_left", "ui_right")
    state.apply_torque(steer * steer_torque)

    # tires grip sideways: keep forward motion, drop most sideways sliding
    state.linear_velocity = forward * forward_speed + right * side_speed * slide


func _on_road_body_exited(body: Node2D) -> void:
    if body == self:
        crashed = true
