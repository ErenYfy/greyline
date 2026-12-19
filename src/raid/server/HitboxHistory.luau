--!strict
-- Lag compensation. Every 1/20 s the server records where each living
-- player's R15 hitbox parts are, keeping the last second. A player's shot is
-- then tested against where targets were `rewind` seconds ago (their ping,
-- capped at 0.25 s), which is roughly what the shooter saw on their screen.
--
-- Double hits: Combat removes every player character from its world raycast
-- and tests players ONLY through these boxes; the raycast handles the world
-- and NPCs. So a round can never hit the same player twice (live + rewound).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Projectile = require(ReplicatedStorage.Shared.Projectile) :: any
local Vec = require(script.Parent.Vec)

export type Box = { name: string, cframe: CFrame, size: Vector3 }
type Sample = { time: number, boxes: { Box } }
type Track = { character: Model, samples: { Sample } }

export type PlayerHit = { player: Player, hitbox: string, t: number, position: Vector3 }

local SAMPLE_INTERVAL = 1 / 20
local KEEP_SECONDS = 1
local MAX_REWIND = 0.25
local BROAD_RADIUS = 7 -- studs from the lower torso that any hitbox can reach (prone)

local R15_PARTS: { string } = {
	"Head",
	"UpperTorso",
	"LowerTorso",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}

local HitboxHistory = {}

local tracks: { [Player]: Track } = {}
-- Bumped whenever the set of player characters changes (Combat rebuilds its raycast filter).
local charactersVersion = 0
local started = false

local function living(player: Player): Model?
	local character = player.Character
	if character == nil or character.Parent == nil then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	return character
end

local function capture(character: Model): { Box }
	local boxes: { Box } = {}
	for _, name in R15_PARTS do
		local part = character:FindFirstChild(name)
		if part ~= nil and part:IsA("BasePart") then
			local p = part :: BasePart
			table.insert(boxes, { name = name, cframe = p.CFrame, size = p.Size })
		end
	end
	return boxes
end

local function sampleAll(now: number)
	for _, player in Players:GetPlayers() do
		local character = living(player)
		if character == nil then
			tracks[player] = nil
			continue
		end
		local track = tracks[player]
		if track == nil or track.character ~= character then
			track = { character = character, samples = {} }
			tracks[player] = track
		end
		local samples = track.samples
		table.insert(samples, { time = now, boxes = capture(character) })
		while #samples > 0 and now - samples[1].time > KEEP_SECONDS + SAMPLE_INTERVAL do
			table.remove(samples, 1)
		end
	end
end

local function lerpBoxes(a: { Box }, b: { Box }, alpha: number): { Box }
	local out: { Box } = {}
	for i, boxA in a do
		local boxB = b[i]
		if boxB ~= nil and boxB.name == boxA.name then
			table.insert(out, {
				name = boxA.name,
				cframe = boxA.cframe:Lerp(boxB.cframe, alpha),
				size = boxA.size:Lerp(boxB.size, alpha),
			})
		else
			table.insert(out, boxA)
		end
	end
	return out
end

-- How far back to test hits for a shot by `shooter` (0 for AI).
function HitboxHistory.rewindFor(shooter: Player?): number
	if shooter == nil then
		return 0
	end
	return math.clamp(shooter:GetNetworkPing(), 0, MAX_REWIND)
end

-- The player's hitboxes at `time` (os.clock()). At or after the newest sample
-- this is where they are right now; before the oldest it is the oldest sample.
function HitboxHistory.at(player: Player, time: number): { Box }?
	local character = living(player)
	if character == nil then
		return nil
	end
	local track = tracks[player]
	if track == nil or track.character ~= character or #track.samples == 0 then
		return capture(character)
	end
	local samples = track.samples
	local newest = samples[#samples]
	if time >= newest.time then
		return capture(character)
	end
	if time <= samples[1].time then
		return samples[1].boxes
	end
	for i = #samples - 1, 1, -1 do
		local a = samples[i]
		if a.time <= time then
			local b = samples[i + 1]
			local span = b.time - a.time
			local alpha = if span > 0 then (time - a.time) / span else 1
			return lerpBoxes(a.boxes, b.boxes, alpha)
		end
	end
	return samples[1].boxes
end

-- Fraction [0, 1] along a -> b where the segment enters the box, or nil.
-- Kept behind one helper so the call into Projectile can be adjusted in one place.
local function segmentBox(a: Vector3, b: Vector3, box: Box): number?
	local t = Projectile.segmentHitsBox(Vec.to(a), Vec.to(b), Vec.box(box.cframe), Vec.to(box.size / 2))
	if type(t) ~= "number" then
		return nil
	end
	return t
end

local function closestDistance(a: Vector3, b: Vector3, p: Vector3): number
	local ab = b - a
	local lengthSq = ab:Dot(ab)
	local t = if lengthSq > 0 then math.clamp((p - a):Dot(ab) / lengthSq, 0, 1) else 0
	return (a + ab * t - p).Magnitude
end

-- The first player hitbox the segment a -> b passes through, with targets
-- rewound to `time`. `ignore` is the shooter.
function HitboxHistory.segmentHit(a: Vector3, b: Vector3, time: number, ignore: Player?): PlayerHit?
	local best: PlayerHit? = nil
	for _, player in Players:GetPlayers() do
		if player == ignore then
			continue
		end
		local boxes = HitboxHistory.at(player, time)
		if boxes == nil or #boxes == 0 then
			continue
		end
		local centre = boxes[1].cframe.Position
		for _, box in boxes do
			if box.name == "LowerTorso" then
				centre = box.cframe.Position
				break
			end
		end
		if closestDistance(a, b, centre) > BROAD_RADIUS then
			continue
		end
		for _, box in boxes do
			local t = segmentBox(a, b, box)
			if t ~= nil and (best == nil or t < best.t) then
				best = { player = player, hitbox = box.name, t = t, position = a:Lerp(b, t) }
			end
		end
	end
	return best
end

-- Every player character in the workspace (alive or not), for raycast filters.
function HitboxHistory.characters(): { Instance }
	local list: { Instance } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character ~= nil then
			table.insert(list, character)
		end
	end
	return list
end

-- Changes whenever a character is added or removed.
function HitboxHistory.version(): number
	return charactersVersion
end

function HitboxHistory.start()
	if started then
		return
	end
	started = true
	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			charactersVersion += 1
		end)
		player.CharacterRemoving:Connect(function()
			charactersVersion += 1
			tracks[player] = nil
		end)
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		charactersVersion += 1
		tracks[player] = nil
	end)
	local accumulated = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulated += dt
		if accumulated < SAMPLE_INTERVAL then
			return
		end
		accumulated = 0
		sampleAll(os.clock())
	end)
end

return HitboxHistory
