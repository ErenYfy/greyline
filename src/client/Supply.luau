--!strict
-- Shows the supply crate: the plane that brings it, the way down under the
-- chute, and the crate on the ground, closed or opened (server/Supply).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ItemView = require("./ItemView")
local Rules = require(ReplicatedStorage.Shared.Raid.Supply)
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local Supply = {}

local PLANE = 3000 -- studs, so the whole map hears it
local LANDING = Senses.carries(Senses.LOUDNESS.supply) -- in the small town too: everybody may want it
local FOLDS = 6 -- seconds the chute stays after landing
local ON_TOP = CFrame.new(0, Rules.SIZE.Y, 0)

local function show(box: BasePart)
	local land, turn, began = box:GetAttribute("Land"), box:GetAttribute("Turn"), box:GetAttribute("Began")
	if typeof(land) ~= "Vector3" or type(turn) ~= "number" or type(began) ~= "number" then
		return
	end
	local function since(): number
		return workspace:GetServerTimeNow() - began
	end
	local crate = ItemView.world("supply_crate")
	local chute: ItemView.ItemView? = nil
	if since() < Rules.FALL then
		chute = ItemView.world("supply_chute")
		Sfx.at(Sounds.takes("raid/supply_plane"), land + Vector3.new(0, Rules.HIGH, 0), 1, PLANE)
	end
	local moving: RBXScriptConnection? = nil
	local function step()
		local now = since()
		local at = Rules.at(land, turn, now)
		crate:place(at)
		local above = chute
		if above then
			-- Once down, it sinks onto the crate and is gone.
			local folded = math.clamp((now - Rules.FALL) / FOLDS, 0, 1)
			above:place(at * ON_TOP * CFrame.Angles(folded * 1.4, 0, 0))
			if folded >= 1 then
				above:destroy()
				chute = nil
			end
		elseif moving then
			moving:Disconnect()
			moving = nil
		end
	end
	if chute then
		moving = RunService.RenderStepped:Connect(step)
		task.delay(Rules.FALL - since(), function()
			if box.Parent then
				Sfx.at(Sounds.takes("raid/supply_land"), land, 1, LANDING)
			end
		end)
	end
	step()
	local function opened()
		if box:GetAttribute("Open") then
			crate:destroy()
			crate = ItemView.world("supply_crate_open")
			crate:place(Rules.at(land, turn, Rules.FALL))
		end
	end
	box:GetAttributeChangedSignal("Open"):Once(opened)
	opened()
	box.Destroying:Once(function()
		if moving then
			moving:Disconnect()
		end
		crate:destroy()
		if chute then
			chute:destroy()
		end
	end)
end

function Supply.start()
	local function added(box: Instance)
		if box:IsA("BasePart") then
			show(box)
		end
	end
	CollectionService:GetInstanceAddedSignal("SupplyCrate"):Connect(added)
	for _, box in CollectionService:GetTagged("SupplyCrate") do
		task.spawn(added, box)
	end
end

return Supply
