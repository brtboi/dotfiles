-- Key hints on their own row(s) under the status bar: one line when the
-- window is wide enough, two when it isn't (whatever still doesn't fit
-- drops off the end). Done by adding a row to yazi's root layout.

local hints = {
	{ "⏎", "open" },
	{ "e", "code" },
	{ "␣", "select" },
	{ "r", "rename" },
	{ "d", "trash" },
	{ "D", "delete" },
	{ "y", "copy" },
	{ "x", "cut" },
	{ "p", "paste" },
	{ "a", "new" },
	{ "/", "find" },
	{ "s", "search" },
	{ "z", "jump" },
	{ ".", "hidden" },
	{ "q", "quit" },
	{ "~", "help" },
	{ "gh", "home" },
	{ "gd", "downloads" },
	{ "cc", "copy path" },
}

local MAX_ROWS = 2
local key_style = ui.Style():fg("#9ecaff"):bold()
local label_style = ui.Style():fg("#8c9199")

-- Greedily pack the hints into rows of at most `width` cells.
local function pack(width)
	local rows, row, used = {}, {}, 1
	for _, h in ipairs(hints) do
		local w = utf8.len(h[1]) + 1 + utf8.len(h[2]) + 3
		if used + w > width and #row > 0 then
			rows[#rows + 1] = row
			if #rows == MAX_ROWS then return rows end
			row, used = {}, 1
		end
		row[#row + 1] = h
		used = used + w
	end
	if #row > 0 then rows[#rows + 1] = row end
	return rows
end

Hints = { _id = "hints" }

function Hints.height(width) return math.max(1, #pack(width)) end

function Hints:new(area) return setmetatable({ _area = area }, { __index = self }) end

function Hints:reflow() return { self } end

function Hints:redraw()
	local lines = {}
	for _, row in ipairs(pack(self._area.w)) do
		local spans = { ui.Span(" ") }
		for _, h in ipairs(row) do
			spans[#spans + 1] = ui.Span(h[1] .. " "):style(key_style)
			spans[#spans + 1] = ui.Span(h[2] .. "   "):style(label_style)
		end
		lines[#lines + 1] = ui.Line(spans)
	end
	return { ui.Text(lines):area(self._area) }
end

function Root:layout()
	self._chunks = ui.Layout()
		:direction(ui.Layout.VERTICAL)
		:constraints({
			ui.Constraint.Length(1),
			ui.Constraint.Length(Tabs.height()),
			ui.Constraint.Fill(1),
			ui.Constraint.Length(1),
			ui.Constraint.Length(Hints.height(self._area.w)),
		})
		:split(self._area)
end

function Root:build()
	self._children = {
		Backdrop:new(self._area),
		Header:new(self._chunks[1], cx.active),
		Tabs:new(self._chunks[2]),
		Tab:new(self._chunks[3], cx.active),
		Status:new(self._chunks[4], cx.active),
		Hints:new(self._chunks[5]),
		Modal:new(self._area),
	}
end
