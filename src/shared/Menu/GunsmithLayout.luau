--!strict
-- The gun building screen: the gun in the middle with a point on every place
-- for a part, what is on it on the left, the parts for the chosen place on the
-- right, and below it what the gun does. Pure, so previews show the same.
local Ballistics = require("../Guns/Ballistics")
local Gunsmith = require("../Gunsmith")
local Guns = require("../Guns")
local Inventory = require("../Inventory")
local ItemTypes = require("../Items/Types")
local Items = require("../Items")
local Look = require("./Look")
local Numbers = require("../Gunsmith/Numbers")
local Page = require("./Page")
local Sheet = require("./Sheet")
local Style = require("./Style")

type Item = ItemTypes.Item

export type Place = { holder: string, slot: string }
export type Turned = { yaw: number, pitch: number, near: number } -- degrees; near 1 fits the whole gun

export type Input = {
	width: number,
	height: number,
	gun: Item,
	owned: { [string]: number }, -- part id to how many are lying around
	place: Place?, -- the chosen place
	hover: string?, -- part id under the mouse
	all: boolean, -- also show parts you don't have
	scroll: number,
	look: Turned,
	notice: string?,
	guns: number, -- how many there are to build on
	index: number, -- which one this is
	money: number?,
	notes: { [string]: string }?, -- pages where something waits
	side: number?, -- how far the list on the right is in, 0 to 1; without it as `place` says
	mouse: Vector2?, -- free places show near it; without a mouse all of them do
}

export type Output = {
	sheet: Sheet.Sheet,
	camera: CFrame, -- in the gun's space
	field: number, -- vertical field of view, degrees
	most: number, -- how far the list scrolls
}

local GunsmithLayout = {}

local NARROW, BESIDE = 6, 3.2 -- in points: how narrow the gun is seen from its end, and how far beside it they stand then
local FIELD = 24
-- What is left free around the gun with a place chosen: the lists on both sides, the strip above, and
-- the numbers and the other strip below.
local LEFT, RIGHT, FOOT, HEAD = 416, 540, 336, 84
local FREE = 40 -- right of the gun while no place is chosen
local POINT = 28
local REACH = 130 -- how near the mouse has to be to a free place to show it
local GAP = 18
local TILE, STRIP = 178, 58 -- a part in the list, and the words under its picture

local NAMES: { [string]: string } = {
	barrel = "Barrel",
	bayonet = "Bayonet",
	bipod = "Bipod",
	bottom = "Rail below",
	buttpad = "Butt pad",
	charging = "Charging handle",
	cheek = "Cheek rest",
	clipon = "Front of scope",
	dot = "Small sight",
	dustcover = "Dust cover",
	extra = "Extra",
	foregrip = "Foregrip",
	frontsight = "Front sight",
	gasblock = "Gas block",
	gastube = "Gas tube",
	handguard = "Handguard",
	irons = "Iron sights",
	leaf = "Rear leaf",
	left = "Left rail",
	magazine = "Magazine",
	magnifier = "Behind the sight",
	mount = "Mount",
	muzzle = "Muzzle",
	offset = "Offset mount",
	optic = "Sight",
	pistolgrip = "Pistol grip",
	rail = "Rail piece",
	rail_ext = "Rail",
	receiver = "Upper receiver",
	right = "Right rail",
	side = "Side rail",
	slide = "Slide",
	sling = "Sling",
	stock = "Stock",
	switch = "Switch",
	tactical = "Light or laser",
	top = "Top rail",
	tube = "Magazine tube",
}

local function name(slot: string): string
	return NAMES[slot] or slot
end

local function rounded(value: number, places: number): string
	return string.format(`%.{places}f`, value)
end

-- One line per thing a gun does. `good` is 1 when more is better.
export type Stat = { label: string, value: number, text: string, share: number, good: number }

function GunsmithLayout.stats(item: Item): { Stat }
	local base = Guns.get(item.id)
	local gun = Gunsmith.gun(item) or base
	if gun == nil then
		return {}
	end
	local magazine = item.parts and item.parts.magazine
	local def = magazine and Items.get(magazine.id)
	local rounds = if gun.inside then gun.magSize elseif def and def.magazine then def.magazine.size else 0
	local group = math.tan(math.rad(gun.spread)) * 100 * 100
	local speed = gun.muzzleSpeed / Ballistics.STUDS
	local loud = (gun.loud or 1) * 100
	local weight = Inventory.weight(item)
	local times = gun.reloadTime
	-- From empty to full where the rounds go in one by one.
	local reload = if gun.inside then times.open + times.round * gun.inside + times.close else times.loaded
	local stats: { Stat } = {
		{
			label = "Recoil",
			value = gun.recoil.climb,
			text = rounded(gun.recoil.climb * 100, 0),
			share = gun.recoil.climb / 0.8,
			good = -1,
		},
		{
			label = "Time to aim",
			value = gun.aimTime,
			text = `{rounded(gun.aimTime * 1000, 0)} ms`,
			share = gun.aimTime / 0.5,
			good = -1,
		},
		{
			label = "Spread at 100 m",
			value = group,
			text = `{rounded(group, 1)} cm`,
			share = group / 14,
			good = -1,
		},
		{
			label = "Bullet speed",
			value = speed,
			text = `{rounded(speed, 0)} m/s`,
			share = speed / 1100,
			good = 1,
		},
		{ label = "Noise", value = loud, text = `{rounded(loud, 0)} %`, share = loud / 130, good = -1 },
		{ label = "Weight", value = weight, text = `{rounded(weight, 2)} kg`, share = weight / 7, good = -1 },
		{ label = "Reload", value = reload, text = `{rounded(reload, 2)} s`, share = reload / 4, good = -1 },
		{ label = "Magazine", value = rounds, text = tostring(rounds), share = rounds / 60, good = 1 },
	}
	return stats
end

-- The gun as it would be with this part in the chosen place.
local function with(gun: Item, place: Place, part: string): Item?
	local trial = Inventory.copy(gun)
	local new = Inventory.new(part, "@trial")
	local _, problem = Gunsmith.swap(trial, place.holder, place.slot, new)
	return if problem then nil else trial
end

local function round(item: Item): ItemTypes.Def?
	local gun = Gunsmith.gun(item) or Guns.get(item.id)
	local magazine = item.parts and item.parts.magazine
	local rounds = if magazine then magazine.rounds else item.rounds
	local first = rounds and rounds[#rounds]
	local def = Items.get(item.chamber or first or "")
	if def and def.ammo then
		return def
	end
	local cheapest: ItemTypes.Def? = nil
	for _, other in Items.list do
		if gun and other.ammo and other.ammo.caliber == gun.caliber then
			if cheapest == nil or other.price < cheapest.price then
				cheapest = other
			end
		end
	end
	return cheapest
end

-- The two things a part changes most, in a few words.
local function effect(part: Gunsmith.Part): string
	local n = Numbers[part.id]
	type Word = { text: string, size: number }
	local words: { Word } = {}
	local function say(share: number?, what: string)
		if share and math.abs(share) >= 0.01 then
			local sign = if share > 0 then "+" else "-"
			table.insert(
				words,
				{ text = `{sign}{rounded(math.abs(share) * 100, 0)} % {what}`, size = math.abs(share) }
			)
		end
	end
	if n.zoom and n.zoom > 1 then
		table.insert(words, { text = `{n.zoom}x`, size = 9 })
	end
	if part.rounds then
		table.insert(words, { text = `{part.rounds} rounds`, size = 9 })
	end
	say(n.recoil, "recoil")
	say(n.loud, "noise")
	say(n.spread, "spread")
	say(n.speed, "speed")
	say((n.aim or 0) - (n.handling or 0) / 150, "aim time")
	table.sort(words, function(a: Word, b: Word)
		return a.size > b.size
	end)
	local text = {}
	for i = 1, math.min(2, #words) do
		-- There's room for two short ones or a long one.
		if i == 1 or #words[1].text + #words[2].text < 18 then
			table.insert(text, words[i].text)
		end
	end
	return if #text > 0 then table.concat(text, ", ") else `{rounded(n.kg, 2)} kg`
end

local function why(choice: Gunsmith.Choice): string
	local other = if choice.other then choice.other.name else "another part"
	if choice.problem == "blocked" or choice.problem == "covered" then
		return `Take off: {other}`
	elseif choice.problem == "needs" then
		return `First: {other}`
	elseif choice.problem == "caliber" then
		return "Take the magazine out"
	end
	return "Doesn't fit now"
end

-- A straight line from one point to another.
local function line(
	sheet: Sheet.Sheet,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	thick: number,
	colour: Style.Colour
)
	local length = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) + thick / 2 -- so bends have no gaps
	table.insert(sheet, {
		x = (x1 + x2 - length) / 2,
		y = (y1 + y2 - thick) / 2,
		w = length,
		h = thick,
		fill = colour,
		turn = math.deg(math.atan2(y2 - y1, x2 - x1)),
	})
end

-- The camera that puts the whole gun in the free space in the middle.
local function frame(
	input: Input,
	scale: number,
	side: number
): (CFrame, { x: number, y: number, w: number, h: number })
	local area = {
		x = math.floor((input.width - 1920 * scale) / 2) + LEFT * scale,
		y = HEAD * scale,
		w = (1920 - LEFT - FREE - (RIGHT - FREE) * side) * scale,
		h = input.height - (HEAD + FOOT) * scale,
	}
	local gun = Gunsmith.gun(input.gun) or Guns.get(input.gun.id)
	local front, back, top, low = -1.8, 1.1, 0.4, -0.65
	if gun then
		front, back = gun.rig.min.Z, gun.rig.max.Z
		top, low = gun.rig.max.Y, gun.rig.min.Y
	end
	local middle = Vector3.new(0, (top + low) / 2, (front + back) / 2)
	local tall = 2 * math.tan(math.rad(FIELD) / 2) -- of the picture, one stud away
	local wide = (back - front) / (area.w / input.height) / 0.9
	local high = (top - low) / (area.h / input.height) / 0.6
	local away = math.max(wide, high) / tall / input.look.near
	local turn = CFrame.Angles(0, math.rad(-90 + input.look.yaw), 0)
		* CFrame.Angles(math.rad(input.look.pitch), 0, 0)
	-- Moved aside so the gun is in the middle of the free space, not of the screen.
	local perPixel = tall * away / input.height
	local x = (area.x + area.w / 2 - input.width / 2) * perPixel
	local y = (area.y + area.h / 2 - input.height / 2) * perPixel
	return CFrame.new(middle) * turn * CFrame.new(-x, y, away), area
end

local function project(input: Input, camera: CFrame, point: Vector3): (number, number)
	local seen = camera:PointToObjectSpace(point)
	local scale = input.height / 2 / math.tan(math.rad(FIELD) / 2) / math.max(0.1, -seen.Z)
	return input.width / 2 + seen.X * scale, input.height / 2 - seen.Y * scale
end

-- `trial` is the gun as it would be with the part under the mouse.
local function graph(
	sheet: Sheet.Sheet,
	input: Input,
	trial: Item?,
	x: number,
	y: number,
	w: number,
	h: number,
	scale: number
)
	local gun, def = Gunsmith.gun(input.gun), round(input.gun)
	local ammo = def and def.ammo
	Look.words(sheet, x, y, w, scale, "Damage", { size = Look.small, colour = Look.dim })
	Look.words(sheet, x, y, w, scale, if def then def.short else "", { size = Look.small, align = "right" })
	if gun == nil or ammo == nil then
		return
	end
	local high = math.ceil(Look.small * scale * 1.2)
	local top, bottom, left = y + high + 14 * scale, y + h - high - 2 * scale, x + 44 * scale
	local right = x + w
	local most, far = 60, 500
	local full = ammo.damage * (ammo.pellets or 1)
	while full > most do
		most += 30
	end
	for i = 0, 2 do
		local at = bottom - (bottom - top) * i / 2
		Sheet.box(sheet, left, at, right - left, 1, Look.line)
		Look.words(sheet, x, at - high / 2, 36 * scale, scale, tostring(most * i // 2), {
			size = Look.small,
			colour = Look.dim,
			align = "right",
		})
	end
	for i, metres in { 0, far // 2, far } do
		local wide = 90 * scale
		local at = left + (right - left) * metres / far
		Look.words(sheet, at - wide * (i - 1) / 2, bottom + 2 * scale, wide, scale, `{metres} m`, {
			size = Look.small,
			colour = Look.dim,
			align = if i == 1 then "left" elseif i == 2 then "middle" else "right",
		})
	end
	local function curve(of: any, colour: Style.Colour)
		local lastX, lastY = 0, 0
		for i = 0, 20 do
			local damage = Ballistics.damage(full, Ballistics.speedAt(of, ammo.speed, far * i / 20))
			local px = left + (right - left) * i / 20
			local py = bottom - (bottom - top) * damage / most
			if i > 0 then
				line(sheet, lastX, lastY, px, py, math.max(2, 3 * scale), colour)
			end
			lastX, lastY = px, py
		end
	end
	local new = if trial then Gunsmith.gun(trial) else nil
	if new and new.muzzleSpeed ~= gun.muzzleSpeed then
		curve(gun, Look.line)
		curve(new, if new.muzzleSpeed > gun.muzzleSpeed then Look.good else Look.bad)
	else
		curve(gun, Look.bone)
	end
end

local function scaled(width: number, height: number): number
	return math.min(width / 1920, height / 1080)
end

-- Is the mouse on the list of parts?
function GunsmithLayout.inList(size: Vector2, mouse: Vector2): boolean
	local scale = scaled(size.X, size.Y)
	return mouse.X > size.X / 2 + (960 - RIGHT) * scale
end

function GunsmithLayout.solve(input: Input): Output
	local scale = scaled(input.width, input.height)
	local sheet: Sheet.Sheet = {}
	local function s(n: number): number
		return math.floor(n * scale + 0.5)
	end
	local gun = input.gun
	local def = Items.get(gun.id)
	local side = input.side or (if input.place then 1 else 0)
	local camera, area = frame(input, scale, side)
	local spots = Gunsmith.spots(gun)
	local place = input.place
	local chosen: Gunsmith.Spot? = nil
	for _, spot in spots do
		if place and spot.holder.uid == place.holder and spot.slot.name == place.slot and not spot.closed then
			chosen = spot
		end
	end

	local foot = input.height - s(Look.NAV)
	local bottom = foot - s(20)
	local x0 = math.floor((input.width - 1920 * scale) / 2) + s(Look.EDGE)
	local missing = Gunsmith.missing(gun)
	local warning = input.notice
	if warning == nil and #missing > 0 then
		warning = `Won't fire without: {string.lower(name(missing[1].name))}`
	end

	-- Left: everything on the gun, deeper parts moved in.
	local soft = s(90)
	Sheet.box(sheet, 0, 0, area.x - soft, input.height, Look.back, 0.04)
	table.insert(
		sheet,
		{
			x = area.x - soft,
			y = 0,
			w = soft,
			h = input.height,
			fill = Look.back,
			fade = 0.04,
			fades = "right",
		} :: any
	)
	local listW = area.x - soft - x0 + s(40)
	local y = s(HEAD)
	local lines, letters = Look.name(if def then def.name else gun.id, listW, 34 * scale)
	for _, text in lines do
		y = Look.words(sheet, x0, y, listW, scale, text, { size = letters / scale, bold = true })
	end
	y += s(10)
	local on: { Gunsmith.Spot } = {}
	for _, spot in spots do
		if spot.item and not spot.closed then
			table.insert(on, spot)
		end
	end
	local under = bottom - (if input.guns > 1 then s(72) else 0)
	local rowHeight = math.min(s(38), (under - y) // math.max(1, #on))
	for _, spot in on do
		local deep = select(2, string.gsub(spot.path, "/", ""))
		local chose = spot == chosen
		local go = { name = "place", arg = { holder = spot.holder.uid, slot = spot.slot.name } }
		table.insert(
			sheet,
			{
				x = x0,
				y = y,
				w = listW,
				h = rowHeight - 1,
				fill = if chose then Look.bone else nil,
				over = if chose then nil else Look.line,
				action = go,
			} :: any
		)
		local part = spot.part
		local x = x0 + s(10) + s(16) * deep
		local text = if part then part.name else name(spot.slot.name)
		local room = x0 + listW - x - s(6)
		local size = math.min(Look.small + 1, rowHeight / scale * 0.8)
		size *= math.min(1, room / math.max(1, Look.width(text, size, scale)))
		Page.word(sheet, x, y, room, rowHeight - 1, scale, text, {
			size = size,
			bold = chose,
			colour = if chose then Look.ink else Look.text,
		})
		y += rowHeight
	end
	if input.guns > 1 then
		Look.button(sheet, x0, bottom - s(56), listW, s(56), scale, {
			text = "Next gun",
			note = `{input.index} of {input.guns}`,
			action = { name = "next", arg = nil },
		})
	end

	-- Middle: a point on every place.
	local size = s(POINT)
	type Point = { x: number, y: number, tx: number, ty: number, spot: Gunsmith.Spot }
	local points: { Point } = {}
	for _, spot in spots do
		if not spot.closed then
			local at = spot.frame.Position
			local mark = spot.slot.mark
			if mark and spot.holder == gun then
				at = mark
			end
			local x, py = project(input, camera, at)
			table.insert(points, { x = x, y = py, tx = x, ty = py, spot = spot })
		end
	end
	-- Seen from the front or the back all of them lie on one spot: then they stand
	-- in a row on either side of the gun, with a line to where they belong.
	local leftmost, rightmost = math.huge, -math.huge
	for _, p in points do
		leftmost = math.min(leftmost, p.tx)
		rightmost = math.max(rightmost, p.tx)
	end
	local ended = #points > 4 and rightmost - leftmost < size * NARROW
	if ended then
		table.sort(points, function(a: Point, b: Point): boolean
			return if a.ty == b.ty then a.tx < b.tx else a.ty < b.ty
		end)
		local rows, middle: number = math.ceil(#points / 2), 0
		for _, p in points do
			middle += p.ty / #points
		end
		for i = 1, #points, 2 do
			local one, other = points[i], points[i + 1]
			if other and other.tx < one.tx then
				one, other = other, one
			end
			local y = middle + ((i - 1) / 2 - (rows - 1) / 2) * size * 1.5
			one.x, one.y = leftmost - size * BESIDE, y
			if other then
				other.x, other.y = rightmost + size * BESIDE, y
			end
		end
	end
	-- Points that would lie on top of each other make room. Those with something on
	-- them stay where they are for a free one.
	for _ = 1, 40 do
		for i, a in points do
			for j = i + 1, #points do
				local b = points[j]
				local dx, dy = b.x - a.x, b.y - a.y
				local apart = math.sqrt(dx * dx + dy * dy)
				local want = size * 1.35
				if apart < want then
					if apart < 0.01 then
						dx, dy, apart = 0, 1, 1
					end
					local push = (want - apart) / apart
					local first, second = a.spot.item ~= nil, b.spot.item ~= nil
					local share = if first == second then 0.5 elseif first then 0 else 1
					a.x -= dx * push * share
					a.y -= dy * push * share
					b.x += dx * push * (1 - share)
					b.y += dy * push * (1 - share)
				end
			end
		end
	end
	local mouse = input.mouse
	-- Free places are only specks until the mouse comes near: the gun is the page.
	local function rests(p: Point): boolean
		return mouse ~= nil
			and p.spot.item == nil
			and p.spot ~= chosen
			and not p.spot.slot.must
			and (mouse - Vector2.new(p.x, p.y)).Magnitude > s(REACH)
	end
	for _, p in points do
		p.x = math.clamp(p.x, area.x + size, area.x + area.w - size)
		p.y = math.clamp(p.y, area.y + size, area.y + area.h - size)
		if not rests(p) and math.abs(p.x - p.tx) + math.abs(p.y - p.ty) > size * 0.8 then
			line(sheet, p.tx, p.ty, p.x, p.y, math.max(1, s(2)), if ended then Look.line else Look.dim)
		end
	end
	for _, p in points do
		local on = p.spot == chosen
		local filled = p.spot.item ~= nil
		local go = { name = "place", arg = { holder = p.spot.holder.uid, slot = p.spot.slot.name } }
		local needed = p.spot.slot.must and not filled
		local edge = if on
			then Look.amber
			elseif needed then Look.bad
			elseif filled then Look.bone
			else Look.dim
		local rest = rests(p)
		local wide = if rest then size * 0.3 elseif filled or on or needed then size else size * 0.76
		table.insert(sheet, {
			x = p.x - wide / 2,
			y = p.y - wide / 2,
			w = wide,
			h = wide,
			fill = if rest then Look.bone else Look.back,
			fade = if rest then 0.45 else 0.2,
			line = if rest then nil else edge,
			round = wide / 2,
			action = go,
		})
		if filled or on then
			local dot = size * (if on then 0.5 else 0.34)
			table.insert(sheet, {
				x = p.x - dot / 2,
				y = p.y - dot / 2,
				w = dot,
				h = dot,
				fill = edge,
				round = dot / 2,
				action = go,
			})
		end
	end

	-- What the chosen point is called, right at it.
	for _, p in points do
		if p.spot == chosen then
			local text = name(p.spot.slot.name)
			local w = Look.width(text, Look.body, scale) + s(28)
			local h = s(38)
			local x = math.clamp(p.x - w / 2, area.x, area.x + area.w - w)
			local above = p.y - size / 2 - h - s(8)
			table.insert(
				sheet,
				{
					x = x,
					y = if above > area.y then above else p.y + size / 2 + s(8),
					w = w,
					h = h,
					fill = Look.back,
					fade = 0.15,
					line = Look.amber,
					text = text,
					look = true,
					size = Look.body * scale,
					bold = true,
					colour = Look.text,
					align = "middle",
				} :: any
			)
		end
	end
	Look.keys(sheet, area.x + area.w - s(16), s(HEAD), s(36), scale, {
		{ key = "Drag", text = "Turn" },
		{ key = "Wheel", text = "Closer" },
	})
	if side == 0 then
		Look.words(
			sheet,
			area.x + s(16),
			s(HEAD + 5),
			area.w / 2,
			scale,
			"Click a point to change the part",
			{
				size = Look.small,
				fade = 0.2,
			}
		)
	end

	-- Right: the parts for the chosen place.
	local open = (input.width + 1920 * scale) / 2 - RIGHT * scale
	local edge = math.floor(input.width - (input.width - open) * side)
	local rx = edge + s(GAP + 6)
	local rw = edge + s(RIGHT - Look.EDGE) - rx
	local listTop = s(HEAD + 112)
	local listHeight = bottom - listTop
	local most = 0
	if chosen and place and side > 0 then
		table.insert(
			sheet,
			{ x = edge, y = 0, w = input.width - edge, h = input.height, fill = Look.back, cover = true } :: any
		)
		Sheet.box(sheet, edge, 0, 1, input.height, Look.line, 0.4)
		local fitted = if chosen.item then chosen.item.id else nil
		local choices: { Gunsmith.Choice } = {}
		local hidden = 0
		for _, choice in Gunsmith.choices(gun, place.holder, place.slot) do
			local on = choice.part.id == fitted
			if Items.get(choice.part.id) then
				if input.all or on or (input.owned[choice.part.id] or 0) > 0 then
					table.insert(choices, choice)
				else
					hidden += 1
				end
			end
		end
		local function rank(choice: Gunsmith.Choice): number
			local on = choice.part.id == fitted
			local have = (input.owned[choice.part.id] or 0) > 0
			return (if on then 0 else 4) + (if have then 0 else 2) + (if choice.problem then 1 else 0)
		end
		table.sort(choices, function(a, b)
			local ra, rb = rank(a), rank(b)
			if ra ~= rb then
				return ra < rb
			end
			local pa, pb = Numbers[a.part.id].price, Numbers[b.part.id].price
			return if pa ~= pb then pa < pb else a.part.id < b.part.id
		end)

		local gap = s(8)
		local w, h, strip = (rw - gap - s(14)) // 2, s(TILE), s(STRIP)
		most = math.max(0, math.ceil(#choices / 2) * (h + gap) - gap - listHeight)
		local scroll = math.clamp(input.scroll, 0, most)
		for i, choice in choices do
			local x = rx + (i - 1) % 2 * (w + gap)
			local ty = listTop + (i - 1) // 2 * (h + gap) - scroll
			if ty + h > listTop and ty < listTop + listHeight then
				local part = choice.part
				local fits = part.id == fitted
				local have = input.owned[part.id] or 0
				local can = choice.problem == nil and (have > 0 or fits)
				local note = if fits
					then "On the gun"
					elseif have > 1 then `{have} in your stash`
					elseif have > 0 then "In your stash"
					else `{Sheet.number(Numbers[part.id].price)} Marks`
				local fade = if can then nil else 0.5
				Look.tile(sheet, x, ty, w, h - strip, scale, {
					picture = part.id,
					sort = "part",
					name = part.name,
					apart = true,
					fade = fade,
				})
				local lit = fits or input.hover == part.id
				table.insert(
					sheet,
					{
						x = x + 1,
						y = ty + h - strip,
						w = w - 1,
						h = strip,
						fill = if fits then Look.bone else Look.cell,
						line = Look.line,
					} :: any
				)
				local ink = if fits then Look.ink else nil
				local function word(text: string, at: number, bold: boolean, colour: Style.Colour)
					local letters = Look.small
						* math.min(1, (w - s(14)) / Look.width(text, Look.small, scale))
					Look.words(sheet, x + s(9), ty + h - strip + at, w - s(14), scale, text, {
						size = letters,
						bold = bold,
						colour = ink or colour,
					})
				end
				word(
					if choice.problem then why(choice) else effect(part),
					s(3),
					true,
					if choice.problem then Look.bad else Look.text
				)
				word(note, s(29), false, if have > 0 then Look.good else Look.dim)
				-- The whole of it can be clicked, and has an edge when the mouse is on it.
				table.insert(
					sheet,
					{
						x = x + 1,
						y = ty + 1,
						w = w - 1,
						h = h - 1,
						line = if lit then Look.bone else Look.line,
						action = (if fits then { name = "off" } else { name = "part", arg = part.id }) :: any,
					} :: any
				)
			end
		end
		-- Drawn after the tiles, so they scroll away under it.
		for _, cover in { { 0, listTop - s(8) }, { bottom, input.height - bottom } } do
			table.insert(
				sheet,
				{
					x = rx - 1,
					y = cover[1],
					w = input.width - rx + 1,
					h = cover[2],
					fill = Look.back,
					cover = true,
				} :: any
			)
		end
		Look.scroll(sheet, rx + rw - s(6), listTop, listHeight, scale, most + listHeight, scroll)
		Look.heading(
			sheet,
			rx,
			s(HEAD),
			rw,
			scale,
			name(place.slot),
			if chosen.part then chosen.part.name else "Empty"
		)
		local offW = if chosen.item then s(130) else 0
		Page.tabs(sheet, rx, s(HEAD + 42), rw - offW, scale, {
			{ text = "In stash", action = { name = "all", arg = false } },
			{ text = "All that fit", action = { name = "all", arg = true } },
		}, if input.all then 2 else 1)
		if chosen.item then
			Look.button(
				sheet,
				rx + rw - offW + s(8),
				s(HEAD + 42),
				offW - s(8),
				math.floor(54 * scale),
				scale,
				{
					text = "Take off",
					middle = true,
					action = { name = "off", arg = nil },
				}
			)
		end
		if #choices == 0 then
			local text = if hidden > 0
				then `{hidden} parts fit, but none is in your stash`
				else "Nothing fits here yet"
			Look.words(sheet, rx, listTop, rw, scale, text, { colour = Look.dim })
		end
	end

	-- Both strips lie over the list.
	Page.finish(sheet, input.width, input.height, {
		page = "guns",
		title = "Gunsmith",
		marks = input.money,
		notes = input.notes,
	})
	if warning then
		Look.words(sheet, (input.width - s(760)) // 2, s(15), s(760), scale, warning, {
			align = "middle",
			bold = true,
			colour = Look.bad,
		})
	end

	-- Below: what the gun does, and what the part under the mouse would change.
	local top = input.height - s(FOOT) + s(16)
	local panel = s(1920 - LEFT - RIGHT - 20)
	local px = math.floor(area.x + (area.w - panel) / 2)
	Look.surface(sheet, px, top, panel, bottom - top)
	local fx, fy = px + s(20), top + s(14)
	local fw, fh = panel - s(40), bottom - top - s(26)
	local now = GunsmithLayout.stats(gun)
	local trial = if input.hover and place then with(gun, place, input.hover) else nil
	local after = if trial then GunsmithLayout.stats(trial) else nil
	local column = math.floor(fw * 0.28)
	local step = math.floor(fh / 4)
	for i, stat in now do
		local x = fx + (i - 1) // 4 * (column + s(28))
		local sy = fy + (i - 1) % 4 * step
		local new = if after then after[i] else nil
		local text, tone = stat.text, nil
		if new and new.text ~= stat.text then
			text = new.text
			tone = if (new.value - stat.value) * stat.good > 0 then Look.good else Look.bad
		end
		Look.meter(
			sheet,
			x,
			sy,
			column,
			scale,
			stat.label,
			text,
			stat.share,
			Look.bone,
			if new and tone then { share = new.share, colour = tone } else nil
		)
	end
	local gx = fx + 2 * (column + s(28)) + s(8)
	graph(sheet, input, trial, gx, fy, fx + fw - gx, fh, scale)
	return { sheet = sheet, camera = camera, field = FIELD, most = most }
end

return GunsmithLayout
