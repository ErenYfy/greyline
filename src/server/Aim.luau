--!strict
-- Looks for help with aiming. Nothing here stops a shot: people do make lucky
-- ones. What no hand does again and again goes to Guard.
--
-- * Hits on someone while looking somewhere else. The server knows the look from
--   the body's facing and Pitch; both arrive late, so it looks a moment longer.
-- * Bursts where the gun doesn't move at all.
-- * Nearly nothing but heads from afar.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Guard = require("./Guard")
local GunServer = require("./GunServer")
local Zones = require(ReplicatedStorage.Shared.Health.Zones)

local Aim = {}

local OFF = 35 -- degrees; swaying, leaning and hip fire stay far below
local LATE = { 0, 0.1, 0.2, 0.35 } -- seconds after the shot at which the look may fit
local FLIGHT = 4 -- seconds a shot is remembered for its hit
local SAME = 8 -- degrees a bullet turns on its way at most
local TOGETHER = 0.15 -- seconds within which pellets of one shot land
local CLOSE = 15 -- studs; nearer than this a small step changes every angle
local BURST = 0.25 -- seconds between shots of one burst
local STEADY = math.rad(0.02) -- about the width of a finger from 100 studs
local SHOTS = 10 -- in a row that steady
local FAR = 200 -- studs from where on heads are counted
local HITS = 20 -- the last ones that count
local HEADS = 17 -- of them

type Shot = { at: number, direction: Vector3, off: number, told: boolean }
type Shooter = {
	shots: { Shot },
	first: Vector3?, -- of the steady run
	run: number,
	last: number,
	hitAt: number,
	far: { boolean },
}

local shooters: { [Player]: Shooter } = {}

local function look(character: Model): Vector3?
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return nil
	end
	local pitch = character:GetAttribute("Pitch")
	local up = math.rad(if type(pitch) == "number" then pitch else 0)
	local flat = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if flat.Magnitude < 0.01 then
		return nil
	end
	return flat.Unit * math.cos(up) + Vector3.new(0, math.sin(up), 0)
end

local function angle(a: Vector3, b: Vector3): number
	return math.deg(math.acos(math.clamp(a:Dot(b), -1, 1)))
end

-- A shot as the client asked for it.
local function fired(player: Player, direction: Vector3)
	local now = os.clock()
	local shooter: Shooter = shooters[player]
		or { shots = {}, first = nil :: Vector3?, run = 0, last = 0, hitAt = 0, far = {} }
	shooters[player] = shooter
	if shooter.first and now - shooter.last < BURST and (shooter.first - direction).Magnitude <= STEADY then
		shooter.run += 1
		if shooter.run == SHOTS then
			Guard.note(player, "steady", `{SHOTS} shots`)
			shooter.first = nil
		end
	else
		shooter.first, shooter.run = direction, 1
	end
	shooter.last = now

	local shot: Shot = { at = now, direction = direction, off = 180, told = false }
	while shooter.shots[1] and now - shooter.shots[1].at > FLIGHT do
		table.remove(shooter.shots, 1)
	end
	table.insert(shooter.shots, shot)
	for _, late in LATE do
		task.delay(late, function()
			local seen = player.Character and look(player.Character)
			-- Without a body there is nothing to compare with.
			shot.off = math.min(shot.off, if seen then angle(seen, direction) else 0)
		end)
	end
end

local function hit(player: Player, part: BasePart, direction: Vector3, pellets: number)
	local shooter, model = shooters[player], part:FindFirstAncestorOfClass("Model")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if shooter == nil or model == nil or model:FindFirstChildOfClass("Humanoid") == nil then
		return
	elseif root == nil or not root:IsA("BasePart") then
		return
	end
	local distance = (part.Position - root.Position).Magnitude
	local now = os.clock()
	if pellets > 1 and now - shooter.hitAt < TOGETHER then
		return
	end
	local shot: Shot? = nil
	for _, one in shooter.shots do
		if not one.told and angle(one.direction, direction) < SAME then
			shot = one
			break
		end
	end
	if shot == nil then
		return
	end
	shooter.hitAt = now
	shot.told = true
	if distance > CLOSE then
		task.delay(LATE[#LATE] + 0.1, function()
			if shot.off > OFF then
				Guard.note(player, "aim", `{math.round(shot.off)} degrees, {math.round(distance)} studs`)
			end
		end)
	end
	if distance > FAR then
		table.insert(shooter.far, Zones.of(part.Name) == "head")
		if #shooter.far >= HITS then
			local heads = 0
			for _, was in shooter.far do
				heads += if was then 1 else 0
			end
			if heads >= HEADS then
				Guard.note(player, "heads", `{heads} of {HITS}`)
				shooter.far = {}
			else
				table.remove(shooter.far, 1)
			end
		end
	end
end

function Aim.start()
	GunServer.onAsk(fired)
	GunServer.onHit(function(result)
		if result.shooter and result.result.Instance:IsA("BasePart") then
			local round = result.ammo.ammo
			hit(result.shooter, result.result.Instance, result.direction, round and round.pellets or 1)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		shooters[player] = nil
	end)
end

return Aim
