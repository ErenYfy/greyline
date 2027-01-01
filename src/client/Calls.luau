--!strict
-- Your squad in the world: a mark over each of them, and what they call. The middle mouse button points at something, twice warns
-- of an enemy, Y asks for help and U calls the others over.
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Calls = require(ReplicatedStorage.Shared.Raid.Calls)
local GunController = require("./GunController")
local HudLayout = require(ReplicatedStorage.Shared.Raid.HudLayout)
local Input = require("./Input")
local MateLayout = require(ReplicatedStorage.Shared.Raid.MateLayout)
local Night = require(ReplicatedStorage.Shared.Raid.Night)
local MenuSounds = require("./MenuSounds")
local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")
local SheetView = require("./SheetView")

local SquadCalls = {}

local TWICE = 0.3 -- seconds between two presses that count as one warning
local OVER = Vector3.new(0, 1.5, 0) -- from the middle of a head to its mark
local LOOT = 6 -- studs from the point to something that can be searched

local player = Players.LocalPlayer
local list: { Calls.Call } = {}
local squad: { number } = {} -- everybody looks alike, so they get a mark
local pressedAt = -10
local pending = 0

local function pointed(): Vector3?
	local camera = workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local look = camera.CFrame.LookVector * (Calls.REACH - 20)
	local result = workspace:Raycast(camera.CFrame.Position, look, Own.ray())
	return result and result.Position
end

local function isLoot(at: Vector3): boolean
	for _, part in CollectionService:GetTagged("Loot") do
		if part:IsA("BasePart") and (part.Position - at).Magnitude < LOOT then
			return true
		end
	end
	return false
end

local function send(kind: Calls.Kind, at: Vector3?)
	Net.event("SquadCall"):FireServer(kind, at)
end

local function point()
	local at = pointed()
	local now = os.clock()
	pending += 1
	if at == nil then
		return
	elseif now - pressedAt < TWICE then
		pressedAt = -10
		send("enemy", at)
		return
	end
	pressedAt = now
	-- Wait whether a second press makes it a warning.
	local this = pending
	task.delay(TWICE, function()
		if pending == this then
			send(if isLoot(at) then "loot" else "look", at)
		end
	end)
end

local function nameOf(id: number): string?
	local who = Players:GetPlayerByUserId(id)
	return if who == player then nil elseif who then Names.of(who) else "Squad"
end

local function draw(view: SheetView.SheetView)
	local camera = workspace.CurrentCamera
	local now = os.clock()
	Calls.pass(list, now)
	local mates: { MateLayout.Mate }, calls = {}, {}
	if camera == nil or Input.inMenu() then
		view:draw({})
		return
	end
	local function seen(at: Vector3): Vector3
		return (camera.CFrame:PointToObjectSpace(at))
	end
	for _, id in squad do
		local mate = Players:GetPlayerByUserId(id)
		local character = if mate and mate ~= player then mate.Character else nil
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local head = character and character:FindFirstChild("Head")
		if mate and humanoid and humanoid.Health > 0 and head and head:IsA("BasePart") then
			table.insert(mates, { name = Names.of(mate), at = seen(head.Position + OVER) })
		end
	end
	for _, call in list do
		table.insert(
			calls,
			{ call = call, name = nameOf(call.who), at = seen(call.position + Vector3.yAxis) }
		)
	end
	view:draw(if #mates + #calls == 0
		then {}
		else MateLayout.solve({
			width = camera.ViewportSize.X,
			height = camera.ViewportSize.Y,
			fov = camera.FieldOfView,
			now = now,
			mates = mates,
			calls = calls,
			aim = GunController.aimShare(),
			dark = 1 - HudLayout.NIGHT * Night.depth(Lighting.ClockTime),
		}))
end

function SquadCalls.start()
	local view = SheetView.new(Own.screen("SquadCalls"))
	Net.event("RaidState").OnClientEvent:Connect(function(state: any)
		squad = state.squad
	end)
	Net.event("RaidResult").OnClientEvent:Connect(function()
		squad = {}
	end)
	Input.onPressed("point", point)
	Input.onPressed("callHelp", function()
		send("help")
	end)
	Input.onPressed("callCome", function()
		send("come")
	end)
	Net.event("SquadCall").OnClientEvent:Connect(function(kind: Calls.Kind, who: number, position: Vector3)
		Calls.add(list, { kind = kind, who = who, position = position, at = os.clock() })
		MenuSounds.play("menu/notice")
	end)
	player.CharacterAdded:Connect(function()
		table.clear(list)
	end)
	RunService.RenderStepped:Connect(function()
		draw(view)
	end)
end

return SquadCalls
