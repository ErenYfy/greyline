--!strict
-- What others see of a soldier, player or enemy: the gun in both hands, bent
-- legs when crouched, the body following where they look (View/Posture). Here
-- they go from pose to pose at once, which is enough for hits: every step would
-- be sent to everybody. Client/Carry makes it smooth. Reads the character's
-- attributes: Holding (item id), Crouched, CrouchDepth
-- (0 to 1), Prone, Lean (-1 to 1), Aside (-1 to 1, a step to the side), Pitch (degrees), Low (gun carried,
-- not aimed), HandsBusy and Reloading.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Guns = require(ReplicatedStorage.Shared.Guns)
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Items = require(ReplicatedStorage.Shared.Items)
local Lamps = require(ReplicatedStorage.Shared.Guns.Lamps)
local Models = require(ReplicatedStorage.Shared.Models)
local Net = require(ReplicatedStorage.Shared.Net)
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)
local Posture = require(ReplicatedStorage.Shared.View.Posture)
local Rewind = require("./Rewind")
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Written = require(ReplicatedStorage.Shared.Gunsmith.Written)
local Size = require(ReplicatedStorage.Shared.Guns.Size)
local Slung = require(ReplicatedStorage.Shared.Wear.Slung)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

type Held = {
	gun: Guns.Gun, -- as big as others see it (Guns/Size)
	mount: Part, -- the gun's own origin; its parts are welded to this
	weld: Motor6D,
}

type Soldier = {
	character: Model,
	humanoid: Humanoid,
	chest: BasePart,
	body: Posture.Body,
	joints: { [string]: Motor6D },
	pitch: number, -- what it is posed for now
	held: Held?,
}

-- A gun beside a dead one.
type Fallen = { mount: Part, gun: string, item: Items.Item, look: string }

local Carry = {}

local BEFORE = 1 -- studs a body has to be before the barrel to be shot from its end
local COARSE = 6 -- degrees they look up or down before the pose follows
local CHECK_EVERY = 0.25 -- seconds between looks whether a dead one's gun was taken

-- Where somebody has guns, in the order they go on the back.
local SLOTS: { Items.Slot } = { "primary", "secondary", "holster" }

local soldiers: { [Model]: Soldier } = {}
-- The gun as an item, with its parts. Set before Holding.
local arms: { [Model]: Items.Item } = setmetatable({}, { __mode = "k" }) :: any
local bodies: { [Model]: Items.Item } = {} -- what is on the dead ones that can be searched
local fallen: { [Model]: Fallen } = {}
local hung: { [Model]: { look: string, mounts: { Part } } } = {} -- the guns they carry but don't hold
local limiter = RateLimiter.new(12, 6)

local function motor(character: Model, name: string, part: string): Motor6D
	return (character:WaitForChild(part) :: Instance):WaitForChild(name) :: Motor6D
end

local function drop(s: Soldier)
	local held = s.held
	if held then
		s.held = nil
		held.mount:Destroy()
	end
end

-- The gun's pieces, welded to its own origin.
local function furnish(mount: Part, gun: string, item: Items.Item?)
	for _, piece in Pieces.of(Models.find, gun, item, true) do
		local part = piece.part:Clone()
		part.Name = piece.name -- their screens move the magazine and the bolt
		part.Size *= Size.SCALE
		part.Anchored = false
		part.CanCollide, part.CanQuery, part.CanTouch, part.Massless = false, false, false, true
		local grip = Instance.new("Weld")
		grip.Part0, grip.Part1 = mount, part
		grip.C0 = Size.at(piece.rest)
		grip.Parent = part
		part.CFrame = mount.CFrame * grip.C0
		part.Parent = mount
	end
	if item then
		mount:SetAttribute("Build", Written.write(item))
	end
end

local function loose(mount: Part)
	for _, part in mount:GetChildren() do
		if part:IsA("BasePart") then
			part.CanCollide = true
			part.CollisionGroup = "Debris"
		end
	end
end

-- A dead hand drops the gun next to the body.
local function letGo(s: Soldier)
	local held = s.held
	if held == nil then
		return
	end
	s.held = nil
	held.weld:Destroy()
	loose(held.mount)
	local item = arms[s.character]
	if item then
		fallen[s.character] =
			{ mount = held.mount, gun = held.gun.id, item = item, look = Written.write(item) }
	end
end

-- The gun on the ground is the one on the body: whoever takes that one takes this one away, and
-- a scope unscrewed from it is gone here too.
local function check(character: Model, one: Fallen)
	local body = bodies[character]
	if body == nil then
		return
	elseif Inventory.find(body, one.item.uid) == nil then
		fallen[character] = nil
		one.mount:Destroy()
		return
	end
	local look = Written.write(one.item)
	if look ~= one.look then
		one.look = look
		for _, part in one.mount:GetChildren() do
			if part:IsA("BasePart") then
				part:Destroy()
			end
		end
		furnish(one.mount, one.gun, one.item)
		loose(one.mount)
	end
end

local function pose(s: Soldier)
	local held = s.held
	local to = Posture.solve(s.character, s.body, if held then held.gun.rig else nil)
	for name, joint in s.joints do
		joint.C0 = to.joints[name]
	end
	if held and to.gun then
		held.weld.C0 = to.gun
	end
	s.pitch = (s.character:GetAttribute("Pitch") :: number?) or 0
end

local function take(s: Soldier)
	if s.humanoid.Health <= 0 then
		return -- it lies beside them now
	end
	drop(s)
	local id = s.character:GetAttribute("Holding")
	local def = if type(id) == "string" then Items.get(id) else nil
	local item = arms[s.character]
	if item and item.id ~= id then
		item = nil
	end
	local built = if item then Gunsmith.gun(item) else nil
	local gun = built or if def and def.gun then Guns.get(def.gun) else nil
	if gun == nil then
		return
	end
	local mount = Instance.new("Part")
	mount.Name = "HeldGun"
	mount.Size = Vector3.one * 0.1
	mount.Transparency = 1
	mount.CanCollide, mount.CanQuery, mount.CanTouch, mount.Massless = false, false, false, true
	furnish(mount, gun.id, item)
	-- Their screens draw the beams from these.
	for _, lamp in if item then Lamps.of(item, gun) else {} do
		local point = Instance.new("Attachment")
		point.Name = "Lamp"
		point:SetAttribute("Lamp", lamp.kind)
		point:SetAttribute("Of", lamp.id)
		point.CFrame = Size.at(lamp.frame)
		point.Parent = mount
	end
	-- And the flash here.
	local big = Size.gun(gun)
	local tip = Instance.new("Attachment")
	tip.Name = "GunTip" -- not "Muzzle": some guns have a piece of that name
	tip.Position = big.rig.points.Muzzle
	tip.Parent = mount
	local weld = Instance.new("Motor6D")
	weld.Name = "GunMount"
	weld.Part0, weld.Part1 = s.chest, mount
	weld.Parent = mount
	local held: Held = { gun = big, mount = mount, weld = weld }
	s.held = held
	pose(s)
	mount.Parent = s.character
end

-- The guns on `person` that are not in the hands hang on the body, for everybody
-- to see: over what they wear, `worn`. Costs nothing while nothing changed.
function Carry.hang(character: Model, person: Items.Item, worn: { string })
	local held = if character:GetAttribute("Holding") then arms[character] else nil
	local lies = fallen[character] and fallen[character].item
	local items: { Items.Item } = {}
	local looks = {}
	for _, slot in SLOTS do
		local item = person.parts and person.parts[slot]
		if item and item ~= held and item ~= lies then
			table.insert(items, item)
			table.insert(looks, `{item.id} {Written.write(item)}`)
		end
	end
	local before = hung[character]
	local look = if #items > 0 then `{table.concat(looks, "|")}|{table.concat(worn, ",")}` else ""
	if (if before then before.look else "") == look then
		return
	end
	local guns: { Guns.Gun } = {}
	for i = #items, 1, -1 do
		local def = Items.get(items[i].id)
		local gun = Gunsmith.gun(items[i]) or if def and def.gun then Guns.get(def.gun) else nil
		if gun then
			table.insert(guns, 1, Size.gun(gun))
		else
			table.remove(items, i)
		end
	end
	for _, mount in if before then before.mounts else {} do
		mount:Destroy()
	end
	local mounts: { Part } = {}
	for i, place in Slung.places(worn, guns) do
		local body = character:FindFirstChild(place.body)
		if body == nil or not body:IsA("BasePart") then
			continue
		end
		local mount = Instance.new("Part")
		mount.Name = `SlungGun{i}` -- client/Nearby looks for them
		mount.Size = Vector3.one * 0.1
		mount.Transparency = 1
		mount.CanCollide, mount.CanQuery, mount.CanTouch, mount.Massless = false, false, false, true
		mount.CFrame = body.CFrame * place.at
		furnish(mount, guns[i].id, items[i])
		for _, part in mount:GetChildren() do
			if part:IsA("BasePart") then
				part.CastShadow = false -- the body's shadow covers it anyway
			end
		end
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1, weld.C0 = body, mount, place.at
		weld.Parent = mount
		mount.Parent = character
		table.insert(mounts, mount)
	end
	hung[character] = { look = look, mounts = mounts }
end

-- Which gun item is in the hands, so the others see its parts. Call it before
-- setting Holding, and again when the parts changed.
function Carry.arm(character: Model, item: Items.Item)
	arms[character] = item
	local s = soldiers[character]
	if s and s.held and character:GetAttribute("Holding") == item.id then
		take(s)
	end
end

-- What is on somebody dead can be searched now: `body`. This can come before their hands let go.
function Carry.lay(character: Model, body: Items.Item)
	bodies[character] = body
end

-- Where a bullet leaves this soldier's gun, or nil with empty hands. Whoever stands
-- beside the barrel or against it, closer than its end, is hit from further back.
function Carry.muzzle(character: Model, target: Vector3?): Vector3?
	local s = soldiers[character]
	local held = s and s.held
	if s == nil or held == nil then
		return nil
	end
	local at, points = s.chest.CFrame * held.weld.C0, held.gun.rig.points
	local muzzle, port = at * points.Muzzle, at * points.Port
	if target and (target - port).Magnitude < (muzzle - port).Magnitude + BEFORE then
		return port
	end
	return muzzle
end

-- Call once for every new R15 body.
function Carry.add(character: Model)
	local joints: { [string]: Motor6D } = {}
	for name, part in Posture.JOINTS do
		joints[name] = motor(character, name, part)
	end
	local s: Soldier = {
		character = character,
		humanoid = character:WaitForChild("Humanoid") :: Humanoid,
		chest = character:WaitForChild("UpperTorso") :: BasePart,
		body = assert(Posture.measure(character), "not an R15 body"),
		joints = joints,
		pitch = 0,
		held = nil,
	}
	soldiers[character] = s
	Rewind.add(character)
	character:GetAttributeChangedSignal("Holding"):Connect(function()
		take(s)
	end)
	for _, name in Posture.READS do
		character:GetAttributeChangedSignal(name):Connect(function()
			local pitch = (character:GetAttribute("Pitch") :: number?) or 0
			if name ~= "Pitch" or math.abs(pitch - s.pitch) >= COARSE then
				pose(s)
			end
		end)
	end
	character.Destroying:Connect(function()
		soldiers[character], fallen[character], bodies[character], hung[character] = nil, nil, nil, nil
	end)
	s.humanoid.Died:Once(function()
		letGo(s)
		soldiers[character] = nil
		Rewind.forget(character)
	end)
	take(s)
	pose(s)
end

function Carry.start()
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited >= CHECK_EVERY then
			waited = 0
			for character, one in fallen do
				check(character, one)
			end
		end
	end)
	Net.event("Look").OnServerEvent:Connect(function(player: Player, pitch: unknown)
		if limiter:allow(player, os.clock()) and Validate.number(pitch, -90, 90) and player.Character then
			player.Character:SetAttribute("Pitch", math.round(pitch :: number))
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

return Carry
