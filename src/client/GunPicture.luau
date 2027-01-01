--!strict
-- The picture of a gun with what is really on it, for every gun that isn't as
-- its still picture shows it (Shared/Inventory/Shown). The real models are put
-- in front of a camera that sees them like the still ones: flat from the side,
-- muzzle to the right. The engine only draws such a picture again when something
-- in it changes, so a stash full of guns costs next to nothing once it is there.
-- It also forgets one when its page was closed, and then doesn't draw it again by
-- itself: the slot stays empty (seen in Studio). So when its page comes back it is
-- moved a hair, and once in a while after that; one of them in each frame.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")

local Dark = require(ReplicatedStorage.Shared.Inventory.Dark)
local Models = require("./Models")
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)
local Shown = require(ReplicatedStorage.Shared.Inventory.Shown)
local Written = require(ReplicatedStorage.Shared.Gunsmith.Written)

local GunPicture = {}

GunPicture.CLEAR = 0.99 -- what is all the way clear isn't drawn
local FIELD = 4 -- degrees: from so far away that nothing gets smaller with distance
local EDGE = 1.03 -- how much more than the gun is seen, like the still pictures
local FULL = 230 -- pixels high; smaller ones are made from the light models
local SPARE = 24 -- pictures nobody shows now, kept for when they come back
local BUILDS = 2 -- new ones in one frame
local HAIR = 0.002 -- studs, away from the camera
local AGAIN = 2 -- seconds
local SETTLE = 1 -- seconds a new one is only drawn as good as clear: its surfaces come later, in Studio after
-- up to 0.7, and a cell was empty when its still picture went after 0.3
local GONE = 1 -- seconds after which one that was put away counts as new
local FRAME = 0.008 -- seconds, less than one frame takes

export type Shot = {
	text: string, -- the gun, as Gunsmith/Written has it
	light: boolean, -- made from the light models
	frame: ViewportFrame,
	camera: Camera,
	middle: Vector3,
	size: Vector3, -- of the gun: length, height, width
	ready: boolean,
	dead: boolean,
	told: (() -> ())?, -- runs once it is there
	at: CFrame?, -- of the camera, once it is fitted
	nudged: boolean,
	seen: boolean, -- when it was last looked at
	drawnAt: number,
	since: number?, -- when it was shown first, since it was last put away for long
	gaveAt: number,
}

local shown: { Shot } = {}
local turn = 0 -- whose turn it is of them
local waking: RBXScriptConnection? = nil
local free: { Shot } = {} -- the one put away last is at the end
local line: { Shot } = {} -- their models are here, they wait to be built
local settling: { Shot } = {}
local whole: { [string]: boolean } = {} -- the guns whose surfaces were fetched once
local counted, built = 0, 0
local connection: RBXScriptConnection? = nil

local CORNERS: { Vector3 } = {}
for i = 0, 7 do
	table.insert(CORNERS, Vector3.new(i % 2 - 0.5, i // 2 % 2 - 0.5, i // 4 - 0.5))
end

local function build(shot: Shot): boolean
	local gun = Written.read(shot.text)
	local empty = Shown.empty(gun)
	local model = Instance.new("Model")
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	local count = 0
	for _, piece in Pieces.of(Models.find, gun.id, gun, shot.light) do
		if empty and piece.name == "Magazine" then
			continue
		end
		local part = piece.part:Clone()
		part.Anchored = true
		part.CFrame = piece.rest
		part.Parent = model
		count += 1
		for _, corner in CORNERS do
			local at = piece.rest * (corner * part.Size)
			low, high = low:Min(at), high:Max(at)
		end
	end
	if count == 0 then
		model:Destroy()
		return false
	end
	shot.middle, shot.size = (low + high) / 2, high - low
	model.Parent = shot.frame
	return true
end

-- It is built at once but only shown with its surfaces: until then its still
-- picture stands there, and not an empty cell.
local function finish(shot: Shot)
	if not build(shot) then
		return
	end
	local function there()
		shot.ready = true
		if shot.told and not shot.dead then
			shot.told()
		end
	end
	local key = `{shot.text}{shot.light}`
	if whole[key] then
		there()
		return
	end
	task.spawn(function()
		ContentProvider:PreloadAsync(shot.frame:GetChildren())
		whole[key] = true
		there()
	end)
end

-- Whether one more may be built in this frame.
local function mayBuild(): boolean
	local now = os.clock()
	if now - counted > FRAME then
		counted, built = now, 0
	end
	built += 1
	return built <= BUILDS
end

local function step()
	while #line > 0 and (line[1].dead or mayBuild()) do
		local shot = table.remove(line, 1) :: Shot
		if not shot.dead then
			finish(shot)
		end
	end
	if #line == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

local function make(text: string, light: boolean): Shot
	local frame = Instance.new("ViewportFrame")
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	-- Bright, as black guns on a dark cell can hardly be seen.
	-- More than 1 is fine: it only makes the surfaces brighter than they are.
	local more = Dark[Written.read(text).id] or 1
	frame.Ambient = Color3.new(0.77 * more, 0.79 * more, 0.82 * more)
	frame.LightColor = Color3.new(1 * more, 0.98 * more, 0.95 * more)
	-- From above and in front, a little from the left of the picture.
	frame.LightDirection = Vector3.new(-0.75, -0.8, -0.35)
	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD
	camera.Parent = frame
	frame.CurrentCamera = camera
	local shot: Shot = {
		text = text,
		light = light,
		frame = frame,
		camera = camera,
		middle = Vector3.zero,
		size = Vector3.one,
		ready = false,
		dead = false,
		told = nil,
		at = nil,
		nudged = false,
		seen = false,
		drawnAt = 0,
		since = nil,
		gaveAt = 0,
	}
	local function here()
		if shot.dead then
			return
		elseif #line == 0 and mayBuild() then
			finish(shot)
			return
		end
		table.insert(line, shot)
		if connection == nil then
			connection = RunService.Heartbeat:Connect(step)
		end
	end
	local gun = Written.read(text)
	if light then
		Models.light(gun.id, gun, here)
	else
		Models.with(Pieces.needs(gun.id, gun), here)
	end
	return shot
end

local function wake()
	for i = #settling, 1, -1 do
		local shot = settling[i]
		if os.clock() - (shot.since or 0) >= SETTLE then
			table.remove(settling, i)
			if shot.told then
				shot.told()
			end
		end
	end
	turn = if turn >= #shown then 1 else turn + 1
	local shot = shown[turn]
	local at = shot and shot.at
	if at == nil then
		return
	end
	local screen = shot.frame:FindFirstAncestorOfClass("ScreenGui")
	local before = shot.seen
	shot.seen = screen ~= nil and screen.Enabled
	if shot.seen and (not before or os.clock() - shot.drawnAt > AGAIN) then
		shot.drawnAt = os.clock()
		shot.nudged = not shot.nudged
		shot.camera.CFrame = if shot.nudged then at * CFrame.new(0, 0, HAIR) else at
	end
end

local function show(shot: Shot): Shot
	table.insert(shown, shot)
	if waking == nil then
		waking = RunService.Heartbeat:Connect(wake)
	end
	return shot
end

local function isLight(w: number, h: number, turned: boolean?): boolean
	return (if turned then w else h) < FULL
end

-- Whether this picture is the right one for that gun at that size.
function GunPicture.suits(shot: Shot, text: string, w: number, h: number, turned: boolean?): boolean
	return shot.text == text and shot.light == isLight(w, h, turned)
end

-- The picture of this gun, at this many pixels. There is nothing on it until it
-- is `ready`. Give it back when it isn't shown any more.
function GunPicture.take(text: string, w: number, h: number, turned: boolean?): Shot
	for i = #free, 1, -1 do
		if GunPicture.suits(free[i], text, w, h, turned) then
			local shot = table.remove(free, i) :: Shot
			if os.clock() - shot.gaveAt > GONE then
				shot.since = nil
			end
			return show(shot)
		end
	end
	return show(make(text, isLight(w, h, turned)))
end

-- Whether it can stand there alone. Until then what it stands for stays, and this one
-- is drawn on top with GunPicture.CLEAR: `told` runs again when that is over.
function GunPicture.settled(shot: Shot): boolean
	if not shot.ready then
		return false
	elseif shot.since == nil then
		shot.since = os.clock()
		table.insert(settling, shot)
	end
	return os.clock() - (shot.since :: number) >= SETTLE
end

function GunPicture.give(shot: Shot)
	shot.told = nil
	shot.gaveAt = os.clock()
	shot.frame.Parent = nil
	local at = table.find(shown, shot)
	if at then
		table.remove(shown, at)
	end
	if #shown == 0 and waking then
		waking:Disconnect()
		waking = nil
	end
	table.insert(free, shot)
	if #free > SPARE then
		local oldest = table.remove(free, 1) :: Shot
		oldest.dead = true
		oldest.frame:Destroy()
	end
end

-- Fits the gun into this many pixels. A turned one points up, like a turned
-- picture; it is the camera that leans, because a frame that is turned itself
-- can't be cut off at the end of a list.
function GunPicture.fit(shot: Shot, w: number, h: number, turned: boolean?)
	shot.frame.Size = UDim2.fromOffset(w, h)
	local long, high = shot.size.Z, shot.size.Y
	if turned then
		long, high = high, long
	end
	local slope = math.tan(math.rad(FIELD / 2)) / EDGE
	local far = math.max(high, long * h / math.max(1, w)) / 2 / slope + shot.size.X / 2
	local at = CFrame.new(shot.middle)
		* CFrame.Angles(0, math.pi / 2, 0)
		* CFrame.new(0, 0, far)
		* CFrame.Angles(0, 0, if turned then -math.pi / 2 else 0)
	shot.at, shot.nudged = at, false
	shot.camera.CFrame = at
end

return GunPicture
