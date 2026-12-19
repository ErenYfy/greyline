--!strict
-- Third-person weapon handling poses for OTHER players' characters: while the
-- server says someone is reloading (character attributes WeaponAction =
-- "tactical" | "empty" | "rack" | "shell" and WeaponActionSeconds, set by
-- Combat), their arms raise and tip the gun, the support arm goes to the
-- mag (out), down to the rig, back up to insert it, then up to the charging
-- handle on an empty reload, with small kicks on the seat and the rack
-- (WeaponAnim.bodyPose: the same phases as the first-person reload).
--
-- Posed locally through the shoulder Motor6D C0s (the server never touches
-- the shoulders; Movement poses hips, knees and waist), restored afterwards.
-- The weapon is welded to the right hand, so it follows the arm.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local WeaponAnim = require(ReplicatedStorage.Shared.WeaponAnim)

local BodyAnims = {}

type Posed = {
	character: Model,
	kind: string?,
	seconds: number,
	start: number,
	right: Motor6D?,
	left: Motor6D?,
	rightC0: CFrame?,
	leftC0: CFrame?,
	blend: number, -- eases in and out so poses don't pop
}

local posed: { [Player]: Posed } = {}

local function motor(character: Model, partName: string, jointName: string): Motor6D?
	local part = character:FindFirstChild(partName)
	local joint = if part then part:FindFirstChild(jointName) else nil
	return if joint ~= nil and joint:IsA("Motor6D") then joint :: Motor6D else nil
end

local function restore(entry: Posed)
	local r, l = entry.right, entry.left
	if r ~= nil and entry.rightC0 ~= nil then
		r.C0 = entry.rightC0 :: CFrame
	end
	if l ~= nil and entry.leftC0 ~= nil then
		l.C0 = entry.leftC0 :: CFrame
	end
end

local function step(dt: number)
	local now = os.clock()
	local localPlayer = Players.LocalPlayer
	for _, player in Players:GetPlayers() do
		if player == localPlayer then
			continue
		end
		local character = player.Character
		local entry = posed[player]
		if entry ~= nil and entry.character ~= character then
			restore(entry)
			posed[player] = nil
			entry = nil
		end
		if character == nil then
			continue
		end
		local kindValue = character:GetAttribute("WeaponAction")
		local kind = if typeof(kindValue) == "string" then kindValue else nil
		local secondsValue = character:GetAttribute("WeaponActionSeconds")
		local seconds = if typeof(secondsValue) == "number" then secondsValue else 0
		if entry == nil then
			if kind == nil then
				continue
			end
			local right = motor(character, "RightUpperArm", "RightShoulder")
			local left = motor(character, "LeftUpperArm", "LeftShoulder")
			local created: Posed = {
				character = character,
				kind = nil,
				seconds = 0,
				start = now,
				right = right,
				left = left,
				rightC0 = if right then right.C0 else nil,
				leftC0 = if left then left.C0 else nil,
				blend = 0,
			}
			posed[player] = created
			entry = created
		end
		local e = entry :: Posed
		if kind ~= nil and (kind ~= e.kind or seconds ~= e.seconds) then
			e.kind = kind
			e.seconds = seconds
			e.start = now
		end
		e.blend = math.clamp(e.blend + (if kind ~= nil then dt else -dt) / 0.2, 0, 1)
		if e.blend <= 0 and kind == nil then
			restore(e)
			posed[player] = nil
			continue
		end
		local rightDeg, leftDeg, leftIn, rightRoll = WeaponAnim.bodyPose(e.kind, now - e.start, e.seconds)
		local b = WeaponAnim.ease(e.blend)
		-- Shoulder X rotation raises the arm forward; Y swings it across the chest.
		local r, l = e.right, e.left
		if r ~= nil and e.rightC0 ~= nil then
			-- Raised, and twisted so the gun tips over (magwell towards the face).
			r.C0 = (e.rightC0 :: CFrame) * CFrame.Angles(math.rad(rightDeg) * b, 0, math.rad(rightRoll) * b)
		end
		if l ~= nil and e.leftC0 ~= nil then
			l.C0 = (e.leftC0 :: CFrame) * CFrame.Angles(math.rad(leftDeg) * b, math.rad(-leftIn) * b, 0)
		end
	end
	for player, entry in posed do
		if player.Parent == nil then
			restore(entry)
			posed[player] = nil
		end
	end
end

function BodyAnims.start()
	RunService.Heartbeat:Connect(step)
end

return BodyAnims
