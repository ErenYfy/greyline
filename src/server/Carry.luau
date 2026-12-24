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

local CarryPose = require(ReplicatedStorage.Shared.View.CarryPose)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local Items = require(ReplicatedStorage.Shared.Items)
local Lamps = require(ReplicatedStorage.Shared.Guns.Lamps)
local Net = require(ReplicatedStorage.Shared.Net)
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)
local Posture = require(ReplicatedStorage.Shared.View.Posture)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

type Held = {
	gun: Guns.Gun,
	mount: Part, -- the gun's own origin; its parts are welded to this
	weld: Weld,
	left: Attachment,
	controls: { IKControl },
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

local Carry = {}

local COARSE = 10 -- degrees they look up or down before the pose follows

local soldiers: { [Model]: Soldier } = {}
-- The gun as an item, with its parts. Set before Holding.
local arms: { [Model]: Items.Item } = setmetatable({}, { __mode = "k" }) :: any
local limiter = RateLimiter.new(12, 6)

local function motor(character: Model, name: string, part: string): Motor6D
	return (character:WaitForChild(part) :: Instance):WaitForChild(name) :: Motor6D
end

local function drop(s: Soldier)
	local held = s.held
	if held then
		s.held = nil
		held.mount:Destroy()
		for _, control in held.controls do
			control:Destroy()
		end
	end
end

-- A dead hand drops the gun next to the body.
local function letGo(s: Soldier)
	local held = s.held
	if held == nil then
		return
	end
	for _, control in held.controls do
		control:Destroy()
	end
	held.weld:Destroy()
	for _, part in held.mount:GetChildren() do
		if part:IsA("BasePart") then
			part.CanCollide = true
			part.CollisionGroup = "Debris"
		end
	end
end

local function hand(s: Soldier, side: string, target: Attachment): IKControl
	local control = Instance.new("IKControl")
	control.Name = `{side}HandOnGun`
	control.Type = Enum.IKControlType.Position
	control.ChainRoot = s.character:FindFirstChild(`{side}UpperArm`) :: Instance
	control.EndEffector = s.character:FindFirstChild(`{side}Hand`) :: Instance
	control.Target = target
	control.SmoothTime = 0.05
	control.Parent = s.humanoid
	return control
end

local function pose(s: Soldier)
	local held = s.held
	local to = Posture.solve(s.character, s.body, if held then held.gun.rig else nil)
	for name, joint in s.joints do
		joint.C0 = to.joints[name]
	end
	if held and to.gun and to.support then
		held.weld.C0, held.left.Position = to.gun, to.support
	end
	s.pitch = (s.character:GetAttribute("Pitch") :: number?) or 0
end

local function take(s: Soldier)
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
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	for _, piece in if assets then Pieces.of(assets, gun.id, item, true) else {} do
		local part = piece.part:Clone()
		part.Anchored = false
		part.CanCollide, part.CanQuery, part.CanTouch, part.Massless = false, false, false, true
		local grip = Instance.new("Weld")
		grip.Part0, grip.Part1 = mount, part
		grip.C0 = piece.rest
		grip.Parent = part
		part.Parent = mount
	end
	local right, left = Instance.new("Attachment"), Instance.new("Attachment")
	right.Name, left.Name = "TriggerHand", "SupportHand"
	right.Position = CarryPose.trigger(gun.rig)
	right.Parent, left.Parent = mount, mount
	-- Their screens draw the beams from these.
	for _, lamp in if item then Lamps.of(item, gun) else {} do
		local point = Instance.new("Attachment")
		point.Name = "Lamp"
		point:SetAttribute("Lamp", lamp.kind)
		point.CFrame = lamp.frame
		point.Parent = mount
	end
	local weld = Instance.new("Weld")
	weld.Name = "GunMount"
	weld.Part0, weld.Part1 = s.chest, mount
	weld.Parent = mount
	local held: Held = { gun = gun, mount = mount, weld = weld, left = left, controls = {} }
	s.held = held
	pose(s)
	mount.Parent = s.character
	held.controls = { hand(s, "Right", right), hand(s, "Left", left) }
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

-- Where a bullet leaves this soldier's gun, or nil with empty hands.
function Carry.muzzle(character: Model): Vector3?
	local s = soldiers[character]
	local held = s and s.held
	if s == nil or held == nil then
		return nil
	end
	return (s.chest.CFrame * held.weld.C0 * CFrame.new(held.gun.rig.points.Muzzle)).Position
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
		soldiers[character] = nil
	end)
	s.humanoid.Died:Once(function()
		letGo(s)
		soldiers[character] = nil
	end)
	take(s)
	pose(s)
end

function Carry.start()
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
