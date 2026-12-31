--!strict
-- The uniform page of the lobby: every uniform as a cell like those in the stash, in groups. Your
-- soldier stands right of them for real (Menu/Set), in the one that is picked.
local Look = require("../Menu/Look")
local Page = require("../Menu/Page")
local Sheet = require("../Menu/Sheet")
local Uniforms = require("./Uniforms")

local UniformLayout = {}

local LEFT = 1190 -- how wide the tiles are together, and more on a wide screen
local GAP, BETWEEN = 8, 22 -- between tiles, and between groups
local HEADING = 40
local TALL = 1.1 -- a tile, against how wide it is
local MOST = 230 -- how wide one gets

function UniformLayout.solve(
	picked: string,
	width: number,
	height: number,
	money: number?,
	notes: { [string]: string }?
): Sheet.Sheet
	local groups: { { name: string, list: { Uniforms.Uniform } } } = {}
	for _, uniform in Uniforms.list do
		if uniform.enemy then
			continue
		end
		local last = groups[#groups]
		if last == nil or last.name ~= uniform.group then
			last = { name = uniform.group, list = {} }
			table.insert(groups, last)
		end
		table.insert(last.list, uniform)
	end
	local wide = LEFT + Page.wider(width, height) * 0.6
	local sheet, area = Page.start(width, height, { wide + 40, 1920 + 4000 })
	local s, px = area.s, area.px
	-- As big as they fit all together, in as many lines as that takes.
	local gap, all = px(GAP), px(wide)
	local columns, w, h = 0, 0, 0
	repeat
		columns += 1
		w = (all - gap * (columns - 1)) // columns
		h = math.floor(w * TALL)
		local tall = -px(BETWEEN)
		for _, group in groups do
			tall += px(HEADING + BETWEEN) + math.ceil(#group.list / columns) * (h + gap) - gap
		end
	until w <= px(MOST) and tall <= area.bottom - area.y or w < px(60)
	local y = area.y
	for _, group in groups do
		Look.heading(sheet, area.x, y, all, s, group.name)
		y += px(HEADING)
		for i, uniform in group.list do
			local mine = uniform.id == picked
			local x = area.x + (i - 1) % columns * (w + gap)
			if i > 1 and (i - 1) % columns == 0 then
				y += h + gap
			end
			Look.tile(sheet, x, y, w, h, s, {
				picture = uniform.id,
				sort = "worn",
				name = uniform.name,
				note = if mine then "On you" else nil,
			})
			table.insert(
				sheet,
				{
					x = x + 1,
					y = y + 1,
					w = w - 1,
					h = h - 1,
					line = if mine then Look.bone else nil,
					over = if mine then nil else Look.bone,
					action = if mine then nil else { name = "pick", arg = uniform.id },
				} :: any
			)
		end
		y += h + px(BETWEEN)
	end
	Page.finish(sheet, width, height, { page = "uniform", title = "Uniform", marks = money, notes = notes })
	return sheet
end

return UniformLayout
