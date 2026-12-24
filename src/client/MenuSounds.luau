--!strict
-- Small sounds for menus and for handling items. It listens to every button and
-- to what the inventory says changed, so no menu has to think about sound.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local MenuSounds = {}

local GAP = 0.06 -- seconds, so sorting a whole bag isn't a rattle
local last: { [string]: number } = {}

-- Also for menus that want a sound of their own: "confirm", "tab", "raid".
function MenuSounds.play(name: string, volume: number?)
	local takes = Sounds.takes(name)
	local now = os.clock()
	if #takes == 0 or now - (last[name] or 0) < GAP then
		return
	end
	last[name] = now
	local sound = Instance.new("Sound")
	sound.SoundId = takes[math.random(#takes)]
	sound.Volume = volume or 0.5
	sound.PlaybackSpeed = 0.98 + math.random() * 0.04
	sound.PlayOnRemove = true
	sound.Parent = SoundService
	sound:Destroy()
end

local function button(thing: Instance)
	if not thing:IsA("GuiButton") then
		return
	end
	thing.MouseEnter:Connect(function()
		MenuSounds.play("menu/hover")
	end)
	thing.Activated:Connect(function()
		MenuSounds.play("menu/click")
	end)
end

function MenuSounds.start()
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui.DescendantAdded:Connect(button)
	for _, thing in gui:GetDescendants() do
		button(thing)
	end
	InventoryClient.onRefused(function()
		MenuSounds.play("menu/error")
	end)

	local before: WorldSounds.Held? = nil
	local owner: string? = nil
	local open: { [string]: string } = {} -- what is being searched, and its id
	InventoryClient.onChanged(function()
		local person = InventoryClient.person()
		if person then
			local now = WorldSounds.held(person)
			-- Reloading moves magazines too, and has its own sounds.
			if before and owner == person.uid and Input.inMenu() then
				local sound = WorldSounds.change(before, now)
				if sound then
					MenuSounds.play(sound)
				end
			elseif before and owner == person.uid then
				local sound = WorldSounds.gained(before, now)
				if sound then
					MenuSounds.play(sound)
				end
			end
			before, owner = now, person.uid
		end
		local roots = InventoryClient.roots()
		for uid, root in roots do
			if open[uid] == nil and uid ~= owner then
				open[uid] = root.id
				-- Things on the ground and the stash aren't opened.
				if root.id == "@person" then
					MenuSounds.play("loot/search")
				elseif root.id == "@crate" then
					MenuSounds.play("loot/crate_open")
				end
			end
		end
		for uid, id in open do
			if roots[uid] == nil then
				open[uid] = nil
				if id == "@crate" then
					MenuSounds.play("loot/crate_close")
				end
			end
		end
	end)
end

return MenuSounds
