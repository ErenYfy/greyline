--!strict
-- Keeps item pictures ready for pages that aren't open yet. Roblox only loads a
-- picture once it is drawn, and lets go of what isn't: so each is drawn here all
-- the time, two pixels big in a corner and too clear to be seen.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Own = require("./Own")
local Pictures = require(ReplicatedStorage.Shared.Items.Pictures)

local Warm = {}

Warm.CLEAR = 0.99 -- what is all the way clear isn't drawn, and so not kept
local SIZE = 2 -- pixels

local gui: ScreenGui? = nil
local kept: { [string]: ImageLabel } = {}

function Warm.keep(ids: { string })
	local to = gui or Own.screen("Warm", -20)
	gui = to
	for _, id in ids do
		local picture = Pictures[id]
		if picture and kept[id] == nil then
			local label = Instance.new("ImageLabel")
			label.BackgroundTransparency = 1
			label.ImageTransparency = Warm.CLEAR
			label.Size = UDim2.fromOffset(SIZE, SIZE)
			label.Image = picture
			label.Parent = to
			kept[id] = label
		end
	end
end

-- Whether all of these can be shown at once. What nobody keeps counts as there.
function Warm.ready(ids: { string }): boolean
	for _, id in ids do
		local label = kept[id]
		if label and label.IsLoaded == false then
			return false
		end
	end
	return true
end

function Warm.drop(ids: { string })
	for _, id in ids do
		if kept[id] then
			kept[id]:Destroy()
			kept[id] = nil
		end
	end
end

return Warm
