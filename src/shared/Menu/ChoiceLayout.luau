--!strict
-- The menu that opens on an item: one line for each thing you can do with it,
-- with the key that does the same. What can't be done says why.
local InventoryMoves = require("./InventoryMoves")
local Look = require("./Look")
local Sheet = require("./Sheet")

export type Box = { x: number, y: number, w: number, h: number }

export type View = {
	width: number,
	height: number,
	scale: number,
	x: number, -- where it was asked for
	y: number,
	item: Box?, -- what it is about, which stays in sight
	name: string,
	choices: { InventoryMoves.Choice },
	why: { string? }, -- for each: why not
	keys: boolean?, -- there is a keyboard
}

local ChoiceLayout = {}

local ROW, HEAD, GAP, LEAST = 40, 38, 9, 250

function ChoiceLayout.solve(view: View): (Sheet.Sheet, Box)
	local sheet: Sheet.Sheet = {}
	-- Fingers need more room than a mouse.
	local s = if view.keys then view.scale else view.scale * 1.15
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	local function beside(i: number): string
		local choice = view.choices[i]
		return view.why[i] or (if view.keys then choice.key else nil) or ""
	end
	local w = math.max(px(LEAST), Look.width(view.name, Look.small, s) + px(36))
	local h = px(HEAD)
	for i, choice in view.choices do
		local right = beside(i)
		local need = Look.width(choice.label, Look.body, s) + px(36)
		need += if right ~= "" then Look.width(right, Look.small, s) + px(34) else 0
		w = math.max(w, need)
		h += px(ROW)
		local before = view.choices[i - 1]
		h += if before and before.group ~= choice.group then px(GAP) else 0
	end
	h += px(5)
	w = math.min(w, view.width)
	-- To the left when there is no room on the right.
	local item = view.item or { x = view.x, y = view.y, w = 0, h = 0 }
	local gap = if view.item then px(4) else 0
	local x = item.x + item.w + gap
	if x + w > view.width - px(4) then
		x = item.x - gap - w
	end
	if x < 0 then -- something as wide as the page: at the mouse after all
		x = math.clamp(view.x, 0, math.max(0, view.width - w))
	end
	local y = math.clamp(view.y, 0, math.max(0, view.height - h - px(4)))
	local function add(element: any)
		table.insert(sheet, element :: Sheet.Element)
	end
	add({ x = x, y = y, w = w, h = h, fill = Look.panel, line = Look.dim, cover = true })
	add({
		x = x,
		y = y,
		w = w,
		h = px(HEAD - 4),
		fill = Look.cell,
		text = view.name,
		look = true,
		size = Look.small * s,
		colour = Look.dim,
		inset = px(16),
	})
	local at = y + px(HEAD)
	for i, choice in view.choices do
		local before = view.choices[i - 1]
		if before and before.group ~= choice.group then
			add({
				x = x + px(16),
				y = at + px(GAP) // 2,
				w = w - px(32),
				h = 1,
				fill = Look.line,
			})
			at += px(GAP)
		end
		local why = view.why[i]
		Look.button(sheet, x + 1, at, w - 2, px(ROW), s, {
			text = choice.label,
			bare = true,
			quiet = why ~= nil,
			action = { name = "choose", arg = i },
		})
		sheet[#sheet].bold = false
		sheet[#sheet].inset = px(16)
		local right = beside(i)
		if right ~= "" then
			local wide = Look.width(right, Look.small, s) + px(20)
			add({
				x = x + w - px(14) - wide,
				y = at,
				w = wide,
				h = px(ROW),
				text = right,
				look = true,
				size = Look.small * s,
				colour = if why then Look.bad else Look.dim,
				align = "right",
			})
		end
		at += px(ROW)
	end
	return sheet, { x = x, y = y, w = w, h = h }
end

return ChoiceLayout
