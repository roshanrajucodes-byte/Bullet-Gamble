extends CharacterBody3D

@export var speed := 5.0
@export var jump_force := 7.0
@export var jump_interval := 1.2
@export var detection_range := 20.0
@export var max_health := 30

@onready var sprite: AnimatedSprite3D = $AnimatedSprite3D


var player: Node3D
var jump_timer := 0.0
var health := 30

func _ready() -> void:
	add_to_group("enemy")
	health = max_health
	player = get_tree().get_first_node_in_group("player")

	if player == null:
		push_warning("Slime couldn't find a player in the 'player' group.")

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	if player:
		face_player()

		var distance := global_position.distance_to(player.global_position)

		if distance <= detection_range:
			jump_timer -= delta

			if jump_timer <= 0.0 and is_on_floor():
				hop_toward_player()
				jump_timer = jump_interval

	move_and_slide()

func face_player() -> void:
	var direction := player.global_position - sprite.global_position
	direction.y = 0.0

	if direction.length_squared() > 0.001:
		sprite.look_at(sprite.global_position + direction, Vector3.UP)

func hop_toward_player() -> void:
	var direction := player.global_position - global_position
	direction.y = 0.0
	direction = direction.normalized()

	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	velocity.y = jump_force


func take_damage(amount: int) -> void:
	health -= amount
	sprite.modulate = Color(3, 3, 3, 1)
	var tween := create_tween()
	tween.tween_property(sprite, "modulate", Color.WHITE, 0.12)
	if health <= 0:
		queue_free()
