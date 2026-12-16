extends Node3D
class_name ArenaBase
## Destructible lane base with a floating HP bar.

signal destroyed(side_name: String)
signal hp_changed(current_hp: int, max_hp_value: int)

@export var max_hp: int = 1500
@export var side: String = "left"
@export var armour_type: String = "armoured"
@export var hp_bar_height: float = 3.2

var current_hp: int = 1500
var is_alive: bool = true

var _hp_bar: HpBar3D
var _flash_tween: Tween


func _ready() -> void:
	current_hp = max_hp
	add_to_group("bases")
	add_to_group("%s_base" % side)
	_hp_bar = HpBar3D.new()
	_hp_bar.bar_width = 2.4
	_hp_bar.bar_height = 0.18
	_hp_bar.position = Vector3(0.0, hp_bar_height, 0.0)
	add_child(_hp_bar)
	_hp_bar.set_ratio(1.0)


func take_damage(amount: int) -> void:
	if not is_alive:
		return
	current_hp = maxi(current_hp - amount, 0)
	hp_changed.emit(current_hp, max_hp)
	if _hp_bar:
		_hp_bar.set_ratio(float(current_hp) / float(max_hp))
	_flash_hit()
	if current_hp <= 0:
		is_alive = false
		destroyed.emit(side)


func get_armour_type() -> String:
	return armour_type


func _flash_hit() -> void:
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	scale = Vector3.ONE
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "scale", Vector3(1.06, 1.06, 1.06), 0.05)
	_flash_tween.tween_property(self, "scale", Vector3.ONE, 0.08)
