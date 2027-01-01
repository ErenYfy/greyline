--!strict
-- Lamps, fires and the fan of the hideout, as Hideout/Alive says. HideoutPlace
-- hands over what there is each time something was built.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Alive = require(ReplicatedStorage.Shared.Hideout.Alive)
local Flicker = require(ReplicatedStorage.Shared.Effects.Flicker)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local HideoutAlive = {}

-- A fire drawn in Blender; its own paler orange shows as yellow in Studio.
local EMBER = Color3.fromRGB(255, 96, 24)
local COAL = Color3.fromRGB(190, 44, 8) -- and when it is low
-- Lanterns are paler than drawn: Studio turns a white wall quite orange by them.
local PALE, WHITE = 0.35, Color3.new(1, 1, 1)
local UNLIT = Color3.new(0.1, 0.1, 0.1)

type Lamp = { light: Light, at: Vector3, full: number, seed: number, delay: number }
type Glow = {
	part: BasePart,
	material: Enum.Material,
	colour: Color3,
	seed: number,
	delay: number,
	lit: boolean?,
}
type Flame = { part: BasePart, seed: number }
type Fan = { part: BasePart, hub: CFrame, from: CFrame }

local CARRIES, RELAYS = 45, 90 -- studs: a tube that lights up, the generator's relays

local lamps: { Lamp } = {}
local fires: { Lamp } = {}
local glows: { Glow } = {}
local flames: { Flame } = {}
local fans: { Fan } = {}
local rooms: { [Vector3]: number } = {} -- with lamps, and when they light up
local waiting: { [Vector3]: number } = {} -- those still dark
local source: Vector3? = nil -- the generator
local power: boolean? = nil
local since = 0 -- seconds since the power came or went
local still = false -- every lamp is as it stays
local speed, angle = 0, 0
local shut: ((at: Vector3) -> boolean)? = nil -- where a switch has the lamps off

local function seedOf(at: Vector3): number
	return Flicker.seed(at.X, at.Y, at.Z)
end

function HideoutAlive.clear(generator: Vector3)
	source, rooms, waiting = generator, {}, {}
	lamps, fires, glows, flames, fans = {}, {}, {}, {}, {}
	power, still = nil, false
end

-- Somebody comes in: the next frame shows it as it is.
function HideoutAlive.enter()
	power = nil
end

-- `room` is where the room's lamps are, which light up together; `far` how far
-- from the generator that is.
function HideoutAlive.lamp(light: Light, full: number, fire: boolean, room: Vector3, far: number)
	local on = light.Parent
	local own = if on and on:IsA("BasePart") then on.Position else room
	local at = if fire then own else room
	table.insert(
		if fire then fires else lamps,
		{ light = light, at = own, full = full, seed = seedOf(at), delay = Alive.delay(far) }
	)
	light.Brightness = full
	if fire then
		local drawn = (light:GetAttribute("Own") or light.Color) :: Color3
		light:SetAttribute("Own", drawn)
		light.Color = drawn:Lerp(WHITE, PALE)
	else
		rooms[room] = Alive.delay(far)
	end
end

local function sounds()
	for room, delay in waiting do
		if since >= delay then
			waiting[room] = nil
			Sfx.at(Sounds.takes("power/lamp"), room + Vector3.new(0, 8, 0), 0.35, CARRIES)
		end
	end
end

-- Everything else that shines or moves.
function HideoutAlive.part(part: BasePart, room: Vector3, far: number)
	if part.Name == "spin" and part:IsA("MeshPart") then
		local hub = CFrame.new((part:GetAttribute("Hub") :: Vector3?) or Vector3.zero)
		table.insert(fans, { part = part, hub = part.CFrame * hub, from = hub:Inverse() })
	elseif part.Material ~= Enum.Material.Neon then
		return
	elseif part.Name == "flame" and part:IsA("MeshPart") then
		part.Color = EMBER
		table.insert(flames, { part = part, seed = seedOf(part.Position) })
	elseif string.sub(part.Name, 1, 5) ~= "flame" then -- those are daylight
		table.insert(glows, {
			part = part,
			material = part.Material,
			colour = part.Color,
			seed = seedOf(room),
			delay = Alive.delay(far),
		})
	end
end

local function light(on: boolean)
	local switched = shut
	for _, lamp in lamps do
		local off = switched and switched(lamp.at)
		local share = if off then 0 else Alive.lamp(since, lamp.delay, lamp.seed, on)
		lamp.light.Enabled = share > 0
		lamp.light.Brightness = lamp.full * share
	end
	for _, glow in glows do
		local off = switched and switched(glow.part.Position)
		local lit = not off and Alive.lamp(since, glow.delay, glow.seed, on) > 0.3
		if glow.lit ~= lit then
			glow.lit = lit
			glow.part.Material = if lit then glow.material else Enum.Material.SmoothPlastic
			glow.part.Color = if lit then glow.colour else glow.colour:Lerp(UNLIT, 0.75)
		end
	end
	still = Alive.settled(since, on)
end

-- Lamps at these places are off, whatever the generator does. Fires burn on.
function HideoutAlive.shut(where: ((at: Vector3) -> boolean)?)
	shut = where
	if power ~= nil then
		light(power)
	end
end

-- One frame. Whoever just came sees it as it is, nobody wants to wait for lamps.
function HideoutAlive.frame(dt: number, now: number, on: boolean)
	if power == nil then
		since, speed = math.huge, if on then Alive.turn(0, math.huge, true) else 0
		still, waiting = false, {}
	elseif power ~= on then
		since, still = 0, false
		waiting = if on then table.clone(rooms) else {}
		if source then
			Sfx.at(Sounds.takes("power/relays"), source + Vector3.new(0, 4, 0), 0.5, RELAYS)
		end
	else
		since += dt
	end
	power = on
	if not still then
		light(on)
		sounds()
	end
	for _, fire in fires do
		fire.light.Brightness = fire.full * Alive.fire(now, fire.seed)
	end
	for _, flame in flames do
		flame.part.Color = EMBER:Lerp(COAL, math.clamp((1.1 - Alive.fire(now, flame.seed)) * 3, 0, 1))
	end
	speed = Alive.turn(speed, dt, on)
	if speed > 0.02 then
		angle = (angle + speed * dt) % (2 * math.pi)
		for _, fan in fans do
			fan.part.CFrame = fan.hub * CFrame.Angles(0, 0, angle) * fan.from
		end
	end
end

return HideoutAlive
