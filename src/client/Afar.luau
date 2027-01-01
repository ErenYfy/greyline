--!strict
-- Draws and plays the war beyond the town (shared/Afar): a soft glow in the mist
-- and the blow seconds later, a flare over the army's line, a helicopter going
-- by. And loose sheet metal where the map has some (Map/Alive).
--
-- The far things go through a group of their own without their bright half, so
-- they can't cover steps, and step back while somebody shoots.
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Alive = require(ReplicatedStorage.Shared.Map.Alive)
local Data = require(ReplicatedStorage.Shared.Afar)
local Ears = require("./Ears")
local Echo = require("./Echo")
local Pictures = require(ReplicatedStorage.Shared.Effects.Pictures)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local Afar = {}

local AWAY = 560 -- studs; in front of the mist's wall (TownSky), behind every house
local VOICE = 180 -- studs to where a sound is put; it is as loud there as here
local INSIDE = 0.35 -- share of the volume in a building
local BOOM = 0.35 -- the older recordings are that much louder
local LATE = 2 -- seconds after which something that was missed isn't begun any more
local RATTLE, CARRIES = 0.8, 150 -- volume and studs

local GLOW = Color3.fromRGB(255, 176, 112)
local BY_DAY, BY_NIGHT = 0.16, 0.5 -- how strong the glow gets
local FLARE = Color3.fromRGB(255, 226, 184)
local LAMP = Color3.fromRGB(255, 206, 150)

local group = Instance.new("SoundGroup")
group.Name = "Afar"

type Light = {
	holder: Part,
	image: ImageLabel,
	from: number,
	step: (light: Light, since: number) -> boolean, -- false once it is over
}
local lights: { Light } = {}
local folder = Instance.new("Folder")
folder.Name = "Afar"

local function clock(): number
	return workspace:GetServerTimeNow() :: number
end

local function eyes(): Vector3
	local camera = workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.zero
end

-- 0 in the black of the night, 1 by day.
local function day(): number
	return math.clamp(Lighting.FogColor.G / 0.6, 0, 1)
end

-- A soft round light in the mist, `wide` by `high` studs at that distance.
local function light(
	wide: number,
	high: number,
	colour: Color3,
	from: number,
	step: (Light, number) -> boolean
)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide, holder.CanQuery, holder.CanTouch, holder.CastShadow = false, false, false, false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.05
	local gui = Instance.new("BillboardGui")
	gui.LightInfluence = 0
	gui.Size = UDim2.fromScale(wide, high)
	gui.Parent = holder
	local image = Instance.new("ImageLabel")
	image.Size = UDim2.fromScale(1, 1)
	image.BackgroundTransparency = 1
	image.Image = Pictures.puff("glow") or ""
	image.ImageColor3 = colour
	image.ImageTransparency = 1
	image.Parent = gui
	holder.Parent = folder
	table.insert(lights, { holder = holder, image = image, from = from, step = step })
end

local function put(l: Light, turn: number, high: number)
	l.holder.Position = eyes() + Data.way(turn, high) * AWAY
end

-- One sound from that way, if it is there yet.
local function voice(takes: { string }, turn: number, roll: number, volume: number): Sound?
	if #takes == 0 then
		return nil
	end
	local spot = Instance.new("Attachment")
	spot.WorldPosition = eyes() + Data.way(turn, 0.15) * VOICE
	spot.Parent = workspace.Terrain
	local sound = Instance.new("Sound")
	sound.SoundId = takes[math.min(#takes, 1 + math.floor(roll * #takes))]
	sound.Volume = volume * (if Echo.place ~= "open" then INSIDE else 1)
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance, sound.RollOffMaxDistance = VOICE * 2, VOICE * 20
	sound.SoundGroup = group
	sound.Parent = spot
	sound:Play()
	Debris:AddItem(spot, 45)
	return sound
end

local function shelling(what: Data.Happening, from: number)
	for _, round in what.rounds do
		task.delay(math.max(0, from + round.at - clock()), function()
			light(300 + 120 * round.roll, 170, GLOW, from + round.at, function(l, since)
				put(l, round.turn, 0.03)
				local strong = Data.glow(since) * (BY_NIGHT + (BY_DAY - BY_NIGHT) * day())
				l.image.ImageTransparency = 1 - strong
				return since < 2
			end)
			task.wait(round.far)
			-- The farther away the battery, the softer.
			local own = Sounds.takes("far/shelling")
			local soft = 1.25 - round.far * 0.06
			if #own > 0 then
				voice(own, round.turn, round.roll, soft)
			else
				voice(Sounds.takes("far/boom"), round.turn, round.roll, soft * BOOM)
			end
		end)
	end
end

local function flare(what: Data.Happening, from: number)
	local long = Data.LASTS.flare
	for _, layer in { { size = 90, clear = 0.55 }, { size = 11, clear = 0 } } do
		light(layer.size, layer.size, FLARE, from, function(l, since)
			local high, bright = Data.flare(since)
			put(l, what.turn + (what.to - what.turn) * since / long, 0.05 + 0.24 * high)
			l.image.ImageTransparency = 1 - bright * (1 - layer.clear) * (1 - 0.5 * day())
			return since < long
		end)
	end
	task.delay(Data.POP + 1.8, voice, Sounds.takes("far/flare"), what.turn, what.roll, 0.9)
end

-- It comes, passes behind the hills and goes: heard more than seen.
local function passes(what: Data.Happening, from: number)
	local long = Data.LASTS[what.kind]
	local loop = if what.kind == "heli" then Sounds.takes("far/heli_loop") else {}
	local sound = voice(
		if #loop > 0 then loop else Sounds.takes(`far/{what.kind}`),
		what.turn,
		what.roll,
		if #loop > 0 then 1 else BOOM
	)
	local full = if sound then sound.Volume else 0
	local function turn(since: number): number
		return what.turn + (what.to - what.turn) * math.clamp(since / long, 0, 1)
	end
	if what.kind == "heli" then
		-- Its lamp, a steady point at night; by day the mist has it.
		light(7, 7, LAMP, from, function(l, since)
			put(l, turn(since), 0.17)
			local seen = math.sin(math.clamp(since / long, 0, 1) * math.pi)
			l.image.ImageTransparency = 1 - 0.55 * seen * (1 - day())
			return since < long
		end)
	end
	if sound then
		sound.Looped = #loop > 0
		task.spawn(function()
			local spot = sound.Parent :: Attachment
			while spot.Parent and clock() - from < long do
				local since = clock() - from
				if sound.Looped then -- the other recordings come and go by themselves
					sound.Volume = full * math.sin(math.clamp(since / long, 0, 1) * math.pi) ^ 1.5
				end
				spot.WorldPosition = eyes() + Data.way(turn(since), 0.15) * VOICE
				task.wait(0.1)
			end
			spot:Destroy()
		end)
	end
end

local function begin(what: Data.Happening, from: number)
	if what.kind == "shelling" then
		shelling(what, from)
	elseif what.kind == "flare" then
		flare(what, from)
	else
		passes(what, from)
	end
end

local function war()
	local last = -1
	while true do
		local slot = math.floor(clock() / Data.SLOT)
		if slot ~= last then
			last = slot
			local what = Data.happening(slot, workspace:GetAttribute("Dark") == true)
			if what then
				local from = slot * Data.SLOT + what.at
				task.delay(math.max(0, from - clock()), function()
					if clock() - from < LATE then
						begin(what, from)
					end
				end)
			end
		end
		task.wait(1)
	end
end

local function wind()
	local last = math.floor(clock() / Data.GUST)
	while true do
		local slot = math.floor(clock() / Data.GUST)
		if slot ~= last then
			last = slot
			local strong = workspace:GetAttribute("Wind")
			local places = Alive.sheets()
			local which, roll = Data.gust(slot, if type(strong) == "number" then strong else 0, #places)
			if which and Ears.calm() > 0.9 then
				local takes = Sounds.either("ambience/sheet", "ambience/creak_metal")
				local take = takes[math.min(#takes, 1 + math.floor(roll * #takes))]
				Sfx.at({ take }, places[which], RATTLE, CARRIES)
			end
		end
		task.wait(1)
	end
end

-- To look at one of them right now, from the command bar in Studio.
function Afar.try(kind: Data.Kind)
	for slot = 1, 1000 do
		local what = Data.happening(slot, true)
		if what and what.kind == kind then
			begin(what, clock())
			return
		end
	end
end

function Afar.start()
	if workspace:GetAttribute("Mist") ~= true then
		return
	end
	group.Parent = Ears.group
	local soft = Instance.new("EqualizerSoundEffect")
	soft.HighGain, soft.MidGain, soft.LowGain = -24, -7, 0
	soft.Parent = group
	folder.Parent = workspace
	task.spawn(war)
	task.spawn(wind)
	RunService.RenderStepped:Connect(function()
		group.Volume = 0.25 + 0.75 * Ears.calm()
		local now = clock()
		for i = #lights, 1, -1 do
			local l = lights[i]
			if not l.step(l, now - l.from) then
				l.holder:Destroy()
				table.remove(lights, i)
			end
		end
	end)
end

return Afar
