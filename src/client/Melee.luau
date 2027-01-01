--!strict
-- Swinging what's in the melee slot: a tap is a quick swing, holding the key
-- winds up a heavy one.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Aimed = require("./Aimed")
local Arms = require("./Arms")
local Contact = require(ReplicatedStorage.Shared.View.Contact)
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

local NEAR = 0.4 -- or the rifle of the person you hit covers your blade
local HOLD = 0.22 -- seconds of holding that make it a heavy swing

type Swing = {
	weapon: Weapons.Weapon,
	attack: Weapons.Attack,
	move: string,
	view: ItemView.ItemView,
	startedAt: number,
	landedAt: number?,
	on: Contact.Kind, -- what it landed on
}

local AGAIN = 0.7 -- seconds after a slash in which the next one comes back the other way

local swing: Swing? = nil
local things: { (from: Vector3, to: Vector3) -> boolean } = {}
local arms = Arms.new()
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

local function person(hit: RaycastResult?): boolean
	local model = hit and hit.Instance:FindFirstAncestorOfClass("Model")
	return model ~= nil and model:FindFirstChildOfClass("Humanoid") ~= nil
end

-- What it meets, in the same fan the server looks in.
local function land(s: Swing): Contact.Kind
	local camera = workspace.CurrentCamera
	local from, look = camera.CFrame.Position, arms:look(camera)
	Net.event("MeleeStrike"):FireServer(look, Aimed.at(from, look))
	local params = Own.ray()
	local ahead = CFrame.lookAt(Vector3.zero, look)
	for _, turn in Weapons.FAN do
		local way = (ahead * CFrame.Angles(math.rad(turn[1]), math.rad(turn[2]), 0)).LookVector
		if person(workspace:Raycast(from, way * s.weapon.reach, params)) then
			return "person" -- the server tells everybody what that sounds like
		end
	end
	local hit = workspace:Raycast(from, look * s.weapon.reach, params)
	if hit == nil then
		for _, meets in things do
			if meets(from, from + look * s.weapon.reach) then
				return "hard"
			end
		end
		return "air"
	end
	Sfx.at(HandSounds.clang, hit.Position, 0.6, 90)
	Effects.impact(hit, look, 0.5, false)
	return "hard"
end

local function ask(heavy: boolean)
	pressedAt = nil
	local _, gun = GunController.current()
	if swing == nil and not (gun and gun.reload) then
		Net.event("MeleeSwing"):FireServer(heavy)
	end
end

local function step(dt: number)
	local now, camera = os.clock(), workspace.CurrentCamera
	if pressedAt then
		if now - pressedAt >= HOLD then
			ask(true)
		elseif not Input.held("melee") then
			ask(false)
		end
	end
	local s = swing
	if camera == nil then
		return
	elseif s == nil then
		arms:rest(camera, dt)
		return
	end
	local progress = (now - s.startedAt) / s.attack.time
	if progress >= Weapons.IMPACT and s.landedAt == nil then
		s.landedAt, s.on = now, land(s)
	end
	local landedAt = s.landedAt
	local hit = if landedAt then Contact.solve(s.on, s.move, now - landedAt, s.attack.time) else nil
	if hit and hit.over then
		putAway()
		return
	end
	local pose =
		HandPose.swing(s.move, if hit then hit.at else progress, pointsOf(s.weapon), s.weapon.twoHands, hit)
	if hit and pose.head then
		pose.head += hit.head
	end
	s.view:show(pose, arms:step(camera, dt, pose.head))
end

-- A quick swing, as if the key had been tapped.
function Melee.quick()
	ask(false)
end

-- Something a blade stops at although rays go through it.
function Melee.onMeet(meets: (from: Vector3, to: Vector3) -> boolean)
	table.insert(things, meets)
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
			view = ItemView.held(id, NEAR, bigger(weapon)),
			startedAt = now,
			landedAt = nil,
			on = "air",
		}
		arms:start()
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
