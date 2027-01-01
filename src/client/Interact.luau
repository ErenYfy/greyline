--!strict
-- Finds what the player is looking at or standing next to, has one line for it
-- (RaidHud shows it), and takes or searches it on the interact key.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Containers = require("./Containers")
local Dim = require("./Dim")
local FreeHand = require("./FreeHand")
local GunController = require("./GunController")
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Sight = require(ReplicatedStorage.Shared.Sight)

local Interact = {}

local REACH = 7 -- a little less than the server allows
local CONE = math.cos(math.rad(24))
local EVERY = 0.08 -- seconds between two looks around
local NEAR_FEET = 3.5 -- this close, looking at it isn't needed
local PATIENCE = 2 -- seconds the answer about a loose item may take

-- Something else to do here, like a door. Things to take come first.
export type Offer = { text: string, use: () -> () }

local offers: { () -> Offer? } = {}
local first: { () -> Offer? } = {}
local offered: Offer? = nil
local leading: Offer? = nil -- comes before everything else here
local current: BasePart? = nil
local opening: BasePart? = nil -- furniture the hand is pulling open
local wanted: { [string]: () -> () } = {} -- loose items asked for, and how to stop waiting
local searchListeners: { (part: BasePart) -> () } = {}

-- Every searchable thing in reach, nearest first.
function Interact.nearby(): { BasePart }
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil then
		return {}
	end
	local found: { BasePart } = {}
	for _, part in CollectionService:GetTagged("Loot") do
		if
			part:IsA("BasePart")
			and not part:GetAttribute("Falls")
			and (part.Position - root.Position).Magnitude <= REACH
			and Sight.reaches(root.Position, part.Position)
		then
			table.insert(found, part)
		end
	end
	table.sort(found, function(a: BasePart, b: BasePart): boolean
		return (a.Position - root.Position).Magnitude < (b.Position - root.Position).Magnitude
	end)
	return found
end

local function words(part: BasePart): string
	local id = part:GetAttribute("Item")
	local def = if type(id) == "string" then Items.get(id) else nil
	if def then
		return `[F]  Take {def.name}`
	end
	local shut = Containers.shut(part)
	if shut then
		return `[F]  {shut}`
	end
	if Containers.is(part) then
		return "[F]  Look inside" -- it stands open
	end
	return if id == "@person" then "[F]  Search body" else "[F]  Search"
end

-- Whether the interact key is for something to take or search right now.
function Interact.busy(): boolean
	return current ~= nil or offered ~= nil or leading ~= nil
end

-- What the interact key would do, such as "[F]  Open".
function Interact.text(): string?
	if opening then
		return nil -- the hand is at it
	elseif leading then
		return leading.text
	end
	return if current then words(current) else offered and offered.text
end

-- Asked all the time while there is nothing to take.
function Interact.onOffer(offer: () -> Offer?)
	table.insert(offers, offer)
end

-- Asked all the time, and before what lies there to take or search.
function Interact.onFirst(offer: () -> Offer?)
	table.insert(first, offer)
end

-- Called when the player wants to open a container or a body: this one.
function Interact.onSearch(listener: (part: BasePart) -> ())
	table.insert(searchListeners, listener)
end

-- The hand goes in again for the next thing on this body.
function Interact.rummage(uid: string)
	if FreeHand.kind() then
		return
	end
	for _, part in Interact.nearby() do
		if part:GetAttribute("Root") == uid and part:GetAttribute("Item") == "@person" then
			FreeHand.reach("search", function()
				return part.Position
			end)
			return
		end
	end
end

-- The hands are done with what they searched, and take the gun again.
function Interact.stop()
	GunController.stow("search", false)
	FreeHand.bend(nil)
	Containers.look(nil)
end

local function aimed(): BasePart?
	local camera = workspace.CurrentCamera
	local best: BasePart?, bestDot = nil, CONE
	for _, part in Interact.nearby() do
		local away = part.Position - camera.CFrame.Position
		local dot = away.Unit:Dot(camera.CFrame.LookVector)
		if dot > bestDot then
			best, bestDot = part, dot
		elseif best == nil and away.Magnitude < NEAR_FEET + 3 and dot > 0.5 then
			best = part
		end
	end
	return best
end

-- Something one looks into or through: open furniture, or somebody on the ground.
local function opensUp(part: BasePart): boolean
	return if Containers.is(part)
		then Containers.shut(part) == nil
		else part:GetAttribute("Item") == "@person"
end

local function look()
	current = if Input.inMenu() then nil else aimed()
	if current and not Dim.shows(current) then
		current = nil
	end
	offered, leading = nil, nil
	if Input.shut() then
		current = nil -- nothing can be seen yet (Curtain)
		GunController.aside(false)
		return
	end
	for _, offer in first do
		leading = leading or (if opening or Input.inMenu() then nil else offer())
	end
	for _, offer in offers do
		offered = offered or (if current or leading or Input.inMenu() then nil else offer())
	end
	GunController.aside(current ~= nil and opensUp(current))
end

local function use()
	if leading then
		leading.use()
		return
	end
	local part = current
	local uid = part and part:GetAttribute("Root")
	if part == nil and offered then
		offered.use()
		return
	end
	if part == nil or type(uid) ~= "string" then
		return
	end
	local id = part:GetAttribute("Item")
	if type(id) == "string" and Items.get(id) then
		-- One loose item: ask what's there, then take it. Pressed again while the
		-- answer is on its way, it is still one thing they want.
		if wanted[uid] then
			return
		end
		local connection: RBXScriptConnection
		local function done()
			connection:Disconnect()
			wanted[uid] = nil
		end
		wanted[uid] = done
		connection = Net.event("InventoryRoot").OnClientEvent:Connect(function(got: string, root: Items.Item?)
			if got ~= uid then
				return
			end
			done()
			local placed = root and root.grids and root.grids[1][1]
			if placed then
				FreeHand.reach("take", part.Position, id)
				InventoryClient.ask("pick", uid, placed.item.uid)
				InventoryClient.leave(uid)
			end
		end)
		task.delay(PATIENCE, function()
			if wanted[uid] == done then
				done()
				InventoryClient.leave(uid) -- too late to reach for it
			end
		end)
		InventoryClient.ask("look", uid)
		return
	end
	if opening then
		return
	end
	-- Both hands and the eyes are in there: the gun hangs down until they're done.
	GunController.stow("search", true)
	FreeHand.bend(part.Position, Containers.into(part))
	Containers.look(part)
	local wait = Containers.open(part)
	if wait == nil then
		FreeHand.reach("search", part.Position)
		for _, listener in searchListeners do
			listener(part)
		end
	else
		-- The server opens it for everyone; the screen waits until they see in.
		opening = part
		InventoryClient.ask("look", uid)
		task.delay(wait, function()
			opening = nil
			look()
			local there = part.Parent and table.find(Interact.nearby(), part) and not Input.inMenu()
			if there and not leading then
				for _, listener in searchListeners do
					listener(part)
				end
			else
				-- They left, or what they came for lies in there and the rest can wait.
				InventoryClient.leave(uid)
				Interact.stop()
			end
		end)
	end
end

function Interact.start()
	InventoryClient.onRefused(function(name)
		if name == "look" then
			for _, done in table.clone(wanted) do
				done()
			end
		end
	end)
	Input.onPressed("interact", function()
		look() -- what they look at now, not a moment ago
		use()
	end)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited >= EVERY then
			waited = 0
			look()
		end
	end)
end

return Interact
