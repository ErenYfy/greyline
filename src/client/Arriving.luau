--!strict
-- Says how far loading is, for the loading screen (src/first). Every step is
-- something that really has to be there; one that takes too long is left behind,
-- because a player who waits for ever is worse than a late picture.
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Models = require("./Models")
local Own = require("./Own")
local Pictures = require(ReplicatedStorage.Shared.Items.Pictures)
local Returning = require("./Returning")

local Arriving = {}

local LOOK = 0.1 -- seconds between looks
local NOTHING = 2 -- seconds until it's sure that no model is needed
local PICTURES = 120 -- most that are loaded before one can start; the others follow
local FLOOR = Vector3.new(0, -12, 0)

-- `done` says how much of it is there, 0 to 1. `upTo` is where the bar is then.
type Step = { words: string, upTo: number, longest: number, done: () -> number }

local function gear(): number
	return if InventoryClient.person() or Returning.asked() then 1 else 0
end

local function models(): () -> number
	local empty = 0
	return function()
		local here, all = Models.tally()
		if all == 0 then
			empty += 1 -- the first ones are asked for in a moment
			return if empty * LOOK > NOTHING then 1 else 0
		end
		return here / all
	end
end

-- What you wear, then what is at the top of the stash.
local function images(): { ImageLabel }
	local seen: { [string]: boolean }, list: { ImageLabel } = {}, {}
	local function add(item: Items.Item)
		local id = Pictures[item.id]
		if id and not seen[id] and #list < PICTURES then
			seen[id] = true
			local image = Instance.new("ImageLabel")
			image.Image = id
			table.insert(list, image)
		end
		for _, part in item.parts or {} do
			add(part)
		end
		for _, grid in item.grids or {} do
			local sorted = table.clone(grid)
			table.sort(sorted, function(a: any, b: any)
				return a.y < b.y
			end)
			for _, placed in sorted do
				add(placed.item)
			end
		end
	end
	for _, root in { InventoryClient.person() or false, InventoryClient.stash() or false } :: { any } do
		if root then
			add(root)
		end
	end
	return list
end

local function pictures(): () -> number
	local all, here = 0, 0
	local asked = false
	return function()
		if not asked then
			asked = true
			local list = images()
			all = #list
			task.spawn(function()
				ContentProvider:PreloadAsync(list, function()
					here += 1
				end)
				here = all
			end)
		end
		return if all > 0 then math.min(1, here / all) else 1
	end
end

-- Solid ground under the feet: with streaming it can come after the player.
local function ground(): number
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root and workspace:Raycast(root.Position, FLOOR, Own.ray()) then 1 else 0
end

-- `waiting` is whether nobody is in the raid yet; then there is no ground. `lit`
-- is for the hideout: whether the menu is there behind this screen.
function Arriving.start(waiting: (() -> boolean)?, lit: (() -> boolean)?)
	local steps: { Step } = {
		{ words = "Getting your gear", upTo = 0.35, longest = 20, done = gear },
		{ words = "Unpacking", upTo = 0.65, longest = 15, done = models() },
		{ words = "Looking through your things", upTo = 0.9, longest = 10, done = pictures() },
	}
	if waiting then
		table.insert(steps, {
			words = "Finding your feet",
			upTo = 1,
			longest = 15,
			done = function()
				return if waiting() then 1 else ground()
			end,
		})
	end
	if lit then
		table.insert(steps, {
			words = "Turning on the lights",
			upTo = 1,
			longest = 8,
			done = function()
				return if lit() then 1 else 0
			end,
		})
	end
	local function say(words: string, share: number)
		ReplicatedFirst:SetAttribute("Step", words)
		ReplicatedFirst:SetAttribute("Share", share)
	end
	task.spawn(function()
		local late = false
		local from = 0.2 -- everything Roblox sends by itself is here
		if not game:IsLoaded() then
			say("Connecting", from / 2)
			game.Loaded:Wait()
		end
		for _, step in steps do
			local since = os.clock()
			local most = 0 -- the bar never goes back
			while true do
				most = math.max(most, step.done())
				say(step.words, from + (step.upTo - from) * most)
				local over = os.clock() - since > step.longest
				if most >= 1 or over then
					late = late or most < 1
					break
				end
				task.wait(LOOK)
			end
			from = step.upTo
		end
		say(if late then "The rest comes while you play" else "Ready", 1)
		ReplicatedFirst:SetAttribute("Ready", true)
	end)
end

return Arriving
