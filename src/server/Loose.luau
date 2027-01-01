--!strict
-- Bottles, cans, cartons and cones that are knocked over, kicked and shot away.
-- They stand still, anchored, until something touches them and are put to rest
-- again when they stop. The server moves them, so they lie the same for everyone.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ai = require("./Ai")
local Breakables = require("./Breakables")
local Cells = require(ReplicatedStorage.Shared.Core.Cells)
local Grenades = require("./Grenades")
local GunServer = require("./GunServer")
local Kinds = require(ReplicatedStorage.Shared.Map.Loose)
local Make = require(ReplicatedStorage.Shared.Guns.Make)
local Melee = require("./Melee")
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)
local Tumble = require(ReplicatedStorage.Shared.Map.Tumble)

type Thing = {
	model: Model,
	kind: Kinds.Kind,
	root: BasePart,
	still: number, -- seconds it hasn't moved
	awake: number, -- seconds since it was pushed, 0 while it rests
}

local Loose = {}

local MOST = 24 -- moving at once
local EVERY = 0.2 -- seconds
local SLOW = 0.35 -- studs per second that count as standing still
local REST = 0.6 -- seconds still before it is put to rest
local LONGEST = 10 -- seconds it may roll about
local FEET = 3 -- studs from the middle of a body to its soles

local things: { [Model]: Thing } = {}
local moving: { Thing } = {}
local cells = Cells.new(16)
local random = Random.new()

local function add(model: Instance)
	local kind = Kinds[model.Name]
	if not model:IsA("Model") or kind == nil or things[model] then
		return
	end
	local root: BasePart? = nil
	local parts: { BasePart } = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(parts, part)
			if root == nil or part.Size.Magnitude > root.Size.Magnitude then
				root = part
			end
		end
	end
	if root == nil then
		return
	end
	for _, part in parts do
		if kind.kicked then
			part.CollisionGroup = "Debris" -- never in anyone's way
		end
		part.CanCollide = part == root -- one shape is enough to roll about
		if part ~= root then
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = root, part
			weld.Parent = part
			part.Massless = true
		end
	end
	model.PrimaryPart = root
	things[model] = { model = model, kind = kind, root = root, still = 0, awake = 0 }
	cells:put(model, root.Position)
end

local function anchor(thing: Thing, on: boolean)
	for _, part in thing.model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = on
		end
	end
end

local function push(thing: Thing, velocity: Vector3, at: Vector3?)
	if thing.awake == 0 then
		if #moving >= MOST then
			return
		end
		anchor(thing, false)
		if thing.root:CanSetNetworkOwnership() then
			thing.root:SetNetworkOwner(nil)
		end
		table.insert(moving, thing)
		thing.awake = 0.001
	end
	thing.still = 0
	thing.root.AssemblyLinearVelocity += velocity
	-- Hit off the middle it turns; a little chance makes no two falls the same.
	local arm = if at then at - thing.root.Position else random:NextUnitVector() * 0.3
	local turn = arm:Cross(velocity) * 3 + random:NextUnitVector() * velocity.Magnitude * 0.2
	thing.root.AssemblyAngularVelocity += if turn.Magnitude > 25 then turn.Unit * 25 else turn
end

local function forget(thing: Thing)
	things[thing.model] = nil
	cells:remove(thing.model)
	local i = table.find(moving, thing)
	if i then
		table.remove(moving, i)
	end
end

local function owner(part: Instance): Thing?
	local model = part:FindFirstAncestorOfClass("Model")
	return if model then things[model] else nil
end

local function burst(thing: Thing, what: string, blow: Vector3)
	forget(thing)
	local root = thing.root
	Breakables.burst(what, root.CFrame, root.Size, blow)
	thing.model:Destroy()
end

local function onBullet(hit: GunServer.Hit)
	local thing = owner(hit.result.Instance)
	if thing == nil then
		return
	elseif thing.kind.breaks then
		burst(thing, thing.kind.breaks, hit.direction)
		return
	end
	local round = Make.rounds[hit.gun.caliber]
	local pellets = if hit.ammo.ammo then hit.ammo.ammo.pellets or 1 else 1
	local grams = if round then round.bullet / pellets else 4
	push(thing, hit.direction * Tumble.shot(thing.kind, grams, hit.speed), hit.result.Position)
end

local function onBang(kind: string, position: Vector3)
	if kind ~= "frag" then
		return
	end
	for _, model: Model in cells:near(position, Tumble.BLAST_REACH) do
		local thing = things[model]
		local way = thing.root.Position - position
		if way.Magnitude < Tumble.BLAST_REACH then
			local speed = Tumble.blast(thing.kind, way.Magnitude)
			if thing.kind.breaks and speed > 12 then
				burst(thing, thing.kind.breaks, way.Unit)
			elseif speed > 1 then
				push(thing, (way.Unit + Vector3.new(0, 0.6, 0)).Unit * speed)
			end
		end
	end
end

local function kicks()
	for _, soldier in CollectionService:GetTagged("Soldier") do
		local root = soldier:FindFirstChild("HumanoidRootPart")
		if root == nil or not root:IsA("BasePart") then
			continue
		end
		local walk = root.AssemblyLinearVelocity
		if walk.Magnitude < Tumble.WALK then
			continue
		end
		local feet = root.Position - Vector3.new(0, FEET, 0)
		for _, model: Model in cells:near(feet, Tumble.BOOT) do
			local thing = things[model]
			local way = thing.root.Position - feet
			if
				thing.awake == 0
				and math.abs(way.Y) < 1.6
				and (way * Vector3.new(1, 0, 1)).Magnitude < Tumble.BOOT
			then
				local velocity = Tumble.kick(thing.kind, walk)
				if velocity then
					push(thing, velocity)
					-- Enemies know the sound of their own boots.
					if not soldier:GetAttribute("Enemy") then
						Ai.hear(feet, Senses.LOUDNESS.loose, soldier :: Model)
					end
				end
			end
		end
	end
end

local function rest(dt: number)
	for i = #moving, 1, -1 do
		local thing = moving[i]
		local root = thing.root
		if thing.model.Parent == nil or root.Parent == nil then -- fell out of the world
			forget(thing)
			continue
		end
		thing.awake += dt
		local slow = root.AssemblyLinearVelocity.Magnitude < SLOW
		thing.still = if slow then thing.still + dt else 0
		if thing.still >= REST or thing.awake > LONGEST and root.AssemblyLinearVelocity.Magnitude < 3 then
			table.remove(moving, i)
			thing.awake = 0
			anchor(thing, true)
			cells:put(thing.model, root.Position)
		end
	end
end

function Loose.start()
	for _, model in CollectionService:GetTagged("Loose") do
		add(model)
	end
	GunServer.onHit(onBullet)
	Grenades.onBang(onBang)
	Melee.onMiss(function(from, to, result)
		local thing = result and owner(result.Instance)
		if result and thing then
			local way = (to - from).Unit
			if thing.kind.breaks then
				burst(thing, thing.kind.breaks, way)
			else
				push(thing, way * Tumble.blow(thing.kind), result.Position)
			end
		end
	end)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited >= EVERY then
			rest(waited)
			kicks()
			waited = 0
		end
	end)
end

return Loose
