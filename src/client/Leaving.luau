--!strict
-- The screen on the way between the hideout and a raid: the loading screen of
-- the next place, already up. It comes as soon as somebody leaves (`set`), Roblox
-- goes on showing it from the moment the teleport starts, and the next place has
-- the same one: so there is only one picture from the button to the street.
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Net = require(ReplicatedStorage.Shared.Net)

local Leaving = {}

local COMES = 0.5 -- seconds

local player = Players.LocalPlayer
local tip = math.random(1, 100)
local own: any = nil -- while it is up here
local since = 0

local function draw(screen: any, passed: number)
	local home = ReplicatedFirst:GetAttribute("Place") == "raid"
	local news = ReplicatedFirst:GetAttribute("News")
	local camera = workspace.CurrentCamera
	local size = if camera then camera.ViewportSize else Vector2.new(1920, 1080)
	screen:draw({
		width = size.X,
		height = size.Y,
		place = if home then "hideout" else "raid",
		travel = true,
		passed = passed,
		step = if home then "Going home" else "Going to the raid",
		share = 0,
		tip = tip,
		skip = false,
		news = if type(news) == "string" then news else nil,
	})
end

local function new(): any
	return require(ReplicatedFirst:WaitForChild("First").Screen).new()
end

local function set()
	local screen = new()
	draw(screen, 0)
	screen.gui:SetAttribute("Tip", tip) -- so the next place doesn't start with another
	TeleportService:SetTeleportGui(screen.gui :: any)
end

-- Whether somebody is leaving now. May be said in every frame.
function Leaving.set(on: boolean)
	if on and own == nil then
		own, since = new(), os.clock()
		draw(own, 0)
		own:fade(1)
		own.gui.Parent = player:WaitForChild("PlayerGui")
	elseif not on and own then
		own.gui:Destroy()
		own = nil
	end
end

-- Also for the loading screen of this place, which can't ask the server itself.
local function hear(news: { text: string, try: number?, of: number? }?)
	local text = news and news.text
	if news and news.try and news.of then
		text = `{news.text} ({news.try} of {news.of})`
	end
	ReplicatedFirst:SetAttribute("News", text)
end

function Leaving.start()
	Net.event("TravelNews").OnClientEvent:Connect(hear)
	set()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(set)
	end
	-- It is used up by a try, also by one that fails.
	player.OnTeleport:Connect(function(state)
		if state == Enum.TeleportState.Failed then
			set()
		end
	end)
	RunService.RenderStepped:Connect(function()
		if own then
			local passed = os.clock() - since
			draw(own, passed)
			own:fade(1 - math.min(1, passed / COMES))
		end
	end)
end

return Leaving
