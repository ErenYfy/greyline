--!strict
-- Keeps item pictures ready for pages that aren't open yet. Roblox only loads a
-- picture once it is drawn, and lets go of what isn't: so each is drawn here all
-- the time, two pixels big in a corner and too clear to be seen.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunPicture = require("./GunPicture")
local Own = require("./Own")
local Pictures = require(ReplicatedStorage.Shared.Items.Pictures)

local Warm = {}

Warm.CLEAR = 0.99 -- what is all the way clear isn't drawn, and so not kept
local SIZE = 2 -- pixels
local GUN = Vector2.new(24, 8)

local gui: ScreenGui? = nil
local guns: { [string]: GunPicture.Shot } = {}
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

-- The same for guns whose picture is made from their parts.
function Warm.guns(texts: { string })
	local to = gui or Own.screen("Warm", -20)
	gui = to
	for _, text in texts do
		if guns[text] == nil then
			local shot = GunPicture.take(text, GUN.X, GUN.Y)
			guns[text] = shot
			local function show()
				GunPicture.fit(shot, GUN.X, GUN.Y)
			end
			shot.told = show
			shot.frame.ImageTransparency = Warm.CLEAR
			shot.frame.Parent = to
			if shot.ready then
				show()
			end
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
