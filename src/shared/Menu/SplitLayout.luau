--!strict
-- Asks how many of a stack: a slider, one more, one less.
local Items = require("../Items")
local Look = require("./Look")
local LootRoll = require("../Inventory/LootRoll")
local Sheet = require("./Sheet")

export type View = {
	width: number,
	height: number,
	scale: number,
	id: string,
	title: string, -- "Split", "Load"
	count: number,
	most: number,
	all: number, -- how many there are
	keys: boolean?, -- there is a keyboard
}

export type Box = { x: number, y: number, w: number, h: number }

local SplitLayout = {}

local WIDE, HIGH, PAD, BUTTON, PICTURE = 560, 262, 22, 48, 92

function SplitLayout.solve(view: View): (Sheet.Sheet, Box)
	local sheet: Sheet.Sheet = {}
	local s = view.scale
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	local function add(element: any)
		table.insert(sheet, element :: Sheet.Element)
	end
	local def = Items.get(view.id)
	local w, h = px(WIDE), px(HIGH)
	local x, y = (view.width - w) // 2, (view.height - h) // 2
	add({ x = 0, y = 0, w = view.width, h = view.height, fill = Look.back, fade = 0.45, cover = true })
	add({ x = x, y = y, w = w, h = h, fill = Look.panel, line = Look.dim, cover = true })
	local left, inner = x + px(PAD), w - px(PAD) * 2
	local top = y + px(PAD)
	if def then
		Look.tile(sheet, left, top, px(PICTURE), px(PICTURE), s, {
			picture = def.id,
			sort = LootRoll.sort(def),
			name = "",
		})
	end
	local beside = left + px(PICTURE + 18)
	local textW = inner - px(PICTURE + 18)
	Look.words(sheet, beside, top, textW - px(130), s, view.title, { size = 28, bold = true })
	Look.words(sheet, beside, top + px(38), textW - px(130), s, if def then def.name else "", {
		size = Look.small,
		colour = Look.dim,
	})
	Look.words(sheet, beside, top + px(64), textW, s, `{view.all - view.count} stay where they are`, {
		size = Look.small,
		colour = Look.dim,
	})
	Look.words(sheet, x + w - px(PAD + 150), top - px(4), px(150), s, tostring(view.count), {
		size = 46,
		bold = true,
		align = "right",
	})

	local line = top + px(PICTURE + 18)
	local size = px(40)
	local function step(at: number, by: number, text: string)
		local can = view.count + by >= 1 and view.count + by <= view.most
		Look.button(sheet, at, line, size, size, s, {
			text = text,
			size = 30,
			middle = true,
			action = if can then { name = "splitBy", arg = by } else nil,
		})
	end
	step(left, -1, "−")
	step(left + inner - size, 1, "+")
	local track = { x = left + size + px(18), y = line, w = inner - size * 2 - px(36), h = size }
	local share = if view.most > 1 then (view.count - 1) / (view.most - 1) else 1
	local thick, knob = px(6), px(16)
	local at = track.x + math.floor((track.w - knob) * share)
	add({ x = track.x, y = line + (size - thick) // 2, w = track.w, h = thick, fill = Look.line, fade = 0.3 })
	add({ x = track.x, y = line + (size - thick) // 2, w = at - track.x, h = thick, fill = Look.bone })
	add({ x = at, y = line + px(5), w = knob, h = size - px(10), fill = Look.bone })
	add({ x = track.x, y = track.y, w = track.w, h = track.h, action = { name = "slide" } })

	local button, half = px(BUTTON), (inner - px(12)) // 2
	local foot = y + h - px(PAD) - button
	Look.button(sheet, left, foot, half, button, s, {
		text = "Cancel",
		middle = true,
		action = { name = "splitNo", arg = nil },
	})
	Look.button(sheet, left + inner - half, foot, half, button, s, {
		text = if view.keys then `{view.title}  (Enter)` else view.title,
		middle = true,
		main = true,
		action = { name = "splitYes", arg = nil },
	})
	return sheet, track
end

-- How many the slider shows with the mouse at `x`.
function SplitLayout.at(track: Box, x: number, most: number): number
	local share = math.clamp((x - track.x) / math.max(1, track.w), 0, 1)
	return math.clamp(math.floor(1 + share * (most - 1) + 0.5), 1, most)
end

return SplitLayout
