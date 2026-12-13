extends RigidBody2D

var thrust = Vector2(0, -250)
var torque = 20000
var crashed:bool
var initial_position:Vector2
var initial_rot:float
var rot_speed = 0.2
func _ready() -> void:
    initial_position = position
    initial_rot = rotation
    
func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
    if Input.is_action_pressed("ui_up"):
        state.apply_force(thrust.rotated(rotation))
    else:
        state.apply_force(Vector2())
    var rotation_direction = 0
    if Input.is_action_pressed("ui_right"):
        rotation_direction += rot_speed
    if Input.is_action_pressed("ui_left"):
        rotation_direction -= rot_speed
    state.apply_torque(rotation_direction * torque)
    if crashed:
        state.linear_velocity = Vector2.ZERO
        state.angular_velocity = 0
        position = initial_position
        rotation = initial_rot
        crashed = false

func _on_road_body_exited(body: Node2D) -> void:
    if body == self:
        crashed = true
