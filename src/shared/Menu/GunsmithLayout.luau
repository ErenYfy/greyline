--!strict
-- The gun building screen. Left: your guns, as they lie in the stash. In the
-- middle the chosen one with a point on every part, under it a cell for every
-- place on it, the free ones too, and what the gun does. Right: the parts for the
-- chosen place, or without one everything in your stash that fits this gun.
-- Pure, so previews show the same.
local Builds = require("../Gunsmith/Builds")
local Gunsmith = require("../Gunsmith")
local Guns = require("../Guns")
local Inventory = require("../Inventory")
local ItemTypes = require("../Items/Types")
local GunLoad = require("../Inventory/GunLoad")
local Items = require("../Items")
local Look = require("./Look")
local LootRoll = require("../Inventory/LootRoll")
local Measure = require("../Gunsmith/Measure")
local Numbers = require("../Gunsmith/Numbers")
local Orders = require("../Progress/Orders")
local Page = require("./Page")
local PartShop = require("../Traders/PartShop")
local QuestTypes = require("../Progress/QuestTypes")
local Sheet = require("./Sheet")
local Shown = require("../Inventory/Shown")
local Style = require("./Style")

type Item = ItemTypes.Item

export type Place = { holder: string, slot: string }
export type Turned = { yaw: number, pitch: number, near: number } -- degrees; near 1 fits the whole gun

export type Order = { task: QuestTypes.Task, name: string } -- the quest's name

-- A part of yours and where it would go.
export type Loose = { part: string, holder: string, slot: string, count: number }

-- One saved build of this gun. `index` is its place in all of them.
export type Saved = { index: number, item: Item, plan: Builds.Plan }

export type Input = {
	width: number,
	height: number,
	gun: Item,
	guns: { { item: Item, worn: boolean } }, -- all that can be built on; `worn`: you carry it
	gunScroll: number?,
	overGun: string?, -- the one the mouse is on
	owned: { [string]: number }, -- part id to how many are lying around
	place: Place?, -- the chosen place
	loose: { Loose }?, -- both from GunsmithLayout.loose
	fits: { [string]: number }?,
	over: Place?, -- the place the mouse is on
	hover: Loose?, -- the part under the mouse
	all: boolean, -- also show parts you don't have
	scroll: number,
	look: Turned,
	notice: string?,
	money: number?,
	notes: { [string]: string }?, -- pages where something waits
	orders: { Order }?, -- quests that ask for a gun built to measure
	shop: { [string]: PartShop.Sold }?, -- by part: what traders sell
	sure: string?, -- the part that is bought with one more click
	saved: { Saved }?, -- saved builds of this gun
	builds: boolean?, -- they are on the right instead of the parts
	buying: boolean?, -- or what traders have for this gun
	offers: { Loose }?, -- that, from GunsmithLayout.offers
	full: boolean?, -- no more can be saved
	overBuild: number?, -- the one the mouse is on
	sureBuild: number?, -- the one that buys its parts with one more click
	keys: boolean?, -- there is a mouse, so say what it does
}

export type Output = {
	sheet: Sheet.Sheet,
	camera: CFrame, -- in the gun's space
	field: number, -- vertical field of view, degrees
	most: number, -- how far the parts scroll
	mostGuns: number, -- how far the guns scroll
}

local GunsmithLayout = {}

local FIELD = 24
local TOP = Look.NAV + 20 -- where everything begins
local LEFT, RIGHT = 300, 500 -- your guns, and the parts
local GAP = 32 -- between those and the middle
local HEADING = 40
local GUN = 124 -- one of your guns
local CELL, BETWEEN = 100, 6 -- a place on the gun
local PANEL = 158 -- what the gun does
local COLUMNS = 4
local DOT = 16
local PART, STRIP = 172, 58 -- a part in the list, and the words under its picture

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

local MODES: { [string]: string } = { semi = "Single", auto = "Auto" }
local BY_HAND: { [string]: string } = { bolt = "Bolt", pump = "Pump" }

-- One line per thing a gun does. `good` is 1 when more is better, and without a
-- `share` there is nothing to measure. How hard it hits isn't here: that is up to the round.
export type Stat = { label: string, value: number, text: string, share: number?, good: number }

function GunsmithLayout.stats(item: Item): { Stat }
	local base = Guns.get(item.id)
	local gun = Gunsmith.gun(item) or base
	if gun == nil then
		return {}
	end
	local numbers = Measure.of(item) :: Measure.Numbers
	local rounds, group, speed = numbers.rounds, numbers.spread, numbers.speed
	local loud, weight = numbers.noise, numbers.weight
	local times = gun.reloadTime
	-- From empty to full where the rounds go in one by one.
	local magazine = item.parts and item.parts.magazine
	local reload = if gun.inside
		then times.open + times.round * gun.inside + times.close
		else times.loaded * GunLoad.heft(gun, magazine)
	local modes = {}
	for _, mode in gun.modes do
		table.insert(modes, MODES[mode])
	end
	local hand = BY_HAND[gun.action]
	local stats: { Stat } = {
		{
			label = "Recoil up",
			value = gun.recoil.climb,
			text = rounded(gun.recoil.climb * 100, 0),
			share = gun.recoil.climb / 1.6,
			good = -1,
		},
		{
			label = "Recoil sideways",
			value = gun.recoil.side,
			text = rounded(gun.recoil.side * 100, 0),
			share = gun.recoil.side / 0.65,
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
		{
			label = "Rounds a minute",
			value = gun.rpm,
			text = tostring(gun.rpm),
			share = gun.rpm / 1100,
			good = 1,
		},
		{ label = "Fires", value = 0, text = hand or table.concat(modes, ", "), good = 1 },
		{ label = "Ammo", value = 0, text = Items.caliber(gun.caliber), good = 1 },
	}
	return stats
end

local ON_IT = { gasblock = true, irons = true, frontsight = true } -- their marks float beside them
local EYES = Vector3.new(0, 0.09, 0) -- from the foot of a sight to its middle

-- Where a place's point is, in the gun's space: on what is there, not where it's mounted.
local function point(gun: Item, spots: { Gunsmith.Spot }, spot: Gunsmith.Spot): Vector3
	local at = spot.frame.Position
	local item, slot = spot.item, spot.slot
	if item and (slot.name == "handguard" or slot.name == "stock") then
		-- What goes on it says how far it reaches.
		local far, reach = at, 0
		for _, other in spots do
			local off = other.frame.Position - at
			if other.holder == item and off.Magnitude > reach then
				far, reach = other.frame.Position, off.Magnitude
			end
		end
		-- In the middle, on its own line.
		return Vector3.new(at.X, (at.Y * 3 + far.Y) / 4, (at.Z + far.Z) / 2)
	elseif item and slot.name == "optic" then
		return at + EYES
	end
	return if slot.mark and spot.holder == gun and not ON_IT[slot.name] then slot.mark else at
end

-- Is it this place?
local function is(spot: Gunsmith.Spot, place: Place?): boolean
	return place ~= nil and spot.holder.uid == place.holder and spot.slot.name == place.slot
end

-- The gun as it would be with this part in the chosen place.
local function with(gun: Item, place: Place, part: string): Item?
	local trial = Inventory.copy(gun)
	local new = Inventory.new(part, "@trial")
	local _, problem = Gunsmith.swap(trial, place.holder, place.slot, new)
	return if problem then nil else trial
end

-- Your parts that would go on this gun now, each with the place for it: a free
-- one if there is one. And how many of them each free place could take, by its
-- path. Takes a moment, so only ask when the gun or your parts have changed.
function GunsmithLayout.loose(gun: Item, owned: { [string]: number }): ({ Loose }, { [string]: number })
	local list: { Loose } = {}
	local order: { [string]: number } = {}
	local fits: { [string]: number } = {}
	local spots = Gunsmith.spots(gun)
	for id, count in owned do
		local found: Gunsmith.Spot?, best = nil, math.huge
		for i, spot in spots do
			local rank = i + (if spot.item then 1000 else 0) + (if spot.slot.name == "top" then 100 else 0) -- kept free for a sight
			local same = spot.item ~= nil and spot.item.id == id
			-- The quick question first, and for a full place only if there's no better one yet.
			if
				not same
				and not spot.closed
				and (spot.item == nil or rank < best)
				and Gunsmith.suits(gun.id, spot.slot, id)
			then
				local part = Inventory.new(id, "@trial")
				if Gunsmith.check(gun, spot.holder.uid, spot.slot.name, part) == nil then
					if spot.item == nil then
						fits[spot.path] = (fits[spot.path] or 0) + count
					end
					if rank < best then
						found, best = spot, rank
					end
				end
			end
		end
		if found then
			order[id] = best
			table.insert(
				list,
				{ part = id, holder = found.holder.uid, slot = found.slot.name, count = count }
			)
		end
	end
	table.sort(list, function(a, b)
		return if order[a.part] ~= order[b.part] then order[a.part] < order[b.part] else a.part < b.part
	end)
	return list, fits
end

-- What traders would sell for this gun now that you don't have: a few for each place,
-- free places first, what you can pay before what you can't, the cheapest first.
local EACH = 4
function GunsmithLayout.offers(
	gun: Item,
	owned: { [string]: number },
	shop: { [string]: PartShop.Sold }
): { Loose }
	local all: { [string]: number } = {}
	for id, sold in shop do
		if sold.can and (owned[id] or 0) == 0 then
			all[id] = 0
		end
	end
	local places: { string }, at: { [string]: { Loose } } = {}, {}
	for _, one in (GunsmithLayout.loose(gun, all)) do
		local key = `{one.holder} {one.slot}`
		if at[key] == nil then
			at[key] = {}
			table.insert(places, key)
		end
		table.insert(at[key], one)
	end
	local list: { Loose } = {}
	for _, key in places do
		local here = at[key]
		table.sort(here, function(a, b)
			local sa, sb = shop[a.part], shop[b.part]
			if sa.rich ~= sb.rich then
				return sa.rich
			end
			return if sa.price ~= sb.price then sa.price < sb.price else a.part < b.part
		end)
		table.move(here, 1, math.min(EACH, #here), #list + 1, list)
	end
	return list
end

local likes: { [string]: string | false } = {}

-- A part that could go on a free place, for its outline.
local function like(gun: string, spot: Gunsmith.Spot): string?
	local key = `{gun} {spot.holder.id} {spot.slot.name}`
	local known: (string | false)? = likes[key]
	if known == nil then
		local found: string | false = false
		for _, def in Items.list do
			if def.part and Gunsmith.suits(gun, spot.slot, def.part) then
				found = def.id
				break
			end
		end
		likes[key], known = found, found
	end
	return known or nil
end

-- The two things a part changes most, in a few words.
local function effect(part: Gunsmith.Part): string
	local n = Numbers[part.id]
	type Word = { text: string, size: number }
	local words: { Word } = {}
	local function say(share: number?, what: string)
		if share and math.abs(share) >= 0.01 then
			local sign = if share > 0 then "+" else "−"
			table.insert(
				words,
				{ text = `{sign}{rounded(math.abs(share) * 100, 0)} % {what}`, size = math.abs(share) }
			)
		end
	end
	if n.zoom and n.zoom > 1 then
		table.insert(words, { text = if n.least then `{n.least}-{n.zoom}x` else `{n.zoom}x`, size = 9 })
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
	-- What it's for counts more than a hundredth on the time to aim.
	local points = part.points
	if points and (points.Light or points.Laser) then
		return if points.Light and points.Laser
			then "Light and laser"
			elseif points.Light then "Light"
			else "Laser"
	elseif #text > 0 then
		return table.concat(text, ", ")
	end
	return if part.slots and #part.slots > 0 then "Holds more parts" else `{rounded(n.kg, 2)} kg`
end

-- And which part it is about.
local function why(choice: Gunsmith.Choice): (string, string?)
	local other = if choice.other then choice.other.name else "another part"
	if choice.problem == "blocked" or choice.problem == "covered" then
		return "Take off first", other
	elseif choice.problem == "needs" then
		return "Needs first", other
	elseif choice.problem == "caliber" then
		return "Take the magazine out", nil
	end
	return "Doesn't fit now", nil
end

type Box = { x: number, y: number, w: number, h: number }

-- The camera that puts the whole gun in the free space in the middle.
local function frame(input: Input, area: Box): CFrame
	local gun = Gunsmith.gun(input.gun) or Guns.get(input.gun.id)
	local front, back, top, low = -1.8, 1.1, 0.4, -0.65
	if gun then
		front, back = gun.rig.min.Z, gun.rig.max.Z
		top, low = gun.rig.max.Y, gun.rig.min.Y
	end
	local middle = Vector3.new(0, (top + low) / 2, (front + back) / 2)
	local tall = 2 * math.tan(math.rad(FIELD) / 2) -- of the picture, one stud away
	local wide = (back - front) / (area.w / input.height) / 0.94
	local high = (top - low) / (area.h / input.height) / 0.86
	local away = math.max(wide, high) / tall / input.look.near
	local turn = CFrame.Angles(0, math.rad(-90 + input.look.yaw), 0)
		* CFrame.Angles(math.rad(input.look.pitch), 0, 0)
	-- Moved aside so the gun is in the middle of the free space, not of the screen.
	local perPixel = tall * away / input.height
	local x = (area.x + area.w / 2 - input.width / 2) * perPixel
	local y = (area.y + area.h / 2 - input.height / 2) * perPixel
	return CFrame.new(middle) * turn * CFrame.new(-x, y, away)
end

local function project(input: Input, camera: CFrame, point: Vector3): (number, number)
	local seen = camera:PointToObjectSpace(point)
	local scale = input.height / 2 / math.tan(math.rad(FIELD) / 2) / math.max(0.1, -seen.Z)
	return input.width / 2 + seen.X * scale, input.height / 2 - seen.Y * scale
end

-- Two places can lie on each other, seen from here. Their points move aside.
local function apart(points: { any }, least: number)
	for _ = 1, 12 do
		local done = true
		for i, a in points do
			for j = i + 1, #points do
				local b = points[j]
				local x, y = b.x - a.x, b.y - a.y
				local far = math.sqrt(x * x + y * y)
				if far < least - 0.5 then
					done = false
					local push = (least - far) / 2
					-- Along the gun when there is no other way to tell.
					x, y = if far > 0.01 then x / far else 1, if far > 0.01 then y / far else 0
					a.x, a.y = a.x - x * push, a.y - y * push
					b.x, b.y = b.x + x * push, b.y + y * push
				end
			end
		end
		if done then
			return
		end
	end
end

local function scaled(width: number, height: number): number
	return math.min(width / 1920, height / 1080)
end

-- Which list the mouse is on, by how far right it is.
function GunsmithLayout.column(size: Vector2, x: number): ("guns" | "parts")?
	local scale = scaled(size.X, size.Y)
	if x < (Look.EDGE + LEFT + GAP / 2) * scale then
		return "guns"
	elseif x > size.X - (Look.EDGE + RIGHT + GAP / 2) * scale then
		return "parts"
	end
	return nil
end

function GunsmithLayout.solve(input: Input): Output
	local width, height = input.width, input.height
	local scale = scaled(width, height)
	local sheet: Sheet.Sheet = {}
	local function s(n: number): number
		return math.floor(n * scale + 0.5)
	end
	local function add(element: any)
		table.insert(sheet, element :: Sheet.Element)
	end
	local gun = input.gun
	local def = Items.get(gun.id)
	local place = input.place
	local spots = Gunsmith.spots(gun)
	local chosen: Gunsmith.Spot? = nil
	local on: { Gunsmith.Spot }, free: { Gunsmith.Spot } = {}, {}
	for _, spot in spots do
		if not spot.closed then
			table.insert(if spot.item then on else free, spot)
			if is(spot, place) then
				chosen = spot
			end
		end
	end
	local hover = input.hover
	-- What the mouse is on: a place, or where the part under it would go.
	local over = input.over
	if over == nil and hover then
		over = { holder = hover.holder, slot = hover.slot }
	end

	local top, bottom = s(TOP), height - s(Look.NAV + 20)
	local left, leftW = s(Look.EDGE), s(LEFT)
	local right, rightW = width - s(Look.EDGE + RIGHT), s(RIGHT)
	local x0 = left + leftW + s(GAP)
	local w0 = right - s(GAP) - x0

	local trial = if hover then with(gun, hover, hover.part) else nil
	for _, one in input.saved or {} do
		if input.builds and one.index == input.overBuild then
			trial = one.item
		end
	end
	-- What a quest wants of this kind of gun. A part under the mouse counts already.
	local terms: { Orders.Term }, asker = {}, ""
	for _, order in input.orders or {} do
		local asked = Orders.terms(order.task, trial or gun)
		if #terms == 0 and asked[1] and asked[1].met then
			terms, asker = asked, order.name
		end
	end

	-- Two rows of cells: what is on it, and what isn't yet, in the order they
	-- are along the gun.
	local between = s(BETWEEN)
	local longest = math.max(#on, #free, 1)
	local cell = math.min(s(CELL), (w0 + between) // longest - between)
	local rows = if #free > 0 then 2 else 1
	local panelY = bottom - s(PANEL)
	local cellsY = panelY - s(18) - rows * (cell + between) + between
	local head = s(if #terms > 0 then 84 else 52)
	local area = { x = x0, y = top + head, w = w0, h = cellsY - s(10) - top - head }
	local camera = frame(input, area)

	-- The room stays dark behind everything but the gun.
	local open, close = x0 - s(GAP // 2), right - s(GAP // 2)
	local soft = s(60)
	Sheet.box(sheet, 0, 0, open, height, Look.back, 0.1)
	Sheet.box(sheet, close, 0, width - close, height, Look.back, 0.1)
	add({ x = open, y = 0, w = soft, h = height, fill = Look.back, fade = 0.1, fades = "right" })
	add({ x = close - soft, y = 0, w = soft, h = height, fill = Look.back, fade = 0.1, fades = "left" })
	add({
		x = open,
		y = cellsY - soft,
		w = close - open,
		h = height - cellsY + soft,
		fill = Look.back,
		fade = 0,
		fades = "up",
	})

	local title = if def then def.name else gun.id
	Look.words(sheet, x0, top - s(6), w0, scale, title, { size = 40, bold = true })
	local tx = x0
	local function term(text: string, bold: boolean, colour: Style.Colour)
		local w = math.ceil(Look.width(text, Look.small, scale)) + s(8)
		Look.words(
			sheet,
			tx,
			top + s(46),
			w,
			scale,
			text,
			{ size = Look.small, bold = bold, colour = colour }
		)
		tx += w
	end
	if #terms > 0 then
		term(asker, true, Look.amber)
	end
	for i = 2, #terms do
		local mark, met = s(12), terms[i].met
		tx += s(16)
		add({
			x = tx,
			y = top + s(46) + (math.ceil(Look.small * scale * 1.2) - mark) // 2,
			w = mark,
			h = mark,
			fill = if met then Look.good else Look.back,
			line = if met then Look.good else Look.dim,
		})
		tx += mark + s(8)
		term(string.gsub(terms[i].text, "^with ", ""), false, if met then Look.good else Look.text)
	end

	-- A point on every part.
	type Stand = { spot: Gunsmith.Spot, x: number, y: number, lit: boolean }
	local stands: { Stand } = {}
	for _, spot in spots do
		local lit = spot == chosen or is(spot, over)
		-- Without a magazine it's hardly a gun, so that place always shows.
		local bare = spot.slot.must or spot.slot.name == "magazine"
		if not spot.closed and (spot.item ~= nil or bare or lit) then
			local x, y = project(input, camera, point(gun, spots, spot))
			table.insert(stands, { spot = spot, x = x, y = y, lit = lit })
		end
	end
	apart(stands, s(DOT + 8))
	for _, stand in stands do
		local spot, filled = stand.spot, stand.spot.item ~= nil
		local colour = if spot == chosen
			then Look.amber
			elseif spot.slot.must and not filled then Look.bad
			else Look.bone
		local dot = s(if stand.lit then DOT + 6 else DOT)
		add({
			x = stand.x - dot / 2,
			y = stand.y - dot / 2,
			w = dot,
			h = dot,
			fill = colour,
			line = Look.back,
			round = dot / 2,
		})
		if not filled then
			-- Nothing on it yet: only a ring.
			local hole = dot - 2 * math.max(2, s(4))
			add({
				x = stand.x - hole / 2,
				y = stand.y - hole / 2,
				w = hole,
				h = hole,
				fill = Look.back,
				round = hole / 2,
			})
		end
		-- Bigger than it looks, so that it can be hit, but never over another one.
		local reach = s(DOT * 2.4)
		for _, other in stands do
			if other ~= stand then
				local far = math.max(math.abs(other.x - stand.x), math.abs(other.y - stand.y))
				reach = math.min(reach, math.max(far, 1))
			end
		end
		add({
			x = stand.x - reach / 2,
			y = stand.y - reach / 2,
			w = reach,
			h = reach,
			action = { name = "place", arg = { holder = spot.holder.uid, slot = spot.slot.name } },
		})
	end
	-- What is at the place under the mouse, over its point.
	for _, stand in stands do
		local spot = stand.spot
		if is(spot, input.over) then
			local first = name(spot.slot.name)
			local second = if spot.part then spot.part.name else "Empty"
			local firstW = Look.width(first, Look.small, scale) + s(10)
			local w, h = firstW + Look.width(second, Look.small, scale) + s(30), s(38)
			local x = math.clamp(stand.x - w / 2, x0, x0 + w0 - w)
			local y = math.max(area.y - s(6), stand.y - s(26) - h)
			add({ x = x, y = y, w = w, h = h, fill = Look.back, fade = 0.06, line = Look.dim })
			Page.word(sheet, x + s(12), y, firstW, h, scale, first, { size = Look.small, colour = Look.dim })
			Page.word(sheet, x + s(12) + firstW, y, w - firstW - s(12), h, scale, second, {
				size = Look.small,
				bold = true,
			})
		end
	end

	-- A cell for every place.
	for row, list in { on, free } do
		table.sort(list, function(a, b)
			local za, zb = point(gun, spots, a).Z, point(gun, spots, b).Z
			return if za ~= zb then za < zb else a.path < b.path
		end)
		for i, spot in list do
			local x = x0 + (i - 1) * (cell + between)
			local y = cellsY + (row - 1) * (cell + between)
			local lit = spot == chosen or is(spot, over)
			local item = spot.item
			local itemDef = item and Items.get(item.id)
			if item and itemDef then
				Look.tile(sheet, x, y, cell, cell, scale, {
					picture = item.id,
					sort = LootRoll.sort(itemDef),
					name = name(spot.slot.name),
					apart = true,
				})
			else
				local mine = input.fits and input.fits[spot.path] or 0
				add({
					x = x + 1,
					y = y + 1,
					w = cell - 1,
					h = cell - 1,
					fill = Look.panel,
					fade = 0.25,
					line = Look.line,
				})
				local outline = like(gun.id, spot)
				if outline then
					local top = s(20)
					add({
						x = x,
						y = y + top,
						w = cell,
						h = cell - top,
						picture = outline,
						shape = true,
						pad = 0.2,
						fade = 0.42,
					})
				end
				local words, letters = Look.name(name(spot.slot.name), cell - s(8), 19 * scale)
				for n, word in words do
					Look.words(
						sheet,
						x + s(5),
						y + s(3) + (n - 1) * math.floor(letters * 0.95),
						cell - s(6),
						1,
						word,
						{
							size = letters,
							colour = if spot.slot.must
								then Look.bad
								elseif mine > 0 then Look.text
								else Look.dim,
						}
					)
				end
				if mine > 0 then
					-- So many of your parts go there.
					Look.words(sheet, x, y + cell - s(29), cell - s(7), scale, `+{mine}`, {
						size = Look.small,
						bold = true,
						colour = Look.good,
						align = "right",
					})
				end
			end
			add({
				x = x + 1,
				y = y + 1,
				w = cell - 1,
				h = cell - 1,
				line = if spot == chosen then Look.amber elseif lit then Look.bone else nil,
				action = { name = "place", arg = { holder = spot.holder.uid, slot = spot.slot.name } },
			})
		end
	end

	-- What the gun does, and what the part under the mouse would change.
	local now = GunsmithLayout.stats(gun)
	local after = if trial then GunsmithLayout.stats(trial) else nil
	Look.surface(sheet, x0, panelY, w0, bottom - panelY)
	local apartX, pad = s(36), s(20)
	local column = (w0 - pad * 2 - apartX * (COLUMNS - 1)) // COLUMNS
	local lines = math.ceil(#now / COLUMNS)
	local step = (bottom - panelY - s(16)) // lines
	for i, stat in now do
		local new = if after then after[i] else nil
		local text, tone = stat.text, nil
		if new and new.text ~= stat.text then
			text = `{stat.text}  >  {new.text}`
			local room = column - Look.width(stat.label, Look.small, scale) - s(10)
			if Look.width(text, Look.body, scale) > room then
				text = new.text
			end
			tone = if (new.value - stat.value) * stat.good > 0 then Look.good else Look.bad
		end
		Look.meter(
			sheet,
			x0 + pad + (i - 1) // lines * (column + apartX),
			panelY + s(8) + (i - 1) % lines * step,
			column,
			scale,
			stat.label,
			text,
			stat.share,
			Look.bone,
			if new and tone then { share = new.share or 0, colour = tone } else nil
		)
	end

	-- To the range with it, level with its name.
	Look.button(sheet, x0 + w0 - s(190), top, s(190), s(50), scale, {
		text = "Try it",
		middle = true,
		action = { name = "try", arg = gun.uid },
	})

	-- Left: your guns.
	Look.heading(sheet, left, top, leftW, scale, "Your guns", tostring(#input.guns))
	local listTop = top + s(HEADING)
	local listH = bottom - listTop
	local gunH, gunStep = s(GUN), s(GUN + BETWEEN)
	local mostGuns = math.max(0, #input.guns * gunStep - s(BETWEEN) - listH)
	local gunScroll = math.clamp(input.gunScroll or 0, 0, mostGuns)
	local gunW = leftW - if mostGuns > 0 then s(14) else 0
	local from = #sheet + 1
	for i, one in input.guns do
		local y = listTop + (i - 1) * gunStep - gunScroll
		local oneDef = Items.get(one.item.id)
		if oneDef and y + gunH > listTop and y < bottom then
			local this = one.item.uid == gun.uid
			Look.tile(sheet, left, y, gunW, gunH, scale, {
				picture = one.item.id,
				gun = Shown.of(one.item),
				sort = "gun",
				name = oneDef.short,
				note = if one.worn then "On you" else nil,
			})
			add({
				x = left + 1,
				y = y + 1,
				w = gunW - 1,
				h = gunH - 1,
				line = if this or one.item.uid == input.overGun then Look.bone else nil,
				action = if this then nil else { name = "gun", arg = one.item.uid },
			})
		end
	end
	Sheet.cut(sheet, from, listTop, bottom)
	Look.scroll(sheet, left + leftW - s(6), listTop, listH, scale, mostGuns + listH, gunScroll)

	-- Right: the parts for the chosen place, or all of yours that fit.
	type Row = {
		part: Gunsmith.Part,
		have: number,
		on: boolean,
		problem: string?,
		about: string?,
		to: Loose,
		where: string?,
	}
	local list: { Row } = {}
	local empty: string
	if chosen and place then
		local fitted = if chosen.item then chosen.item.id else nil
		local hidden = 0
		for _, choice in Gunsmith.choices(gun, place.holder, place.slot) do
			local id = choice.part.id
			if Items.get(id) then
				local have = input.owned[id] or 0
				local problem: string?, about: string? = nil, nil
				if choice.problem then
					problem, about = why(choice)
				end
				if input.all or id == fitted or have > 0 then
					table.insert(
						list,
						{
							part = choice.part,
							have = have,
							on = id == fitted,
							problem = problem,
							about = about,
							to = { part = id, holder = place.holder, slot = place.slot, count = have },
						} :: Row
					)
				else
					hidden += 1
				end
			end
		end
		local function rank(row: Row): number
			local sold = if input.shop then input.shop[row.part.id] else nil
			return (if row.on then 0 else 8)
				+ (if row.have > 0 then 0 else 4)
				+ (if sold and sold.can then 0 else 2)
				+ (if row.problem then 1 else 0)
		end
		table.sort(list, function(a, b)
			local ra, rb = rank(a), rank(b)
			if ra ~= rb then
				return ra < rb
			end
			local pa, pb = Numbers[a.part.id].price, Numbers[b.part.id].price
			return if pa ~= pb then pa < pb else a.part.id < b.part.id
		end)
		Look.heading(
			sheet,
			right,
			top,
			rightW,
			scale,
			name(place.slot),
			if chosen.part then chosen.part.name else "Empty"
		)
		local offW = if chosen.item then s(130) else 0
		Page.tabs(sheet, right, listTop, rightW - offW, scale, {
			{ text = "In stash", action = { name = "all", arg = false } },
			{ text = "All that fit", action = { name = "all", arg = true } },
		}, if input.all then 2 else 1)
		if chosen.item then
			Look.button(
				sheet,
				right + rightW - offW + s(8),
				listTop,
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
		listTop += s(66)
		empty = if hidden > 0
			then `{hidden} parts fit, but none is in your stash`
			else "Nothing fits here yet"
	else
		local buying = input.buying and input.offers ~= nil
		for _, one: Loose in (if buying then input.offers else input.loose) or {} do
			local part = Gunsmith.part(one.part)
			if part then
				table.insert(
					list,
					{ part = part, have = one.count, on = false, to = one, where = name(one.slot) } :: Row
				)
			end
		end
		if input.saved then
			Look.heading(sheet, right, top, rightW, scale, "Parts and builds")
			Page.tabs(sheet, right, listTop, rightW, scale, {
				{ text = `Yours  {#(input.loose or {})}`, action = { name = "builds", arg = "yours" } },
				{ text = "To buy", action = { name = "builds", arg = "buy" } },
				{ text = `Builds  {#input.saved}`, action = { name = "builds", arg = "builds" } },
			}, if input.builds then 3 elseif buying then 2 else 1)
			listTop += s(66)
		else
			Look.heading(sheet, right, top, rightW, scale, "Your parts for it", tostring(#list))
		end
		empty = if buying
			then "No trader sells you anything more for this gun yet"
			else "None of your parts fit this gun"
	end
	local saved = if input.builds and not chosen then input.saved else nil
	if saved then
		list = {}
		local known = false
		for _, one in saved do
			known = known or one.plan.same
		end
		Look.button(sheet, right, listTop, rightW, s(54), scale, {
			text = if known
				then "This gun is saved"
				elseif input.full then "No room for more builds"
				else "Save this gun as it is",
			middle = true,
			action = if known or input.full then nil else { name = "save", arg = gun.uid },
		})
		listTop += s(66)
		empty = "Save how a gun is built, and later put all of it on again with one click."
	end
	listH = bottom - listTop
	local gap = s(8)
	local w, h, strip = (rightW - gap - s(14)) // 2, s(PART), s(STRIP)
	local wide, tall = rightW - s(14), s(GUN) + strip
	local most = math.max(0, math.ceil(#list / 2) * (h + gap) - gap - listH)
	if saved then
		most = math.max(0, #saved * (tall + gap) - gap - listH)
	end
	local scroll = math.clamp(input.scroll, 0, most)
	from = #sheet + 1
	for i, row in list do
		local x = right + (i - 1) % 2 * (w + gap)
		local y = listTop + (i - 1) // 2 * (h + gap) - scroll
		if y + h > listTop and y < bottom then
			local part, partDef = row.part, Items.get(row.part.id)
			-- What isn't yours can be bought right here, if a trader has it.
			local sold = if input.shop and row.have == 0 and not row.on then input.shop[part.id] else nil
			local buys = sold ~= nil and sold.can and row.problem == nil
			local sure = buys and input.sure == part.id
			local note = if row.on
				then "On the gun"
				elseif sure then "Click again to buy it"
				elseif row.where and sold then (if sold.rich then row.where else "You can't pay that yet")
				elseif row.where then (if row.have > 1
					then `{row.where}, you have {row.have}`
					else row.where)
				elseif row.have > 1 then `{row.have} in your stash`
				elseif row.have > 0 then "In your stash"
				elseif sold and sold.can then `Buy for {Sheet.number(sold.price)} Marks`
				elseif sold then sold.why
				elseif input.shop then "Only found in raids"
				else `{Sheet.number(Numbers[part.id].price)} Marks`
			Look.tile(sheet, x, y, w, h - strip, scale, {
				picture = part.id,
				sort = if partDef then LootRoll.sort(partDef) else "part",
				name = part.name,
				apart = true,
				note = if row.where and sold then Sheet.number(sold.price) else nil,
				fade = if row.on or buys or (row.problem == nil and row.have > 0) then nil else 0.5,
			})
			local lit = row.on or (hover ~= nil and hover.part == part.id)
			add({
				x = x + 1,
				y = y + h - strip,
				w = w - 1,
				h = strip,
				fill = if row.on or sure then Look.bone else Look.cell,
				line = Look.line,
			})
			local function word(text: string, at: number, bold: boolean, colour: Style.Colour)
				Page.fit(sheet, x + s(9), y + h - strip + at, w - s(14), s(28), scale, text, {
					size = Look.small,
					bold = bold,
					colour = if row.on or sure then Look.ink else colour,
				})
			end
			word(row.problem or effect(part), s(2), true, if row.problem then Look.bad else Look.text)
			local tone = Look.dim
			if row.have > 0 and not row.where then
				tone = Look.good
			elseif buys and sold then
				tone = if sold.rich then Look.text else Look.bad
			end
			-- It can't be bought now anyway, so what is in its way is said instead of the price.
			word(row.about or note, s(28), sure, if row.about then Look.text else tone)
			-- The whole of it can be clicked, and has an edge when the mouse is on it.
			add({
				x = x + 1,
				y = y + 1,
				w = w - 1,
				h = h - 1,
				line = if lit then Look.bone else Look.line,
				action = if row.on then { name = "off" } else { name = "part", arg = row.to },
			})
		end
	end
	for i, one in saved or {} do
		local y = listTop + (i - 1) * (tall + gap) - scroll
		if y + tall <= listTop or y >= bottom then
			continue
		end
		local plan = one.plan
		local lacks = #plan.lacking
		local rich = plan.price <= (input.money or 0)
		local sure = input.sureBuild == one.index
		local count = if lacks == 1 then "1 part" else `{lacks} parts`
		local what, note, tone = "Put it on", "You have all of it", Look.good
		if plan.same then
			what, note, tone = "On the gun", "", Look.dim
		elseif plan.why then
			what, note, tone = `{count} missing`, plan.why, Look.dim
		elseif lacks > 0 then
			what = if sure then "Click again to buy" else `Buy {count}`
			note, tone = `{Sheet.number(plan.price)} Marks`, if rich then Look.text else Look.bad
		end
		local lit = plan.same or sure
		Look.tile(sheet, right, y, wide, tall - strip, scale, {
			picture = one.item.id,
			gun = Shown.of(one.item),
			sort = "gun",
			name = `Build {i}`,
			apart = true,
			fade = if plan.why then 0.4 else nil,
		})
		local remove = s(110)
		add({
			x = right + 1,
			y = y + 1,
			w = wide - 1,
			h = tall - 1,
			line = if plan.same or input.overBuild == one.index then Look.bone else Look.line,
			action = if plan.same then nil else { name = "build", arg = one.index },
		})
		add({
			x = right + 1,
			y = y + tall - strip,
			w = wide - remove - 1,
			h = strip,
			fill = if lit then Look.bone else Look.cell,
			line = Look.line,
			action = if plan.same then nil else { name = "build", arg = one.index },
		})
		local function word(text: string, align: ("left" | "right")?, colour: Style.Colour)
			Page.word(sheet, right + s(12), y + tall - strip, wide - remove - s(24), strip, scale, text, {
				size = Look.small,
				bold = align == nil,
				align = align,
				colour = if lit then Look.ink else colour,
			})
		end
		word(what, nil, if plan.why then Look.dim else Look.text)
		word(note, "right", tone)
		Look.button(sheet, right + wide - remove, y + tall - strip, remove, strip, scale, {
			text = "Delete",
			size = Look.small,
			middle = true,
			action = { name = "forget", arg = one.index },
		})
	end
	Sheet.cut(sheet, from, listTop, bottom)
	Look.scroll(sheet, right + rightW - s(6), listTop, listH, scale, most + listH, scroll)
	if #list == 0 and (saved == nil or #saved == 0) then
		for i, text in Look.lines(empty, rightW, Look.body, scale) do
			Look.words(sheet, right, listTop + (i - 1) * s(30), rightW, scale, text, { colour = Look.dim })
		end
	end

	Page.finish(sheet, width, height, {
		page = "guns",
		title = "Gunsmith",
		marks = input.money,
		notes = input.notes,
		side = left,
	})
	local missing = Gunsmith.missing(gun)
	local warning = input.notice
	if warning == nil and #missing > 0 then
		warning = `Won't fire without: {string.lower(name(missing[1].name))}`
	end
	if warning then
		Look.words(sheet, (width - s(760)) // 2, s(15), s(760), scale, warning, {
			align = "middle",
			bold = true,
			colour = Look.bad,
		})
	elseif input.keys then
		local money = if input.money
			then Look.width(`{Sheet.number(input.money)} Marks`, 30, scale) + s(30)
			else 0
		Look.keys(sheet, width - left - money, 0, s(Look.NAV), scale, {
			{ key = "Click", text = "Change a part" },
			{ key = "Drag", text = "Turn" },
			{ key = "Wheel", text = "Closer" },
		})
	end

	return { sheet = sheet, camera = camera, field = FIELD, most = most, mostGuns = mostGuns }
end

return GunsmithLayout
