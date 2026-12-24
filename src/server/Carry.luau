--!strict
-- What others see of a soldier, player or enemy: the gun in both hands, bent
-- legs when crouched, the body following where they look. Reads the character's
-- attributes: Holding (item id), Crouched, CrouchDepth
-- (0 to 1), Prone, Lean (-1 to 1), Aside (-1 to 1, a step to the side), Pitch (degrees), Low (gun carried,
-- not aimed), HandsBusy and Reloading.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CarryPose = require(ReplicatedStorage.Shared.View.CarryPose)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local Items = require(ReplicatedStorage.Shared.Items)
local Lamps = require(ReplicatedStorage.Shared.Guns.Lamps)
local Movement = require(ReplicatedStorage.Shared.Movement)
local Net = require(ReplicatedStorage.Shared.Net)
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

type Held = {
	gun: Guns.Gun,
	mount: Part, -- the gun's own origin; its parts are welded to this
	weld: Weld,
	left: Attachment,
	controls: { IKControl },
}

type Joint = { motor: Motor6D, rest: CFrame }

type Soldier = {
	character: Model,
	humanoid: Humanoid,
	chest: BasePart,
	body: CarryPose.Body,
	joints: { [string]: Joint },
	thigh: number,
	shin: number,
	held: Held?,
}

local Carry = {}

local MOVE = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local LIE = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
local FOLLOW = TweenInfo.new(0.12, Enum.EasingStyle.Linear)
local JOINTS: { [string]: string } = {
	Root = "LowerTorso",
	Waist = "UpperTorso",
	Neck = "Head",
	LeftHip = "LeftUpperLeg",
	RightHip = "RightUpperLeg",
	LeftKnee = "LeftLowerLeg",
	RightKnee = "RightLowerLeg",
	LeftAnkle = "LeftFoot",
	RightAnkle = "RightFoot",
}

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

local function how(s: Soldier): "aimed" | "low" | "reload"
	if s.character:GetAttribute("Reloading") then
		return "reload"
	end
	return if s.character:GetAttribute("Low") or s.character:GetAttribute("HandsBusy") then "low" else "aimed"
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
	Carry.follow(s.character, true)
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

-- Turns chest, head and gun to where the soldier is looking.
function Carry.follow(character: Model, atOnce: boolean?)
	local s = soldiers[character]
	if s == nil then
		return
	end
	local degrees = character:GetAttribute("Pitch")
	local pitch = math.rad(if type(degrees) == "number" then degrees else 0)
	local held = s.held
	local function set(joint: Motor6D | Weld, to: CFrame)
		if atOnce then
			joint.C0 = to
		else
			TweenService:Create(joint, FOLLOW, { C0 = to }):Play()
		end
	end
	local waist, neck = s.joints.Waist, s.joints.Neck
	local prone = character:GetAttribute("Prone") == true
	local lean = math.rad(Movement.LEAN) * ((character:GetAttribute("Lean") :: number?) or 0)
	if held == nil then
		local bare = if prone then CarryPose.waist(pitch, 0, true) else CFrame.Angles(0, 0, -lean)
		set(waist.motor, waist.rest * bare)
		set(
			neck.motor,
			neck.rest * (if prone then CarryPose.neck(pitch, 0, true) else CFrame.Angles(pitch, 0, 0))
		)
		return
	end
	local pose = how(s)
	local gun = CarryPose.gun(held.gun.rig, s.body, pitch, pose, prone)
	held.left.Position = CarryPose.support(held.gun.rig, s.body, gun, pose)
	set(waist.motor, waist.rest * CarryPose.waist(pitch, lean, prone))
	set(neck.motor, neck.rest * CarryPose.neck(pitch, lean, prone))
	set(held.weld, gun)
end

local function legs(s: Soldier)
	local down = -Movement.CROUCH_EYE * Movement.depth(s.character)
	local aside = Movement.ASIDE * ((s.character:GetAttribute("Aside") :: number?) or 0)
	local hip, knee, ankle = 0, 0, 0
	if down > 0 then
		hip, knee, ankle = CarryPose.crouch(s.thigh, s.shin, down)
	end
	local function bend(name: string, turn: CFrame)
		local joint = s.joints[name]
		TweenService:Create(joint.motor, MOVE, { C0 = joint.rest * turn }):Play()
	end
	local root = s.joints.Root
	if s.character:GetAttribute("Prone") then
		local body = s.humanoid.RootPart
		local height = s.humanoid.HipHeight + (if body then body.Size.Y / 2 else 1)
		local hips = CarryPose.hips(height) * root.rest.Rotation
		TweenService:Create(root.motor, LIE, { C0 = hips }):Play()
		for _, side in { "Left", "Right" } do
			local out = math.rad(if side == "Left" then -9 else 9)
			bend(`{side}Hip`, CFrame.Angles(0, 0, out))
			bend(`{side}Knee`, CFrame.new())
			bend(`{side}Ankle`, CFrame.Angles(math.rad(-65), 0, 0))
		end
		return
	end
	TweenService:Create(root.motor, MOVE, { C0 = CFrame.new(aside, -down, 0) * root.rest }):Play()
	for _, side in { "Left", "Right" } do
		bend(`{side}Hip`, CFrame.Angles(hip, 0, 0))
		bend(`{side}Knee`, CFrame.Angles(knee, 0, 0))
		bend(`{side}Ankle`, CFrame.Angles(ankle, 0, 0))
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
	local joints: { [string]: Joint } = {}
	for name, part in JOINTS do
		local m = motor(character, name, part)
		joints[name] = { motor = m, rest = m.C0 }
	end
	local left, right =
		motor(character, "LeftShoulder", "LeftUpperArm"), motor(character, "RightShoulder", "RightUpperArm")
	local elbow, wrist =
		motor(character, "RightElbow", "RightLowerArm"), motor(character, "RightWrist", "RightHand")
	local s: Soldier = {
		character = character,
		humanoid = character:WaitForChild("Humanoid") :: Humanoid,
		chest = character:WaitForChild("UpperTorso") :: BasePart,
		body = {
			leftShoulder = left.C0.Position,
			rightShoulder = right.C0.Position,
			arm = (elbow.C0.Position - right.C1.Position).Magnitude
				+ (wrist.C0.Position - elbow.C1.Position).Magnitude
				+ wrist.C1.Position.Magnitude,
		},
		joints = joints,
		thigh = (joints.RightKnee.rest.Position - joints.RightHip.motor.C1.Position).Magnitude,
		shin = (joints.RightAnkle.rest.Position - joints.RightKnee.motor.C1.Position).Magnitude,
		held = nil,
	}
	soldiers[character] = s
	character:GetAttributeChangedSignal("Holding"):Connect(function()
		take(s)
	end)
	for _, name in { "Crouched", "CrouchDepth", "Prone", "Aside" } do
		character:GetAttributeChangedSignal(name):Connect(function()
			legs(s)
		end)
	end
	for _, name in { "Pitch", "Prone", "Lean", "Low", "Reloading", "HandsBusy" } do
		character:GetAttributeChangedSignal(name):Connect(function()
			Carry.follow(character)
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
	Carry.follow(character, true)
end

function Carry.start()
	Net.event("Look").OnServerEvent:Connect(function(player: Player, pitch: unknown)
		if limiter:allow(player, os.clock()) and Validate.number(pitch, -90, 90) and player.Character then
			player.Character:SetAttribute("Pitch", pitch)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

return Carry
