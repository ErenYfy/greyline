--!strict
-- What is known before a raid (from the server, and what was picked on this
-- screen), and what follows from it. Raid/GoLayout draws it.
local Items = require("../Items")
local Belongings = require("../Economy/Belongings")
local Injuries = require("../Health/Injuries")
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
	level: number?,
}

-- What the server tells each player.
export type View = {
	me: number,
	leader: number?,
	squad: { Member },
	invites: { Person }, -- squads that want you
	others: { { id: number, name: string, asked: boolean, level: number? } }, -- people here to invite
	queue: { leavesAt: number, players: number, going: boolean, late: boolean, running: boolean? }?,
	drifter: Standing.State?, -- once your save is there
}

export type Step = "who" | "where" | "ready"

export type Screen = {
	width: number,
	height: number,
	now: number, -- Unix time
	loaded: boolean, -- your gear is there
	notice: string?,
	name: string?, -- yours
	money: number?,
	xp: number?, -- your experience, once it's loaded
	person: Items.Item?, -- what you have on
	stash: Items.Item?,
	step: Step?, -- nil is the main menu
	place: string?, -- the pin that was clicked last
	drifts: boolean?, -- you want to go as a drifter
	late: boolean, -- the time of day you picked
	notes: { [string]: string }, -- page id: something waits there
	injuries: { state: Injuries.State, speed: number }?, -- as the server saved them
	theirs: { Belongings.Theirs }?, -- gear of squad mates you carried out
}
local Going = {}

local WEATHER: { [string]: string } = {
	clear = "Clear sky",
	cloudy = "Light cloud",
	overcast = "Dark clouds",
	rain = "Rain",
	fog = "Fog",
}

function Going.sky(unix: number): string
	return WEATHER[Sky.weather(unix).kind]
end

-- "Night" and so on, for a time like 16.5.
function Going.daytime(hour: number): string
	if hour < 5.2 or hour >= 19.3 then
		return "Night"
	elseif hour < 9 then
		return "Morning"
	end
	return if hour < 16.8 then "Day" else "Evening"
end

function Going.alone(view: View): boolean
	return #view.squad <= 1
end

-- As a drifter: only somebody who isn't in a squad with others.
function Going.drifts(view: View, screen: Screen): boolean
	return screen.drifts == true and Going.alone(view) and view.drifter ~= nil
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
export type Stage = { shot: Set.Shot, soldier: number?, drifter: number? }

function Going.stage(view: View, screen: Screen): Stage
	local step, drifts = Going.step(view, screen), Going.drifts(view, screen)
	if step == "who" then
		return { shot = Set.WHO, soldier = -Set.APART, drifter = Set.APART }
	elseif step == "where" then
		return { shot = Set.WHO }
	end
	return {
		shot = if view.queue then Set.MENU else Set.BESIDE,
		soldier = if drifts then nil else 0,
		drifter = if drifts then 0 else nil,
	}
end

return Going
