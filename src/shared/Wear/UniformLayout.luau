--!strict
-- The uniform page of the lobby: every uniform as a tall tile, in groups. Your
-- soldier stands right of them for real (Menu/Set), in the one that is picked.
local Look = require("../Menu/Look")
local Page = require("../Menu/Page")
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")
local Uniforms = require("./Uniforms")

local UniformLayout = {}

local LEFT = 1190 -- how wide the tiles are together
local GAP, BETWEEN = 8, 16 -- between tiles, and between groups
local HEADING = 40

function UniformLayout.solve(
	picked: string,
	width: number,
	height: number,
	money: number?,
	notes: { [string]: string }?
): Sheet.Sheet
	local sheet, area = Page.start(width, height, { 1230, 1920 + 4000 })
	local s, px = area.s, area.px
	local groups: { { name: string, list: { Uniforms.Uniform } } } = {}
	local most = 0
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
		most = math.max(most, #last.list)
	end
	-- As big as fits, and never wider than a person is.
	local gap = px(GAP)
	local w = (px(LEFT) - gap * (most - 1)) // most
	local h = math.floor(math.min((area.bottom - area.y) / #groups - px(HEADING + BETWEEN), w * 1.6))
	local nameH = px(54)
	local y = area.y
	for _, group in groups do
		Look.heading(sheet, area.x, y, px(LEFT), s, group.name)
		y += px(HEADING)
		for i, uniform in group.list do
			local mine = uniform.id == picked
			local x = area.x + (i - 1) * (w + gap)
			table.insert(
				sheet,
				{
					x = x,
					y = y,
					w = w,
					h = h,
					fill = Look.sorts.worn,
					line = if mine then Look.bone else Look.sortsLine.worn,
					over = if mine then nil else Look.line,
					action = if mine then nil else { name = "pick", arg = uniform.id },
				} :: any
			)
			table.insert(
				sheet,
				{ x = x, y = y, w = w, h = h - nameH, picture = uniform.id, pad = 0.05 } :: any
			)
			Sheet.box(sheet, x, y + h - nameH, w, nameH, if mine then Look.bone else Look.back, 0.1)
			local lines, letters = Look.name(uniform.name, w - px(12), Look.small * s)
			local colour: Style.Colour = if mine then Look.ink else Look.text
			local high = math.floor(letters * 1.12)
			local top = y + h - nameH + (nameH - high * #lines) // 2
			for l, line in lines do
				table.insert(
					sheet,
					{
						x = x,
						y = top + (l - 1) * high,
						w = w,
						h = high,
						text = line,
						look = true,
						flat = mine,
						size = letters,
						bold = mine,
						colour = colour,
						align = "middle",
					} :: any
				)
			end
		end
		y += h + px(BETWEEN)
	end
	Page.finish(sheet, width, height, { page = "uniform", title = "Uniform", marks = money, notes = notes })
	return sheet
end

return UniformLayout
