--!strict
-- Boots and gear of everyone nearby, the player too. Each screen works the
-- steps out from how far someone moved, so nothing is sent for them.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Acts = require("./Acts")
local Sfx = require("./Sfx")
local Mover = require("./Mover")
local Own = require("./Own")
local Steps = require("./Steps")
local Ailing = require(ReplicatedStorage.Shared.View.Ailing)
local Climb = require(ReplicatedStorage.Shared.Climb)
local Movement = require(ReplicatedStorage.Shared.Movement)
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Tread = require(ReplicatedStorage.Shared.View.Tread)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local Footsteps = {}

local WALK = Movement.WALK
local NEAR = 230 -- studs, further away nobody's steps can be heard, even with a headset
local UNDER = 4.2 -- studs from the middle of the body to just under the soles
local OWN = 0.5 -- one's own steps are quieter than they'd be to others
local FALLING = 0.15 -- seconds in the air before coming down makes a thump
local JUMPED = 12 -- studs per second upwards
local RUNG = 2.1 -- studs climbed from one rung to the next
local THUD = 0.45 -- seconds a body takes to reach the ground
local APART = 0.4 -- studs each foot lands beside the middle
local STARTS = 0.6 -- of a stride is done when somebody sets off, so the first step comes soon
local HAUL = 0.5 -- volume of getting over a wall as loud as a walk
local RATTLES = 0.3 -- of a full load
local DRAG = 1.3 -- seconds at least from one pull along the ground to the next
local GEAR = Senses.carries(Senses.LOUDNESS.gear) -- studs that cloth and buckles carry
local LADDER = Senses.carries(Senses.LOUDNESS.ladder)
local SKY = 70 -- studs up without a roof is under the open sky
local OVER = 1.5 -- studs above the ears where the feet of somebody upstairs begin
local SHIFTS = 18 -- studs over which somebody who stands still can be heard
local STILL = 0.4 -- volume of that

type Walker = {
	character: Model,
	root: BasePart,
	own: boolean,
	last: Vector3,
	moved: number, -- studs since the last footfall
	air: number, -- seconds off the ground
	fell: number, -- studs per second downwards, the most since then
	climbed: number, -- studs since the last rung
	steps: number,
	shifts: number, -- os.clock() when they next move their weight, standing still
	dragged: number, -- os.clock() of the last pull along the ground
	seen: number?, -- footfalls of the legs on the screen
	rise: Climb.Rise,
}

local walkers: { [Model]: Walker } = {}

local function gear(w: Walker, name: string, volume: number)
	Sfx.at(Sounds.takes(`gear/{name}`), w.root.Position, volume * (if w.own then OWN else 1), GEAR)
end

local function ground(w: Walker): RaycastResult?
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { w.character, workspace.CurrentCamera }
	return workspace:Raycast(w.root.Position, Vector3.new(0, -UNDER, 0), params)
end

-- Rain falls on it.
local function wet(at: Vector3): boolean
	local rain = workspace:GetAttribute("Rain")
	if type(rain) ~= "number" or rain < WorldSounds.WET then
		return false
	end
	return workspace:Raycast(at + Vector3.new(0, 1, 0), Vector3.new(0, SKY, 0), Own.ray()) == nil
end

-- They walk on the ceiling of the room this player is in.
local function above(under: RaycastResult): boolean
	local camera = workspace.CurrentCamera
	if camera == nil or under.Position.Y < camera.CFrame.Position.Y + OVER then
		return false
	end
	local ear = camera.CFrame.Position
	local params = Own.ray()
	local up = workspace:Raycast(ear, Vector3.new(0, under.Position.Y - ear.Y + OVER, 0), params)
	-- A roof over the head, and no open way to their feet, like up some stairs.
	return up ~= nil
		and workspace:Raycast(ear, (under.Position + Vector3.new(0, 0.3, 0)) - ear, params) ~= nil
end

local function onLadder(at: Vector3): boolean
	for _, ladder in CollectionService:GetTagged("Ladder") do
		if ladder:IsA("BasePart") then
			local way = at - ladder.Position
			if math.abs(way.Y) < ladder.Size.Y / 2 + 4 and Vector3.new(way.X, 0, way.Z).Magnitude < 3.2 then
				return true
			end
		end
	end
	return false
end

local function footfall(w: Walker, under: RaycastResult, speed: number, fell: number?)
	local load = w.character:GetAttribute("LoadShare") :: number?
	local floor = WorldSounds.ground(under.Material.Name, under.Instance:GetAttribute("Ground"))
	local volume, reach = WorldSounds.step(speed, w.character:GetAttribute("Crouched") == true, load, floor)
	if fell then
		volume, reach = WorldSounds.landing(fell, load, floor)
	end
	if volume == nil then
		return
	end
	local drags = if fell == nil and w.character:GetAttribute("Prone")
		then Sounds.takes("combat/crawl")
		else {}
	if #drags > 0 then
		-- The whole body over the ground, not the soles.
		if os.clock() - w.dragged > DRAG then
			w.dragged = os.clock()
			Sfx.at(drags, under.Position, volume * (if w.own then OWN else 1), reach)
		end
		return
	end
	w.steps += 1
	-- The foot the view goes over, or the one everybody sees.
	local tread = if w.own then Mover.tread() else nil
	local _, foot = Acts.steps(w.character)
	local right = if tread then Tread.right(tread) else foot
	if right ~= nil then
		w.steps = if right then 0 else 1
	end
	local names = WorldSounds.steps(floor, wet(under.Position), not w.own and above(under))
	local takes, paced, name = Steps.take(names, speed)
	local side = w.root.CFrame.RightVector * (if w.steps % 2 == 0 then APART else -APART)
	local weight = 0.85 + math.random() * 0.3 -- no two steps are as heavy
	-- A bad foot hardly carries any weight, the other one comes down hard.
	weight *= Ailing.step((w.character:GetAttribute("Limp") :: number?) or 0, w.steps % 2 == 0)
	Sfx.at(takes, under.Position + side, volume * weight * (if w.own then OWN else 1), reach, name == "above")
	-- Recorded runs already have the kit moving in them.
	if w.steps % 2 == 0 then
		if not paced and WorldSounds.gait(speed) == "run" then
			gear(w, "run", 0.22)
		elseif (load or 0) > RATTLES and WorldSounds.gait(speed) ~= "run" then
			gear(w, "run", 0.16 * load :: number) -- plates and a full bag at a walk as well
		end
	end
end

local function step(w: Walker, dt: number)
	local now = w.root.Position
	local way = now - w.last
	w.last = now
	local flat = Vector3.new(way.X, 0, way.Z).Magnitude
	local speed = flat / dt
	if speed > 60 then
		return -- put somewhere else, not walked there
	end
	-- Nobody stands quite still. Only the very closest hear it.
	if speed < 1 and not w.own and os.clock() > w.shifts then
		if w.shifts > 0 then
			Sfx.at(Sounds.takes("gear/still"), now, STILL, SHIFTS)
		end
		w.shifts = os.clock() + 3 + 6 * math.random()
	end
	w.moved = if speed < 1 then WorldSounds.stride(WALK) * STARTS else w.moved + flat
	-- Cloth and buckles against the edge they get over, louder the quicker it goes.
	local over = Climb.noise(w.rise, way.Y, flat, dt)
	if over and not onLadder(now) then
		local volume = HAUL * (over / Senses.LOUDNESS.walk) ^ 0.8 * (if w.own then OWN else 1)
		local told = Climb.read(w.character:GetAttribute("Climb"))
		local kind = if told then told.kind else "climb"
		if kind ~= "vault" then
			Sfx.at(Sounds.either("climb/grab", "gear/rustle"), now, volume, Senses.carries(over))
		end
		if kind ~= "climb" then
			Sfx.at(
				Sounds.either(`climb/{kind}`, if kind == "vault" then "gear/rustle" else ""),
				now,
				volume,
				Senses.carries(over)
			)
		end
	end
	-- With the feet everybody can see, or by the distance.
	local tread = if w.own then Mover.tread() else nil -- the camera dips with these
	local seen = if tread then tread.steps else Acts.steps(w.character)
	local due = if seen then w.seen ~= nil and seen ~= w.seen else w.moved >= WorldSounds.stride(speed)
	w.seen = seen
	-- Looking for the ground is only needed for a step or around a jump.
	if not due and w.air == 0 and math.abs(way.Y / dt) < 3 then
		return
	end
	-- A jump is so low that the ground is nearly always in reach; for oneself it is known.
	local under = if tread and not Mover.grounded then nil else ground(w)
	if under == nil and onLadder(now) then
		w.climbed += math.abs(way.Y)
		w.air, w.moved = 0, 0
		if w.climbed > RUNG then
			w.climbed = 0
			Sfx.at(
				Sounds.takes("steps/ladder"),
				now - Vector3.new(0, 2, 0),
				0.35 * (if w.own then OWN else 1),
				LADDER
			)
		end
		return
	elseif under == nil then
		if w.air == 0 and way.Y / dt > JUMPED then
			gear(w, "jump", 0.35)
		end
		w.air += dt
		w.fell = math.max(w.fell, -way.Y / dt)
		w.moved = 0
		return
	end
	if w.air > FALLING then
		gear(w, "land", 0.6)
		footfall(w, under, Movement.SPRINT, w.fell)
		w.moved = 0
	elseif due then
		footfall(w, under, speed)
		w.moved = 0
	end
	w.air, w.fell = 0, 0
end

local function add(character: Model)
	if walkers[character] then
		return
	end
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if root == nil or not root:IsA("BasePart") or character.Parent == nil then
		return
	end
	local w: Walker = {
		character = character,
		root = root,
		own = character == Players.LocalPlayer.Character,
		last = root.Position,
		moved = 0,
		air = 0,
		fell = 0,
		climbed = 0,
		steps = 0,
		shifts = 0,
		dragged = -10,
		rise = Climb.rise(),
	}
	walkers[character] = w
	character:GetAttributeChangedSignal("Crouched"):Connect(function()
		gear(w, "crouch", 0.3)
	end)
	character:GetAttributeChangedSignal("Prone"):Connect(function()
		gear(w, "prone", 0.45)
	end)
	for name, file in { NightVisionDown = "optic", VisorDown = "visor" } :: { [string]: string } do
		character:GetAttributeChangedSignal(name):Connect(function()
			gear(w, `{file}_{if character:GetAttribute(name) then "down" else "up"}`, 0.45)
		end)
	end
	character:GetAttributeChangedSignal("Holding"):Connect(function()
		gear(w, "draw", 0.4)
	end)
	local function gone()
		walkers[character] = nil
	end
	character.Destroying:Once(gone)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Once(function()
			gone()
			task.delay(THUD, function()
				Sfx.at(Sounds.takes("gear/fall"), root.Position, 0.7, 90)
			end)
		end)
	end
	-- Roblox's own running and jumping sounds.
	for _, thing in root:GetChildren() do
		if thing:IsA("Sound") then
			thing.Volume = 0
		end
	end
	root.ChildAdded:Connect(function(thing)
		if thing:IsA("Sound") then
			thing.Volume = 0
		end
	end)
end

function Footsteps.start()
	Sfx.ready(Sounds.under("climb/"))
	local function watch(player: Player)
		player.CharacterAdded:Connect(add)
		if player.Character then
			task.spawn(add, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	-- Enemies are plain models in the world. Listening for everything that comes
	-- into the world would cost a lot while the map streams in.
	local function enemy(thing: Instance)
		if thing:IsA("Model") and thing:GetAttribute("Enemy") then
			task.spawn(add, thing)
		end
	end
	CollectionService:GetInstanceAddedSignal("Soldier"):Connect(enemy)
	for _, thing in CollectionService:GetTagged("Soldier") do
		enemy(thing)
	end
	RunService.Heartbeat:Connect(function(dt)
		local camera = workspace.CurrentCamera
		if camera == nil then
			return
		end
		local ear = camera.CFrame.Position
		for _, w in walkers do
			if (w.root.Position - ear).Magnitude < NEAR then
				step(w, dt)
			else
				w.last, w.moved, w.air = w.root.Position, 0, 0
			end
		end
	end)
end

return Footsteps
