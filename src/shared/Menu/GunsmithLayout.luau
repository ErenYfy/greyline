--!strict
-- The gun building screen: the gun in the middle, above and below it a tile for
-- every place with what is on it and a line to where it sits, the parts for the
-- chosen place on the right, and at the foot what the gun does. The tiles stand
-- still while the gun turns. Pure, so previews show the same.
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
	mouse: Vector2?, -- the tile under it says what the part is called
}

export type Output = {
	sheet: Sheet.Sheet,
	camera: CFrame, -- in the gun's space
	field: number, -- vertical field of view, degrees
	most: number, -- how far the list scrolls
}

local GunsmithLayout = {}

local FIELD = 24
local RIGHT = 540 -- the list on the right
local NAME = 78 -- where the gun's name stands
local ROWS, TILE = 134, 104 -- where the upper tiles begin, and how big they are at most
local PANEL = 206 -- what the gun does
local AIR = 10 -- between tiles and gun
local DOT = 14
local GAP = 18
local PART, STRIP = 178, 58 -- a part in the list, and the words under its picture

local NAMES: { [string]: string } = {
	barrel = "Barrel",
	bayonet = "Bayonet",
	bipod = "Bipod",
	bottom = "Rail below",
	buttpad = "Butt pad",
	charging = "Charge handle",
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
	magnifier = "Magnifier",
	mount = "Mount",
	muzzle = "Muzzle",
	offset = "Offset mount",
	optic = "Sight",
	pistolgrip = "Pistol grip",
	rail = "Rail piece",
	rail_ext = "Rail",
	receiver = "Receiver",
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
	colour: Style.Colour,
	fade: number?
)
	local length = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) + thick / 2 -- so bends have no gaps
	table.insert(sheet, {
		x = (x1 + x2 - length) / 2,
		y = (y1 + y2 - thick) / 2,
		w = length,
		h = thick,
		fill = colour,
		fade = fade,
		turn = math.deg(math.atan2(y2 - y1, x2 - x1)),
	})
end

-- The camera that puts the whole gun in the free space in the middle.
local function frame(
	input: Input,
	scale: number,
	side: number
): (CFrame, { x: number, y: number, w: number, h: number })
	local over = ROWS + TILE + AIR
	local area = {
		x = math.floor((input.width - 1920 * scale) / 2) + Look.EDGE * scale,
		y = over * scale,
		w = (1920 - Look.EDGE * 2 - (RIGHT - Look.EDGE + GAP) * side) * scale,
		h = input.height - (over + AIR + TILE + GAP + PANEL + 20 + Look.NAV) * scale,
	}
	local gun = Gunsmith.gun(input.gun) or Guns.get(input.gun.id)
	local front, back, top, low = -1.8, 1.1, 0.4, -0.65
	if gun then
		front, back = gun.rig.min.Z, gun.rig.max.Z
		top, low = gun.rig.max.Y, gun.rig.min.Y
	end
	local middle = Vector3.new(0, (top + low) / 2, (front + back) / 2)
	local tall = 2 * math.tan(math.rad(FIELD) / 2) -- of the picture, one stud away
	local wide = (back - front) / (area.w / input.height) / 0.94
	local high = (top - low) / (area.h / input.height) / 0.9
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

-- Puts things that want to stand at `want` next to each other, `apart` from one
-- another and between `low` and `high`, as near to there as they can. They come in order.
function GunsmithLayout.spread(list: { any }, apart: number, low: number, high: number)
	type Group = { first: number, count: number, sum: number }
	local groups: { Group } = {}
	local function start(group: Group): number
		local at = group.sum / group.count
		return math.clamp(at, low, math.max(low, high - (group.count - 1) * apart))
	end
	for i, thing in list do
		table.insert(groups, { first = i, count = 1, sum = thing.want })
		while #groups > 1 do
			local a, b = groups[#groups - 1], groups[#groups]
			if start(a) + a.count * apart <= start(b) then
				break
			end
			-- Those of `b` stand a.count places further than where the group begins.
			a.sum += b.sum - b.count * a.count * apart
			a.count += b.count
			table.remove(groups)
		end
	end
	for _, group in groups do
		for i = 0, group.count - 1 do
			list[group.first + i].at = start(group) + i * apart
		end
	end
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
	local tiles: Sheet.Sheet, later: Sheet.Sheet = {}, {}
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

	-- The light falls on the gun, not on what stands around it.
	for _, band in
		{
			{ 0, area.y, "down" },
			{ area.y + area.h, input.height - area.y - area.h, "up" },
		} :: { any }
	do
		table.insert(
			sheet,
			{
				x = 0,
				y = band[1],
				w = input.width,
				h = band[2],
				fill = Look.back,
				fade = 0.06,
				fades = band[3],
			} :: any
		)
	end

	-- Its name, and the way to the next one.
	local title = if def then def.name else gun.id
	local titleW = math.min(math.ceil(Look.width(title, 40, scale)), area.w - s(260))
	Look.words(sheet, x0, s(NAME), titleW, scale, title, { size = 40, bold = true })
	if input.guns > 1 then
		Look.button(sheet, x0 + titleW + s(24), s(NAME + 2), s(220), s(44), scale, {
			text = "Next gun",
			note = `{input.index} of {input.guns}`,
			action = { name = "next", arg = nil },
		})
	end
	if side == 0 then
		Look.keys(sheet, area.x + area.w, s(NAME + 6), s(36), scale, {
			{ key = "Click", text = "Change a part" },
			{ key = "Drag", text = "Turn" },
			{ key = "Wheel", text = "Closer" },
		})
	end

	-- A tile for every place. Where it stands is counted with the gun at rest, so
	-- only the lines move when it turns.
	local still = frame(
		{
			width = input.width,
			height = input.height,
			gun = gun,
			look = { yaw = 0, pitch = 0, near = 1 },
		} :: any,
		scale,
		side
	)
	type Stand = { spot: Gunsmith.Spot, x: number, y: number, want: number, up: number, at: number }
	local stands: { Stand } = {}
	for _, spot in spots do
		if not spot.closed then
			local at = spot.frame.Position
			local mark = spot.slot.mark
			if mark and spot.holder == gun then
				at = mark
			end
			local x, y = project(input, camera, at)
			table.insert(
				stands,
				{ spot = spot, x = x, y = y, want = project(input, still, at), up = at.Y, at = 0 }
			)
		end
	end
	table.sort(stands, function(a: Stand, b: Stand): boolean
		return if a.up ~= b.up then a.up > b.up else a.spot.path < b.spot.path
	end)
	local half = math.ceil(#stands / 2)
	local gap = s(8)
	local size = math.min(s(TILE), math.floor((area.w + gap) / math.max(1, half) - gap))
	for row = 1, 2 do
		local list: { Stand } = {}
		table.move(stands, if row == 1 then 1 else half + 1, if row == 1 then half else #stands, 1, list)
		table.sort(list, function(a: Stand, b: Stand): boolean
			return if a.want ~= b.want then a.want < b.want else a.spot.path < b.spot.path
		end)
		GunsmithLayout.spread(list, size + gap, area.x + size / 2, area.x + area.w - size / 2)
		local y = if row == 1 then s(ROWS) + (s(TILE) - size) else math.floor(area.y + area.h + s(AIR))
		for _, stand in list do
			local spot = stand.spot
			local chose, filled = spot == chosen, spot.item ~= nil
			local needed = spot.slot.must and not filled
			local x = math.floor(stand.at - size / 2)
			local mouse = input.mouse
			local lit = mouse ~= nil
				and mouse.X >= x
				and mouse.X < x + size
				and mouse.Y >= y
				and mouse.Y < y + size
			local go = { name = "place", arg = { holder = spot.holder.uid, slot = spot.slot.name } }
			local colour = if chose
				then Look.amber
				elseif needed then Look.bad
				elseif filled or lit then Look.bone
				else Look.dim
			local strong = chose or lit or needed
			local from = if row == 1 then y + size else y
			line(
				sheet,
				stand.at,
				from,
				stand.x,
				stand.y,
				math.max(1, s(if strong then 3 else 2)),
				colour,
				if strong then 0.1 elseif filled then 0.5 else 0.78
			)
			local dot = s(if filled or strong then DOT else DOT * 0.6)
			table.insert(sheet, {
				x = stand.x - dot / 2,
				y = stand.y - dot / 2,
				w = dot,
				h = dot,
				fill = colour,
				fade = if filled or strong then 0 else 0.35,
				line = Look.back,
				round = dot / 2,
			})
			-- Bigger than it looks, so that it can be hit, but never over another one.
			local reach = s(DOT * 2)
			for _, other in stands do
				if other ~= stand then
					local apart = math.max(math.abs(other.x - stand.x), math.abs(other.y - stand.y))
					reach = math.min(reach, math.max(apart, 1))
				end
			end
			table.insert(sheet, {
				x = stand.x - reach / 2,
				y = stand.y - reach / 2,
				w = reach,
				h = reach,
				action = go,
			})
			table.insert(
				tiles,
				{
					x = x,
					y = y,
					w = size,
					h = size,
					fill = if filled then Look.cell else Look.panel,
					fade = if filled then 0.02 else 0.25,
					line = if strong then colour elseif filled then Look.dim else Look.line,
					over = Look.line,
					action = go,
				} :: any
			)
			local label = name(spot.slot.name)
			local letters = math.min(19, 19 * (size - s(8)) / math.max(1, Look.width(label, 19, scale)))
			local under = math.ceil(19 * scale * 1.25)
			Look.words(tiles, x + s(4), y + s(3), size - s(8), scale, label, {
				size = letters,
				bold = chose,
				colour = if chose
					then Look.amber
					elseif needed then Look.bad
					elseif filled then Look.text
					else Look.dim,
			})
			if spot.item then
				table.insert(tiles, {
					x = x,
					y = y + under,
					w = size,
					h = size - under - s(3),
					picture = spot.item.id,
					pad = 0.05,
				})
			end
			if lit and not chose then
				local text = if spot.part then spot.part.name else "Free"
				local w = math.ceil(Look.width(text, Look.small, scale)) + s(24)
				table.insert(
					later,
					{
						x = math.clamp(stand.at - w / 2, area.x, area.x + area.w - w),
						y = if row == 1 then y + size + s(6) else y - s(40),
						w = w,
						h = s(34),
						fill = Look.back,
						fade = 0.08,
						line = Look.dim,
						text = text,
						look = true,
						size = Look.small * scale,
						colour = Look.text,
						align = "middle",
					} :: any
				)
			end
		end
	end
	-- Over all lines, and the names over all of it.
	for _, over in { tiles, later } do
		table.move(over, 1, #over, #sheet + 1, sheet)
	end

	-- At the foot: what the gun does, and what the part under the mouse would change.
	local top = bottom - s(PANEL)
	Look.surface(sheet, x0, top, area.w, bottom - top)
	local fx, fy = x0 + s(20), top + s(12)
	local fw, fh = area.w - s(40), bottom - top - s(22)
	local now = GunsmithLayout.stats(gun)
	local trial = if input.hover and place then with(gun, place, input.hover) else nil
	local after = if trial then GunsmithLayout.stats(trial) else nil
	local column, between = s(350), s(36)
	local step = math.floor(fh / 4)
	for i, stat in now do
		local x = fx + (i - 1) // 4 * (column + between)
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
	local gx = fx + 2 * (column + between)
	graph(sheet, input, trial, gx, fy, fx + fw - gx, fh, scale)

	-- Right: the parts for the chosen place.
	local open = (input.width + 1920 * scale) / 2 - RIGHT * scale
	local edge = math.floor(input.width - (input.width - open) * side)
	local rx = edge + s(GAP + 6)
	local rw = edge + s(RIGHT - Look.EDGE) - rx
	local listTop = s(NAME + 118)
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
		local w, h, strip = (rw - gap - s(14)) // 2, s(PART), s(STRIP)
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
			s(NAME + 6),
			rw,
			scale,
			name(place.slot),
			if chosen.part then chosen.part.name else "Empty"
		)
		local offW = if chosen.item then s(130) else 0
		Page.tabs(sheet, rx, s(NAME + 48), rw - offW, scale, {
			{ text = "In stash", action = { name = "all", arg = false } },
			{ text = "All that fit", action = { name = "all", arg = true } },
		}, if input.all then 2 else 1)
		if chosen.item then
			Look.button(
				sheet,
				rx + rw - offW + s(8),
				s(NAME + 48),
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

	return { sheet = sheet, camera = camera, field = FIELD, most = most }
end

return GunsmithLayout
