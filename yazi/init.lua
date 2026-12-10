-- Key hints in the status bar, between the file name (left) and the
-- permissions (right). Hints drop off the end when the window is too
-- narrow to fit them next to the rest of the bar.

local hints = {
	{ "⏎", "open" },
	{ "e", "code" },
	{ "r", "rename" },
	{ "d", "trash" },
	{ "y", "copy" },
	{ "x", "cut" },
	{ "p", "paste" },
	{ "a", "new" },
	{ ".", "hidden" },
	{ "~", "help" },
}

local key_style = ui.Style():fg("#9ecaff"):bold()
local label_style = ui.Style():fg("#8c9199")

Status:children_add(function(self)
	local h = self._current.hovered
	-- Room left after the left side (mode, size, name) and the right side
	-- (permissions, percent, position), roughly.
	local used = 24 + (h and utf8.len(h.name) or 0) + 30
	local room = self._area.w - used

	local spans, width = {}, 0
	for _, hint in ipairs(hints) do
		local w = utf8.len(hint[1]) + 1 + utf8.len(hint[2]) + 2
		if width + w > room then break end
		spans[#spans + 1] = ui.Span(hint[1] .. " "):style(key_style)
		spans[#spans + 1] = ui.Span(hint[2] .. "  "):style(label_style)
		width = width + w
	end
	return ui.Line(spans)
end, 500, Status.RIGHT)
