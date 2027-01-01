--!strict
-- Turns recipes into particles. Each recipe has a few spots that are moved to
-- where it is needed next, so shooting creates nothing.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Pictures = require(ReplicatedStorage.Shared.Effects.Pictures)
local Recipes = require(ReplicatedStorage.Shared.Effects.Recipes)
local Rules = require(ReplicatedStorage.Shared.Speed)
local Speed = require("../Speed")

export type Spot = {
	at: Attachment,
	emitters: { ParticleEmitter },
	recipe: Recipes.Recipe,
	lamp: PointLight?,
	scale: number,
	tint: Color3?,
	used: number,
}

local Pool = {}

local MOST = 14 -- spots of one recipe
local FRESH = 0.05 -- seconds before a spot may move: its particles aren't out yet
local BIGGEST = 10 -- studs, the most Roblox allows

local rings: { [string]: { Spot } } = {}
local turns: { [string]: number } = {}
local lit: { [PointLight]: { till: number, fades: number } } = {} -- until when each is at its brightest
local FADES = 0.055 -- seconds to a third; with rapid fire it never goes quite out

local GRIDS = {
	[2] = Enum.ParticleFlipbookLayout.Grid2x2,
	[4] = Enum.ParticleFlipbookLayout.Grid4x4,
}

local function shade(s: Recipes.Shade): Color3
	return Color3.fromRGB(s[1], s[2], s[3])
end

local function sizes(curve: Recipes.Curve, scale: number): NumberSequence
	local points = {}
	for i, key in curve do
		points[i] = NumberSequenceKeypoint.new(key[1], math.min(BIGGEST, key[2] * scale))
	end
	return NumberSequence.new(points)
end

function Pool.colours(puff: Recipes.Puff, tint: Color3?): ColorSequence
	local first, last = shade(puff.colour[1]), shade(puff.colour[#puff.colour])
	local share = puff.tint
	if tint == nil or share == nil then
		return ColorSequence.new(first, last)
	end
	return ColorSequence.new(first:Lerp(tint, share), last:Lerp(tint, share))
end

-- One particle emitter for one line of a recipe. It emits nothing by itself.
function Pool.emitter(puff: Recipes.Puff, scale: number, tint: Color3?): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Name = puff.picture
	emitter.EmissionDirection = Enum.NormalId.Front
	local picture = Pictures.puffs[puff.picture]
	local id, own = Pictures.puff(puff.picture)
	emitter.Texture = id or ""
	if own and picture.grid then
		emitter.FlipbookLayout = GRIDS[picture.grid]
		if picture.how == "play" then
			emitter.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		else
			emitter.FlipbookMode = Enum.ParticleFlipbookMode.Loop
			emitter.FlipbookFramerate = NumberRange.new(if picture.how == "loop" then 18 else 0)
			emitter.FlipbookStartRandom = true
		end
	end
	emitter.Lifetime = NumberRange.new(puff.life[1], puff.life[2])
	emitter.Speed = NumberRange.new(puff.speed[1] * scale ^ 0.5, puff.speed[2] * scale ^ 0.5)
	emitter.SpreadAngle = Vector2.new(puff.spread, puff.spread)
	emitter.Size = sizes(puff.size, scale)
	local clear = {}
	for i, key in puff.clear do
		clear[i] = NumberSequenceKeypoint.new(key[1], key[2])
	end
	emitter.Transparency = NumberSequence.new(clear)
	emitter.Color = Pool.colours(puff, tint)
	local light = puff.light or 0
	emitter.LightEmission = light
	emitter.LightInfluence = 1 - light
	emitter.Brightness = puff.bright or 1
	emitter.Drag = puff.drag or 0
	emitter.Acceleration = Vector3.new(0, puff.rise or 0, 0)
	if not puff.upright and puff.along == nil then
		emitter.Rotation = NumberRange.new(0, 360)
	end
	if puff.spin then
		emitter.RotSpeed = NumberRange.new(puff.spin[1], puff.spin[2])
	end
	if puff.along == "flight" then
		emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	elseif puff.along == "ground" then
		emitter.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	end
	emitter.LockedToPart = puff.stays == true
	emitter.WindAffectsDrag = puff.wind == true
	return emitter
end

-- A spot of one's own, for something that moves along or burns for long.
function Pool.spot(name: string, parent: Instance): Spot
	local recipe = assert(Recipes[name], `no effect {name}`)
	local at = Instance.new("Attachment")
	at.Name = name
	local emitters = {}
	for i, puff in recipe.puffs do
		emitters[i] = Pool.emitter(puff, 1, nil)
		emitters[i].Parent = at
	end
	local lamp: PointLight? = nil
	if recipe.lamp then
		local light = Instance.new("PointLight")
		light.Enabled = false
		light.Color = shade(recipe.lamp.colour)
		light.Parent = at
		lamp = light
	end
	at.Parent = parent
	return { at = at, emitters = emitters, recipe = recipe, lamp = lamp, scale = 1, tint = nil, used = -1 }
end

-- Other sizes and colours for the particles that come from now on.
function Pool.dress(spot: Spot, scale: number, tint: Color3?)
	if spot.scale == scale and spot.tint == tint then
		return
	end
	for i, puff in spot.recipe.puffs do
		local emitter = spot.emitters[i]
		if spot.scale ~= scale then
			emitter.Size = sizes(puff.size, scale)
			emitter.Speed = NumberRange.new(puff.speed[1] * scale ^ 0.5, puff.speed[2] * scale ^ 0.5)
		end
		if spot.tint ~= tint and puff.tint then
			emitter.Color = Pool.colours(puff, tint)
		end
	end
	spot.scale, spot.tint = scale, tint
end

local function burst(spot: Spot)
	for i, puff in spot.recipe.puffs do
		if spot.emitters[i].Texture ~= "" then
			spot.emitters[i]:Emit(Rules.count(puff.count, Speed.now().puffs, puff.vital))
		end
	end
end

-- One burst from a spot. `lamp` is how strong its light is, if it has one.
function Pool.fire(spot: Spot, scale: number, tint: Color3?, lamp: number?)
	Pool.dress(spot, scale, tint)
	spot.used = os.clock()
	Pool.light(spot, lamp or 1)
	local from = spot.recipe.lamp
	if from and from.ahead and (lamp or 1) > 0 then
		RunService.Heartbeat:Once(function()
			burst(spot)
		end)
	else
		burst(spot)
	end
end

-- Only the light of a spot, for a moment.
function Pool.light(spot: Spot, strong: number)
	local light, from = spot.lamp, spot.recipe.lamp
	if light and from then
		local night = workspace:GetAttribute("Dark") == true
		light.Range = math.min(60, (night and from.reach or from.range) * strong ^ 0.5)
		local bright = from.bright * strong
		if night and from.dark then
			bright *= from.dark
		end
		light.Brightness = if light.Enabled then math.max(light.Brightness, bright) else bright
		light.Shadows = Speed.now().shadows > 0
		light.Enabled = strong > 0
		lit[light] = { till = os.clock() + from.seconds, fades = night and from.fades or FADES }
	end
end

local function next(name: string): Spot
	local ring = rings[name]
	if ring == nil then
		ring = {}
		rings[name], turns[name] = ring, 0
	end
	local turn = turns[name] % math.max(1, #ring) + 1
	local spot = ring[turn]
	if spot == nil or (os.clock() - spot.used < FRESH and #ring < MOST) then
		spot = Pool.spot(name, workspace.Terrain)
		turn = #ring + 1
		ring[turn] = spot
	end
	turns[name] = turn
	return spot
end

-- Far enough away that nobody sees it.
function Pool.lost(position: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera == nil or (camera.CFrame.Position - position).Magnitude > Speed.now().hits
end

-- Plays an effect once. It flies towards the front of `at`.
function Pool.play(name: string, at: CFrame, scale: number?, tint: Color3?, lamp: number?)
	local spot = next(name)
	spot.at.WorldCFrame = at
	Pool.fire(spot, scale or 1, tint, lamp)
end

-- Fetches every picture once, or the first hole of its kind shows up seconds
-- after the shot. Roblox only does that for things that wear the pictures.
local function fetch()
	local wearing = {}
	for _, id in Pictures.all() do
		local decal = Instance.new("Decal")
		decal.Texture = id
		table.insert(wearing, decal)
	end
	ContentProvider:PreloadAsync(wearing)
	for _, decal in wearing do
		decal:Destroy()
	end
end

function Pool.start()
	task.spawn(fetch)
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for light, burning in lit do
			-- Never from bright to black at once: that flickers, and flickering hurts some people.
			if now > burning.till then
				light.Brightness *= math.exp(-dt / burning.fades)
				if now > burning.till + burning.fades * 5 then
					light.Enabled = false
					lit[light] = nil
				end
			end
		end
	end)
end

return Pool
