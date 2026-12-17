class_name EnvironmentMoodController
extends Node3D

const ATMOSPHERE_MOTION := preload("res://shaders/meadow_atmosphere_particles.gdshader")
const ATMOSPHERE_DRAW := preload("res://shaders/meadow_atmosphere.gdshader")
const SUNLIGHT := Color("#ffd79a")
const MOONLIGHT := Color("#6c7bff")
const GOLDEN_AMBIENT := Color("#2d4a4e")
const TWILIGHT_AMBIENT := Color("#24224a")
const GOLDEN_ANGLE := Vector3(-31.0, 48.0, 0.0)
const TWILIGHT_ANGLE := Vector3(-47.0, 14.0, 0.0)
const TRANSITION_SECONDS := 1.3

@onready var _environment: Environment = $"../WorldEnvironment".environment
@onready var _key_light: DirectionalLight3D = $"../DirectionalLight3D"
@onready var _scenery: ArenaScenery = $"../Scenery"

var _golden_motes: GPUParticles3D
var _twilight_rain: GPUParticles3D
var _mood := 0.0
var _target := 0.0


func _ready() -> void:
	_golden_motes = _make_atmosphere("GoldenMotes", false, 144, 6.0)
	_twilight_rain = _make_atmosphere("TwilightRain", true, 560, 1.9)
	_golden_motes.emitting = true
	_apply_mood(0.0)


func toggle_mood() -> void:
	_target = 1.0 - _target
	if _mood == _target:
		_settle_emitters()
		return
	var incoming := _twilight_rain if _target > 0.5 else _golden_motes
	if not incoming.emitting:
		incoming.restart()
		incoming.emitting = true


func _process(delta: float) -> void:
	var time_scale := maxf(Engine.time_scale, 0.001)
	var particle_speed := 1.0 / time_scale
	if not is_equal_approx(_golden_motes.speed_scale, particle_speed):
		_golden_motes.speed_scale = particle_speed
		_twilight_rain.speed_scale = particle_speed
	if _mood == _target:
		return
	_mood = move_toward(_mood, _target, delta / (TRANSITION_SECONDS * time_scale))
	_apply_mood(smoothstep(0.0, 1.0, _mood))
	if _mood == _target:
		_settle_emitters()


func _settle_emitters() -> void:
	_golden_motes.emitting = _target == 0.0
	_twilight_rain.emitting = _target == 1.0


func _apply_mood(blend: float) -> void:
	_key_light.light_color = SUNLIGHT.lerp(MOONLIGHT, blend)
	_key_light.light_energy = lerpf(1.6, 0.65, blend)
	_key_light.rotation_degrees = GOLDEN_ANGLE.lerp(TWILIGHT_ANGLE, blend)
	_environment.ambient_light_color = GOLDEN_AMBIENT.lerp(TWILIGHT_AMBIENT, blend)
	_environment.ambient_light_energy = lerpf(0.65, 0.92, blend)
	_environment.background_color = _environment.ambient_light_color
	RenderingServer.global_shader_parameter_set("twilight_amount", blend)
	_scenery.set_lantern_mood(blend)


func _make_atmosphere(
	label: String, rainy: bool, count: int, lifetime: float
) -> GPUParticles3D:
	var process_material := ShaderMaterial.new()
	process_material.shader = ATMOSPHERE_MOTION
	process_material.set_shader_parameter("rainy", rainy)

	var draw_material := ShaderMaterial.new()
	draw_material.shader = ATMOSPHERE_DRAW
	draw_material.set_shader_parameter("rainy", rainy)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = draw_material

	var particles := GPUParticles3D.new()
	particles.name = label
	particles.emitting = false
	particles.amount = count
	particles.lifetime = lifetime
	particles.preprocess = lifetime
	particles.fixed_fps = 30
	particles.local_coords = true
	particles.visibility_aabb = AABB(Vector3(-40.0, -1.0, -43.0), Vector3(80.0, 16.0, 63.0))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	particles.process_material = process_material
	particles.draw_pass_1 = quad
	add_child(particles)
	return particles
