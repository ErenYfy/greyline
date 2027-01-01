--!strict
-- Small sounds for menus and for handling items. It listens to every button, to
-- what the inventory says changed and to levels and quests, so no menu has to
-- think about sound.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Furniture = require(ReplicatedStorage.Shared.Map.Furniture)
local Heard = require(ReplicatedStorage.Shared.Hideout.Heard)
local Hideout = require(ReplicatedStorage.Shared.Hideout)
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Pointer = require("./Pointer")
local Net = require(ReplicatedStorage.Shared.Net)
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Search = require(ReplicatedStorage.Shared.Inventory.Search)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local SheetView = require("./SheetView")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local MenuSounds = {}

-- What hands sound like in each piece of furniture.
local SEARCH: { [string]: string } = {}
for _, kind in Furniture do
	SEARCH[kind.root] = kind.search
end

local RUMMAGE = 0.4 -- seconds: what turns up quicker needs no digging
local GAP = 0.06 -- seconds, so sorting a whole bag isn't a rattle
local loudness = 1 -- how loud the player wants menus
local last: { [string]: number } = {}

function MenuSounds.setVolume(volume: number)
	loudness = volume
end

-- `name` is a file, like "menu/raid". RaidSounds uses this too.
function MenuSounds.play(name: string, volume: number?)
	local takes = Sounds.takes(name)
	local now = os.clock()
	if #takes == 0 or now - (last[name] or 0) < GAP then
		return
	end
	last[name] = now
	local sound = Instance.new("Sound")
	sound.SoundId = takes[math.random(#takes)]
	sound.Volume = (volume or 0.5) * loudness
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

-- Most menus are sheets, whose buttons are only drawn.
local function sheets()
	local on: Sheet.Element? = nil
	local onName = ""
	local mouse = Vector2.zero
	RunService.RenderStepped:Connect(function()
		on = SheetView.hovered()
		local action = on and on.action
		local name = if on and action then `{action.name} {on.text or ""} {on.x} {on.y}` else ""
		local at = Pointer.at()
		-- Not when the page moved under a mouse that rests, or the mouse turns a gun.
		if
			name ~= onName
			and name ~= ""
			and at ~= mouse
			and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
		then
			MenuSounds.play("menu/hover")
		end
		onName, mouse = name, at
	end)
	Pointer.onPressed(function(more, how)
		local action = on and on.action
		if action and not more and how ~= "hold" then
			MenuSounds.play(WorldSounds.click(action.name))
		end
	end)
end

-- Levels, quests and the news lines.
local function progress()
	local before: Quests.Progress? = nil
	local playedAt = -math.huge
	Net.event("ProgressState").OnClientEvent:Connect(function(new: Quests.Progress)
		local sound = before and WorldSounds.progress(before, new)
		before = new
		if sound then
			playedAt = os.clock()
			MenuSounds.play(sound, 0.7)
		end
	end)
	Net.event("ProgressNews").OnClientEvent:Connect(function()
		-- The line usually belongs to what was just heard.
		if os.clock() - playedAt > 0.5 then
			MenuSounds.play("menu/notice")
		end
	end)
end

-- Work in the hideout, once the server did it.
local function hideout()
	local before: Hideout.State? = nil
	Net.event("HideoutState").OnClientEvent:Connect(function(new: Hideout.State)
		local sound = before and Heard.changed(before, new)
		before = new
		if sound then
			MenuSounds.play(sound, 0.6)
		end
	end)
end

-- Hands that move things aside, until the next one turns up.
local function rummage(before: Items.Item?, now: Items.Item)
	local next, last = now.finding, before and before.finding
	if next and next.time > RUMMAGE and (last == nil or last.till ~= next.till) then
		local own = SEARCH[now.id]
		MenuSounds.play(if own and #Sounds.takes(own) > 0 then own else "loot/search", 0.16)
	end
end

function MenuSounds.start()
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui.DescendantAdded:Connect(button)
	for _, thing in gui:GetDescendants() do
		button(thing)
	end
	sheets()
	progress()
	hideout()
	local function refused()
		MenuSounds.play("menu/error")
	end
	InventoryClient.onRefused(refused)
	Net.event("LobbyNo").OnClientEvent:Connect(refused)
	Net.event("TraderNo").OnClientEvent:Connect(refused)

	local before: WorldSounds.Held? = nil
	local owner: string? = nil
	local worn: Items.Item? = nil
	local views: { [string]: Items.Item } = {} -- the same, as it was before
	local open: { [string]: string } = {} -- what is being searched, and its id
	InventoryClient.onChanged(function()
		local person, stash = InventoryClient.person(), InventoryClient.stash()
		if person then
			-- A bag on one's own back that wasn't gone through yet.
			rummage(worn, person)
			worn = person
			local now = if stash then WorldSounds.held(person, stash) else WorldSounds.held(person)
			local whose = if stash then `{person.uid} {stash.uid}` else person.uid
			if before and owner == whose then
				-- Reloading moves magazines too, and has its own sounds.
				local sound = if stash
					then WorldSounds.deal(before, now)
					elseif Input.inMenu() then WorldSounds.change(before, now)
					else WorldSounds.gained(before, now)
				if sound then
					MenuSounds.play(sound)
				end
			end
			before, owner = now, whose
		end
		local roots = InventoryClient.roots()
		for uid, root in roots do
			if open[uid] == nil and (person == nil or uid ~= person.uid) then
				open[uid] = root.id
				-- Things on the ground and the stash aren't opened.
				if root.id == "@person" then
					MenuSounds.play("loot/search")
				elseif root.id == "@crate" then
					MenuSounds.play("loot/crate_open")
				end
			end
		end
		for uid in open do
			local root, view = roots[uid], views[uid]
			if root and root ~= view then
				views[uid] = root
				local new = view and Search.found(view, root)
				if new then
					MenuSounds.play(WorldSounds.item(new.id), 0.45)
				end
				rummage(view, root)
			end
		end
		for uid, id in open do
			if roots[uid] == nil then
				views[uid] = nil
				open[uid] = nil
				if id == "@crate" then
					MenuSounds.play("loot/crate_close")
				end
			end
		end
	end)
end

return MenuSounds
