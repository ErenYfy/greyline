--!strict
-- Draws the compass strip (Raid/Compass) while the player walks around in a raid.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Input = require("./Input")
local Night = require(ReplicatedStorage.Shared.Raid.Night)
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")
local Rules = require(ReplicatedStorage.Shared.Raid.Compass)
local SheetView = require("./SheetView")

local Compass = {}

local function middleOf(player: Player?): Vector3?
	local character = player and player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root and humanoid and humanoid.Health > 0 then root.Position else nil
end

function Compass.start()
	local gui = Own.screen("Compass")
	local view = SheetView.new(gui)
	local running = false
	local squad: { number } = {}
	Net.event("RaidState").OnClientEvent:Connect(function(state: any)
		running, squad = state.phase == "running", state.squad
	end)
	Net.event("RaidResult").OnClientEvent:Connect(function()
		running = false
	end)
	RunService.RenderStepped:Connect(function()
		local me = middleOf(Players.LocalPlayer)
		local camera = workspace.CurrentCamera
		gui.Enabled = running and me ~= nil and camera ~= nil and not Input.inMenu()
		if not gui.Enabled or me == nil then
			return
		end
		local mates = {}
		for _, id in squad do
			local mate = if id == Players.LocalPlayer.UserId then nil else Players:GetPlayerByUserId(id)
			local there = middleOf(mate)
			if there then
				table.insert(mates, Rules.bearing(there - me))
			end
		end
		view:draw(Rules.solve({
			width = gui.AbsoluteSize.X,
			look = Rules.bearing(camera.CFrame.LookVector),
			squad = mates,
			night = Night.depth(Lighting.ClockTime),
		}))
	end)
end

return Compass
