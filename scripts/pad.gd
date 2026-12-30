class_name Pad
## Which device the player is using, and the rumble of the gamepad.

## True once the gamepad was the last device used.
static var used := false
static var _device := 0


## Returns true when the player switched device.
static func watch(event: InputEvent) -> bool:
	var before := used
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4):
		used = true
		_device = event.device
	elif event is InputEventKey or event is InputEventMouseButton:
		used = false
	return used != before


## weak: fast buzz, strong: heavy knock, 0 to 1.
static func rumble(weak: float, strong: float, seconds: float) -> void:
	if used:
		Input.start_joy_vibration(_device, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), seconds)
