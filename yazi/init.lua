-- Key hints. Normally a short list sits in the status bar, between the file
-- name and the permissions. `?` (plugins/hints.yazi) toggles an expanded
-- panel under the status bar with many more keys.

local short = {
	{ "e", "code" },
	{ "r", "rename" },
	{ "d", "trash" },
	{ "y", "copy" },
	{ "x", "cut" },
	{ "p", "paste" },
	{ "a", "new" },
	{ ".", "hidden" },
	{ "!", "shell" },
	{ "?", "more" },
}

-- Expanded panel: one group per line where the window is wide enough.
local groups = {
	{ "Open", {
		{ "⏎", "open" }, { "⇧⏎", "open with…" }, { "e", "VS Code" },
		{ "Alt ←/→", "back/forward" }, { "⇞/⇟", "page" },
	} },
	{ "Select", {
		{ "␣", "toggle" }, { "v", "range" }, { "Ctrl+A", "all" },
		{ "Ctrl+R", "invert" }, { "Esc", "clear" },
	} },
	{ "Files", {
		{ "y", "copy" }, { "x", "cut" }, { "p", "paste" }, { "P", "overwrite" },
		{ "d", "trash" }, { "D", "delete forever" }, { "a", "new (end /=folder)" },
		{ "r", "rename" },
	} },
	{ "Find", {
		{ "/", "find here" }, { "n/N", "next/prev" }, { "f", "filter" },
		{ "s", "search names" }, { "S", "search contents" },
		{ "z", "fuzzy jump" }, { "Z", "frequent folders" },
	} },
	{ "Go", {
		{ "gh", "home" }, { "gd", "downloads" }, { "gc", "config" },
		{ "gt", "trash bin" }, { "g␣", "type a path" },
	} },
	{ "Copy", {
		{ "cc", "path" }, { "cd", "folder path" }, { "cf", "file name" },
		{ "cn", "name w/o ext" },
	} },
	{ "View", {
		{ ".", "hidden" }, { ",m/,s/,n", "sort modified/size/name" },
		{ "ms/mm/mp", "show size/modified/perms" },
	} },
	{ "Other", {
		{ "tt", "new tab" }, { "1-9", "switch tab" }, { "[/]", "prev/next tab" },
		{ "!", "shell here" }, { "T", "terminal here" }, { ";", "run command" }, { "w", "tasks" }, { "~", "all keys" },
		{ "q", "quit" }, { "?", "fewer hints" },
	} },
}

local key_style = ui.Style():fg("#9ecaff"):bold()
local label_style = ui.Style():fg("#8c9199")
local title_style = ui.Style():fg("#d6bee4"):bold()

local function hint_spans(spans, h)
	spans[#spans + 1] = ui.Span(h[1] .. " "):style(key_style)
	spans[#spans + 1] = ui.Span(h[2] .. "   "):style(label_style)
	return utf8.len(h[1]) + 1 + utf8.len(h[2]) + 3
end

-- Lay the groups out as lines no wider than `width`; a group that doesn't
-- fit on one line continues on the next, indented under its title.
local function expanded_lines(width)
	local lines = {}
	for _, g in ipairs(groups) do
		local title = string.format(" %-7s", g[1])
		local spans, used = { ui.Span(title):style(title_style) }, utf8.len(title)
		for _, h in ipairs(g[2]) do
			local w = utf8.len(h[1]) + 1 + utf8.len(h[2]) + 3
			if used + w > width and #spans > 1 then
				lines[#lines + 1] = ui.Line(spans)
				spans, used = { ui.Span(string.rep(" ", utf8.len(title))) }, utf8.len(title)
			end
			used = used + hint_spans(spans, h)
		end
		lines[#lines + 1] = ui.Line(spans)
	end
	return lines
end

Hints = { _id = "hints", expanded = false }

function Hints.height(width)
	return Hints.expanded and #expanded_lines(width) or 0
end

function Hints:new(area) return setmetatable({ _area = area }, { __index = self }) end

function Hints:reflow() return { self } end

function Hints:redraw()
	if not Hints.expanded then return {} end
	return { ui.Text(expanded_lines(self._area.w)):area(self._area) }
end

-- Short hints in the status bar (dropped from the end if they don't fit).
Status:children_add(function(self)
	if Hints.expanded then
		local spans = {}
		hint_spans(spans, { "?", "fewer hints" })
		return ui.Line(spans)
	end
	local h = self._current.hovered
	local room = self._area.w - (24 + (h and utf8.len(h.name) or 0) + 30)
	local spans, width = {}, 0
	for _, hint in ipairs(short) do
		local w = utf8.len(hint[1]) + 1 + utf8.len(hint[2]) + 3
		if width + w > room then break end
		width = width + hint_spans(spans, hint)
	end
	return ui.Line(spans)
end, 500, Status.RIGHT)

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
