extends SceneTree

## Build a full-bleed iOS icon from the macOS icon. The macOS PNG has rounded
## transparent corners; iOS applies its own corner mask, so the source must be
## opaque to the edges. Scaling the artwork up pushes its own corners outside
## the square, leaving a single set of iOS-rounded corners.

func _init() -> void:
	var source := Image.load_from_file("res://assets/icons/OpenSC2K.png")
	var size := source.get_size()
	var background := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var enlarged := source.duplicate()

	enlarged.resize(int(size.x * 1.45), int(size.y * 1.45), Image.INTERPOLATE_BILINEAR)
	var offset := Vector2i((enlarged.get_width() - size.x) / 2, (enlarged.get_height() - size.y) / 2)
	background.blend_rect(enlarged, Rect2i(offset, size), Vector2i.ZERO)
	background.save_png("res://assets/icons/OpenSC2K-ios.png")
	print("Wrote res://assets/icons/OpenSC2K-ios.png")
	quit()
