--- @sync entry
-- `?`: toggle the expanded key-hint panel (see ../../init.lua).
return {
	entry = function()
		Hints.expanded = not Hints.expanded
		ui.render()
	end,
}
