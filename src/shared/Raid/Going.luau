--!strict
-- What is known before a raid (from the server, and what was picked on this
-- screen), and what follows from it. Raid/GoLayout draws it.
local Early = require("../Progress/Early")
local Friends = require("./Friends")
local Items = require("../Items")
local Belongings = require("../Economy/Belongings")
local Injuries = require("../Health/Injuries")
local Card = require("../Progress/Card")
local Deals = require("../Traders/Deals")
local Outfits = require("../Inventory/Outfits")
local OutfitShop = require("../Traders/OutfitShop")
local Refill = require("../Traders/Refill")
local Rules = require("./Rules")
local Set = require("../Menu/Set")
local Sky = require("../Sky")
local Standing = require("./Standing")

export type Person = { id: number, name: string, level: number? }
-- `soldier` is what their soldier is called, once they have one.
export type Member = {
	id: number,
	name: string,
	soldier: string?,
	ready: boolean,
	away: boolean,
	elsewhere: boolean?, -- away, but in another lobby and not in a raid
	level: number?,
}

-- What the server tells each player.
export type View = {
	me: number,
	leader: number?,
	squad: { Member },
	invites: { Person }, -- squads that want you
	others: { { id: number, name: string, asked: boolean, busy: boolean?, level: number? } }, -- people here to invite; busy: about to leave
	queue: {
		leavesAt: number,
		players: number,
		going: boolean,
		late: boolean,
		running: boolean?, -- they go after a raid that has left already
	}?,
	drifter: Standing.State?, -- once your save is there
	practice: boolean?, -- nobody else in there, and nothing of it counts
	late: boolean?, -- the leader picked the other time of day
	follow: number?, -- whose lobby you can go to
	raids: number?, -- the place the raids are in, to see which friends are in one
}

export type Step = "who" | "where" | "ready"

export type Screen = {
	width: number,
	height: number,
	whole: boolean?, -- false: the page is bigger than what is seen of it
	now: number, -- Unix time
	loaded: boolean, -- your gear is there
	notice: string?,
	news: boolean?, -- the notice is nothing that went wrong
	name: string?, -- yours
	money: number?,
	xp: number?, -- your experience, once it's loaded
	person: Items.Item?, -- what you have on
	stash: Items.Item?,
	step: Step?, -- nil is the main menu
	place: string?, -- the pin that was clicked last
	brought: number?, -- things a drifter of yours carried out, not collected yet
	knows: boolean?, -- has been in a raid: may go straight to the last step
	fell: boolean?, -- you died in your last raid
	touch: boolean?, -- on a phone, which has no buttons for a raid yet
	early: Early.Step?, -- what a new player does best next
	drifts: boolean?, -- you want to go as a drifter
	late: boolean, -- the time of day you picked
	notes: { [string]: string }, -- page id: something waits there
	again: OutfitShop.Plan?, -- what it takes to wear the same as in the last raid
	went: Outfits.Thing?, -- and that gear
	card: Card.Card?, -- somebody they look at closer
	stranger: number?, -- the same, if they aren't a friend on Roblox yet
	friends: { Friends.Friend }?, -- who play right now, but not in this lobby
	damage: Deals.Damage?, -- guns and armor on them that have suffered
	fixes: Refill.Fixes?, -- what is missing and can be had
	refill: Refill.Plan?, -- what it takes to fill their magazines
	injuries: { state: Injuries.State, speed: number }?, -- as the server saved them
	theirs: { Belongings.Theirs }?, -- gear of squad mates you carried out
}
local Going = {}

local WEATHER: { [string]: string } = {
	clear = "Some cloud",
	cloudy = "Cloudy",
	overcast = "Dark clouds",
	rain = "Rain",
	fog = "Fog",
}

-- `kind` is what the weather really is, where somebody chose it.
function Going.sky(unix: number, kind: any?): string
	return WEATHER[kind] or WEATHER[Sky.weather(unix).kind]
end

function Going.alone(view: View): boolean
	return #view.squad <= 1
end

-- Your squad in one line, and whether it waits for you. Nil when you are alone.
function Going.squad(view: View): (string?, boolean)
	local waits: { string } = {}
	local away: Member? = nil
	local mine = false
	for _, member in view.squad do
		if member.away then
			away = away or member
		elseif member.id ~= view.leader and not member.ready then
			mine = mine or member.id == view.me
			table.insert(waits, member.soldier or member.name)
		end
	end
	if #view.squad < 2 then
		return nil, false
	elseif mine then
		return "Your squad waits for you", true
	elseif away then
		local who = away.soldier or away.name
		return if away.elsewhere then `{who} is in another lobby` else `{who} is still in a raid`, false
	elseif #waits == 1 then
		return `{waits[1]} isn't ready yet`, false
	elseif #waits > 1 then
		return `{#waits} of your squad aren't ready yet`, false
	elseif view.leader == view.me then
		return "Your squad is ready", false
	end
	return "Your leader can start", false
end

-- As a drifter: only somebody who isn't in a squad with others.
function Going.drifts(view: View, screen: Screen): boolean
	return screen.drifts == true and Going.alone(view) and view.drifter ~= nil
end

-- A drifter has nothing to lose anyway.
function Going.practice(view: View, screen: Screen): boolean
	return view.practice == true and not Going.drifts(view, screen)
end

function Going.leaving(view: View, now: number): boolean
	local queue = view.queue
	return queue ~= nil and (queue.going or queue.leavesAt - now <= Rules.LOCK)
end

-- The step that is really shown: who doesn't lead has nothing to pick.
function Going.step(view: View, screen: Screen): Step?
	if screen.step and (view.queue or view.leader ~= view.me) then
		return "ready"
	end
	return screen.step
end

-- Where the step before this one is; nil is the main menu.
function Going.back(view: View, screen: Screen): Step?
	local step = Going.step(view, screen)
	if view.queue or view.leader ~= view.me then
		return nil
	end
	return if step == "ready" then "where" elseif step == "where" then "who" else nil
end

-- What stands in the tunnel behind a page: who, and how many studs beside the middle.
-- The squad stands around them.
export type Mate = { member: Member, side: number, back: number }
export type Stage = { shot: Set.Shot, soldier: number?, drifter: number?, mates: { Mate }? }

function Going.mates(view: View): { Mate }
	local mates: { Mate } = {}
	for _, member in view.squad do
		local place = Set.MATES[#mates + 1]
		if place and member.id ~= view.me and not member.away then
			table.insert(mates, { member = member, side = place.side, back = place.back })
		end
	end
	return mates
end

function Going.stage(view: View, screen: Screen): Stage
	local step, drifts = Going.step(view, screen), Going.drifts(view, screen)
	if step == nil then
		return { shot = Set.MENU, soldier = 0, mates = Going.mates(view) }
	elseif step == "who" then
		return { shot = Set.WHO, soldier = -Set.APART, drifter = Set.APART }
	elseif step == "where" then
		return { shot = Set.WHO }
	end
	local mates = Going.mates(view)
	return {
		shot = if view.queue then Set.MENU elseif #mates > 0 then Set.SQUAD else Set.BESIDE,
		soldier = if drifts then nil else 0,
		drifter = if drifts then 0 else nil,
		mates = mates,
	}
end

return Going
