--!strict
-- The place behind the main menu and the inventory in the lobby (Menu/Set), with
-- your soldier in it. On the player's own screen only.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Builder = require(ReplicatedStorage.Shared.Map.Builder)
local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local Figure = require("./Figure")
local Models = require("./Models")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Speed = require("./Speed")

local MenuPlace = {}

local FLY = 0.55 -- seconds from one view to the next

local root: Folder? = nil
local asked = false
local figure: Figure.Figure? = nil
local before: { [string]: any }? = nil -- the Lighting of the rest of the lobby
local now: Set.Shot = Set.MENU -- where the camera is, on its way to `goal`
local from: Set.Shot, goal: Set.Shot, flown = Set.MENU, Set.MENU, 1

local function value(number: any): any
	return if type(number) == "table" then Color3.fromRGB(number[1], number[2], number[3]) else number
end

local function build(): Folder?
	if root then
		return root
	end
	local sketch = Set.sketch()
	local names = Builder.needs({ sketch })
	if not Models.here(names) then
		if not asked then
			asked = true
			Models.with(names, function() end)
		end
		return nil
	end
	local made = Builder.build("MenuPlace", sketch)
	-- The first lamps of the set are the ones on the soldier.
	local left = Speed.now().shadows
	for _, thing in made:GetDescendants() do
		if thing:IsA("Light") then
			thing.Shadows = left > 0
			left -= 1
		elseif thing:IsA("BasePart") then
			thing.CanCollide, thing.CanQuery = false, false
		end
	end
	Builder.report("MenuPlace")
	root = made
	figure = Figure.new(made)
	return made
end

local function enter()
	if before then
		return
	end
	local old: { [string]: any } = {}
	for name, number in Set.AIR do
		old[name] = (Lighting :: any)[name];
		(Lighting :: any)[name] = value(number)
	end
	before = old
	now, from, flown = goal, goal, 1
end

-- Something else is shown: the light is as it was.
function MenuPlace.hide()
	local old = before
	if old == nil then
		return
	end
	before = nil
	for name, number in old do
		(Lighting :: any)[name] = number
	end
	if root then
		root.Parent = nil
	end
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
	end
end

-- One frame. `shot` says where on the screen the soldier has to be, `turn` how far
-- they are turned on the spot.
function MenuPlace.frame(dt: number, shot: Set.Shot, turn: number?)
	if shot.x ~= goal.x or shot.top ~= goal.top or shot.bottom ~= goal.bottom then
		from, goal, flown = now, shot, 0
	end
	enter()
	flown = math.min(1, flown + dt / FLY)
	local share = Ease.smooth(flown)
	local at: { [string]: number } = {}
	for name, to in goal :: any do
		at[name] = Ease.lerp((from :: any)[name], to, share)
	end
	now = at :: any
	local camera = workspace.CurrentCamera
	if camera then
		local size = camera.ViewportSize
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = now.field
		camera.CFrame = Set.camera(now, size.X / math.max(1, size.Y))
	end
	local place = build()
	if place then
		place.Parent = workspace
	end
	if figure then
		figure:frame(os.clock(), turn)
	end
end

return MenuPlace
