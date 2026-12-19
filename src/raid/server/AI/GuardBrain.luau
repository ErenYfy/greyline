--!strict
-- Yard Crew: The Foreman's three guards. Each keeps 8-20 studs from the
-- Foreman on its own side of him, holds an angle (the threat, else its
-- assigned compound entrance), shoots what it sees in bursts and suppresses
-- the squad's last known position for a few seconds after losing sight.
-- When the Foreman walks off they drop the angle and fall back in around
-- him. With the Foreman dead they hold the compound on their own.
--
-- Priorities (re-checked every tick):
--   1. fall back  hp < 25%: get behind the Foreman, patch up
--   2. engage     a player is in sight
--   3. regroup    more than 20 studs from the Foreman
--   4. suppress   sight lost under 6 s ago: bursts at the last known position
--   5. hold       stand at the slot beside the Foreman, watch the angle

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AimModel = require(ReplicatedStorage.Shared.AimModel)
local BT = require(ReplicatedStorage.Shared.BehaviorTree)
local Perception = require(ReplicatedStorage.Shared.Perception)
local BossCommon = require(script.Parent.BossCommon)
local Npc = require(script.Parent.Npc)
local NpcCombat = require(script.Parent.NpcCombat)

type Npc = Npc.Npc

local MIN_SPACING = 8
local MAX_SPACING = 20
local SLOT_RADIUS = 13
local FALL_BACK_BELOW = 0.25
local FALL_BACK_LOCKOUT = 40
local SUPPRESS_WINDOW = 6 -- seconds after losing sight
local SUPPRESS_RANGE = 180
local SUPPRESS_GAP = 1.6 -- extra seconds between suppressive bursts

local SENSES: Perception.Senses = {
	viewDistance = 340,
	fovDegrees = 120,
	peripheralDistance = 18,
	hearingMultiplier = 1.1,
}

export type Options = {
	squad: BossCommon.Squad?,
	index: number?, -- 1..3: which side of the Foreman and which entrance to watch
}

export type Board = {
	npc: Npc,
	leader: Npc?,
	squad: BossCommon.Squad,
	index: number,
	home: Vector3,
	awareness: any,
	target: BossCommon.Target?,
	burst: BossCommon.Burst,
	skill: AimModel.Skill,
	rng: Random,
	fallBackLockUntil: number,
	fallBackAt: number?,
	nextSuppressAt: number,
}

export type BrainHandle = {
	tick: (dt: number) -> (),
	onShot: (from: Vector3) -> (),
	onNoise: (event: any) -> (),
	destroy: () -> (),
}

local GuardBrain = {}

local function leaderOf(bb: Board): Npc?
	local leader = bb.leader
	return if BossCommon.alive(leader) then leader else nil
end

-- This guard's spot: on its own side of the Foreman (120 degrees apart,
-- turned toward the threat), or its spawn point once he is dead.
local function slot(bb: Board): Vector3
	local leader = leaderOf(bb)
	if leader == nil then
		return bb.home
	end
	local centre = leader.root.Position
	local facing = leader.root.CFrame.LookVector
	local threat = bb.squad.lastKnown
	if threat ~= nil then
		local flat = (threat - centre) * Vector3.new(1, 0, 1)
		if flat.Magnitude > 1 then
			facing = flat.Unit
		end
	end
	local base = math.atan2(facing.Z, facing.X)
	-- Index 1 forward-left, 2 forward-right, 3 behind: a loose wedge.
	local offsets = { math.rad(50), math.rad(-50), math.rad(180) }
	local angle = base + offsets[(bb.index - 1) % 3 + 1]
	local p = centre + Vector3.new(math.cos(angle), 0, math.sin(angle)) * SLOT_RADIUS
	return BossCommon.clamp(bb.squad.compound, p)
end

local function watchPoint(bb: Board): Vector3
	local lastKnown = bb.squad.lastKnown
	if lastKnown ~= nil and os.clock() - bb.squad.lastKnownAt < 60 then
		return lastKnown
	end
	local entrances = bb.squad.entrances
	if #entrances > 0 then
		return entrances[(bb.index - 1) % #entrances + 1]
	end
	return bb.npc.root.Position + bb.npc.root.CFrame.LookVector * 20
end

local function leaderDistance(bb: Board): number
	local leader = leaderOf(bb)
	if leader == nil then
		return 0
	end
	return BossCommon.flatDistance(bb.npc.root.Position, leader.root.Position)
end

local function buildTree(): BT.Node<Board>
	local fallBack = BT.sequence({
		BT.condition(function(bb: Board)
			return BossCommon.hpFraction(bb.npc) < FALL_BACK_BELOW and os.clock() >= bb.fallBackLockUntil
		end),
		BT.timeout(
			15,
			BT.action(function(bb: Board, _dt: number)
				local npc = bb.npc
				local leader = leaderOf(bb)
				local threat = bb.squad.lastKnown or npc.root.Position
				local anchor = if leader then leader.root.Position else bb.home
				-- Put the Foreman (or the home spot) between us and the threat.
				local away = (anchor - threat) * Vector3.new(1, 0, 1)
				local spot = anchor + (if away.Magnitude > 1 then away.Unit else Vector3.xAxis) * 10
				spot = BossCommon.clamp(bb.squad.compound, spot)
				if BossCommon.flatDistance(npc.root.Position, spot) > 4 then
					BossCommon.moveTo(npc, spot)
					return "running"
				end
				local now = os.clock()
				if bb.fallBackAt == nil then
					BossCommon.stop(npc)
					bb.fallBackAt = now
				end
				if now - (bb.fallBackAt :: number) < 2.5 then
					return "running"
				end
				BossCommon.patchUp(npc)
				bb.fallBackAt = nil
				bb.fallBackLockUntil = now + FALL_BACK_LOCKOUT
				return "success"
			end, nil)
		),
	})

	local engage = BT.sequence({
		BT.condition(function(bb: Board)
			return bb.target ~= nil
		end),
		BT.action(function(bb: Board, _dt: number)
			local npc = bb.npc
			local target = bb.target :: BossCommon.Target
			local distance = leaderDistance(bb)
			if distance > MAX_SPACING or (leaderOf(bb) ~= nil and distance < MIN_SPACING) then
				BossCommon.moveTo(npc, slot(bb))
			else
				BossCommon.stop(npc)
			end
			local aim = AimModel.aimPoint(
				BossCommon.vec(target.root.Position),
				BossCommon.vec(target.head.Position),
				bb.skill,
				function()
					return bb.rng:NextNumber()
				end
			)
			BossCommon.shoot(
				npc,
				bb.burst,
				target.player,
				Vector3.new(aim.x, aim.y, aim.z),
				target.root.AssemblyLinearVelocity,
				bb.skill,
				bb.rng,
				false
			)
			return "running"
		end),
	})

	-- The Foreman moved off: drop the angle and fall back in around him.
	local regroup = BT.sequence({
		BT.condition(function(bb: Board)
			return leaderDistance(bb) > MAX_SPACING
		end),
		BT.action(function(bb: Board, _dt: number)
			local goal = slot(bb)
			if BossCommon.flatDistance(bb.npc.root.Position, goal) <= 3 then
				return "success"
			end
			BossCommon.moveTo(bb.npc, goal)
			return "running"
		end),
	})

	local suppress = BT.sequence({
		BT.condition(function(bb: Board)
			local lastKnown = bb.squad.lastKnown
			local since = os.clock() - bb.squad.lastSeenAt
			return lastKnown ~= nil
				and since > 0.5
				and since < SUPPRESS_WINDOW
				and (lastKnown - bb.npc.root.Position).Magnitude < SUPPRESS_RANGE
				and NpcCombat.hasAmmo(bb.npc)
		end),
		BT.action(function(bb: Board, _dt: number)
			local npc = bb.npc
			BossCommon.stop(npc)
			local now = os.clock()
			if now < bb.nextSuppressAt then
				BossCommon.face(npc, bb.squad.lastKnown :: Vector3)
				return "running"
			end
			-- Chest height at the last known spot, spread a little so it reads as cover fire.
			local spot = (bb.squad.lastKnown :: Vector3)
				+ Vector3.new(bb.rng:NextNumber(-3, 3), bb.rng:NextNumber(0, 2), bb.rng:NextNumber(-3, 3))
			BossCommon.shoot(npc, bb.burst, nil, spot, nil, bb.skill, bb.rng, true)
			if bb.burst.shotsLeft <= 0 then
				bb.nextSuppressAt = now + SUPPRESS_GAP + bb.rng:NextNumber() * 1.2
			end
			return "running"
		end),
	})

	local hold = BT.action(function(bb: Board, _dt: number)
		local npc = bb.npc
		NpcCombat.reloadIfNeeded(npc)
		local goal = slot(bb)
		if BossCommon.flatDistance(npc.root.Position, goal) > 3 then
			BossCommon.moveTo(npc, goal)
		else
			BossCommon.stop(npc)
			BossCommon.face(npc, watchPoint(bb))
		end
		return "running"
	end)

	return BT.reactiveSelector({ fallBack, engage, regroup, suppress, hold } :: { BT.Node<Board> })
end

-- `leader` is The Foreman; pass the Foreman brain's squad in `opts.squad` so
-- the crew shares what each of them sees and hears.
function GuardBrain.new(npc: Npc, leader: Npc?, opts: Options?): BrainHandle
	local squad = (opts and opts.squad) or BossCommon.newSquad()
	table.insert(squad.members, npc)
	local bb: Board = {
		npc = npc,
		leader = leader,
		squad = squad,
		index = (opts and opts.index) or #squad.members,
		home = Vector3.zero, -- set on the first tick, once the body stands where it spawned
		awareness = Perception.newAwareness(),
		target = nil,
		burst = BossCommon.newBurst(),
		skill = AimModel.TIERS.veteran,
		rng = Random.new(),
		fallBackLockUntil = 0,
		fallBackAt = nil,
		nextSuppressAt = 0,
	}
	local tree = buildTree()
	local destroyed = false
	local placed = false

	return {
		tick = function(dt: number)
			if destroyed or not BossCommon.alive(npc) then
				return
			end
			if not placed then
				placed = true
				bb.home = BossCommon.clamp(squad.compound, npc.root.Position)
			end
			bb.target = BossCommon.look(npc, squad, bb.awareness, SENSES, dt)
			tree:tick(bb, dt)
		end,
		onShot = function(from: Vector3)
			BossCommon.shotFrom(npc, squad, from)
		end,
		onNoise = function(event: any)
			BossCommon.hear(npc, squad, SENSES, event, bb.rng)
		end,
		destroy = function()
			destroyed = true
			tree:reset()
			BossCommon.forget(npc)
		end,
	}
end

return GuardBrain
