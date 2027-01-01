--!strict
-- From the last second of the waiting (RaidHud) the view is black behind the name
-- of the place, until what stands around you, your arms and your gun have their pictures. One
-- who saw a black road and a grey sleeve first would never forget it.
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Input = require("./Input")
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")

local Curtain = {}

local NEAR = 45 -- studs around you that have to be there
local FAR = 110 -- what stands up to here has a moment more to come
local PATIENT = 5 -- seconds from the start for that
local LEAST = 0.3 -- seconds until the eyes stand where they belong
local GUN = 1.5 -- seconds the arms and the gun have to be made in; who has none waits as long
local SETTLE = 0.8 -- seconds between here and drawn
local SEEN = 0.3 -- the same when all of it came during the countdown (client/Outlook shows it)
local MOST = 10 -- who waits longer gets it as it is
local BUSY = 25 -- the same while Workspace says `Loading`
local FADE = 0.8
local AT_ONCE = 24 -- things asked for together
local BODY = 20 -- and without a body: then something went wrong, and the page says so

local player = Players.LocalPlayer
local shutting: (() -> ())? = nil
local black = 0
local asked = math.huge -- when it was all asked for, while others were waited for
local since = 0 -- when it closed
local had: { [string]: boolean } = {} -- what was fetched in this raid, by look and shape
local got, all = 0, 0 -- of the things that have to be there; 0 of 0 until they are asked for
local counting: any = nil -- the latest asking

type Need = { key: string, part: Instance }

-- One of each look and shape that isn't here yet, the nearest first.
local function around(at: Vector3): ({ Need }, { Need })
	local far: { [string]: number } = {}
	local first: { [string]: Instance } = {}
	local function add(part: MeshPart, gap: number)
		-- A running game may not read which pictures a SurfaceAppearance has.
		local named = part:GetAttribute("Look") or part:GetAttribute("Leaf")
		if named == nil and part:FindFirstChildOfClass("SurfaceAppearance") then
			named = part:GetFullName() .. tostring(part.Position)
		end
		local key = `{part.MeshId} {part.TextureID} {named or ""}`
		if not had[key] and (far[key] == nil or gap < far[key]) then
			far[key], first[key] = gap, part
		end
	end
	for _, part in workspace:GetDescendants() do
		if part:IsA("MeshPart") then
			-- A road is long: its middle may be far from who stands on it.
			local gap = (part.Position - at).Magnitude - part.Size.Magnitude / 2
			if gap < FAR then
				add(part, gap)
			end
		end
	end
	local keys: { string } = {}
	for key in first do
		table.insert(keys, key)
	end
	table.sort(keys, function(a: string, b: string): boolean
		return far[a] < far[b]
	end)
	local close: { Need }, later: { Need } = {}, {}
	for _, key in keys do
		table.insert(if far[key] < NEAR then close else later, { key = key, part = first[key] })
	end
	return close, later
end

-- Waits for these, several at a time. With `count` the page says how many are here.
local function fetch(close: { Need }, count: boolean)
	local mine = { got = 0, next = 1 }
	if count then
		got, all, counting = 0, #close, mine
	end
	local function work()
		while mine.next <= #close do
			local thing = close[mine.next]
			mine.next += 1
			ContentProvider:PreloadAsync({ thing.part })
			had[thing.key] = true
			mine.got += 1
			if counting == mine then
				got = mine.got
			end
		end
	end
	for _ = 1, AT_ONCE do
		task.spawn(work)
	end
	while mine.got < #close do
		task.wait(0.05)
	end
end

-- How much of the view is black.
function Curtain.share(since: number, hereSince: number?, longest: number, seen: boolean?): number
	local opens = if hereSince
		then math.max(LEAST, hereSince) + (if seen then SEEN else SETTLE)
		else math.huge
	return 1 - math.clamp((since - math.min(opens, longest)) / FADE, 0, 1)
end

-- How much of it there is now, 1 for all black, and for how many seconds
-- already. Then how many things of the street are here, and of how many.
function Curtain.now(): (number, number, number, number)
	return black, if black > 0 then os.clock() - since else 0, got, all
end

-- The raid begins, and the body comes in a moment: nothing of the empty map is seen.
function Curtain.expect()
	if shutting and player.Character == nil then
		shutting()
	end
end

-- Gets what stands around the start while others are still waited for.
function Curtain.prepare(at: Vector3)
	asked = os.clock() + 1.5
	task.delay(1.5, function() -- it is only sent from now on
		-- Twice: with a slow connection half of it is only sent meanwhile.
		for _ = 1, 2 do
			while workspace:GetAttribute("Loading") == true and player.Character == nil do
				task.wait(0.1)
			end
			local close, later = around(at)
			fetch(close, false)
			fetch(later, false)
		end
	end)
end

-- `armed` says whether the gun is in the hands, with its arms.
function Curtain.start(armed: (() -> any)?)
	local gui = Own.screen("Curtain", 14) -- under the words of the raid
	gui.Enabled = false
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.new(0, 0, 0)
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local from = 0
	local here: number? = nil -- since when all of it is
	local seen = false -- it was all here before the body was
	local turn = 0

	local function shut()
		if black < 1 then
			since = os.clock()
		end
		from, here, seen, black = os.clock(), nil, false, 1
		got, all, counting = 0, 0, nil
		frame.BackgroundTransparency = 0
		gui.Enabled = true
		Input.setShut(true)
	end
	shutting = shut

	local function close()
		turn += 1
		local mine = turn
		shut()
		task.delay(LEAST, function()
			while workspace:GetAttribute("Loading") == true and os.clock() - from < BUSY do
				task.wait(0.1)
			end
			local character = player.Character
			local camera = workspace.CurrentCamera
			local at = if camera
				then camera.CFrame.Position
				elseif character then character:GetPivot().Position
				else nil
			local came = false
			if at then
				local close, later = around(at)
				came = #close == 0 and #later == 0
				fetch(close, true)
				local done = false
				task.spawn(function()
					fetch(later, false)
					done = true
				end)
				-- What had the whole countdown to come and isn't there won't come now.
				local patient = PATIENT - math.max(0, from - asked)
				while not done and os.clock() - from < patient do
					task.wait(0.05)
				end
			end
			local ready = armed or function() end
			while not ready() and os.clock() - from < GUN do
				task.wait(0.05)
			end
			asked = math.huge
			if turn == mine then
				here = os.clock() - from
				seen = came
			end
		end)
	end
	player.CharacterAdded:Connect(close)
	if player.Character then
		close()
	end

	RunService.RenderStepped:Connect(function()
		if not gui.Enabled then
			return
		end
		local longest = if player.Character == nil
			then BODY
			elseif workspace:GetAttribute("Loading") == true then BUSY
			else MOST
		local share = Curtain.share(os.clock() - from, here, longest, seen)
		black = share
		frame.BackgroundTransparency = 1 - share
		gui.Enabled = share > 0
		if Input.shut() and (share < 1 or not gui.Enabled) then
			Input.setShut(false)
			Net.event("RaidSeen"):FireServer() -- from now on others can hurt you
		end
	end)
end

return Curtain
