--!strict
-- Swings of whatever is in the melee slot. The client says when it starts and
-- where it lands; the server keeps the time and finds out who is hit.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hands = require("./Hands")
local Health = require("./Health")
local InventoryServer = require("./InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Rewind = require("./Rewind")
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)
local Weapons = require(ReplicatedStorage.Shared.Melee)

type Swing = { weapon: Weapons.Weapon, attack: Weapons.Attack, character: Model, startedAt: number }

local Melee = {}

local swings: { [Player]: Swing } = {}
local limit = RateLimiter.new(6, 4)
local listeners: { (from: Vector3, to: Vector3, result: RaycastResult?) -> () } = {}

-- Called for the way of every blow that didn't land on a person, and with what
-- it hit, if anything.
function Melee.onMiss(listener: (from: Vector3, to: Vector3, result: RaycastResult?) -> ())
	table.insert(listeners, listener)
end

local function worn(player: Player): Weapons.Weapon?
	local person = InventoryServer.person(player)
	local item = person and person.parts and person.parts.melee
	local def = item and Items.get(item.id)
	return if def and def.melee then Weapons.get(def.melee) else nil
end

-- Hits the first person in a small fan around `direction`. Enemies use it too.
-- `back` is how many seconds ago a player saw the others.
function Melee.strike(
	by: Model,
	weapon: Weapons.Weapon,
	attack: Weapons.Attack,
	direction: Vector3,
	back: number
): boolean
	local head = by:FindFirstChild("Head")
	if head == nil or not head:IsA("BasePart") then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignored: { Instance } = Rewind.bodies()
	table.insert(ignored, by)
	params.FilterDescendantsInstances = ignored
	local look = CFrame.lookAt(Vector3.zero, direction)
	for _, turn in Weapons.FAN do
		local way = (look * CFrame.Angles(math.rad(turn[1]), math.rad(turn[2]), 0)).LookVector
		local eye, reach = head.Position, way * weapon.reach
		local result = Rewind.cast(by, eye, eye, reach, back, params)
		if
			result
			and Health.hit(result.Instance, result.Position, way, {
				damage = attack.damage,
				penetration = weapon.penetration,
				armorDamage = weapon.armorDamage,
				bleed = weapon.bleed,
				by = by,
				weapon = weapon.name,
				cause = "melee",
			})
		then
			return true
		end
	end
	local reach = direction.Unit * weapon.reach
	local wall = workspace:Raycast(head.Position, reach, params)
	for _, listener in listeners do
		listener(head.Position, if wall then wall.Position else head.Position + reach, wall)
	end
	return false
end

local function onSwing(player: Player, heavy: unknown)
	local character, weapon = player.Character, worn(player)
	if not limit:allow(player, os.clock()) or character == nil or weapon == nil then
		return
	end
	if
		not Health.alive(character)
		or not Hands.take(player, "melee", `{if heavy == true then "heavy" else "swing"} {weapon.id}`)
	then
		return
	end
	local attack = if heavy == true then weapon.heavy else weapon.quick
	local swing = { weapon = weapon, attack = attack, character = character, startedAt = os.clock() }
	swings[player] = swing
	Net.event("MeleeSwing"):FireClient(player, weapon.id, heavy == true)
	task.delay(attack.time, function()
		if swings[player] == swing then
			swings[player] = nil
		end
		Hands.free(player, "melee")
	end)
end

local function onStrike(player: Player, direction: unknown, seen: unknown, place: unknown)
	local swing = swings[player]
	if swing == nil or not Validate.direction(direction) then
		return
	end
	local landed = swing.startedAt + swing.attack.time * Weapons.IMPACT
	if os.clock() < landed - Weapons.EARLY or not Health.alive(swing.character) then
		return
	end
	swings[player] = nil -- one hit per swing
	Melee.strike(
		swing.character,
		swing.weapon,
		swing.attack,
		direction :: Vector3,
		Rewind.back(player, seen, place)
	)
end

function Melee.start()
	Net.event("MeleeSwing").OnServerEvent:Connect(onSwing)
	Net.event("MeleeStrike").OnServerEvent:Connect(onStrike)
	Players.PlayerRemoving:Connect(function(player)
		swings[player] = nil
		limit:forget(player)
	end)
end

return Melee
