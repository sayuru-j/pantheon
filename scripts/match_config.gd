extends Node
## Cross-scene match settings selected from the main menu.

var mode: String = "vs_cpu" ## "vs_cpu" | "local_2p" | "cpu_vs_cpu"
var left_god_id: String = "sri_lankan_kataragama"
var right_god_id: String = "sri_lankan_vibhishana"
var wave_interval: float = 29.0


func is_left_cpu() -> bool:
	return mode == "cpu_vs_cpu"


func is_right_cpu() -> bool:
	return mode == "vs_cpu" or mode == "cpu_vs_cpu"


func reset_defaults() -> void:
	mode = "vs_cpu"
	left_god_id = "sri_lankan_kataragama"
	right_god_id = "sri_lankan_vibhishana"
	wave_interval = 29.0
