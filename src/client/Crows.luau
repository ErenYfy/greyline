--!strict
-- Draws the crows: sitting and looking about, flying up together, coming back.
-- When and where to is the server's (server/Crows), so everybody sees the same.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Alive = require(ReplicatedStorage.Shared.Map.Alive)
local Data = require(ReplicatedStorage.Shared.Crows)
local Ears = require("./Ears")
local Roll = require(ReplicatedStorage.Shared.Afar).roll
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local Crows = {}

local LOUD, QUIET = 1, 0.5 -- volume: flying up, and a caw while they sit
local CAW_HEARD = 90 -- studs
local LATE = 1.5 -- seconds after which the noise isn't made any more
local LOOKS = 90 -- studs at which one sees them turn their heads
local DRAWN = 420 -- studs
local GLANCE, CALM = 4, 23 -- seconds: each looks elsewhere, and a flock may caw
local FADES = 1.5 -- seconds at the end in which the mist takes them

type Bird = {
	at: CFrame,
	roll: number,
	sit: BasePart,
	body: BasePart,
	wings: { { part: BasePart, shoulder: CFrame, side: number } },
	turned: number, -- degrees from where it looks usually
}
type Flock = {
	id: number,
	middle: Vector3,
	birds: { Bird },
	state: "sits" | "flies" | "lands" | "away",
	since: number, -- clock of the server
	way: Vector3,
	slot: number,
}

local flocks: { Flock } = {}
local folder = Instance.new("Folder")
folder.Name = "Birds"

local function clock(): number
	return workspace:GetServerTimeNow() :: number
end

local function copy(part: Instance?): BasePart
	local new = (part :: Instance):Clone() :: BasePart
	new.Anchored = true
	new.CanCollide, new.CanQuery, new.CanTouch = false, false, false
	return new
end

local function bird(model: Instance, at: CFrame, roll: number): Bird
	local wings = {}
	for name, side in { WingL = -1, WingR = 1 } :: { [string]: number } do
		local part = copy(model:FindFirstChild(name))
		part.CastShadow = false
		local shoulder = part:GetAttribute("Shoulder")
		table.insert(wings, {
			part = part,
			shoulder = CFrame.new(if typeof(shoulder) == "Vector3" then shoulder else Vector3.zero),
			side = side,
		})
	end
	local body = copy(model:FindFirstChild("Body"))
	body.CastShadow = false
	return {
		at = at,
		roll = roll,
		sit = copy(model:FindFirstChild("Sit")),
		body = body,
		wings = wings,
		turned = 0,
	}
end

local function show(one: Bird, how: "sits" | "flies" | "no")
	one.sit.Parent = if how == "sits" then folder else nil
	local flying = if how == "flies" then folder else nil
	one.body.Parent = flying
	for _, wing in one.wings do
		wing.part.Parent = flying
	end
end

local function pose(one: Bird, at: CFrame, wings: number, clear: number)
	one.body:PivotTo(at)
	one.body.Transparency = clear
	for _, wing in one.wings do
		wing.part:PivotTo(at * wing.shoulder * CFrame.Angles(0, 0, math.rad(wings) * wing.side))
		wing.part.Transparency = clear
	end
end

local function fly(flock: Flock, one: Bird, since: number, clear: number)
	local moved, ahead, wings = Data.flight(flock.way, one.roll, since)
	if moved == nil then
		show(one, "sits")
		return
	end
	show(one, "flies")
	local from = one.at.Position + moved
	pose(one, CFrame.lookAt(from, from + ahead + Vector3.new(0, 0.25, 0)), wings, clear)
end

local function land(flock: Flock, one: Bird, since: number)
	local moved, ahead, wings = Data.flight(flock.way, one.roll, Data.landing(since))
	if moved == nil then
		show(one, "sits")
		return
	end
	show(one, "flies")
	local from = one.at.Position + moved
	local _, _, beat = Data.flight(flock.way, one.roll, since + 1) -- forwards, or they'd beat backwards
	pose(one, CFrame.lookAt(from, from - ahead), (wings + beat) / 2, 0)
end

local function sit(flock: Flock)
	for _, one in flock.birds do
		one.turned = 0
		one.sit:PivotTo(one.at)
		show(one, "sits")
	end
end

local function hide(flock: Flock)
	for _, one in flock.birds do
		show(one, "no")
	end
end

local function caws(flock: Flock, distance: number)
	local slot = math.floor(clock() / CALM)
	if slot == flock.slot then
		return
	end
	flock.slot = slot
	if Roll(slot, 200 + flock.id) < 0.16 and distance < CAW_HEARD and Ears.calm() > 0.9 then
		Sfx.at(Sounds.either("birds/crow_calm", "ambience/crow"), flock.middle, QUIET, CAW_HEARD)
	end
end

-- Each looks somewhere else now and then, with a quick turn.
local function glances(flock: Flock)
	for i, one in flock.birds do
		local slot = math.floor(clock() / GLANCE + one.roll)
		local turned = (Roll(slot, flock.id * 10 + i) - 0.5) * 90
		if turned ~= one.turned then
			one.turned = turned
			one.sit:PivotTo(one.at * CFrame.Angles(0, math.rad(turned), 0))
		end
	end
end

local function read(flock: Flock, source: Instance, first: boolean)
	local gone, way = source:GetAttribute(`Gone{flock.id}`), source:GetAttribute(`Way{flock.id}`)
	if type(gone) ~= "number" then
		return
	end
	if typeof(way) == "Vector3" then
		flock.way = way
	end
	local now = clock()
	if gone == 0 then
		flock.state, flock.since = if first then "sits" else "lands", now
		if first then
			sit(flock)
		end
		return
	end
	flock.state, flock.since = "flies", math.abs(gone)
	if gone > 0 and now - gone < LATE then
		-- The wings first, then the voices.
		local own = Sounds.takes("birds/crows_up")
		local range = Senses.carries(Senses.LOUDNESS.crows)
		if #own > 0 then
			Sfx.at(own, flock.middle, LOUD, range)
		else
			Sfx.at(Sounds.takes("ambience/wings"), flock.middle, LOUD, range)
			task.delay(0.5, function()
				Sfx.at(Sounds.takes("ambience/crow"), flock.middle + flock.way * 12, LOUD, range)
			end)
		end
	end
end

local function step()
	local camera = workspace.CurrentCamera
	local eyes = if camera then camera.CFrame.Position else Vector3.zero
	local now = clock()
	for _, flock in flocks do
		local since = now - flock.since
		local distance = (flock.middle - eyes).Magnitude
		if flock.state == "sits" then
			caws(flock, distance)
			if distance < LOOKS then
				glances(flock)
			end
		elseif flock.state == "flies" then
			if since > Data.GONE or distance > DRAWN then
				flock.state = "away"
				hide(flock)
				continue
			end
			local clear = math.clamp((since - Data.GONE + FADES) / FADES, 0, 1)
			for _, one in flock.birds do
				fly(flock, one, since, clear)
			end
		elseif flock.state == "lands" then
			if since > Data.COMES or distance > DRAWN then
				flock.state = "sits"
				sit(flock)
				continue
			end
			for _, one in flock.birds do
				land(flock, one, since)
			end
		end
	end
end

function Crows.start()
	task.spawn(function()
		-- The server only makes it where there are crows.
		local source = workspace:WaitForChild("Crows", 60)
		local model = ReplicatedStorage:FindFirstChild("Crow")
		if source == nil or model == nil then
			return
		end
		folder.Parent = workspace
		for id, sitting in Alive.flocks() do
			local birds: { Bird } = {}
			local middle = Vector3.zero
			for i, at in sitting do
				middle += at.Position / #sitting
				table.insert(birds, bird(model, at, Roll(id, 300 + i)))
			end
			local flock: Flock = {
				id = id,
				middle = middle,
				birds = birds,
				state = "away",
				since = 0,
				way = Vector3.xAxis,
				slot = math.floor(clock() / CALM),
			}
			table.insert(flocks, flock)
			read(flock, source, true)
			source:GetAttributeChangedSignal(`Gone{id}`):Connect(function()
				read(flock, source, false)
			end)
		end
		RunService.RenderStepped:Connect(step)
	end)
end

return Crows
