--!strict
-- Things that belong to this player's own screen, for every system on it.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local Own = {}

-- What a ray from this player passes through: the own body and the first person
-- picture. There is no body while waiting, dead or out, and a list with a hole
-- in it is an error, so always ask here.
function Own.ignored(more: Instance?): { Instance }
	local list: { Instance } = {}
	local character, camera = Players.LocalPlayer.Character, workspace.CurrentCamera
	if character then
		table.insert(list, character)
	end
	if camera then
		table.insert(list, camera)
	end
	if more then
		table.insert(list, more)
	end
	return list
end

-- Params for a ray that passes through those.
function Own.ray(more: Instance?): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = Own.ignored(more)
	return params
end

-- A new layer of the screen. By itself Roblox would draw pictures inside a box
-- behind it: only Sibling puts them in front. A higher `order` is further up.
function Own.screen(name: string, order: number?): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = order or 0
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

-- Puts away what Roblox itself shows. The player list would open on Tab, which
-- is the inventory here, and tell everyone who is in the raid.
function Own.hideRoblox()
	for _, kind in
		{
			Enum.CoreGuiType.Backpack,
			Enum.CoreGuiType.EmotesMenu,
			Enum.CoreGuiType.Health,
			Enum.CoreGuiType.PlayerList,
		}
	do
		StarterGui:SetCoreGuiEnabled(kind, false)
	end
	-- Its own way to pick buttons takes the walking keys away, and is on the key that
	-- opens the gear on a controller. client/Pointer does that here.
	GuiService.GuiNavigationEnabled = false
	GuiService.AutoSelectGuiEnabled = false
end

return Own
