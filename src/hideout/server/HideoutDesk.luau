--!strict
-- Building the hideout and making things in it, in the lobby. The rules are in
-- Shared/Hideout.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Daily = require(ReplicatedStorage.Shared.Progress.Daily)
local Deals = require(ReplicatedStorage.Shared.Traders.Deals)
local Errand = require(ReplicatedStorage.Shared.Traders.Errand)
local Extras = require(ReplicatedStorage.Shared.Hideout.Extras)
local CareDesk = require("./CareDesk")
local Hideout = require(ReplicatedStorage.Shared.Hideout)
local InventoryServer = require(ServerScriptService.Common.InventoryServer)
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Progress = require(ServerScriptService.Common.Progress)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require(ServerScriptService.Common.Saves)
local Skills = require(ReplicatedStorage.Shared.Progress.Skills)
local Standing = require(ReplicatedStorage.Shared.Raid.Standing)
local TraderServer = require(ServerScriptService.Common.TraderServer)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

local HideoutDesk = {}

local limit = RateLimiter.new(4, 8)
local random = Random.new()

type Ask = { player: Player, data: Saves.Data, state: Hideout.State, stash: Items.Item, now: number }

local function who(ask: Ask): Hideout.Who
	return {
		skills = ask.data.progress.skills,
		trust = function(trader)
			return Deals.level(ask.data.traders[trader], ask.data.progress, trader)
		end,
	}
end

local function roll(): number
	return random:NextNumber()
end

local function collect(ask: Ask, id: string): string?
	local job = ask.state.jobs[id]
	local why = Hideout.collect(ask.state, ask.stash, id, ask.now, Saves.newUid)
	if why == nil and id == "gym" and job then
		local skills, skill = ask.data.progress.skills, job.recipe :: Skills.Id
		local before = Skills.level(skills, skill)
		local points = Extras.POINTS * Hideout.help(ask.state, "train_body")
		Skills.train(skills, skill, points, 0, Daily.day(ask.now))
		Progress.send(ask.player)
		local after = Skills.level(skills, skill)
		if after > before then
			Progress.say(ask.player, `You are getting fitter  ·  level {after}`)
		end
	end
	return why
end

-- `id` is a station, or what the action needs.
local actions: { [string]: (ask: Ask, id: string) -> string? } = {
	build = function(ask, id)
		return Hideout.build(ask.state, ask.stash, id, ask.now, who(ask), ask.data.person)
	end,
	finish = function(ask, id)
		local why = Hideout.finish(ask.state, ask.stash, id, ask.now)
		CareDesk.send(ask.player) -- the medical room heals faster now
		return why
	end,
	make = function(ask, id)
		return Hideout.make(ask.state, ask.stash, id, ask.now)
	end,
	collect = collect,
	-- Everything that is finished, from all rooms. What doesn't fit stays there.
	all = function(ask)
		local first: string? = nil
		Hideout.pass(ask.state, ask.now)
		for _, id in Hideout.finished(ask.state, ask.now) do
			local why = collect(ask, id)
			first = first or why
		end
		return first
	end,
	-- "room/<id>" or "make/<id>": what is missing for it, from whoever sells it.
	errand = function(ask, id)
		local kind, of = string.match(id, "^(%a+)/([%w_]+)$")
		local step = if kind == "room" and of then Hideout.next(ask.state, of) else nil
		local recipe = if kind == "make" and of then Hideout.recipe(of) else nil
		local needs = if step then step.goods elseif recipe then recipe.needs else nil
		local account = TraderServer.account(ask.player)
		if needs == nil or account == nil then
			return nil
		end
		if kind == "make" then
			account.person = nil -- only a room is built with what is in the bags
		end
		local why = Errand.go(account, needs, ask.now, Saves.newUid)
		TraderServer.tell(ask.player)
		return if why == nil
			then nil
			elseif why == "money" then "Not enough Marks"
			elseif why == "space" then "No room for it in your stash"
			else "Nobody sells it right now"
	end,
	fuel = function(ask)
		return Hideout.fuel(ask.state, ask.stash, ask.now)
	end,
	switch = function(ask)
		return Hideout.switch(ask.state, ask.now)
	end,
	workout = function(ask, id)
		return Extras.workout(ask.state, id, ask.now)
	end,
	send = function(ask, id)
		local pause = Standing.wait(ask.data.drifter.standing) / Standing.wait(0)
		return Extras.send(ask.state, ask.stash, id, ask.now, roll, pause)
	end,
	hang = function(ask, id)
		return Extras.hang(ask.state, ask.stash, id)
	end,
	unhang = function(ask, id)
		return Extras.unhang(ask.state, ask.stash, id, Saves.newUid)
	end,
	rack = function(ask, uid)
		return Extras.rack(ask.state, ask.stash, uid)
	end,
	unrack = function(ask, uid)
		return Extras.unrack(ask.state, ask.stash, uid)
	end,
	swap = function(ask, stand)
		local person = ask.data.person
		return if person then Extras.swap(ask.state, person, tonumber(stand) or 0) else "Not now"
	end,
	leave = function(ask, uids)
		return Extras.leave(ask.state, ask.stash, string.split(uids, " "), ask.now, roll)
	end,
}

-- Not what the runner brings: that is a surprise.
local function send(player: Player, data: Saves.Data)
	local shown = table.clone(data.hideout)
	shown.jobs = {}
	for id, job in data.hideout.jobs do
		local copy = table.clone(job)
		copy.brings = nil
		shown.jobs[id] = copy
	end
	Net.event("HideoutState"):FireClient(player, shown)
end

function HideoutDesk.start()
	Net.event("HideoutAsk").OnServerEvent:Connect(function(player: Player, name: unknown, id: unknown)
		local action = if type(name) == "string" then actions[name] else nil
		local data = Saves.data(player)
		if action == nil or data == nil or data.stash == nil or not Validate.string(id, 240) then
			return
		elseif not limit:allow(player, os.clock()) then
			return
		end
		local why = action(
			{ player = player, data = data, state = data.hideout, stash = data.stash, now = os.time() },
			id :: string
		)
		if why then
			Progress.say(player, why)
		end
		InventoryServer.lobby(player) -- some of it may have worked
		send(player, data)
	end)
	Saves.onLoaded(send)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
end

return HideoutDesk
