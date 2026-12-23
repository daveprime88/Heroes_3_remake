extends RefCounted
## The candle painting with its blue wax and flame turned gold, for the
## homecoming, when every family's candle turns gold. It is made once from
## the painted candle: each blue pixel takes a warm gold hue and keeps its
## brightness, so the cream wax, the copper holder and the shading stay as
## painted. Mipmaps keep it smooth on the map, as `map/sprites.gd` does.

const UIArt := preload("res://assets/art/art.gd")

## The blue hues of the painting, as fractions of the colour wheel, and the
## gold hue that replaces them.
const BLUE_FROM := 0.45
const BLUE_TO := 0.75
const GOLD_HUE := 0.11
## Paler pixels than this saturation are wax or highlights and stay as they are.
const MIN_SATURATION := 0.12

static var _texture: Texture2D

## The gold candle, or the painted blue candle if the painting cannot be read.
static func texture() -> Texture2D:
	if _texture != null:
		return _texture
	var src: Image = UIArt.JOURNEY.get_image()
	if src == null or src.is_empty():
		_texture = preload("res://ui/map/sprites.gd").scenery("candle")
		return _texture
	var img := src.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img = img.get_region(Rect2i(UIArt.ITEMS["candle"]))
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a <= 0.0 or c.s < MIN_SATURATION or c.h < BLUE_FROM or c.h > BLUE_TO:
				continue
			img.set_pixel(x, y, Color.from_hsv(GOLD_HUE, minf(1.0, c.s * 1.15), minf(1.0, c.v * 1.05), c.a))
	img.generate_mipmaps()
	_texture = ImageTexture.create_from_image(img)
	return _texture
