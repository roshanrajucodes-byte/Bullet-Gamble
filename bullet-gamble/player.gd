extends CharacterBody3D


const SPEED = 5.0
const JUMP_VELOCITY = 4.5
const MOUSE_SENS = 0.01
@onready var neck: Node3D = $neck
@onready var gun: Node3D = $neck/Gun
@onready var cam: Camera3D = get_node_or_null("neck/Eyes")
@onready var body_mesh: MeshInstance3D = get_node_or_null("MeshInstance3D")
@onready var muzzle: Node3D = get_node_or_null("neck/Gun/Muzzle")
@onready var spin_point: Node3D = get_node_or_null("neck/Gun/SpinPoint")
@onready var bullet_row: HBoxContainer = $CanvasLayer/AmmoBox/Bullets
@onready var stamina_bar: Range = get_node_or_null("CanvasLayer/Stamina")

@export var bullet_texture: Texture2D
@export var laser_width := 0.08
@export var laser_time := 0.12

@export var flash_texture: Texture2D
@export var flash_size := 0.01
@export var flash_time := 0.05

@export var recoil_kick_up := 0.05
@export var recoil_kick_back := 0.08
@export var recoil_tilt := 0.35
@export var recoil_return := 12.0

@export var max_ammo := 6
@export var reload_time := 1.0
@export var bullet: Texture2D
@export var bullet_empty: Texture2D
@export var bullet_icon_size := Vector2(24, 48)

@export var spin_turns := 2
@export var spin_axis := Vector3(0, 0, 1)

@export var launch_force := 9.0
@export var launch_range := 4.0

@export var dash_speed := 24.0
@export var dash_time := 0.14
@export var max_stamina := 3.0
@export var stamina_regen := 1.2
@export var dash_jump_speed := 16.0
@export var dash_jump_up := 6.0
@export var air_control := 3.0
@export var dash_fov_kick := 14.0

var recoil := 0.0
var spin_angle := 0.0
var gun_rest_pos: Vector3
var gun_rest_rot: Vector3
var gun_rest_scale: Vector3
var spin_pivot: Vector3
var ammo := 6
var reloading := false
var ammo_icons: Array[TextureRect] = []

var dashing := false
var dash_id := 0
var dash_dir := Vector3.ZERO
var stamina := 3.0
var base_fov := 75.0

func shoot() -> void:
	if reloading:
		return
	if ammo <= 0:
		reload()
		return
	ammo -= 1
	update_ammo()

	var ray := $neck/RayCast3D
	var start: Vector3 = muzzle.global_position if muzzle else gun.global_position
	var end: Vector3 = ray.to_global(ray.target_position)
	if ray.is_colliding():
		end = ray.get_collision_point()
		var normal: Vector3 = ray.get_collision_normal()
		var dist := global_position.distance_to(end)
		if normal.y > 0.6 and dist < launch_range:
			var power := 1.0 - (dist / launch_range) * 0.5
			velocity.y = max(velocity.y, 0.0) + launch_force * power

	recoil = 1.0
	muzzle_flash(start)

	if ammo <= 0:
		reload()

	var length := start.distance_to(end)
	if length < 0.1:
		return

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.albedo_texture = bullet_texture
	mat.emission_enabled = true
	mat.emission_texture = bullet_texture
	mat.emission = Color.WHITE
	mat.emission_energy_multiplier = 3.0

	var quad := QuadMesh.new()
	quad.size = Vector2(length, laser_width)

	var laser := Node3D.new()
	get_tree().current_scene.add_child(laser)
	laser.global_position = start
	laser.look_at(end, Vector3.UP)

	var a := MeshInstance3D.new()
	a.mesh = quad
	a.material_override = mat
	a.basis = Basis(Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, -1, 0))
	a.position = Vector3(0, 0, -length / 2.0)
	laser.add_child(a)

	var b := MeshInstance3D.new()
	b.mesh = quad
	b.material_override = mat
	b.basis = Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0))
	b.position = Vector3(0, 0, -length / 2.0)
	laser.add_child(b)

	var tween := laser.create_tween().set_parallel(true)
	tween.tween_property(laser, "scale", Vector3(0.1, 0.1, 1.0), laser_time)
	tween.tween_property(mat, "albedo_color:a", 0.0, laser_time)
	tween.chain().tween_callback(laser.queue_free)

func dash() -> void:
	if dashing or stamina < 1.0:
		return
	stamina -= 1.0
	var input_dir := Input.get_vector("Left", "Right", "Up", "Down")
	dash_dir = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if dash_dir == Vector3.ZERO:
		dash_dir = -transform.basis.z
	dashing = true
	dash_id += 1
	var my_id := dash_id

	if cam:
		var fov_tween := create_tween()
		fov_tween.tween_property(cam, "fov", base_fov + dash_fov_kick, dash_time * 0.5)
		fov_tween.tween_property(cam, "fov", base_fov, 0.3)

	await get_tree().create_timer(dash_time).timeout
	if my_id == dash_id and dashing:
		dashing = false
		velocity.x = dash_dir.x * SPEED * 1.5
		velocity.z = dash_dir.z * SPEED * 1.5
		velocity.y = 0.0

func dash_jump() -> void:
	dashing = false
	dash_id += 1
	velocity = dash_dir * dash_jump_speed
	velocity.y = dash_jump_up

func reload() -> void:
	if reloading or ammo == max_ammo:
		return
	reloading = true

	spin_angle = 0.0
	var spin := create_tween()
	spin.tween_property(self, "spin_angle", TAU * spin_turns, reload_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	var step := reload_time / float(max_ammo - ammo)
	while ammo < max_ammo:
		await get_tree().create_timer(step).timeout
		ammo += 1
		update_ammo()

	if spin.is_running():
		await spin.finished
	spin_angle = 0.0
	reloading = false

func build_ammo_icons() -> void:
	for child in bullet_row.get_children():
		child.queue_free()
	ammo_icons.clear()
	for i in max_ammo:
		var icon := TextureRect.new()
		icon.texture = bullet
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = bullet_icon_size
		bullet_row.add_child(icon)
		ammo_icons.append(icon)

func update_ammo() -> void:
	for i in ammo_icons.size():
		var icon := ammo_icons[i]
		if i < ammo:
			icon.texture = bullet
			icon.visible = true
		elif bullet_empty:
			icon.texture = bullet_empty
			icon.visible = true
		else:
			icon.visible = false

func muzzle_flash(pos: Vector3) -> void:
	if flash_texture == null:
		return
	var flash := Sprite3D.new()
	flash.texture = flash_texture
	flash.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	flash.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	flash.shaded = false
	flash.no_depth_test = true
	flash.pixel_size = flash_size
	flash.flip_h = randf() > 0.5
	flash.flip_v = randf() > 0.5
	flash.modulate = Color(2, 2, 2, 1)
	gun.add_child(flash)
	flash.global_position = pos
	flash.scale = Vector3.ONE * randf_range(0.8, 1.2)
	await get_tree().create_timer(flash_time).timeout
	flash.queue_free()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mouse_motion:Vector2 = event.relative
		rotate_y(-(mouse_motion.x * MOUSE_SENS))
		neck.rotate_x(-(mouse_motion.y * MOUSE_SENS))
		neck.rotation.x = deg_to_rad(clamp(rad_to_deg(neck.rotation.x), -90, 50))

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	gun_rest_pos = gun.position
	gun_rest_rot = gun.rotation
	gun_rest_scale = gun.scale
	if spin_point:
		spin_pivot = gun.transform * spin_point.position
	else:
		spin_pivot = gun_rest_pos
	if cam:
		base_fov = cam.fov
		cam.set_cull_mask_value(2, false)
	if body_mesh:
		body_mesh.layers = 0
		body_mesh.set_layer_mask_value(2, true)
	stamina = max_stamina
	if stamina_bar:
		stamina_bar.max_value = max_stamina
		stamina_bar.step = 0.01
	ammo = max_ammo
	build_ammo_icons()
	update_ammo()

func _process(delta: float) -> void:
	stamina = min(stamina + stamina_regen * delta, max_stamina)
	if stamina_bar:
		stamina_bar.value = stamina

	recoil = lerp(recoil, 0.0, recoil_return * delta)
	var pos := gun_rest_pos + Vector3(0, recoil * recoil_kick_up, recoil * recoil_kick_back)
	var rot_basis := Basis.from_euler(gun_rest_rot + Vector3(recoil * recoil_tilt, 0, 0)).scaled(gun_rest_scale)

	if spin_angle != 0.0:
		var axis := (Basis.from_euler(gun_rest_rot) * spin_axis).normalized()
		var spin_basis := Basis(axis, spin_angle)
		pos = spin_pivot + spin_basis * (pos - spin_pivot)
		rot_basis = spin_basis * rot_basis

	gun.transform = Transform3D(rot_basis, pos)

func _physics_process(delta: float) -> void:
	# Add the gravity.
	if Input.is_action_just_pressed("shoot") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		shoot()
	if Input.is_action_just_pressed("reload"):
		reload()
	if Input.is_action_just_pressed("dash"):
		dash()

	if dashing:
		if Input.is_action_just_pressed("Boung"):
			dash_jump()
		else:
			velocity = dash_dir * dash_speed
			move_and_slide()
			return

	if not is_on_floor():
		velocity += get_gravity() * delta

	# Handle jump.
	if Input.is_action_just_pressed("Boung") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	# Get the input direction and handle the movement/deceleration.
	# As good practice, you should replace UI actions with custom gameplay actions.
	var input_dir := Input.get_vector("Left", "Right", "Up", "Down")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if is_on_floor():
		if direction:
			velocity.x = direction.x * SPEED
			velocity.z = direction.z * SPEED
		else:
			velocity.x = move_toward(velocity.x, 0, SPEED)
			velocity.z = move_toward(velocity.z, 0, SPEED)
	else:
		var flat := Vector2(velocity.x, velocity.z)
		if direction:
			var target := Vector2(direction.x, direction.z) * maxf(SPEED, flat.length())
			flat = flat.lerp(target, air_control * delta)
		else:
			flat = flat.move_toward(Vector2.ZERO, 2.0 * delta)
		velocity.x = flat.x
		velocity.z = flat.y

	move_and_slide()
