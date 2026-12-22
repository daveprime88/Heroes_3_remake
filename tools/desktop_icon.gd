extends SceneTree
## Renders the game's SVG icon as a square PNG for the Mac and Windows icons.
##
## Usage (tools/desktop-build.sh runs this):
##   Godot --headless --script tools/desktop_icon.gd -- IN.svg OUT.png SIZE
##
## game/icon.svg is 128 px wide. If the exporters read it directly, Godot
## rasterises it at 128 px and scales that image up to 1024 px for the Mac
## icon, which looks blurred. This script rasterises the vector at SIZE px.
## It exits with status 1 if it cannot read the SVG or write the PNG.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		printerr("Usage: -- IN.svg OUT.png SIZE")
		quit(1)
		return
	var svg := FileAccess.get_file_as_string(args[0])
	var image := Image.new()
	var err := image.load_svg_from_string(svg, 1.0)
	if err != OK:
		printerr("Cannot read SVG %s: %s" % [args[0], error_string(err)])
		quit(1)
		return
	var size := int(args[2])
	err = image.load_svg_from_string(svg, float(size) / image.get_width())
	if err == OK:
		err = image.save_png(args[1])
	if err != OK:
		printerr("Cannot write PNG %s: %s" % [args[1], error_string(err)])
		quit(1)
		return
	print("Icon %s: %d x %d" % [args[1], image.get_width(), image.get_height()])
	quit(0)
