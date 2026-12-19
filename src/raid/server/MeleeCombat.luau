--!strict
-- Server-authoritative melee. The client draws the melee weapon (Equip
-- "melee", Combat) and sends MeleeSwing(eye, look) as the blade lands; this
-- module decides everything else (rules: shared Melee.luau):
--   - the player is alive, in the raid, and the melee weapon is drawn and
--     still in their melee slot (Combat.meleeInHand)
--   - one swing per `swingTime` of that weapon (Melee.ready)
--   - the claimed eye is at the server's head and not through a wall
--   - a short fan of rays out to the weapon's reach: the world and NPCs by
--     raycast (which also stops the swing at walls: line of sight), players
--     by their lag-compensated hitboxes up to that point (HitboxHistory, as
--     for bullets), the nearest body hit wins
-- The hit goes through RaidHealth / Npc like a round (Melee.strike), so
-- armor and its zone coverage apply.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Melee = require(ReplicatedStorage.Shared.Melee)
local Net = require(ReplicatedStorage.Shared.Net)
local UseAnim = require(ReplicatedStorage.Shared.UseAnim)
local Validate = require(ReplicatedStorage.Shared.Validate)
local ItemUse = require(ServerScriptService.Common.ItemUse)
local RateLimiter = require(ServerScriptService.Common.RateLimiter)
local Combat = require(script.Parent.Combat)
local HitboxHistory = require(script.Parent.HitboxHistory)
local RaidHealth = require(script.Parent.RaidHealth)
local RaidPlayers = require(script.Parent.RaidPlayers)
local Noise = require(script.Parent.AI.Noise)

type Target = {
	ray: number,
	distance: number,
	position: Vector3,
	direction: Vector3,
	player: Player?,
	model: Model?,
	hitbox: string,
}

local MeleeCombat = {}

-- The first body each fan ray reaches within `length` studs of `origin`.
local function trace(
	attacker: Player,
	character: Model,
	origin: Vector3,
	look: Vector3,
	length: number
): { Target }
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	-- Players are only tested through their rewound hitboxes, like bullets.
	local exclude = HitboxHistory.characters()
	table.insert(exclude, character)
	params.FilterDescendantsInstances = exclude
	local rewind = HitboxHistory.rewindFor(attacker)
	local frame = CFrame.lookAt(origin, origin + look)
	local targets: { Target } = {}
	for i, r in Melee.FAN do
		local dir = (frame * CFrame.Angles(math.rad(r.pitch), math.rad(-r.yaw), 0)).LookVector
		local reach = length
		local result = Workspace:Raycast(origin, dir * length, params)
		if result ~= nil then
			reach = result.Distance
			local model = result.Instance:FindFirstAncestorOfClass("Model")
			local humanoid = model and model:FindFirstChildOfClass("Humanoid")
			if model ~= nil and humanoid ~= nil and humanoid.Health > 0 then
				table.insert(targets, {
					ray = i,
					distance = result.Distance,
					position = result.Position,
					direction = dir,
					player = nil,
					model = model,
					hitbox = Combat.hitboxName(result.Instance),
				})
				continue
			end
		end
		-- A player in front of the wall (or NPC) this ray stopped at.
		local hit = HitboxHistory.segmentHit(origin, origin + dir * reach, os.clock() - rewind, attacker)
		if hit ~= nil then
			table.insert(targets, {
				ray = i,
				distance = hit.t * reach,
				position = hit.position,
				direction = dir,
				player = hit.player,
				model = nil,
				hitbox = hit.hitbox,
			})
		end
	end
	return targets
end

local function onSwing(player: Player, rawOrigin: unknown, rawDirection: unknown)
	local state = RaidPlayers.get(player)
	if state == nil or not state.alive or state.finished then
		return
	end
	-- An item in the hands: the press cancels the use instead (as with Fire).
	if ItemUse.usingItem(player) then
		if UseAnim.cancels("fire") then
			ItemUse.cancel(player)
		end
		return
	end
	local origin = Validate.vector(rawOrigin, 5000)
	local direction = Validate.vector(rawDirection, 1.1)
	if origin == nil or direction == nil or direction.Magnitude < 0.9 then
		return
	end
	local item, stats = Combat.meleeInHand(player)
	if item == nil or stats == nil then
		return
	end
	local now = os.clock()
	if not Melee.ready(state.lastSwing, now, stats.swingTime) then
		return
	end
	local character = player.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character == nil or head == nil or humanoid == nil or humanoid.Health <= 0 then
		return
	end
	local toOrigin = origin - head.Position
	if toOrigin.Magnitude > Melee.MAX_ORIGIN_OFFSET then
		return
	end
	-- The claimed eye must be reachable from the head (no swinging from inside a wall).
	if toOrigin.Magnitude > 0.05 then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }
		if Workspace:Raycast(head.Position, toOrigin, params) ~= nil then
			return
		end
	end
	state.lastSwing = now
	Noise.emit(origin, "melee", character, nil)

	local maxDistance = Melee.maxDistance(stats)
	local targets = trace(player, character, origin, direction.Unit, maxDistance)
	local candidates: { Melee.Candidate } = {}
	for _, t in targets do
		table.insert(candidates, { ray = t.ray, distance = t.distance })
	end
	local best = Melee.best(candidates, maxDistance)
	if best == nil then
		return
	end
	local target: Target? = nil
	for _, t in targets do
		if t.ray == best.ray then
			target = t
			break
		end
	end
	if target == nil then
		return
	end
	local strike = Melee.strike(item.defId, stats)
	local victim = target.player
	local model = target.model
	if victim ~= nil then
		RaidHealth.applyRoundHit(victim, target.hitbox, strike, origin, target.position)
	elseif model ~= nil then
		RaidHealth.applyNpcRoundHit(model, target.hitbox, strike, origin, target.position, player)
	end
	-- Blood and the flesh impact sound for everyone nearby.
	Net.fireAll("BulletImpact", target.position, -target.direction, "Flesh", true)
end

function MeleeCombat.start()
	-- The fastest swing is 0.4 s; a little burst for jitter.
	Net.listen("MeleeSwing", RateLimiter.new(4, 5), onSwing)
end

return MeleeCombat
