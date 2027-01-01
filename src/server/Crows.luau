--!strict
-- Looks whether somebody comes too close to the crows (shared/Crows). Only
-- numbers go to the clients, as attributes of the folder Crows in Workspace:
-- `Gone<flock>` is when they flew up (below 0: by themselves, without a noise;
-- 0: they sit), `Way<flock>` is where to. The birds are drawn by client/Crows,
-- and where they sit is in Map/Alive.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ai = require("./Ai")
local Alive = require(ReplicatedStorage.Shared.Map.Alive)
local Data = require(ReplicatedStorage.Shared.Crows)
local Grenades = require("./Grenades")
local GunServer = require("./GunServer")
local GunSounds = require(ReplicatedStorage.Shared.Guns.Sounds)
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)
local Weather = require("./Weather")

local Crows = {}

local FREE = 45 -- studs ahead that must be open to the sky
local JUMPED = 40 -- studs per second: put somewhere, not walked there

type Flock = { id: number, middle: Vector3, back: number? } -- `back`: os.clock() when they may return

local random = Random.new()
local flocks: { Flock } = {}
local last: { [Model]: Vector3 } = {}
local folder: Folder

local function movers(passed: number): { Data.Mover }
	local list: { Data.Mover } = {}
	local now: { [Model]: Vector3 } = {}
	local function add(body: Instance?, player: boolean)
		local root = body and body:FindFirstChild("HumanoidRootPart")
		if body == nil or not body:IsA("Model") or root == nil or not root:IsA("BasePart") then
			return
		end
		local at = root.Position
		local speed = if last[body] then (at - last[body]).Magnitude / passed else 0
		now[body] = at
		table.insert(list, { at = at, speed = if speed > JUMPED then 0 else speed, player = player })
	end
	for _, player in Players:GetPlayers() do
		add(player.Character, true)
	end
	for _, body in CollectionService:GetTagged("Soldier") do
		if body:GetAttribute("Enemy") then
			add(body, false)
		end
	end
	last = now
	return list
end

local function way(flock: Flock, from: Vector3?): Vector3
	local ways = Data.ways(flock.middle, from, random:NextNumber())
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	for _, each in ways do
		local ahead = (each + Vector3.new(0, Data.STEEP, 0)).Unit * FREE
		if workspace:Raycast(flock.middle + Vector3.new(0, 1, 0), ahead, params) == nil then
			return each
		end
	end
	return ways[1]
end

local function leave(flock: Flock, from: Vector3?, loud: boolean)
	flock.back = os.clock() + Data.pause(random:NextNumber())
	folder:SetAttribute(`Way{flock.id}`, way(flock, from))
	local now = workspace:GetServerTimeNow()
	folder:SetAttribute(`Gone{flock.id}`, if loud then now else -now)
end

local function look(passed: number)
	local all = movers(passed)
	local rain = workspace:GetAttribute("Rain")
	local about = Data.about(Weather.night(), if type(rain) == "number" then rain else 0)
	for _, flock in flocks do
		local back = flock.back
		if back == nil then
			local who = Data.startled(flock.middle, all)
			if who then
				leave(flock, who.at, true)
				if who.player then
					-- Enemies know their own people are about.
					Ai.hear(flock.middle, Senses.LOUDNESS.crows, nil)
				end
			elseif not about then
				leave(flock, nil, false)
			end
		elseif about and os.clock() > back and Data.clear(flock.middle, all) then
			flock.back = nil
			folder:SetAttribute(`Gone{flock.id}`, 0)
		end
	end
end

local function bang(at: Vector3, carries: number)
	for _, flock in flocks do
		if flock.back == nil and Data.banged((flock.middle - at).Magnitude, carries) then
			leave(flock, at, true)
		end
	end
end

-- Without birds to draw (the model Crow) there is nothing to be heard either.
function Crows.start()
	if ReplicatedStorage:FindFirstChild("Crow") == nil then
		return
	end
	for id, sitting in Alive.flocks() do
		local middle = Vector3.zero
		for _, at in sitting do
			middle += at.Position / #sitting
		end
		table.insert(flocks, { id = id, middle = middle })
	end
	if #flocks == 0 then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "Crows"
	for _, flock in flocks do
		folder:SetAttribute(`Gone{flock.id}`, 0)
	end
	folder.Parent = workspace
	GunServer.onShot(function(_, gun, origin, _, loud)
		local _, _, carries = GunSounds.fired(gun.sounds, loud)
		bang(origin, Senses.shot(carries))
	end)
	Grenades.onBang(function(kind, position)
		if kind == "frag" or kind == "flash" then
			bang(position, (Senses.LOUDNESS :: { [string]: number })[kind])
		end
	end)
	task.spawn(function()
		local before = os.clock()
		while true do
			task.wait(Data.LOOK)
			local now = os.clock()
			look(math.max(now - before, 0.01))
			before = now
		end
	end)
end

return Crows
