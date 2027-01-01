--!strict
-- The player's own health on their screen, and the keys to treat it. Menus use
-- `use` for a chosen item and zone.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Body = require(ReplicatedStorage.Shared.Health.Body)
local Care = require(ReplicatedStorage.Shared.Health.Care)
local Cause = require(ReplicatedStorage.Shared.Health.Cause)
local GunController = require("./GunController")
local Input = require("./Input")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")
local Said = require("./Said")
local Screen = require("@self/Screen")
local Story = require(ReplicatedStorage.Shared.Raid.Story)
local Treat = require(ReplicatedStorage.Shared.Health.Treat)
local Treating = require("@self/Treating")

local Health = {}

local OVER = 19 -- above every page, under how the raid ended
local LATE = 15 -- seconds an answer may take on the worst connection
local DRIP = 10 -- health, less isn't worth going on for while they bleed
local SOON = 1 -- seconds in which the body has to come after that
local BREATH = 0.15 -- seconds between one wound and the next
local GONE = 1.2 -- seconds until the screen is dark after dying or getting out

local body: Body.Body? = nil
local using: { name: string, from: number, seconds: number }? = nil
local death: { reason: string, zone: Items.Zone?, tale: Story.Tale?, at: number }? = nil
local meant: { id: string, words: string }? = nil -- what was asked for last
local goesOn = false -- all wounds, one after the other, until something else is pressed
local askedAt = -math.huge -- when that was, until the answer is here
local doneAt = -math.huge -- one is done, and the body as it is then hasn't come yet
local listeners: { (body: Body.Body) -> () } = {}

function Health.body(): Body.Body?
	return body
end

function Health.onChange(listener: (body: Body.Body) -> ())
	table.insert(listeners, listener)
end

-- What you carry that helps most, or helps this part of the body.
function Health.remedy(zone: Items.Zone?): Items.Item?
	local person, now = InventoryClient.person(), body
	if person == nil or now == nil then
		return nil
	end
	local list: { Treat.Choice } = {}
	Inventory.walk(person, function(item)
		local def = Items.get(item.id)
		if def and def.medical then
			table.insert(list, { medical = def.medical, item = item })
		end
		return false
	end)
	local choice = Treat.pick(now, list, zone)
	return if choice then choice.item else nil
end

-- What is being used right now, and how much of it is done.
function Health.using(): { name: string, share: number }?
	return using and { name = using.name, share = (os.clock() - using.from) / using.seconds }
end

-- How it ended, and when.
function Health.death(): { reason: string, zone: Items.Zone?, tale: Story.Tale?, at: number }?
	return death
end

-- Uses a carried item. No id picks what's needed most, no zone the worst one.
local function use(uid: string?, zone: Items.Zone?)
	local _, gun = GunController.current()
	if using or (gun and gun.reload) then
		return
	end
	local person, now = InventoryClient.person(), body
	local place = if person and uid then Inventory.find(person, uid) else nil
	local item = if uid then place and place.item else Health.remedy()
	local medical = item and (Items.get(item.id) :: Items.Def).medical
	if item and now then
		local plan = if medical then Treat.plan(now, medical, Treat.left(medical, item), zone) else nil
		if medical and plan == nil then
			Said.say(`Nothing to use it on: {Items.name(item.id)}`)
			return
		end
		meant = { id = item.id, words = Care.words(item.id, plan) }
	end
	askedAt = os.clock()
	Net.event("HealthUse"):FireServer(uid, zone)
end

-- One thing, asked for by name: nothing follows it.
function Health.use(uid: string?, zone: Items.Zone?)
	goesOn = false
	use(uid, zone)
end

-- The key for it: the worst wound first, then the others. Pills are only taken when
-- somebody asks for them.
function Health.treat()
	local now, item = body, Health.remedy()
	if now == nil or now.dead then
		return
	elseif item == nil then
		Said.say(Care.none(now))
		return
	end
	Said.clear()
	goesOn = true
	use()
end

local function another()
	local now, item = body, Health.remedy()
	local medical = item and (Items.get(item.id) :: Items.Def).medical
	local plan = if now and item and medical then Treat.plan(now, medical, Treat.left(medical, item)) else nil
	-- With a wound open that nothing they have closes, it would drip out of them as
	-- fast as it goes in, until the kit is empty.
	local drips = now and plan and plan.action == "heal" and plan.cost <= DRIP and Body.bleeding(now)
	if goesOn and using == nil and plan and plan.action ~= "pain" and not drips then
		use()
	else
		goesOn = false
	end
end

function Health.cancel()
	goesOn, doneAt = false, -math.huge
	-- Also when they have only just asked: or the hands let go of the gun a moment
	-- after they reached for it.
	if using or os.clock() - askedAt < LATE then
		askedAt = -math.huge
		Net.event("HealthCancel"):FireServer()
	end
end

function Health.start()
	local gui = Own.screen("Health", -1) -- behind the menus
	Screen.start(gui, Own.screen("Shot at", OVER))
	Treating.start()

	Net.event("HealthState").OnClientEvent
		:Connect(function(new: Body.Body, hit: number?, way: Vector3?, zone: Items.Zone?, stopped: boolean?)
			if body == nil or (body.dead and not new.dead) then
				Screen.reset()
				death = nil
			end
			body = new
			Screen.show(new, hit, way, zone, stopped)
			if os.clock() - doneAt < SOON and not new.dead then
				doneAt = -math.huge
				task.delay(BREATH, another)
			end
			for _, listener in listeners do
				task.spawn(listener, new)
			end
		end)
	Net.event("HealthUse").OnClientEvent:Connect(function(id: string?, seconds: number?, zone: Items.Zone?)
		askedAt = -math.huge
		local def = id and Items.get(id)
		local words = if meant and meant.id == id then meant.words elseif def then def.name else ""
		-- Nobody let go of it, so it is done.
		local done = goesOn and id == nil and using ~= nil and os.clock() - using.from > using.seconds * 0.9
		doneAt = if done then os.clock() else -math.huge
		using = if id then { name = words, from = os.clock(), seconds = seconds or 1 } else nil
		if id then
			Treating.begin(id, seconds or 1, false, zone)
		else
			Treating.stop()
		end
	end)
	Net.event("HealthDied").OnClientEvent
		:Connect(function(cause: string, zone: Items.Zone?, weapon: string?, tale: Story.Tale?)
			-- The story names the gun already.
			local hits = if tale then tale.others else 0
			for _, count in if tale then tale.you else {} do
				hits += count
			end
			local reason = Cause.words(cause, zone, if tale then nil else weapon, hits)
			death = { reason = reason, zone = zone, tale = tale, at = os.clock() }
		end)
	-- It's over: what comes now is not seen through those eyes any more.
	Net.event("RaidResult").OnClientEvent:Connect(function()
		task.delay(GONE, function()
			if body == nil or body.dead or death == nil then
				Screen.reset()
			end
		end)
	end)

	Input.onPressed("heal", function()
		if using then
			Health.cancel()
		else
			Health.treat()
		end
	end)
	-- Reaching for the gun lets go of the bandage.
	for _, action in { "fire", "reload" } :: { Input.Action } do
		Input.onPressed(action, Health.cancel)
	end
end

return Health
