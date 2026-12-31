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
local Own = require("./Own")
local Sfx = require("./Sfx")
local Weapons = require(ReplicatedStorage.Shared.Melee)

local Melee = {}

local HOLD = 0.22 -- seconds of holding that make it a heavy swing

type Swing = {
	weapon: Weapons.Weapon,
	attack: Weapons.Attack,
	move: string,
	view: ItemView.ItemView,
	startedAt: number,
	landed: boolean,
}

local AGAIN = 0.7 -- seconds after a slash in which the next one comes back the other way

local swing: Swing? = nil
local slashedAt = -10 -- when the last slash from the right was over
local pressedAt: number? = nil

local BIGGER = 1.25 -- a knife next to the guns, which are larger in the own hands as well

-- How much larger it is drawn; long ones fill the view as they are.
local function bigger(weapon: Weapons.Weapon): number
	return if weapon.twoHands then 1 else BIGGER
end

local function pointsOf(weapon: Weapons.Weapon): any
	local size, points = bigger(weapon), weapon.points
	return {
		grip = points.grip * size,
		front = points.front * size,
		edge = points.edge * size,
		length = points.length * size,
	}
end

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
	local hit = workspace:Raycast(from, look * s.weapon.reach, Own.ray())
	if hit then
		local model = hit.Instance:FindFirstAncestorOfClass("Model")
		if model == nil or model:FindFirstChildOfClass("Humanoid") == nil then
			Sfx.at(HandSounds.clang, hit.Position, 0.6, 90)
			Effects.impact(hit, look, 0.5, false)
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
	s.view:show(HandPose.swing(s.move, progress, pointsOf(s.weapon), s.weapon.twoHands))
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
		local attack = if heavy then weapon.heavy else weapon.quick
		local now = os.clock()
		local move: string = attack.move
		if move == "slash" and now - slashedAt < AGAIN then
			move, slashedAt = "back", -10
		elseif move == "slash" then
			slashedAt = now + attack.time
		end
		swing = {
			weapon = weapon,
			attack = attack,
			move = move,
			view = ItemView.held(id, bigger(weapon)),
			startedAt = now,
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
