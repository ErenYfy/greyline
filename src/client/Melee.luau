--!strict
-- Swinging what's in the melee slot: a tap is a quick swing, holding the key
-- winds up a heavy one.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Effects = require("./Effects")
local GunController = require("./GunController")
local HandPose = require(ReplicatedStorage.Shared.View.HandPose)
local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local Input = require("./Input")
local ItemView = require("./ItemView")
local Net = require(ReplicatedStorage.Shared.Net)
local Sfx = require("./Sfx")
local Weapons = require(ReplicatedStorage.Shared.Melee)

local Melee = {}

local HOLD = 0.22 -- seconds of holding that make it a heavy swing

type Swing = {
	weapon: Weapons.Weapon,
	attack: Weapons.Attack,
	view: ItemView.ItemView,
	startedAt: number,
	landed: boolean,
}

local swing: Swing? = nil
local pressedAt: number? = nil

local function putAway()
	if swing then
		swing.view:destroy()
		swing = nil
	end
	GunController.stow("melee", false)
end

local function land(s: Swing)
	local camera = workspace.CurrentCamera
	local from, look = camera.CFrame.Position, camera.CFrame.LookVector
	Net.event("MeleeStrike"):FireServer(look)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { camera, Players.LocalPlayer.Character :: any }
	local hit = workspace:Raycast(from, look * s.weapon.reach, params)
	if hit then
		local model = hit.Instance:FindFirstAncestorOfClass("Model")
		if model == nil or model:FindFirstChildOfClass("Humanoid") == nil then
			Sfx.at(HandSounds.clang, hit.Position, 0.8, 90)
			Effects.impact(hit.Position, hit.Normal, hit.Material)
		end
	end
end

local function ask(heavy: boolean)
	pressedAt = nil
	local _, gun = GunController.current()
	if swing == nil and not (gun and gun.reload) then
		Net.event("MeleeSwing"):FireServer(heavy)
	end
end

local function step()
	local now = os.clock()
	if pressedAt then
		if now - pressedAt >= HOLD then
			ask(true)
		elseif not Input.held("melee") then
			ask(false)
		end
	end
	local s = swing
	if s == nil then
		return
	end
	local progress = (now - s.startedAt) / s.attack.time
	if progress >= Weapons.IMPACT and not s.landed then
		s.landed = true
		land(s)
	end
	if progress >= 1 then
		putAway()
		return
	end
	s.view:show(HandPose.swing(s.attack.move, progress, s.weapon.points, s.weapon.twoHands))
end

function Melee.start()
	Input.onPressed("melee", function()
		pressedAt = os.clock()
	end)
	Net.event("MeleeSwing").OnClientEvent:Connect(function(id: string, heavy: boolean)
		local weapon = Weapons.get(id)
		if weapon == nil then
			return
		end
		putAway()
		swing = {
			weapon = weapon,
			attack = if heavy then weapon.heavy else weapon.quick,
			view = ItemView.held(id),
			startedAt = os.clock(),
			landed = false,
		}
		GunController.stow("melee", true)
		Sfx.at(
			if heavy then HandSounds.swing_heavy else HandSounds.swing_light,
			workspace.CurrentCamera.CFrame.Position,
			0.5,
			60
		)
	end)
	Players.LocalPlayer.CharacterAdded:Connect(putAway)
	RunService:BindToRenderStep("Melee", Enum.RenderPriority.Camera.Value + 2, step)
end

return Melee
