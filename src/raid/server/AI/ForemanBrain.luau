--!strict
-- The Foreman: holds the factory with his M12. Once he knows where a player
-- is he pushes straight at them and fires buckshot in short bursts, but he
-- never leaves the factory compound. Below 35% HP he falls back to the
-- building farthest from the threat, patches himself up and comes back.
--
-- Priorities (re-checked every tick, higher ones preempt lower ones):
--   1. heal    hp < 35% and not healed in the last 30 s
--   2. engage  a player is in sight: shoot and close in to shotgun range
--   3. push    the squad has a recent last known position: go there
--   4. patrol  walk between the compound's buildings, reload

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AimModel = require(ReplicatedStorage.Shared.AimModel)
local BT = require(ReplicatedStorage.Shared.BehaviorTree)
local Perception = require(ReplicatedStorage.Shared.Perception)
local BossCommon = require(script.Parent.BossCommon)
local Npc = require(script.Parent.Npc)
local NpcCombat = require(script.Parent.NpcCombat)

type Npc = Npc.Npc

local HEAL_BELOW = 0.35
local HEAL_LOCKOUT = 30 -- seconds between fall-backs to heal
local HEAL_SETTLE = 3 -- seconds in cover before patching up
local PUSH_MEMORY = 40 -- seconds a last known position stays worth pushing
local CLOSE_RANGE = 10 -- studs: close enough, stop and shoot
local SEARCH_TIME = 5 -- seconds spent looking around a reached last known position
local PATROL_HOLD = 12

-- Sees a little further and wider than a Drifter: he knows his yard.
local SENSES: Perception.Senses = {
	viewDistance = 360,
	fovDegrees = 140,
	peripheralDistance = 22,
	hearingMultiplier = 1.2,
}

export type Board = {
	npc: Npc,
	squad: BossCommon.Squad,
	awareness: any,
	target: BossCommon.Target?,
	burst: BossCommon.Burst,
	skill: AimModel.Skill,
	rng: Random,
	healLockUntil: number,
	healSpot: Vector3?,
	healArrivedAt: number?,
	searchStartedAt: number?,
	patrolIndex: number,
	patrolUntil: number,
}

export type BrainHandle = {
	tick: (dt: number) -> (),
	onShot: (from: Vector3) -> (),
	onNoise: (event: any) -> (),
	destroy: () -> (),
	squad: BossCommon.Squad,
}

local ForemanBrain = {}

local function rngFn(bb: Board): () -> number
	return function()
		return bb.rng:NextNumber()
	end
end

-- Rally point farthest from the threat (or from himself when there is none).
local function coverSpot(bb: Board): Vector3
	local threat = bb.squad.lastKnown or bb.npc.root.Position
	local best, bestDist = bb.npc.root.Position, -1
	for _, p in bb.squad.rally do
		local d = BossCommon.flatDistance(p, threat)
		if d > bestDist then
			best, bestDist = p, d
		end
	end
	return best
end

local function fireAtTarget(bb: Board, target: BossCommon.Target)
	local aim = AimModel.aimPoint(
		BossCommon.vec(target.root.Position),
		BossCommon.vec(target.head.Position),
		bb.skill,
		rngFn(bb)
	)
	BossCommon.shoot(
		bb.npc,
		bb.burst,
		target.player,
		Vector3.new(aim.x, aim.y, aim.z),
		target.root.AssemblyLinearVelocity,
		bb.skill,
		bb.rng,
		false
	)
end

local function buildTree(): BT.Node<Board>
	local heal = BT.sequence({
		BT.condition(function(bb: Board)
			return BossCommon.hpFraction(bb.npc) < HEAL_BELOW and os.clock() >= bb.healLockUntil
		end),
		BT.timeout(
			25,
			BT.action(function(bb: Board, _dt: number)
				local npc = bb.npc
				local spot = bb.healSpot
				if spot == nil then
					spot = coverSpot(bb)
					bb.healSpot = spot
					bb.healArrivedAt = nil
				end
				if spot == nil then
					return "failure"
				end
				local target = bb.target
				if BossCommon.flatDistance(npc.root.Position, spot) > 6 then
					BossCommon.moveTo(npc, spot)
					-- Covering fire while falling back.
					if target ~= nil then
						fireAtTarget(bb, target)
					end
					return "running"
				end
				local now = os.clock()
				if bb.healArrivedAt == nil then
					BossCommon.stop(npc)
					bb.healArrivedAt = now
				end
				if now - (bb.healArrivedAt :: number) < HEAL_SETTLE then
					return "running"
				end
				BossCommon.patchUp(npc)
				bb.healLockUntil = now + HEAL_LOCKOUT
				bb.healSpot = nil
				bb.healArrivedAt = nil
				return "success"
			end, nil)
		),
	})

	local engage = BT.sequence({
		BT.condition(function(bb: Board)
			return bb.target ~= nil
		end),
		BT.action(function(bb: Board, _dt: number)
			local target = bb.target :: BossCommon.Target
			local npc = bb.npc
			local goal = BossCommon.clamp(bb.squad.compound, target.root.Position)
			if BossCommon.flatDistance(npc.root.Position, target.root.Position) > CLOSE_RANGE then
				BossCommon.moveTo(npc, goal)
			else
				BossCommon.stop(npc)
			end
			fireAtTarget(bb, target)
			return "running"
		end),
	})

	local push = BT.sequence({
		BT.condition(function(bb: Board)
			return bb.squad.lastKnown ~= nil and os.clock() - bb.squad.lastKnownAt < PUSH_MEMORY
		end),
		BT.action(function(bb: Board, _dt: number)
			local npc = bb.npc
			local lastKnown = bb.squad.lastKnown :: Vector3
			local goal = BossCommon.clamp(bb.squad.compound, lastKnown)
			if BossCommon.flatDistance(npc.root.Position, goal) > 5 then
				bb.searchStartedAt = nil
				BossCommon.moveTo(npc, goal)
				return "running"
			end
			local now = os.clock()
			if bb.searchStartedAt == nil then
				BossCommon.stop(npc)
				bb.searchStartedAt = now
			end
			-- Look toward where they were (may be outside the compound), then sweep.
			local elapsed = now - (bb.searchStartedAt :: number)
			local sweep = math.sin(elapsed * 1.4) * 0.9
			local toward = (lastKnown - npc.root.Position) * Vector3.new(1, 0, 1)
			local dir = if toward.Magnitude > 1 then toward.Unit else npc.root.CFrame.LookVector
			BossCommon.face(
				npc,
				npc.root.Position + CFrame.fromAxisAngle(Vector3.yAxis, sweep):VectorToWorldSpace(dir) * 10
			)
			if elapsed < SEARCH_TIME then
				return "running"
			end
			bb.searchStartedAt = nil
			if os.clock() - bb.squad.lastKnownAt >= SEARCH_TIME then
				bb.squad.lastKnown = nil
			end
			return "success"
		end, nil),
	})

	local patrol = BT.action(function(bb: Board, _dt: number)
		local npc = bb.npc
		NpcCombat.reloadIfNeeded(npc)
		local now = os.clock()
		local rally = bb.squad.rally
		if #rally == 0 then
			return "running"
		end
		if now >= bb.patrolUntil then
			bb.patrolIndex = bb.patrolIndex % #rally + 1
			bb.patrolUntil = now + PATROL_HOLD + bb.rng:NextNumber() * 8
		end
		local goal = BossCommon.clamp(bb.squad.compound, rally[bb.patrolIndex])
		if BossCommon.flatDistance(npc.root.Position, goal) > 6 then
			BossCommon.moveTo(npc, goal)
		end
		return "running"
	end)

	return BT.reactiveSelector({ heal, engage, push, patrol } :: { BT.Node<Board> })
end

-- `squad` is shared with the Yard Crew; a new one is made when nil.
function ForemanBrain.new(npc: Npc, squad: BossCommon.Squad?): BrainHandle
	local theSquad = squad or BossCommon.newSquad()
	theSquad.leader = npc
	table.insert(theSquad.members, npc)
	local bb: Board = {
		npc = npc,
		squad = theSquad,
		awareness = Perception.newAwareness(),
		target = nil,
		burst = BossCommon.newBurst(),
		skill = AimModel.TIERS.boss,
		rng = Random.new(),
		healLockUntil = 0,
		healSpot = nil,
		healArrivedAt = nil,
		searchStartedAt = nil,
		patrolIndex = 1,
		patrolUntil = 0,
	}
	local tree = buildTree()
	local destroyed = false

	return {
		squad = theSquad,
		tick = function(dt: number)
			if destroyed or not BossCommon.alive(npc) then
				return
			end
			-- Out of bounds (knocked or pushed): walk back in before anything else.
			if not BossCommon.inside(theSquad.compound, npc.root.Position) then
				BossCommon.moveTo(npc, BossCommon.clamp(theSquad.compound, npc.root.Position))
			end
			bb.target = BossCommon.look(npc, theSquad, bb.awareness, SENSES, dt)
			tree:tick(bb, dt)
		end,
		onShot = function(from: Vector3)
			BossCommon.shotFrom(npc, theSquad, from)
		end,
		onNoise = function(event: any)
			BossCommon.hear(npc, theSquad, SENSES, event, bb.rng)
		end,
		destroy = function()
			destroyed = true
			tree:reset()
			BossCommon.forget(npc)
		end,
	}
end

return ForemanBrain
