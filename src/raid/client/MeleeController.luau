--!strict
-- First-person melee for the local player. The melee weapon is drawn with G
-- (WeaponController.equip("melee"), the server switches); while it is in
-- hand the server's WeaponState carries its id (meleeId) and no gun.
--
-- There is no in-hand model for melee weapons: the hands are the same bare
-- arms item use shows (Viewmodel.newArms), the right arm swings, the left
-- stays down out of view. LMB (or holding it) swings once per the weapon's
-- swingTime; the swing request (MeleeSwing: eye and look direction) goes out
-- as the blade lands (Melee.IMPACT). The server decides whether and what it
-- hits (MeleeCombat).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Items = require(ReplicatedStorage.Shared.Items)
local Melee = require(ReplicatedStorage.Shared.Melee)
local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)
local Audio = require(script.Parent.Audio)
local Viewmodel = require(script.Parent.Viewmodel)

local MeleeController = {}

local meleeId: string? = nil
local stats: Types.MeleeDef? = nil
local arms: Viewmodel.Arms? = nil
local drawnAt = 0
local swingStart: number? = nil
local swingSent = false
local held = false
local enabled = true
local destroyed = false

local function twist(h: Melee.Hand): CFrame
	return CFrame.Angles(h.tilt, 0, h.roll)
end

local function clear()
	local a = arms
	if a ~= nil then
		a:destroy()
		arms = nil
	end
	swingStart = nil
	swingSent = false
end

-- From WeaponState: the melee weapon in hand, or nil.
function MeleeController.setState(id: string?)
	if id == meleeId then
		return
	end
	clear()
	meleeId = id
	stats = if id ~= nil then Melee.statsOf(Items.get(id)) else nil
	if stats ~= nil and not destroyed then
		arms = Viewmodel.newArms()
		drawnAt = os.clock()
		Audio.foley("draw")
	end
end

function MeleeController.isDrawn(): boolean
	return arms ~= nil
end

-- Inventory open: no swings, hands hidden.
function MeleeController.setEnabled(on: boolean)
	enabled = on
	if not on then
		held = false
	end
end

local function swing()
	local s = stats
	if arms == nil or s == nil or not enabled or Viewmodel.isLowered() then
		return
	end
	local now = os.clock()
	if now - drawnAt < Melee.DRAW_TIME then
		return
	end
	local started = swingStart
	if started ~= nil and now - started < s.swingTime then
		return
	end
	swingStart = now
	swingSent = false
	Audio.foley("melee_swing")
end

local function render()
	local a = arms
	local s = stats
	local camera = Workspace.CurrentCamera
	if a == nil or s == nil or camera == nil then
		return
	end
	local now = os.clock()
	local started = swingStart
	if started == nil and held then
		swing()
		started = swingStart
	elseif started ~= nil and now - started >= s.swingTime then
		swingStart = nil
		started = nil
		if held then
			swing()
			started = swingStart
		end
	end
	local right = Melee.drawPose(now - drawnAt)
	if started ~= nil then
		local elapsed = now - started
		right = Melee.swingPose(elapsed / s.swingTime)
		if not swingSent and elapsed >= s.swingTime * Melee.IMPACT then
			swingSent = true
			Net.send("MeleeSwing", camera.CFrame.Position, camera.CFrame.LookVector)
		end
	end
	local left = Melee.HIDDEN_LEFT
	local character = Players.LocalPlayer.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	local firstPerson = head ~= nil and (camera.CFrame.Position - head.Position).Magnitude < 4
	-- Item use (UseAnims) brings up its own arms: these step aside.
	local visible = firstPerson and enabled and not Viewmodel.isLowered()
	a:render(
		camera.CFrame,
		Vector3.new(right.x, right.y, right.z),
		Vector3.new(left.x, left.y, left.z),
		twist(right),
		twist(left),
		visible
	)
end

function MeleeController.destroy()
	clear()
	meleeId = nil
	stats = nil
	destroyed = true
	enabled = false
end

function MeleeController.start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not enabled then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			held = true
			swing()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			held = false
		end
	end)
	RunService:BindToRenderStep("GreylineMelee", Enum.RenderPriority.Camera.Value + 2, render)
end

return MeleeController
