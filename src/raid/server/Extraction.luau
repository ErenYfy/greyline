--!strict
-- Extract zones and the raid timer. Standing in an open extract for
-- EXTRACT_SECONDS ends the raid for that player with everything they carry.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Greybox = require(script.Parent.Greybox)
local RaidPlayers = require(script.Parent.RaidPlayers)

local EXTRACT_SECONDS = 8
local TICK = 0.25

export type ExtractInfo = { name: string, open: boolean, rule: string, position: Vector3 }

local Extraction = {}

local extracts: { ExtractInfo } = {}
local radii: { [string]: number } = {}
local endsAt = 0

function Extraction.info()
	return { endsAt = endsAt, extracts = extracts, extractSeconds = EXTRACT_SECONDS }
end

-- Phase 1: "always" extracts are open and "random" ones roll at raid start.
-- Key, payment and radio extracts open in Phase 7.
local function isOpen(rule: string, rng: Random): boolean
	if rule == "always" then
		return true
	elseif rule == "random" then
		return rng:NextNumber() < 0.5
	end
	return false
end

function Extraction.start(
	spots: { Greybox.ExtractSpot },
	rng: Random,
	onExtract: (Player, string) -> (),
	onTimeUp: (Player) -> ()
)
	for _, spot in spots do
		table.insert(
			extracts,
			{ name = spot.name, open = isOpen(spot.rule, rng), rule = spot.rule, position = spot.position }
		)
		radii[spot.name] = spot.radius
	end
	endsAt = Workspace:GetServerTimeNow() + Config.Raid.DurationSeconds
	ReplicatedStorage:SetAttribute("RaidEndsAt", endsAt)

	task.spawn(function()
		local timeUp = false
		while true do
			task.wait(TICK)
			if not timeUp and Workspace:GetServerTimeNow() >= endsAt then
				timeUp = true
				for player, state in RaidPlayers.all() do
					if not state.finished then
						onTimeUp(player)
					end
				end
			end
			for player, state in RaidPlayers.all() do
				if not state.alive or state.finished or player.Parent ~= Players then
					continue
				end
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root == nil then
					continue
				end
				local inside: string? = nil
				for _, e in extracts do
					if e.open then
						local flat =
							Vector3.new(root.Position.X - e.position.X, 0, root.Position.Z - e.position.Z)
						if flat.Magnitude <= radii[e.name] then
							inside = e.name
							break
						end
					end
				end
				if inside == nil then
					if state.extractName ~= nil then
						state.extractName = nil
						state.extractTime = 0
						Net.fireClient("ExtractProgress", player, nil, nil)
					end
				else
					if state.extractName ~= inside then
						state.extractName = inside
						state.extractTime = 0
					end
					state.extractTime += TICK
					Net.fireClient(
						"ExtractProgress",
						player,
						inside,
						math.min(1, state.extractTime / EXTRACT_SECONDS)
					)
					if state.extractTime >= EXTRACT_SECONDS then
						onExtract(player, inside)
					end
				end
			end
		end
	end)
end

return Extraction
