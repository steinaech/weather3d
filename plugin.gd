@tool
extends EditorPlugin

## Registers the global shader parameters Weather3D sets, so custom shaders can read the
## weather as soon as the addon is enabled. The node and resource types register
## themselves through class_name.

const SHADER_GLOBALS := {
	"weather_wetness": {"type": "float", "value": 0.0},
	"weather_rain": {"type": "float", "value": 0.0},
}
const SETTING_PREFIX := "shader_globals/"


func _enter_tree() -> void:
	var added := false
	for parameter: String in SHADER_GLOBALS:
		var setting := SETTING_PREFIX + parameter
		if ProjectSettings.has_setting(setting):
			continue
		ProjectSettings.set_setting(setting, SHADER_GLOBALS[parameter])
		added = true
	if added:
		ProjectSettings.save()
