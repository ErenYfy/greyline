--!strict
-- Grenades on wires. A player sets one up between two solid things, whoever
-- walks into it, friend or enemy, sets it off, and anybody can take it down.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Grenades = require("./Grenades")
local Hands = require("./Hands")
local Health = require("./Health")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require("./InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local Kinds = require(ReplicatedStorage.Shared.Grenades)
local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Rules = require(ReplicatedStorage.Shared.Grenades.Tripwire)

type Wire = {
	line: Rules.Line,
	part: BasePart,
	item: Items.Item, -- the grenade on it
	owner: Player,
	by: Model,
	pulled: boolean,
}

local Tripwires = {}

local EVERY = 0.05 -- seconds between looks at who walks where
local LOOSE = { "Door", "Window", "Loose", "LampModel" }
local STILL = 1.5 -- studs someone may move while their hands are busy with it
local NEAR = 14 -- studs from the wire where bodies are looked at

local wires: { [BasePart]: Wire } = {}
local working: { [Player]: number } = {}
local jobs = 0
local before: { [Model]: Vector3 } = {}
local limit = RateLimiter.new(4, 4)

local function cast(from: Vector3, move: Vector3): Vector3?
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris" -- passes through people
	params.RespectCanCollide = true
	local hit = workspace:Raycast(from, move, params)
	-- Nothing that moves away or breaks can hold a wire.
	for _, tag in LOOSE do
		local model = hit and hit.Instance:FindFirstAncestorOfClass("Model")
		if hit and (hit.Instance:HasTag(tag) or (model and model:HasTag(tag))) then
			return nil
		end
	end
	return hit and hit.Position
end

local function middle(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if character and root and Health.alive(character) then root else nil
end

local function stop(player: Player)
	if working[player] then
		working[player] = nil
		Hands.free(player, "tripwire")
		Net.event("Tripwire"):FireClient(player, nil)
	end
end

-- Both hands for a while, standing still. `done` runs if nothing got in the way.
local function work(player: Player, id: string, takes: number, done: (root: BasePart) -> ())
	local root = middle(player)
	if root == nil or working[player] or not Hands.take(player, "tripwire", `place {id}`) then
		return
	end
	jobs += 1
	local job, from = jobs, root.Position
	working[player] = job
	Net.event("Tripwire"):FireClient(player, id, takes)
	task.spawn(function()
		local waited = 0
		while waited < takes do
			waited += task.wait(0.1) or 0.1
			if working[player] ~= job then
				return
			elseif middle(player) ~= root or (root.Position - from).Magnitude > STILL then
				stop(player)
				return
			end
		end
		stop(player)
		done(root)
	end)
end

local function remove(wire: Wire)
	wires[wire.part] = nil
	wire.part:Destroy()
end

local function put(player: Player, item: Items.Item, line: Rules.Line)
	local mine: { Wire } = {}
	for _, wire in wires do
		if wire.owner == player then
			table.insert(mine, wire)
		end
	end
	if #mine >= Rules.MOST then
		Net.event("Tripwire"):FireClient(player, nil, nil, `You have {Rules.MOST} tripwires already`)
		return
	end
	local person = InventoryServer.person(player)
	local taken = person and Inventory.remove(person, item.uid)
	if taken == nil then
		return
	end
	InventoryServer.touched(player)
	local part = Instance.new("Part")
	part.Name = "Tripwire"
	part.Size = Vector3.new(0.03, 0.03, (line.a - line.b).Magnitude)
	part.CFrame = CFrame.lookAt((line.a + line.b) / 2, line.b)
	part.Color = Color3.fromRGB(70, 72, 66)
	part.Material = Enum.Material.Metal
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.CastShadow = false
	part:SetAttribute("Item", taken.id)
	part:SetAttribute("Owner", player.UserId)
	part:AddTag("Tripwire")
	part.Parent = workspace
	wires[part] = {
		line = line,
		part = part,
		item = taken,
		owner = player,
		by = player.Character :: Model,
		pulled = false,
	}
end

local function set(player: Player, uid: string)
	local root, person = middle(player), InventoryServer.person(player)
	local place = person and Inventory.find(person, uid)
	local def = place and Items.get(place.item.id)
	local kind = if def and def.grenade then Kinds.get(def.grenade) else nil
	if root == nil or place == nil or kind == nil or kind.frag == nil then
		return
	elseif Rules.span(root.Position, root.CFrame.LookVector, cast) == nil then
		Net.event("Tripwire")
			:FireClient(player, nil, nil, "A tripwire needs something solid left and right of it")
		return
	end
	local item = place.item
	work(player, item.id, Rules.SET, function(now)
		local line = Rules.span(now.Position, now.CFrame.LookVector, cast)
		if line then
			put(player, item, line)
		end
	end)
end

local function takeDown(player: Player, wire: Wire)
	local root = middle(player)
	if root == nil or (Rules.nearest(wire.line, root.Position) - root.Position).Magnitude > Rules.REACH then
		return
	end
	work(player, wire.item.id, Rules.TAKE, function(now)
		if wires[wire.part] ~= wire or wire.pulled then
			return
		end
		remove(wire)
		local person = InventoryServer.person(player)
		local left = if person then Inventory.stow(person, wire.item) else wire.item
		InventoryServer.touched(player)
		if left then
			InventoryServer.lay(left, now.CFrame)
		end
	end)
end

local function pull(wire: Wire)
	wire.pulled = true
	wire.part:SetAttribute("Pulled", true) -- a click, for whoever is close
	task.delay(Rules.FUSE, function()
		local at = wire.line.a
		local def = Items.get(wire.item.id)
		local kind = def and def.grenade and Kinds.get(def.grenade)
		remove(wire)
		if kind and kind.frag then
			Grenades.burst(at:Lerp(wire.line.b, 0.03), kind.frag, `Tripwire, {kind.name}`, wire.by)
		end
	end)
end

local function look()
	if next(wires) == nil then
		table.clear(before)
		return
	end
	local now: { [Model]: Vector3 } = {}
	for _, character in Health.living() do
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			now[character] = root.Position
		end
	end
	for _, wire in table.clone(wires) do
		local middleOf = (wire.line.a + wire.line.b) / 2
		for character, at in now do
			local from = before[character]
			if
				from
				and not wire.pulled
				and (at - middleOf).Magnitude < NEAR
				and (at - from).Magnitude < NEAR
				and Rules.pulled(wire.line, from, at)
			then
				pull(wire)
			end
		end
	end
	before = now
end

function Tripwires.start()
	-- An item id to set up, a wire to take down, or nothing to stop.
	Net.event("Tripwire").OnServerEvent:Connect(function(player: Player, what: unknown)
		if not limit:allow(player, os.clock()) then
			return
		elseif what == nil then
			stop(player)
		elseif type(what) == "string" and #what <= 60 then
			set(player, what)
		elseif wires[what :: any] then
			takeDown(player, wires[what :: any])
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		working[player] = nil
		limit:forget(player)
	end)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited >= EVERY then
			waited = 0
			look()
		end
	end)
end

return Tripwires
