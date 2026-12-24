extends RefCounted
## Checks of an open spellbook that the town, map and battle suites share.

## What is wrong with the spellbook in `cover`, the holder that
## `Spellbook.cover()` made, on a screen whose area is `screen` in global
## coordinates. An empty list means: the backdrop is opaque and covers the
## screen and the whole window, the book fills the screen, both pages and all six cards lie inside it in
## the same order as before, each card uses most of its page's width and
## shows every line of its text, the hint fits the band above the pages, and
## Close is a full touch target in the top right corner.
static func problems(cover: Control, screen: Rect2) -> Array:
	var out := []
	if cover == null:
		return ["no spellbook"]
	var back := cover.get_node_or_null("Backdrop") as ColorRect
	if back == null:
		out.append("no backdrop")
	else:
		if back.color.a < 1.0:
			out.append("the backdrop lets %.2f through" % (1.0 - back.color.a))
		var window := cover.get_viewport().get_visible_rect()
		if not back.get_global_rect().grow(0.5).encloses(screen) or not back.get_global_rect().grow(0.5).encloses(window):
			out.append("the backdrop covers %s, not %s and the window %s" % [back.get_global_rect(), screen, window])
	var book: Control = cover.find_child("Spellbook", true, false)
	if book == null:
		return out + ["no book"]
	if not book.get_global_rect().is_equal_approx(screen):
		out.append("the book covers %s, not %s" % [book.get_global_rect(), screen])
	var g: Dictionary = book.geometry()
	var to_screen := book.get_global_transform()
	var binding: Rect2 = to_screen * g["book"]
	if not screen.encloses(binding):
		out.append("the binding leaves the screen")
	var pages: Array = []
	for side in 2:
		var page: Rect2 = to_screen * (g["pages"][side] as Rect2)
		pages.append(page)
		if not binding.encloses(page):
			out.append("page %d leaves the binding" % side)
	if pages[0].intersects(pages[1]):
		out.append("the pages overlap")
	var order: Array = book.PAGES[0] + book.PAGES[1]
	if book.cards.keys() != order:
		out.append("the cards are %s, not %s" % [book.cards.keys(), order])
	for side in 2:
		for key in book.PAGES[side]:
			var card: Button = book.cards[key]
			var r := card.get_global_rect()
			if not pages[side].encloses(r):
				out.append("%s leaves its page: %s" % [key, r])
			if r.size.x < pages[side].size.x - 40.0:
				out.append("%s is %d wide on a page of %d" % [key, r.size.x, pages[side].size.x])
			for n in card.find_children("*", "Control", true, false):
				var c := n as Control
				if c.visible and not r.encloses(c.get_global_rect()):
					out.append("%s: %s leaves the card" % [key, c.name])
				if c is Label and (c as Label).get_line_count() > (c as Label).get_visible_line_count():
					out.append("%s: %s hides a line of \"%s\"" % [key, c.name, (c as Label).text])
	var close: Button = book.get_node_or_null("Close")
	if close == null:
		out.append("no Close")
	else:
		var r := close.get_global_rect()
		if r.size.y < UI.TOUCH or not binding.encloses(r):
			out.append("Close is %s" % r)
		if binding.end.x - r.end.x > 40.0 or r.position.y - binding.position.y > 20.0:
			out.append("Close is not in the top right corner: %s" % r)
	var top: float = (to_screen * (g["pages"][0] as Rect2)).position.y
	for l in [book._heading, book._mana, book._tip]:
		var r: Rect2 = (l as Control).get_global_rect()
		if r.end.y > top or not binding.encloses(r):
			out.append("\"%s\" leaves the band above the pages: %s" % [l.text, r])
		if (l as Label).get_line_count() > (l as Label).get_visible_line_count():
			out.append("\"%s\" hides a line" % l.text)
	return out
