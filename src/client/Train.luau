--!strict
-- Shows the army train (server/Train, Raid/Train): it comes out of the mist,
-- brakes, stands with its engine running and drives off again. Each client moves
-- its own copy of the model the map brings, tagged ArmyTrain. Its pieces:
-- `wheel_*` turn around their own Z, `lamps_front` is what shines ahead when it
-- comes, `lamps_back` when it leaves, `lamp_inside` burns as long as it stands,
-- and `door_*` slide shut by their attribute `Shut` (a Vector3) before it goes.
-- Without a model there are only its sounds.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ears = require("./Ears")
local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local GunController = require("./GunController")
local Rules = require(ReplicatedStorage.Shared.Raid.Train)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local Train = {}

local RADIUS = 1.45 -- studs, of a wheel
local HORN = 1800 -- studs, so the whole town hears it
local NEAR = 420
local FROM = 700 -- studs down the line, where its horn is heard first
local SQUEAL = 7 -- seconds before it stands
local SHUTS = 2.4 -- seconds before it goes that the doors start to close
local SLIDE = 1.8 -- seconds that takes
local SHAKES = 45 -- studs within which the ground shakes
local FULL = 32 -- studs per second at which it is loudest

type Bit = { part: BasePart, at: CFrame, wheel: boolean, shut: Vector3? }
type Show = {
	zone: BasePart,
	stands: number,
	bits: { Bit },
	folder: Folder,
	engine: BasePart, -- its sounds come from here
	rolls: Sound?,
	idles: Sound?,
	done: { [string]: boolean },
	shaken: number,
}

local shows: { [BasePart]: Show } = {}

local function loop(name: string, parent: Instance, range: number): Sound?
	local takes = Sounds.takes(name)
	if #takes == 0 then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.SoundId, sound.Looped, sound.Volume = takes[1], true, 0
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance, sound.RollOffMaxDistance = 25, range
	sound.SoundGroup = Ears.group
	sound.Parent = parent
	sound:Play()
	return sound
end

local function build(zone: BasePart, stands: number): Show
	local folder = Instance.new("Folder")
	folder.Name = "ArmyTrainShown"
	local engine = Instance.new("Part")
	engine.Name, engine.Anchored, engine.Transparency = "Engine", true, 1
	engine.CanCollide, engine.CanQuery, engine.CanTouch = false, false, false
	engine.Size = Vector3.one
	engine.Parent = folder
	local bits: { Bit } = {}
	local model = CollectionService:GetTagged("ArmyTrain")[1]
	if model then
		local solid = model:FindFirstChild("Solid")
		for _, piece in model:GetDescendants() do
			if not piece:IsA("BasePart") or (solid and piece:IsDescendantOf(solid)) then
				continue
			end
			local copy = piece:Clone()
			copy.Anchored = true
			copy.CanCollide, copy.CanQuery, copy.CanTouch = false, false, false
			copy.Parent = folder
			local shut = piece:GetAttribute("Shut")
			table.insert(bits, {
				part = copy,
				at = zone.CFrame:ToObjectSpace(piece.CFrame),
				wheel = string.find(piece.Name, "^wheel") ~= nil,
				shut = if typeof(shut) == "Vector3" then shut else nil,
			})
		end
	end
	folder.Parent = workspace
	return {
		zone = zone,
		stands = stands,
		bits = bits,
		folder = folder,
		engine = engine,
		rolls = loop("train/rolls", engine, 900),
		idles = loop("train/idle", engine, 260),
		done = {},
		shaken = 0,
	}
end

local function lamps(show: Show, name: string, on: boolean)
	for _, bit in show.bits do
		if string.find(bit.part.Name, name, 1, true) == 1 then
			bit.part.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
			for _, light in bit.part:GetChildren() do
				if light:IsA("Light") then
					light.Enabled = on
				end
			end
		end
	end
end

local function place(show: Show, away: number, shut: number)
	local parts: { BasePart }, places: { CFrame } = {}, {}
	local at = show.zone.CFrame * CFrame.new(-away, 0, 0)
	for _, bit in show.bits do
		local to = bit.at
		if bit.wheel then
			to *= CFrame.Angles(0, 0, away / RADIUS)
		elseif bit.shut then
			to = CFrame.new(bit.shut * shut) * to
		end
		table.insert(parts, bit.part)
		table.insert(places, at * to)
	end
	workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	show.engine.CFrame = at * CFrame.new(-show.zone.Size.X / 2 - Rules.ENGINE / 2, 0, 0)
end

-- Everything that happens once, when its time has come. What was missed because
-- somebody came into the raid later stays silent.
local function at(show: Show, name: string, time: number, now: number, run: () -> ())
	if now >= time and not show.done[name] then
		show.done[name] = true
		if now < time + 3 then
			run()
		end
	end
end

local function step(show: Show, dt: number)
	local now = workspace:GetServerTimeNow()
	local told = show.zone:GetAttribute("Leaves")
	-- Until it is known when it goes, it stands there for ever.
	local leaves = if type(told) == "number" then told else math.huge
	local away, speed = Rules.away({ stands = show.stands, leaves = leaves }, now)
	local stop, way = show.zone.Position, show.zone.CFrame.RightVector

	at(show, "far", show.stands - Rules.CALLS + 1, now, function()
		Sfx.at(Sounds.takes("train/horn_far"), stop - way * FROM, 0.9, HORN, true, 300)
	end)
	at(show, "comes", show.stands - Rules.ROLLS + 1, now, function()
		Sfx.at(Sounds.takes("train/horn"), stop - way * 250, 1, HORN, nil, 60)
		lamps(show, "lamps_front", true)
	end)
	at(show, "brakes", show.stands - SQUEAL, now, function()
		Sfx.at(Sounds.takes("train/brakes"), stop, 1, NEAR, nil, 30)
	end)
	if now >= show.stands and now <= leaves then
		at(show, "stands", show.stands, now, function() end)
		if not show.done.lit then
			show.done.lit = true
			lamps(show, "lamp_inside", true)
			lamps(show, "lamps_front", false)
		end
	end
	at(show, "whistle", leaves - Rules.WHISTLE, now, function()
		Sfx.at(Sounds.takes("train/horn"), show.engine.Position, 1, HORN, nil, 60)
	end)
	at(show, "doors", leaves - SHUTS, now, function()
		Sfx.at(Sounds.takes("train/doors"), stop, 0.8, 160)
	end)
	at(show, "leaves", leaves + Rules.PULLS, now, function()
		Sfx.at(Sounds.takes("train/leaves"), show.engine.Position, 1, NEAR, nil, 30)
		lamps(show, "lamps_back", true)
	end)

	show.folder.Parent = if away then workspace else nil
	if away then
		place(show, away, Ease.ramp(now, leaves - SHUTS, leaves - SHUTS + SLIDE))
	end
	if show.rolls then
		show.rolls.Volume = math.min(1, speed / FULL)
		show.rolls.PlaybackSpeed = 0.75 + 0.25 * math.min(1, speed / FULL)
	end
	if show.idles then
		show.idles.Volume = if away then 0.5 else 0
	end
	-- The ground shakes under whoever stands beside it.
	local camera = workspace.CurrentCamera
	show.shaken += dt
	if away and speed > 3 and camera and show.shaken > 0.22 then
		show.shaken = 0
		local near = 1 - (camera.CFrame.Position - (stop - way * away)).Magnitude / SHAKES
		if near > 0 then
			GunController.jolt(0.12 * near * speed / FULL)
		end
	end
end

function Train.start()
	local function follow(zone: Instance)
		if not zone:IsA("BasePart") or zone:GetAttribute("Id") ~= "army_train" then
			return
		end
		local function changed()
			local stands, old = zone:GetAttribute("Comes"), shows[zone]
			if old and old.stands ~= stands then
				old.folder:Destroy()
				shows[zone] = nil
			end
			if type(stands) == "number" and shows[zone] == nil then
				Sfx.ready(Sounds.under("train/"))
				shows[zone] = build(zone, stands)
			end
		end
		zone:GetAttributeChangedSignal("Comes"):Connect(changed)
		changed()
	end
	CollectionService:GetInstanceAddedSignal("Extract"):Connect(follow)
	for _, zone in CollectionService:GetTagged("Extract") do
		follow(zone)
	end
	RunService.RenderStepped:Connect(function(dt)
		for _, show in shows do
			step(show, dt)
		end
	end)
end

return Train
