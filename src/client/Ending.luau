--!strict
-- What is seen while the end of a raid is told (Raid/EndLayout has the words).
-- Dead: your body where it fell, from behind, and the way the shot came. Out:
-- you are back in the tunnel of the menu, and what you found lands on the table
-- in front of you, one thing after the other.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local EndLayout = require(ReplicatedStorage.Shared.Raid.EndLayout)
local Fallen = require(ReplicatedStorage.Shared.View.Fallen)
local Haul = require(ReplicatedStorage.Shared.Raid.Haul)
local InventoryClient = require("./InventoryClient")
local Lying = require("./Lying")
local MenuPlace = require("./MenuPlace")
local MenuSounds = require("./MenuSounds")
local Net = require(ReplicatedStorage.Shared.Net)
local Ride = require("./Ride")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Spread = require(ReplicatedStorage.Shared.View.Spread)
local Story = require(ReplicatedStorage.Shared.Raid.Story)
local Watching = require("./Watching")
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local Ending = {}

local DARK = 1.9 -- seconds after dying until the picture comes back
local OPENS = 1.4 -- seconds it takes
local COMES = 14 -- seconds the camera takes to come closer
local SETTLE = 2.5 -- seconds a body rolls about
local SMALL, MOST = 0.7, 2.2 -- studs a thing should be long at least, and how much bigger it gets for that
local NEAR, STAYS = 8, 5 -- nobody stands closer to the camera, and seconds until that counts
local LAND = 0.3 -- seconds something falls that came late
local DROP = 1.1 -- studs it falls onto the table

type Thing = { model: Model, size: Vector3, at: CFrame?, came: number, lies: boolean }
type Dead = {
	body: Model,
	way: Vector3,
	tale: Story.Tale?,
	since: number,
	turned: Vector3?,
	free: number,
	middle: Vector3,
	eye: CFrame,
	high: number, -- of the eyes above the ground
	side: number,
	push: Vector3,
	room: number,
	landed: boolean,
}
type Lost = { eye: CFrame, top: number, since: number }
type Out = {
	since: number,
	ride: boolean,
	haul: { Haul.Find },
	things: { [number]: Thing },
	laid: boolean,
	heard: number,
}

local dead: Dead? = nil
local out: Out? = nil
local lost: Lost? = nil -- time ran out
local open = 0
local mark: { x: number, y: number, text: string }? = nil
local field: number? = nil -- of the camera before
local grade: ColorCorrectionEffect
local off: { PostEffect } = {} -- what the raid does to the colours, while you're back home
local air: Atmosphere? = nil -- and its haze

-- How much of it is to be seen, 0 to 1.
function Ending.open(): number
	return open
end

-- Whether the bus is seen leaving before you're home.
function Ending.ride(): boolean
	return out ~= nil and out.ride
end

-- Where on the screen the shot came from, and whose it was.
function Ending.mark(): { x: number, y: number, text: string }?
	return mark
end

local function part(body: Model, name: string): BasePart?
	local found = body:FindFirstChild(name)
	return if found and found:IsA("BasePart") then found else nil
end

local function room(body: Model): (from: Vector3, to: Vector3) -> number
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris" -- passes through people
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { body, workspace.CurrentCamera :: Instance }
	return function(from, to)
		local hit = workspace:Raycast(from, to, params)
		return if hit then hit.Distance else to.Magnitude
	end
end

-- The same for something as wide as a picture: a car or a wall that covers half
-- of it is in the way too.
local function broad(free: (from: Vector3, to: Vector3) -> number): (from: Vector3, to: Vector3) -> number
	return function(from, to)
		local right = Fallen.flat(to, Vector3.zAxis):Cross(Vector3.yAxis)
		local least = to.Magnitude
		for _, aside in { Vector3.zero, right * 1.1, right * -1.1, Vector3.new(0, -1.2, 0) } do
			least = math.min(least, free(from, to + aside))
		end
		return least
	end
end

local hidden: { [Model]: boolean } = {}

-- Whoever did it comes to have a look, and would stand in the picture.
local function clearView(eye: Vector3, own: Model)
	for _, touched in workspace:GetPartBoundsInRadius(eye, NEAR) do
		local model = touched:FindFirstAncestorOfClass("Model")
		while model and model:FindFirstChildOfClass("Humanoid") == nil do
			model = model:FindFirstAncestorOfClass("Model")
		end
		if model and model ~= own then
			hidden[model] = true
		end
	end
	for model in hidden do
		for _, thing in model:GetDescendants() do
			if thing:IsA("BasePart") then
				thing.LocalTransparencyModifier = 1
			end
		end
	end
end

-- Your own body was hidden while you looked out of it, and Roblox goes on
-- hiding it, so this has to be said again in every frame. While you fall it stays
-- hidden: the eye would lie in your own sleeve.
local function appear(body: Model, gone: boolean?)
	for _, thing in body:GetDescendants() do
		if thing:IsA("BasePart") then
			thing.LocalTransparencyModifier = if gone then 1 else 0
		end
	end
end

local function stepDead(now: Dead, camera: Camera)
	local passed = os.clock() - now.since
	if passed < DARK then
		appear(now.body, true)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = Fallen.drop(now.eye, passed, now.high, now.side, now.push, now.room)
		local share = Ease.smooth(passed / Fallen.LANDS)
		grade.Saturation, grade.Contrast, grade.Brightness = -0.5 * share, 0.15 * share, -0.06 * share
		grade.Enabled = true
		if passed >= Fallen.LANDS and not now.landed then
			now.landed = true
			MenuSounds.play("gear/fall", 0.7)
		end
		return
	end
	local torso = part(now.body, "UpperTorso")
	if torso and passed < DARK + SETTLE then
		now.middle = torso.Position
	end
	local turned = now.turned
	appear(now.body)
	if turned == nil then
		local way, free = Fallen.choose(now.middle, now.way, broad(room(now.body)))
		turned, now.turned, now.free = way, way, free
	end
	open = Ease.smooth((passed - DARK) / OPENS)
	local size = camera.ViewportSize
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = Fallen.FIELD
	camera.CFrame = Fallen.camera(
		now.middle,
		turned :: Vector3,
		now.free,
		Ease.outCubic((passed - DARK) / COMES),
		size.X / math.max(1, size.Y)
	)
	grade.Saturation, grade.Contrast, grade.Brightness = -0.55, 0.12, -0.04
	grade.Enabled = true
	if passed > DARK + STAYS then
		clearView(camera.CFrame.Position, now.body)
	end
	mark = nil
	local tale = now.tale
	if tale then
		local at, seen = camera:WorldToViewportPoint(tale.at)
		if seen then
			local metres = if tale.metres == 1 then "1 metre" else `{tale.metres} metres`
			mark = { x = at.X, y = at.Y, text = `{tale.name}, {metres}` }
		end
	end
end

local function stepLost(now: Lost, camera: Camera)
	local passed = os.clock() - now.since - EndLayout.LOST
	if passed < 0 then
		return
	end
	open = Ease.smooth(passed / OPENS)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = Fallen.FIELD
	camera.CFrame = Fallen.rise(now.eye, now.top, passed)
	grade.Saturation, grade.Contrast, grade.Brightness = -0.55, 0.05, -0.08
	grade.Enabled = true
end

local function load(now: Out)
	for i = 1, math.min(#now.haul, EndLayout.MOST) do
		local find = now.haul[i]
		Lying.model(find.id, find.look, function(model, size)
			if out ~= now then
				model:Destroy()
				return
			end
			local scale = Spread.grow(size, SMALL, MOST, Set.TABLE.w - 0.9)
			model:ScaleTo(scale)
			now.things[i] = {
				model = model,
				size = size * scale,
				at = nil,
				came = os.clock() - now.since,
				lies = false,
			}
			now.laid = false -- the others make room
		end)
	end
end

-- Places on the table for what is here by now. A model can come later.
local function lay(now: Out, place: CFrame)
	local list: { Thing }, sizes: { Spread.Size } = {}, {}
	for i = 1, math.min(#now.haul, EndLayout.MOST) do
		local thing = now.things[i]
		if thing then
			table.insert(list, thing)
			table.insert(sizes, { w = thing.size.X, d = thing.size.Z })
		end
	end
	local t = Set.TABLE
	for i, spot in Spread.lay(sizes, t.w - 0.8, t.d - 0.3) do
		list[i].at, list[i].lies = nil, false
		if spot then
			-- Nobody lays things down perfectly straight.
			local turn = math.rad((i * 37 % 13) - 6 + (if spot.turned then 90 else 0))
			list[i].at = place
				* CFrame.new(t.x + spot.x, t.y + 0.07, t.z + spot.z)
				* CFrame.Angles(0, turn, 0)
		end
	end
	now.laid = true
end

local function stepOut(now: Out, dt: number, camera: Camera)
	local passed = os.clock() - now.since
	local leave = EndLayout.leave(now.ride)
	if passed < leave then
		MenuPlace.home()
		MenuPlace.ready()
		if now.ride then
			Ride.film(passed, camera)
		end
		return
	end
	Ride.clear()
	local place = MenuPlace.home()
	if #off == 0 then
		for _, effect in Lighting:GetChildren() do
			if effect:IsA("PostEffect") and effect.Enabled and effect ~= grade then
				effect.Enabled = false
				table.insert(off, effect)
			end
		end
	end
	local haze = Lighting:FindFirstChildOfClass("Atmosphere")
	if haze then
		haze.Parent = nil
		air = haze
	end
	MenuPlace.frame(dt, Set.HOME)
	open = if MenuPlace.ready() then Ease.smooth((passed - leave) / OPENS) else 0
	local laid, last = EndLayout.laid(passed, #now.haul, now.ride)
	if laid == 0 then
		return
	end
	if not now.laid then
		lay(now, place)
	end
	local most = math.min(#now.haul, EndLayout.MOST)
	for j = 1, laid do
		local i = most - j + 1 -- the least valuable first
		local thing = now.things[i]
		local share = if j == laid then last else 1
		if thing then
			share = math.min(share, math.clamp((passed - thing.came) / LAND, 0, 1))
		end
		if thing and thing.at and not thing.lies then
			thing.model:PivotTo(thing.at + Vector3.new(0, DROP * (1 - Ease.inQuad(share)), 0))
			thing.model.Parent = workspace
			thing.lies = share >= 1
		end
		if j > now.heard and share >= 0.85 then
			now.heard = j
			MenuSounds.play(WorldSounds.item(now.haul[i].id), 0.55)
		end
	end
end

local function clear()
	local camera = workspace.CurrentCamera
	if (dead or out or lost) and camera then
		camera.CameraType = Enum.CameraType.Custom
	end
	if out then
		Ride.clear()
		for _, thing in out.things do
			thing.model:Destroy()
		end
		MenuPlace.hide()
	end
	if field and camera then
		camera.FieldOfView = field
	end
	for _, effect in off do
		effect.Enabled = true
	end
	off = {}
	if air then
		air.Parent = Lighting
		air = nil
	end
	grade.Enabled = false
	for model in hidden do
		appear(model)
	end
	table.clear(hidden)
	dead, out, lost, open, mark, field = nil, nil, nil, 0, nil, nil
end

-- The menu copies you from here once your body is gone (client/Figure).
local function remember()
	local player = Players.LocalPlayer
	local character = player.Character
	local folder = ReplicatedStorage:FindFirstChild("Mannequins")
	if character == nil then
		return
	end
	if folder == nil then
		folder = Instance.new("Folder");
		(folder :: Folder).Name = "Mannequins"
		(folder :: Folder).Parent = ReplicatedStorage
	end
	local name = tostring(player.UserId)
	local old = (folder :: Instance):FindFirstChild(name)
	if old and not old:GetAttribute("Own") then
		return -- the server has one
	end
	character.Archivable = true
	local copy = character:Clone()
	if old then
		old:Destroy()
	end
	copy.Name = name
	copy:SetAttribute("Own", true)
	copy.Parent = folder
end

function Ending.start()
	grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "Ending"
	grade.Enabled = false
	grade.Parent = Lighting
	Net.event("HealthDied").OnClientEvent
		:Connect(function(_: string, _: string?, _: string?, tale: Story.Tale?)
			local character, camera = Players.LocalPlayer.Character, workspace.CurrentCamera
			local torso = character and part(character, "UpperTorso")
			if character == nil or torso == nil or camera == nil then
				return
			end
			clear()
			field = camera.FieldOfView
			local eye = camera.CFrame
			local facing = eye.LookVector
			local way = Fallen.flat(if tale then tale.at - torso.Position else facing, facing)
			local free = room(character)
			local right = Fallen.flat(eye.RightVector, Vector3.xAxis)
			-- Also further down: one falls onto the bonnet of a car, not into it.
			local function aside(to: Vector3): number
				local least = free(eye.Position, to)
				for _, down in { 1.4, 2.8 } do
					least = math.min(least, free(eye.Position - Vector3.new(0, down, 0), to))
				end
				return least
			end
			local one, other = aside(right * 3), aside(right * -3)
			dead = {
				body = character,
				way = way,
				tale = tale,
				since = os.clock(),
				turned = nil,
				free = 0,
				middle = torso.Position,
				eye = eye,
				high = free(eye.Position, Vector3.new(0, -12, 0)),
				side = if one >= other then 1 else -1,
				push = -way,
				room = math.clamp((math.min(math.max(one, other), aside(way * -3)) - 0.8) / 2, 0, 1),
				landed = false,
			}
		end)
	Net.event("RaidExit").OnClientEvent:Connect(function(exit: any)
		if exit and exit.leaveAt then
			remember()
			MenuPlace.home()
			MenuPlace.ready()
		end
	end)
	Net.event("RaidResult").OnClientEvent:Connect(function(result: any)
		if result.outcome == "died" then
			return
		end
		clear()
		if result.outcome == "missing" then
			local eye = workspace.CurrentCamera
			if eye then
				field = eye.FieldOfView
				local at = eye.CFrame.Position
				local hit = workspace:Raycast(at + Vector3.new(0, 150, 0), Vector3.new(0, -150, 0))
				lost = { eye = eye.CFrame, top = if hit then hit.Position.Y else at.Y, since = os.clock() }
			end
			return
		end
		local camera = workspace.CurrentCamera
		field = if camera then camera.FieldOfView else nil
		local haul: { Haul.Find } = result.haul
		local person = InventoryClient.person()
		if #haul == 0 and person then
			haul = Haul.carried(person) -- they took that along, and it's still theirs
		end
		local now: Out = {
			since = os.clock(),
			ride = Ride.leave(),
			haul = haul,
			things = {},
			laid = false,
			heard = 0,
		}
		out = now
		load(now)
	end)
	Net.event("RaidState").OnClientEvent:Connect(clear)
	RunService:BindToRenderStep("Ending", Enum.RenderPriority.Camera.Value + 6, function(dt)
		local camera = workspace.CurrentCamera
		if camera == nil then
			return
		elseif Watching.name() then
			-- Through somebody else's eyes now.
			open, mark, grade.Enabled = 0, nil, false
			if out or lost then
				clear()
			end
		elseif dead then
			stepDead(dead, camera)
		elseif lost then
			stepLost(lost, camera)
		elseif out then
			stepOut(out, dt, camera)
		end
	end)
end

return Ending
