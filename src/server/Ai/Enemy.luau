--!strict
-- One living enemy: looks around, lets its Mind decide, and carries the orders
-- out with a real body, a real gun and real magazines.
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Body = require("./Body")
local Carry = require("../Carry")
local Cover = require(ReplicatedStorage.Shared.Ai.Cover)
local Eyes = require("./Eyes")
local GunLoad = require(ReplicatedStorage.Shared.Inventory.GunLoad)
local GunServer = require("../GunServer")
local GunState = require(ReplicatedStorage.Shared.Guns.GunState)
local Gunner = require(ReplicatedStorage.Shared.Ai.Gunner)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Health = require("../Health")
local Items = require(ReplicatedStorage.Shared.Items)
local Kinds = require(ReplicatedStorage.Shared.Ai.Kinds)
local Kit = require(ReplicatedStorage.Shared.Ai.Kit)
local Memory = require(ReplicatedStorage.Shared.Ai.Memory)
local Mind = require(ReplicatedStorage.Shared.Ai.Mind)
local Routes = require(ReplicatedStorage.Shared.Ai.Routes)
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)
local Squad = require(ReplicatedStorage.Shared.Ai.Squad)
local Walker = require("./Walker")

export type Enemy = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	head: BasePart,
	kind: Kinds.Kind,
	skill: Kinds.Skill,
	zone: string,
	mind: Mind.Mind,
	squad: Squad.Squad,
	walker: Walker.Walker,
	gunner: Gunner.Gunner,
	route: Routes.Route,
	turn: AlignOrientation,
	person: Items.Item,
	gunItem: Items.Item,
	gun: Guns.Gun,
	state: GunState.State,
	refills: number,
	heals: number,
	healTill: number?,
	order: Mind.Order?,
	thinkAt: number,
	thoughtAt: number,
	far: boolean,
}

-- Somebody it could see: a living player.
export type Prey = { model: Model, head: BasePart, chest: BasePart, root: BasePart }

export type Spec = {
	kind: string,
	danger: number,
	zone: string,
	at: Vector3,
	squad: Squad.Squad,
	patrol: { Vector3 },
	parent: Instance,
}

local Enemy = {}

local SPEED: { [string]: number } = { walk = 7.5, jog = 12, run = 16.5 }
local CROUCH_SPEED = 5
local HEAL_TIME = 4
local HEALS = 0.45 -- share of its health one patch gives back
local REFILLS = 3
local PITCH_STEP = 2
local BEYOND = 120 -- studs behind the target where a miss could still hit a friend

local dice = Random.new()

function Enemy.random(): number
	return dice:NextNumber()
end

local function newUid(): string
	return HttpService:GenerateGUID(false)
end

-- 1 by day, down to 0.25 in the night.
local function daylight(): number
	local fromNoon = math.abs(Lighting.ClockTime - 12)
	return math.clamp(1 - (fromNoon - 5.5) / 2, 0.25, 1)
end

local function attribute(e: Enemy, name: string, fallback: number): number
	local value = e.model:GetAttribute(name)
	return if type(value) == "number" then value else fallback
end

function Enemy.new(spec: Spec): Enemy
	local kind = Kinds.get(spec.kind)
	local person, gunItem = Kit.make(kind, spec.danger, Enemy.random, newUid)
	local def = assert(Items.get(gunItem.id), "a gun that isn't an item")
	local gun = assert(def.gun and Guns.get(def.gun), `{def.id} is no gun`)
	local body = Body.make(spec.kind, spec.at, spec.parent, Enemy.random)

	local anchor = Instance.new("Attachment")
	anchor.Name = "Facing"
	anchor.Parent = body.root
	local turn = Instance.new("AlignOrientation")
	turn.Mode = Enum.OrientationAlignmentMode.OneAttachment
	turn.Attachment0 = anchor
	turn.Responsiveness = 28
	turn.MaxTorque = 1e6
	turn.Enabled = false
	turn.Parent = body.root

	local state = GunLoad.state(gun, person, gunItem, nil)
	state.mode = table.find(gun.modes, "auto" :: Guns.FireMode) or state.mode
	local e: Enemy = {
		model = body.model,
		humanoid = body.humanoid,
		root = body.root,
		head = body.head,
		kind = kind,
		skill = Kinds.skill(kind, spec.danger, Enemy.random),
		zone = spec.zone,
		mind = Mind.new(kind, spec.at, spec.squad),
		squad = spec.squad,
		walker = Walker.new(body.humanoid, body.root),
		gunner = Gunner.new(body.root.CFrame.LookVector, dice:NextNumber(0, 1000)),
		route = Routes.new(spec.patrol),
		turn = turn,
		person = person,
		gunItem = gunItem,
		gun = gun,
		state = state,
		refills = REFILLS,
		heals = kind.heals,
		healTill = nil,
		order = nil,
		thinkAt = os.clock() + Enemy.random(),
		thoughtAt = os.clock(),
		far = false,
	}
	local worn: { Items.Item } = {}
	for _, item in person.parts or {} do
		table.insert(worn, item)
	end
	Health.add(body.model)
	Health.setArmor(body.model, worn)
	Carry.add(body.model)
	body.model:SetAttribute("Low", true)
	body.model:SetAttribute("Holding", gunItem.id)
	return e
end

local function feet(e: Enemy): Vector3
	return e.root.Position - Vector3.new(0, e.humanoid.HipHeight + e.root.Size.Y / 2, 0)
end

function Enemy.world(e: Enemy): Mind.World
	return {
		now = os.clock(),
		random = Enemy.random,
		clear = Eyes.clear,
		ground = Eyes.ground,
		patrol = function()
			return Routes.next(e.route, feet(e), Enemy.random)
		end,
	}
end

local function look(e: Enemy, prey: { Prey }, dt: number, now: number)
	local memory = e.mind.memory
	local eye, facing = e.head.Position, e.gunner.direction
	local light, sharp = daylight(), Mind.sharpness(e.mind, now)
	local there: { [any]: boolean } = {}
	for _, p in prey do
		there[p.model] = true
		local rate = Senses.notice(e.kind.eyes, eye, facing, {
			position = p.chest.Position,
			speed = p.root.AssemblyLinearVelocity.Magnitude,
			crouched = p.model:GetAttribute("Crouched") == true,
			light = light,
		})
		if rate > 0 and (Eyes.clear(eye, p.head.Position) or Eyes.clear(eye, p.chest.Position)) then
			local feetAt = p.root.Position - Vector3.new(0, 3, 0)
			Memory.see(memory, p.model, feetAt, p.root.AssemblyLinearVelocity, rate * sharp, dt, now)
		else
			Memory.unseen(memory, p.model, dt, now)
		end
	end
	-- Dead or gone: nothing left to look for.
	for who in table.clone(memory.contacts) do
		if not there[who] then
			Memory.forget(memory, who)
		end
	end
end

local function canReload(e: Enemy): boolean
	return GunState.canReload(e.state)
end

local function countRounds(e: Enemy)
	e.state = GunLoad.state(e.gun, e.person, e.gunItem, e.state)
	if #e.state.spares == 0 and e.refills > 0 then
		e.state.spares = { e.gun.magSize }
	end
end

function Enemy.think(e: Enemy, prey: { Prey }, now: number)
	local dt = math.min(now - e.thoughtAt, 1)
	e.thoughtAt = now
	look(e, prey, dt, now)
	local condition = Health.condition(e.model)
	local order = Mind.think(e.mind, Enemy.world(e), {
		position = feet(e),
		look = e.gunner.direction,
		health = condition.health,
		bleeding = condition.bleeding,
		heals = e.heals,
		rounds = GunState.rounds(e.state),
		magSize = e.gun.magSize,
		spares = canReload(e),
		reloading = e.state.reload ~= nil,
		healing = e.healTill ~= nil,
		stuck = e.walker.stuck,
	})
	e.order = order
	e.model:SetAttribute("Doing", order.state)
	e.model:SetAttribute("Crouched", order.crouch)
	local calm = order.state == "patrol" or order.state == "follow"
	e.model:SetAttribute("Low", (calm or order.pace == "run" and order.move ~= nil) and order.target == nil)
	if order.heal and e.healTill == nil and e.heals > 0 then
		e.healTill = now + HEAL_TIME
	end
	if order.reload and e.healTill == nil then
		GunState.startReload(e.gun, e.state, now)
	end
	e.model:SetAttribute("Reloading", e.state.reload ~= nil or e.healTill ~= nil)
end

local function finishJobs(e: Enemy, now: number)
	if e.healTill and now >= e.healTill then
		e.healTill = nil
		e.heals -= 1
		Health.patch(e.model, HEALS)
		e.model:SetAttribute("Reloading", nil)
	end
	if GunState.finishReload(e.state, now) then
		if #GunLoad.spares(e.person, e.gunItem) > 0 then
			GunLoad.swap(e.person, e.gunItem)
		else
			e.refills -= 1
			Kit.refill(e.gunItem)
		end
		countRounds(e)
		e.model:SetAttribute("Reloading", nil)
	end
end

local function aimAt(order: Mind.Order): Gunner.Target?
	local contact = order.target
	if contact == nil or not (contact.visible or order.blind) then
		return nil
	end
	local model = contact.who :: Model
	local chest = model:FindFirstChild("UpperTorso") :: BasePart?
	local head = model:FindFirstChild("Head") :: BasePart?
	if contact.visible and chest and head then
		return {
			who = model,
			point = chest.Position,
			head = head.Position,
			velocity = contact.velocity,
			visible = true,
		}
	end
	return {
		who = model,
		point = contact.position + Cover.CHEST,
		head = nil,
		velocity = Vector3.zero,
		visible = false,
	}
end

local function shoot(e: Enemy, muzzle: Vector3, target: Gunner.Target, others: { Enemy }, now: number)
	local direction = e.gunner.direction
	local distance = (target.point - muzzle).Magnitude
	local friends = {}
	for _, other in others do
		if other ~= e then
			table.insert(friends, other.root.Position)
		end
	end
	if Gunner.inTheWay(friends, muzzle, direction, distance + BEYOND) then
		return
	end
	if not Eyes.clear(e.head.Position, muzzle) then
		return -- the barrel is through a wall
	end
	if target.visible and not Eyes.clear(muzzle, target.point) then
		-- Only the head shows from here, or nothing does.
		if target.head == nil or not Eyes.clear(muzzle, target.head) then
			return
		end
		e.gunner.aimHead = true
	end
	while Gunner.ready(e.gunner) and GunState.fire(e.gun, e.state, now) do
		local ammo = GunLoad.fire(e.gunItem)
		if ammo then
			GunServer.shoot(e.model, e.gun, ammo.id, muzzle, direction)
		end
		Gunner.fired(e.gunner, e.skill, distance, Enemy.random)
	end
end

-- Every frame: walk, turn, aim, shoot. `others` are all living enemies.
function Enemy.step(e: Enemy, others: { Enemy }, dt: number, now: number)
	local order = e.order
	if order == nil then
		return
	end
	finishJobs(e, now)
	local pace = if order.crouch then CROUCH_SPEED else SPEED[order.pace]
	if e.model:GetAttribute("HurtNoSprint") then
		pace = math.min(pace, SPEED.jog)
	end
	e.humanoid.WalkSpeed = pace * attribute(e, "HurtSpeed", 1)
	Walker.step(e.walker, if e.healTill then nil else order.move, now)
	if e.far then
		e.humanoid.AutoRotate, e.turn.Enabled = true, false
		return
	end

	local velocity = e.root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local muzzle = Carry.muzzle(e.model) or e.head.Position
	local target = if e.healTill then nil else aimAt(order)
	local toward = if order.look
		then order.look - e.head.Position
		elseif velocity.Magnitude > 1 then velocity
		else e.gunner.direction * Vector3.new(1, 0.2, 1)
	if toward.Magnitude < 0.1 then
		toward = e.root.CFrame.LookVector
	end
	local pull = Gunner.step(e.gunner, e.skill, {
		eye = muzzle,
		look = toward,
		target = target,
		speed = velocity.Magnitude,
		shake = attribute(e, "HurtShake", 1) - 1,
		bulletSpeed = e.gun.muzzleSpeed,
	}, dt, Enemy.random)

	-- The body turns with the gun.
	local direction = e.gunner.direction
	local level = direction * Vector3.new(1, 0, 1)
	if level.Magnitude > 0.05 then
		e.humanoid.AutoRotate, e.turn.Enabled = false, true
		e.turn.CFrame = CFrame.lookAt(Vector3.zero, level)
	end
	local pitch = math.deg(math.asin(math.clamp(direction.Y, -1, 1)))
	if math.abs(pitch - attribute(e, "Pitch", 0)) >= PITCH_STEP then
		e.model:SetAttribute("Pitch", pitch)
	end
	if pull and target then
		shoot(e, muzzle, target, others, now)
	end
end

function Enemy.hurt(e: Enemy, by: Model?, now: number)
	Gunner.flinch(e.gunner, e.skill)
	local from = by and by.PrimaryPart
	Mind.hurt(e.mind, Enemy.world(e), by, if from then from.Position else nil, feet(e))
	e.thinkAt = math.min(e.thinkAt, now + 0.15) -- wakes up at once
end

-- Stops being an enemy. The body stays where it fell.
function Enemy.finish(e: Enemy)
	Mind.leave(e.mind)
	Walker.stop(e.walker)
	e.turn:Destroy()
	e.model:SetAttribute("Doing", nil)
end

return Enemy
