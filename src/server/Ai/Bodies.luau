--!strict
-- The dead that enemies may search: who lies where, who is busy with whom, and
-- what goes into whose pockets.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Eyes = require("./Eyes")
local InventoryServer = require("../InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local Kit = require(ReplicatedStorage.Shared.Ai.Kit)

type Dead = { uid: string, at: () -> Vector3?, searched: boolean, by: Model? }

local Bodies = {}

local REACH = 90 -- studs
local HANDS = 7 -- studs from the body while searching
local TAKES = 3 -- things
local ALONE = 40 -- studs a living player keeps them from it
local UP = Vector3.new(0, 1.5, 0)

local dead: { Dead } = {}

-- A new body lies in the raid.
function Bodies.add(uid: string, at: () -> Vector3?)
	table.insert(dead, { uid = uid, at = at, searched = false, by = nil })
end

local function lonely(at: Vector3): boolean
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character.PrimaryPart
		if root and (root.Position - at).Magnitude < ALONE then
			return false
		end
	end
	return true
end

-- The nearest body this one can see and nobody has touched, or nil.
function Bodies.near(who: Model, eye: Vector3): Vector3?
	local best: Vector3?, bestAway = nil, REACH
	for _, one in dead do
		local at = if one.searched or (one.by and one.by ~= who) then nil else one.at()
		if at == nil then
			continue
		end
		local away = (at - eye).Magnitude
		if away < bestAway and lonely(at) and Eyes.clear(eye, at + UP) then
			best, bestAway = at, away
		end
	end
	return best
end

-- Starts searching the body here. False when somebody was quicker.
function Bodies.take(who: Model, at: Vector3): boolean
	for _, one in dead do
		local place = if one.searched or one.by then nil else one.at()
		if place and (place - at).Magnitude < 3 and lonely(place) then
			one.by = who
			return true
		end
	end
	return false
end

function Bodies.leave(who: Model)
	for _, one in dead do
		if one.by == who then
			one.by = nil
		end
	end
end

-- Puts the best things from the body into this one's own pockets and bags.
function Bodies.empty(who: Model, person: Items.Item)
	for _, one in dead do
		local at = if one.by == who then one.at() else nil
		if at and who.PrimaryPart and (who.PrimaryPart.Position - at).Magnitude < HANDS then
			one.searched = true
			InventoryServer.collect(one.uid, person, Kit.spoils, TAKES)
		end
	end
	Bodies.leave(who)
end

return Bodies
