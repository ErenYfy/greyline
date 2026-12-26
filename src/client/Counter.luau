--!strict
-- What lies on a trader's table (Menu/Set): things are put down one after the
-- other, make room for each other and are taken away again.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local Lying = require("./Lying")
local MenuSounds = require("./MenuSounds")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Spread = require(ReplicatedStorage.Shared.View.Spread)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

export type Good = { key: string, id: string, look: string? } -- look: how a gun is built (Gunsmith/Written)

local Counter = {}

local MOST = 14 -- things
local SMALL, BIGGER = 0.8, 2.2 -- studs a thing should be long at least, and how much it grows for that
local DROP, FALLS = 0.8, 0.22 -- studs above the table it starts, and seconds
local SLIDE = 12 -- how quickly things make room

type Thing = {
	good: Good,
	model: Model?,
	size: Vector3,
	goal: CFrame?,
	at: CFrame?,
	fallen: number, -- 0 to 1
}

local things: { Thing } = {}
local room: Set.Room = Set.TRADE_ROOM

local function arrange()
	local here: { Thing }, sizes: { Spread.Size } = {}, {}
	for _, thing in things do
		if thing.model then
			table.insert(here, thing)
			table.insert(sizes, { w = thing.size.X, d = thing.size.Z })
		end
	end
	local t = Set.TABLE
	for i, spot in Spread.lay(sizes, room.w, t.d - 0.5) do
		if spot then
			-- The front half can be seen best.
			local turn = (i * 37 % 13) - 6 + (if spot.turned then 90 else 0)
			here[i].goal = CFrame.new(room.x + spot.x, t.y + 0.07, t.z + 0.1 + spot.z)
				* CFrame.Angles(0, math.rad(turn), 0)
		else
			here[i].goal = nil
		end
	end
end

local function drop(thing: Thing)
	if thing.model then
		thing.model:Destroy()
	end
end

-- What has to lie there now, and on which part of the table.
function Counter.set(goods: { Good }, on: Set.Room)
	local wanted: { [string]: Good } = {}
	for i = 1, math.min(#goods, MOST) do
		wanted[goods[i].key] = goods[i]
	end
	local changed = room ~= on
	room = on
	for i = #things, 1, -1 do
		local key = things[i].good.key
		if wanted[key] then
			wanted[key] = nil
		else
			drop(things[i])
			table.remove(things, i)
			changed = true
		end
	end
	for i = 1, math.min(#goods, MOST) do
		local good = goods[i]
		if wanted[good.key] ~= good then
			continue
		end
		local thing: Thing =
			{ good = good, model = nil, size = Vector3.zero, goal = nil, at = nil, fallen = 0 }
		table.insert(things, thing)
		Lying.model(good.id, good.look, function(model, size)
			if table.find(things, thing) == nil then
				model:Destroy()
				return
			end
			local scale = Spread.grow(size, SMALL, BIGGER, room.w - 0.05)
			model:ScaleTo(scale)
			thing.model, thing.size = model, size * scale
			arrange()
		end)
	end
	if changed then
		arrange()
	end
end

-- One frame; `parent` is where the table stands.
function Counter.frame(dt: number, parent: Instance)
	for _, thing in things do
		local model, goal = thing.model, thing.goal
		if model == nil then
			continue
		elseif goal == nil then
			model.Parent = nil -- no room left
			continue
		end
		local at = if thing.at then thing.at:Lerp(goal, 1 - math.exp(-SLIDE * dt)) else goal
		local before = thing.fallen
		thing.fallen = math.min(1, before + dt / FALLS)
		if thing.at == nil or thing.fallen ~= before or not at:FuzzyEq(thing.at, 1e-4) then
			model:PivotTo(at + Vector3.new(0, DROP * (1 - Ease.inQuad(thing.fallen)), 0))
		end
		thing.at = at
		if before < 1 and thing.fallen >= 1 then
			MenuSounds.play(WorldSounds.item(thing.good.id), 0.45)
		end
		model.Parent = parent
	end
end

return Counter
