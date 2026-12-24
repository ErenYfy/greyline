--!strict
-- Moves the bodies of soldiers smoothly. The server only says how someone
-- stands, in attributes, and puts the joints there in rough steps (server/Carry);
-- every screen moves the ones nearby from pose to pose by itself.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Guns = require(ReplicatedStorage.Shared.Guns)
local Items = require(ReplicatedStorage.Shared.Items)
local Posture = require(ReplicatedStorage.Shared.View.Posture)

type Joint = Motor6D | Weld

type Soldier = {
	character: Model,
	humanoid: Humanoid,
	body: Posture.Body,
	joints: { [string]: Joint },
	at: { [string]: CFrame }, -- where each joint is on this screen
	goal: Posture.Pose,
	mount: Instance?, -- the gun the server put in the hands
	connections: { RBXScriptConnection },
}

local Carry = {}

local FAR = 350 -- studs; beyond this the server's rough steps will do
local AGAIN = 0.5 -- seconds between looks for bodies that weren't complete
local BODY, LYING = 14, 7 -- how fast a pose is reached; getting down takes longer
local CLOSE = 1e-3
local GUN = "Gun"

local soldiers: { [Model]: Soldier } = {}
local waiting: { [Model]: boolean } = {}

local function forget(character: Model)
	waiting[character] = nil
	local s = soldiers[character]
	if s then
		soldiers[character] = nil
		for _, connection in s.connections do
			connection:Disconnect()
		end
	end
end

local function goal(character: Model, body: Posture.Body): Posture.Pose
	local id = character:GetAttribute("Holding")
	local def = if type(id) == "string" then Items.get(id) else nil
	local gun = if def and def.gun then Guns.get(def.gun) else nil
	return Posture.solve(character, body, if gun then gun.rig else nil)
end

-- False while parts of the body are still on their way.
local function add(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local body = Posture.measure(character)
	if humanoid == nil or body == nil then
		return false
	end
	local joints: { [string]: Joint } = {}
	local at: { [string]: CFrame } = {}
	for name, part in Posture.JOINTS do
		local holder = character:FindFirstChild(part)
		local motor = holder and holder:FindFirstChild(name)
		if motor == nil or not motor:IsA("Motor6D") then
			return false -- also the constraint of the same name, before server/Rig
		end
		joints[name], at[name] = motor, motor.C0
	end
	local s: Soldier = {
		character = character,
		humanoid = humanoid,
		body = body,
		joints = joints,
		at = at,
		goal = goal(character, body),
		mount = nil,
		connections = {},
	}
	local function changed()
		s.goal = goal(character, body)
	end
	for _, name in Posture.READS do
		table.insert(s.connections, character:GetAttributeChangedSignal(name):Connect(changed))
	end
	table.insert(s.connections, character:GetAttributeChangedSignal("Holding"):Connect(changed))
	soldiers[character] = s
	return true
end

-- A new gun is where it belongs at once.
local function findGun(s: Soldier)
	local mount = s.character:FindFirstChild("HeldGun")
	if mount == s.mount and s.joints[GUN] then
		return
	end
	local weld = mount and mount:FindFirstChild("GunMount")
	s.mount = mount
	s.joints[GUN] = if weld and weld:IsA("Weld") then weld else nil :: any
	s.at[GUN] = s.goal.gun :: any
end

local function step(s: Soldier, dt: number)
	findGun(s)
	local share = 1 - math.exp(-dt * (if s.character:GetAttribute("Prone") then LYING else BODY))
	for name, joint in s.joints do
		local to = if name == GUN then s.goal.gun else s.goal.joints[name]
		if to == nil then
			continue
		end
		local at = s.at[name] or to
		if at ~= to then
			at = if at:FuzzyEq(to, CLOSE) then to else at:Lerp(to, share)
			s.at[name] = at
		end
		-- The server's next rough step also ends up here.
		if joint.C0 ~= at then
			joint.C0 = at
		end
	end
	local support, mount = s.goal.support, s.mount
	local left = if support and mount then mount:FindFirstChild("SupportHand") :: Attachment? else nil
	if left and support and left.Position ~= support then
		left.Position = support
	end
end

function Carry.start()
	local function come(thing: Instance)
		if thing:IsA("Model") then
			waiting[thing] = true
		end
	end
	CollectionService:GetInstanceAddedSignal("Soldier"):Connect(come)
	-- Also when they walk out of what this player is sent.
	CollectionService:GetInstanceRemovedSignal("Soldier"):Connect(function(thing)
		forget(thing :: Model)
	end)
	for _, thing in CollectionService:GetTagged("Soldier") do
		come(thing)
	end
	local waited = AGAIN
	RunService.PreAnimation:Connect(function(dt)
		waited += dt
		if waited >= AGAIN then
			waited = 0
			for character in waiting do
				if add(character) then
					waiting[character] = nil
				end
			end
		end
		local camera = workspace.CurrentCamera
		if camera == nil then
			return
		end
		local eye = camera.CFrame.Position
		for character, s in soldiers do
			if s.humanoid.Health <= 0 then
				forget(character) -- the body falls by itself
			elseif (character:GetPivot().Position - eye).Magnitude < FAR then
				step(s, dt)
			end
		end
	end)
end

return Carry
