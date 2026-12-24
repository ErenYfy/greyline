--!strict
-- The uniform page of the lobby: every uniform as a tall tile, in groups.
local Page = require("../Menu/Page")
local Sheet = require("../Menu/Sheet")
local Uniforms = require("./Uniforms")
local Widgets = require("../Menu/Widgets")

local UniformLayout = {}

local GAP, BETWEEN = 8, 14 -- between tiles, and between groups, at scale 1
local HEADING = 31 -- what Widgets.heading takes at scale 1

function UniformLayout.solve(
	picked: string,
	width: number,
	height: number,
	money: number?,
	notes: { [string]: string }?
): Sheet.Sheet
	local sheet, frame = Page.start(width, height)
	local s = frame.s
	local groups: { { name: string, list: { Uniforms.Uniform } } } = {}
	local most = 0
	for _, uniform in Uniforms.list do
		local last = groups[#groups]
		if last == nil or last.name ~= uniform.group then
			last = { name = uniform.group, list = {} }
			table.insert(groups, last)
		end
		table.insert(last.list, uniform)
		most = math.max(most, #last.list)
	end
	-- As big as fits, and never wider than a person is.
	local room = (frame.bottom - frame.y) / #groups - (HEADING + BETWEEN) * s
	local gap = frame.px(GAP)
	local w = math.floor((frame.w - gap * (most - 1)) / most)
	local h = math.floor(math.min(room, w * 1.5))
	local y = frame.y
	for _, group in groups do
		y = Widgets.heading(sheet, frame.x, y, frame.w, s, string.upper(group.name))
		for i, uniform in group.list do
			local mine = uniform.id == picked
			Widgets.tile(sheet, frame.x + (i - 1) * (w + gap), y, w, h, s, {
				picture = uniform.id,
				sort = "worn",
				name = uniform.name,
				note = if mine then "Wearing" else nil,
				chosen = mine,
				action = if mine then nil else { name = "pick", arg = uniform.id },
			})
		end
		y += h + frame.px(BETWEEN)
	end
	Page.finish(sheet, width, height, { page = "uniform", marks = money, notes = notes })
	return sheet
end

return UniformLayout
