class_name UiTheme
extends RefCounted
## Shared UI look (fonts, colours).

static var _font: Font = null
static var _tried := false

const ACCENT := Color(1.0, 0.78, 0.2)
const PANEL := Color(0.12, 0.1, 0.2, 0.85)


static func font() -> Font:
	if not _tried:
		_tried = true
		for path in ["res://assets/fonts/LilitaOne-Regular.ttf", "res://assets/fonts/display.ttf"]:
			if ResourceLoader.exists(path):
				_font = load(path)
				break
	return _font
