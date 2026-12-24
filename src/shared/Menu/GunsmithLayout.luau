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
local Numbers = require("../Gunsmith/Numbers")
local Sheet = require("./Sheet")
local Style = require("./Style")

type Item = ItemTypes.Item

export type Place = { holder: string, slot: string }
export type Look = { yaw: number, pitch: number, near: number } -- degrees; near 1 fits the whole gun

export type Input = {
	width: number,
	height: number,
	gun: Item,
	owned: { [string]: number }, -- part id to how many are lying around
	place: Place?, -- the chosen place
	hover: string?, -- part id under the mouse
	all: boolean, -- also show parts you don't have
	scroll: number,
	look: Look,
	notice: string?,
	guns: number, -- how many there are to build on
	index: number, -- which one this is
}

export type Output = {
	sheet: Sheet.Sheet,
	camera: CFrame, -- in the gun's space
	field: number, -- vertical field of view, degrees
	most: number, -- how far the list scrolls
}

local GunsmithLayout = {}

local FIELD = 24
local LEFT, RIGHT, FOOT, HEAD = 330, 470, 290, 84
local POINT = 24
local PAD = 28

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
	local rounds = if def and def.magazine then def.magazine.size else 0
	local group = math.tan(math.rad(gun.spread)) * 100 * 100
	local speed = gun.muzzleSpeed / Ballistics.STUDS
	local loud = (gun.loud or 1) * 100
	local weight = Inventory.weight(item)
	local reload = gun.reloadTime.loaded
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

local function round(item: Item): ItemTypes.Ammo?
	local gun = Gunsmith.gun(item) or Guns.get(item.id)
	local magazine = item.parts and item.parts.magazine
	local rounds = if magazine then magazine.rounds else item.rounds
	local first = rounds and rounds[#rounds]
	local def = Items.get(item.chamber or first or "")
	if def and def.ammo then
		return def.ammo
	end
	local cheapest: ItemTypes.Def? = nil
	for _, other in Items.list do
		if gun and other.ammo and other.ammo.caliber == gun.caliber then
			if cheapest == nil or other.price < cheapest.price then
				cheapest = other
			end
		end
	end
	return cheapest and cheapest.ammo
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
				{ text = `{sign}{rounded(math.abs(share) * 100, 0)}% {what}`, size = math.abs(share) }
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
		table.insert(text, words[i].text)
	end
	return if #text > 0 then table.concat(text, "   ") else `{rounded(n.kg, 2)} kg`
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
	local length = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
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
local function frame(input: Input, scale: number): (CFrame, { x: number, y: number, w: number, h: number })
	local area = {
		x = LEFT * scale,
		y = HEAD * scale,
		w = input.width - (LEFT + RIGHT) * scale,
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
	local wide = (back - front) / (area.w / input.height) / 0.86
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

local function graph(
	sheet: Sheet.Sheet,
	input: Input,
	x: number,
	y: number,
	w: number,
	h: number,
	scale: number
)
	local gun, ammo = Gunsmith.gun(input.gun), round(input.gun)
	local small = math.floor(12 * scale)
	Sheet.text(sheet, x, y, w, "DAMAGE BY DISTANCE", { size = small, colour = Style.dim, bold = true })
	if gun == nil or ammo == nil then
		return
	end
	local top, bottom, left = y + 30 * scale, y + h - 24 * scale, x + 34 * scale
	local right = x + w
	local most, far = 60, 500
	local full = ammo.damage * (ammo.pellets or 1)
	while full > most do
		most += 30
	end
	for i = 0, 3 do
		local level = most * i / 3
		local at = bottom - (bottom - top) * i / 3
		Sheet.box(sheet, left, at, right - left, 1, Style.line)
		Sheet.text(
			sheet,
			x,
			at - small * 0.75,
			28 * scale,
			tostring(math.floor(level)),
			{ size = small, colour = Style.dim, align = "right" }
		)
	end
	for i = 0, 5 do
		local at = left + (right - left) * i / 5
		local align: "left" | "right" | "middle" = if i == 0
			then "left"
			elseif i == 5 then "right"
			else "middle"
		local from = if i == 0 then at elseif i == 5 then at - 60 * scale else at - 30 * scale
		Sheet.text(
			sheet,
			from,
			bottom + 4 * scale,
			60 * scale,
			`{far * i // 5}{if i == 5 then " m" else ""}`,
			{ size = small, colour = Style.dim, align = align }
		)
	end
	local lastX, lastY = 0, 0
	for i = 0, 20 do
		local damage = Ballistics.damage(full, Ballistics.speedAt(gun, ammo.speed, far * i / 20))
		local px = left + (right - left) * i / 20
		local py = bottom - (bottom - top) * damage / most
		if i > 0 then
			line(sheet, lastX, lastY, px, py, math.max(2, 2.5 * scale), Style.accent)
		end
		lastX, lastY = px, py
	end
end

local function scaled(width: number, height: number): number
	return math.min(width / 1920, height / 1080)
end

-- Is the mouse on the list of parts?
function GunsmithLayout.inList(size: Vector2, mouse: Vector2): boolean
	return mouse.X > size.X - RIGHT * scaled(size.X, size.Y)
end

function GunsmithLayout.solve(input: Input): Output
	local scale = scaled(input.width, input.height)
	local sheet: Sheet.Sheet = {}
	local function s(n: number): number
		return math.floor(n * scale + 0.5)
	end
	local gun = input.gun
	local def = Items.get(gun.id)
	local camera, area = frame(input, scale)
	local spots = Gunsmith.spots(gun)
	local place = input.place
	local chosen: Gunsmith.Spot? = nil
	for _, spot in spots do
		if place and spot.holder.uid == place.holder and spot.slot.name == place.slot and not spot.closed then
			chosen = spot
		end
	end

	-- Head: the gun's name, and why it won't fire.
	local pad = s(PAD)
	Sheet.button(sheet, pad, s(24), s(92), s(36), "Back", { name = "back", arg = nil }, { size = s(15) })
	Sheet.text(
		sheet,
		pad + s(112),
		s(22),
		area.x + area.w - pad - s(112),
		if def then def.name else gun.id,
		{ size = s(24), bold = true }
	)
	if input.guns > 1 then
		Sheet.button(
			sheet,
			pad,
			input.height - pad - s(36),
			s(200),
			s(36),
			`Next gun ({input.index} of {input.guns})`,
			{ name = "next", arg = nil },
			{ size = s(14) }
		)
	end
	local missing = Gunsmith.missing(gun)
	local warning = input.notice
	if warning == nil and #missing > 0 then
		warning = `Won't fire without: {string.lower(name(missing[1].name))}`
	end
	if warning then
		Sheet.text(
			sheet,
			area.x,
			area.y + s(4),
			area.w,
			warning,
			{ size = s(16), colour = Style.bad, align = "middle", bold = true }
		)
	end

	-- Left: everything on the gun, deeper parts moved in.
	local y = s(HEAD + 16)
	local rowHeight = s(23)
	Sheet.text(sheet, pad, y, s(240), "ON THIS GUN", { size = s(12), colour = Style.dim, bold = true })
	y += s(24)
	for _, spot in spots do
		if spot.item and not spot.closed then
			local deep = select(2, string.gsub(spot.path, "/", ""))
			local x = pad + s(14) * deep
			local w = s(LEFT) - x
			local on = chosen ~= nil and spot == chosen
			local go = { name = "place", arg = { holder = spot.holder.uid, slot = spot.slot.name } }
			table.insert(sheet, {
				x = pad - s(6),
				y = y,
				w = s(LEFT) - pad + s(6),
				h = rowHeight - 1,
				fill = if on then Style.cell else Style.back,
				fade = if on then 0 else 1,
				action = go,
			})
			local part = spot.part
			Sheet.text(
				sheet,
				x,
				y + s(1),
				w,
				if part then part.name else name(spot.slot.name),
				{ size = s(14), colour = if on then Style.accent else Style.text }
			)
			y += rowHeight
		end
	end

	-- Middle: a point on every place.
	local size = s(POINT)
	local points: { { x: number, y: number, tx: number, ty: number, spot: Gunsmith.Spot } } = {}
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
	-- Points that would lie on top of each other make room.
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
					local push = (want - apart) / 2 / apart
					a.x -= dx * push
					a.y -= dy * push
					b.x += dx * push
					b.y += dy * push
				end
			end
		end
	end
	for _, p in points do
		p.x = math.clamp(p.x, area.x + size, area.x + area.w - size)
		p.y = math.clamp(p.y, area.y + size, area.y + area.h - size)
		if math.abs(p.x - p.tx) + math.abs(p.y - p.ty) > size * 0.8 then
			line(sheet, p.tx, p.ty, p.x, p.y, math.max(1, s(1)), Style.dim)
		end
	end
	for _, p in points do
		local on = p.spot == chosen
		local filled = p.spot.item ~= nil
		local go = { name = "place", arg = { holder = p.spot.holder.uid, slot = p.spot.slot.name } }
		local needed = p.spot.slot.must and not filled
		local edge = if on
			then Style.accent
			elseif needed then Style.bad
			elseif filled then Style.text
			else Style.dim
		table.insert(sheet, {
			x = p.x - size / 2,
			y = p.y - size / 2,
			w = size,
			h = size,
			fill = Style.back,
			fade = 0.25,
			line = edge,
			round = size / 2,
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

	-- Right: the parts for the chosen place.
	local rx, rw = input.width - s(RIGHT) + s(10), s(RIGHT) - s(10) - pad
	local listTop = s(HEAD + 84)
	local listHeight = input.height - listTop - pad
	Sheet.box(sheet, rx - s(16), 0, s(RIGHT) + s(6), input.height, Style.panel, 0.12)
	local most = 0
	if chosen == nil or place == nil then
		Sheet.text(sheet, rx, s(30), rw, "Pick a point on the gun", { size = s(18), bold = true })
	else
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

		local gap = s(10)
		local w, h = (rw - gap) // 2, s(136)
		most = math.max(0, math.ceil(#choices / 2) * (h + gap) - gap - listHeight)
		local scroll = math.clamp(input.scroll, 0, most)
		for i, choice in choices do
			local x = rx + (i - 1) % 2 * (w + gap)
			local ty = listTop + (i - 1) // 2 * (h + gap) - scroll
			if ty + h > listTop and ty < listTop + listHeight then
				local part = choice.part
				local on = part.id == fitted
				local have = input.owned[part.id] or 0
				local can = choice.problem == nil and (have > 0 or on)
				table.insert(sheet, {
					x = x,
					y = ty,
					w = w,
					h = h,
					fill = Style.cell,
					fade = if can then 0 else 0.45,
					line = if on
						then Style.accent
						elseif input.hover == part.id then Style.text
						else Style.line,
					action = if on then { name = "off", arg = nil } else { name = "part", arg = part.id },
				})
				table.insert(sheet, {
					x = x + s(26),
					y = ty + s(8),
					w = w - s(52),
					h = s(62),
					picture = part.id,
					fade = if can then 0 else 0.5,
				})
				Sheet.text(
					sheet,
					x + s(10),
					ty + s(74),
					w - s(20),
					part.name,
					{ size = s(14), bold = true, colour = if can then Style.text else Style.dim }
				)
				Sheet.text(
					sheet,
					x + s(10),
					ty + s(93),
					w - s(20),
					effect(part),
					{ size = s(12), colour = Style.dim }
				)
				local note, tone = "", Style.dim
				if on then
					note, tone = "On the gun", Style.accent
				elseif choice.problem then
					note, tone = why(choice), Style.bad
				elseif have > 0 then
					note, tone = if have > 1 then `{have} in stash` else "In stash", Style.good
				else
					note = `Not in stash · {Sheet.number(Numbers[part.id].price)}`
				end
				Sheet.text(sheet, x + s(10), ty + s(112), w - s(20), note, { size = s(12), colour = tone })
			end
		end
		-- Drawn after the tiles, so they scroll away under it.
		for _, edge in { { 0, listTop - s(8) }, { input.height - pad + s(4), pad } } do
			table.insert(sheet, {
				x = rx - s(16),
				y = edge[1],
				w = s(RIGHT) + s(6),
				h = edge[2],
				fill = Style.panel,
				cover = true,
			})
		end
		Sheet.text(sheet, rx, s(24), rw - s(100), name(place.slot), { size = s(22), bold = true })
		Sheet.text(
			sheet,
			rx,
			s(54),
			rw,
			if chosen.part then chosen.part.name else "Empty",
			{ size = s(14), colour = Style.dim }
		)
		if chosen.item then
			Sheet.button(
				sheet,
				rx + rw - s(92),
				s(26),
				s(92),
				s(34),
				"Take off",
				{ name = "off", arg = nil },
				{ size = s(14) }
			)
		end
		local half = (rw - gap) // 2
		for i, tab in { { text = "In stash", all = false }, { text = "All that fit", all = true } } do
			local on = tab.all == input.all
			Sheet.button(
				sheet,
				rx + (i - 1) * (half + gap),
				s(HEAD + 34),
				half,
				s(32),
				tab.text,
				{ name = "all", arg = tab.all },
				{ size = s(14), colour = if on then Style.accent else Style.dim, bold = on }
			)
		end
		if #choices == 0 then
			local text = if hidden > 0
				then `{hidden} parts fit, none in your stash`
				else "Nothing fits here yet"
			Sheet.text(sheet, rx, listTop + s(20), rw, text, { size = s(15), colour = Style.dim })
		end
	end

	-- Below: what the gun does, and what the part under the mouse would change.
	local fx, fy = area.x + s(20), input.height - s(FOOT) + s(16)
	local fw, fh = area.w - s(56), s(FOOT) - s(16) - pad
	Sheet.box(sheet, fx - s(20), fy - s(16), fw + s(40), fh + s(32), Style.panel, 0.2)
	local now = GunsmithLayout.stats(gun)
	local trial = if input.hover and place then with(gun, place, input.hover) else nil
	local after = if trial then GunsmithLayout.stats(trial) else nil
	local column = math.floor(fw * 0.29)
	local step = math.floor(fh / 4)
	for i, stat in now do
		local x = fx + (i - 1) // 4 * (column + s(28))
		local sy = fy + (i - 1) % 4 * step
		local new = if after then after[i] else nil
		local change = if new then new.value - stat.value else 0
		local text, tone = stat.text, Style.text
		if new and new.text ~= stat.text then
			text = new.text
			tone = if change * stat.good > 0 then Style.good else Style.bad
		end
		Sheet.text(sheet, x, sy, column, stat.label, { size = s(13), colour = Style.dim })
		Sheet.text(sheet, x, sy, column, text, { size = s(15), colour = tone, align = "right", bold = true })
		local bar, share = sy + s(25), math.clamp(stat.share, 0, 1)
		Sheet.box(sheet, x, bar, column, s(4), Style.line)
		if new and tone ~= Style.text then
			local to = math.clamp(new.share, 0, 1)
			Sheet.box(sheet, x, bar, math.floor(column * math.min(share, to)), s(4), Style.text)
			local from = math.floor(column * math.min(share, to))
			Sheet.box(
				sheet,
				x + from,
				bar,
				math.max(2, math.floor(column * math.abs(share - to))),
				s(4),
				tone
			)
		else
			Sheet.box(sheet, x, bar, math.floor(column * share), s(4), Style.text)
		end
	end
	local gx = fx + 2 * (column + s(28)) + s(8)
	graph(sheet, input, gx, fy, fx + fw - gx, fh, scale)
	return { sheet = sheet, camera = camera, field = FIELD, most = most }
end

return GunsmithLayout
