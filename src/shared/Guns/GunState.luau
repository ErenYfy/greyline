--!strict
-- The rules of one gun in someone's hands: rounds, chamber, bolt, fire mode and
-- reload. The server owns the real one; the client runs the same code to show
-- the result without waiting. Times are passed in, so it runs in tests too.
local Loading = require("./Loading")
local Types = require("./Types")
local Wear = require("./Wear")

export type Reload = {
	kind: Types.ReloadKind,
	startedAt: number,
	endsAt: number,
	heft: number?, -- of the magazine it was started with
}

export type State = {
	mode: number, -- index into gun.modes
	mag: number, -- rounds in the magazine
	chambered: boolean,
	boltOpen: boolean, -- locked back after the last round
	spares: { number }, -- rounds in each spare magazine, clip or speedloader
	hefts: { number }, -- how much longer each of them takes than the usual one
	heft: number, -- and the one in the gun
	skill: number, -- the share of the usual time the hands take, see Progress/Mastery
	loose: number, -- loose rounds in reach, for guns loaded round by round
	nextShotAt: number,
	reload: Reload?,
	wear: Wear.Wear,
}

local GunState = {}

-- How early a shot may arrive because the network bunched messages together.
GunState.EARLY = 0.12
-- A second press this soon after the first lets the old magazine fall. Both ways
-- of doing it start with the same move (View/Reloads), so nothing jumps.
GunState.HURRY = 0.32

function GunState.new(gun: Types.Gun, spareMags: number): State
	local mode = table.find(gun.modes, "semi" :: Types.FireMode) or 1
	return {
		mode = mode,
		mag = gun.inside or gun.magSize,
		chambered = true,
		boltOpen = false,
		spares = table.create(spareMags, gun.magSize),
		hefts = table.create(spareMags, 1),
		heft = 1,
		skill = 1,
		loose = 0,
		nextShotAt = 0,
		reload = nil,
		wear = Wear.new(),
	}
end

function GunState.copy(state: State): State
	local copy = table.clone(state)
	copy.spares = table.clone(state.spares)
	copy.hefts = table.clone(state.hefts)
	copy.wear = table.clone(state.wear)
	copy.reload = if state.reload then table.clone(state.reload) else nil
	return copy
end

function GunState.fireMode(gun: Types.Gun, state: State): Types.FireMode
	return gun.modes[state.mode]
end

function GunState.rounds(state: State): number
	return state.mag + (if state.chambered then 1 else 0)
end

-- Why the gun can't fire right now, or nil if it can. `early` is the slack the
-- server gives the network.
function GunState.blocked(gun: Types.Gun, state: State, now: number, early: number?): string?
	if state.reload ~= nil then
		return "reloading"
	elseif GunState.fireMode(gun, state) == "safe" then
		return "safe"
	elseif state.wear.jammed then
		return "jam"
	elseif now + (early or 0) < state.nextShotAt then
		return "cycling"
	elseif not state.chambered then
		return "empty"
	end
	return nil
end

function GunState.fire(gun: Types.Gun, state: State, now: number, early: number?): boolean
	if GunState.blocked(gun, state, now, early) ~= nil then
		return false
	end
	-- Counted from the planned time, so arriving early never adds up to a faster gun.
	state.nextShotAt = math.max(state.nextShotAt, now) + 60 / gun.rpm
	if state.mag > 0 then
		state.mag -= 1
	else
		state.chambered = false
		state.boltOpen = true
	end
	-- It's the next round that gets stuck, so there has to be one, and two of them
	-- to be pushed into each other.
	if Wear.fired(state.wear, gun, now) and state.chambered then
		local kind = Wear.kind(state.wear, gun, state.heft)
		state.wear.jammed = if kind == "feed" and state.mag == 0 then "case" else kind
	end
	return true
end

-- The fullest one with no more than `most` in it.
local function bestSpare(state: State, most: number?): number?
	local best: number? = nil
	for i, rounds in state.spares do
		if rounds > 0 and rounds <= (most or math.huge) and (best == nil or rounds > state.spares[best]) then
			best = i
		end
	end
	return best
end

-- What comes next for a gun that is loaded round by round.
local function step(gun: Types.Gun, state: State): Types.ReloadKind
	local room = (gun.inside or 0) - state.mag + (if state.chambered then 0 else 1)
	if room > 0 and bestSpare(state, room) then
		return "clip"
	elseif room > 0 and state.loose > 0 then
		return if not state.chambered and gun.reloadTime.first then "first" else "round"
	end
	return "close"
end

function GunState.canReload(gun: Types.Gun, state: State): boolean
	if state.wear.jammed then
		return state.reload == nil
	elseif gun.inside then
		return state.reload == nil and step(gun, state) ~= "close"
	end
	local best = bestSpare(state)
	return state.reload == nil and best ~= nil and (not state.chambered or state.spares[best] > state.mag)
end

-- How heavy the magazine is that goes in next.
function GunState.nextHeft(state: State): number
	local best = bestSpare(state)
	return if best then state.hefts[best] or 1 else 1
end

function GunState.startReload(gun: Types.Gun, state: State, now: number): Reload?
	if not GunState.canReload(gun, state) then
		return nil
	end
	local kind: Types.ReloadKind = if state.wear.jammed
		then state.wear.jammed
		elseif gun.inside then (if not state.chambered and gun.reloadTime.openEmpty
			then "openEmpty"
			else "open")
		elseif state.chambered then "loaded"
		else "empty"
	-- What goes in decides, and that is the same one again after two rounds are out.
	local heft = if kind == "feed"
		then state.heft
		elseif kind == "loaded" or kind == "empty" then GunState.nextHeft(state)
		else 1
	local length = Loading.length(gun.reloadTime, kind, heft) * state.skill
	local reload: Reload = { kind = kind, startedAt = now, endsAt = now + length, heft = heft }
	state.reload = reload
	return reload
end

-- Pressed again right away: the old magazine falls instead of going back, and
-- the new one is in sooner. `late` is the slack the server gives the network.
function GunState.hurry(gun: Types.Gun, state: State, now: number, late: number?): boolean
	local reload = state.reload
	if reload == nil or reload.kind ~= "loaded" or gun.reloadTime.fast == nil then
		return false
	elseif now > reload.startedAt + GunState.HURRY + (late or 0) then
		return false
	end
	state.reload = {
		kind = "fast",
		startedAt = reload.startedAt,
		endsAt = reload.startedAt + Loading.length(gun.reloadTime, "fast", reload.heft or 1) * state.skill,
		heft = reload.heft,
	}
	return true
end

-- With the action open for the first shell there is no way back.
local STOPS: { [Types.ReloadKind]: boolean? } = { open = true, round = true, clip = true }

-- No more rounds: closes a gun that is being loaded round by round. False when
-- there is nothing to stop.
function GunState.stop(gun: Types.Gun, state: State, now: number): boolean
	local reload = state.reload
	if reload == nil or gun.inside == nil or not STOPS[reload.kind] then
		return false
	end
	state.reload = { kind = "close", startedAt = now, endsAt = now + gun.reloadTime.close * state.skill }
	return true
end

-- Puts in what this step was for and starts the next one.
local function nextStep(gun: Types.Gun, state: State, done: Reload)
	if done.kind == "close" then
		return
	elseif done.kind == "clip" then
		local room = (gun.inside or 0) - state.mag + (if state.chambered then 0 else 1)
		local best = bestSpare(state, room)
		state.mag += if best then table.remove(state.spares, best) :: number else 0
		if best then
			table.remove(state.hefts, best)
		end
	elseif (done.kind == "round" or done.kind == "first") and state.loose > 0 then
		state.loose -= 1
		state.mag += 1
	end
	if not state.chambered and state.mag > 0 then
		state.chambered, state.boltOpen = true, false
		state.mag -= 1
	end
	local kind = step(gun, state)
	-- Counted from the planned time, so a slow frame doesn't make it longer.
	state.reload =
		{ kind = kind, startedAt = done.endsAt, endsAt = done.endsAt + gun.reloadTime[kind] * state.skill }
end

-- Brings up the next round, if there is one.
local function chamber(state: State)
	state.chambered = state.mag > 0
	state.boltOpen = not state.chambered
	state.mag = math.max(0, state.mag - 1)
end

-- Swaps the magazines once the time is up. A half-full magazine goes back to the
-- pouch, unless it was let go; an empty one is dropped. Says what kind of reload
-- it was.
function GunState.finishReload(gun: Types.Gun, state: State, now: number, early: number?): Types.ReloadKind?
	local reload = state.reload
	if reload == nil or now + (early or 0) < reload.endsAt then
		return nil
	end
	state.reload = nil
	local lost = Wear.lost(reload.kind)
	if lost then
		state.wear.jammed = nil
		for _ = 1, lost do
			chamber(state)
		end
		return reload.kind
	elseif gun.inside then
		nextStep(gun, state, reload)
		return reload.kind
	end
	local best = bestSpare(state)
	if best == nil then
		return nil
	end
	local fresh = table.remove(state.spares, best) :: number
	local heft = table.remove(state.hefts, best) or 1
	if state.mag > 0 and reload.kind ~= "fast" then
		table.insert(state.spares, state.mag)
		table.insert(state.hefts, state.heft)
	end
	state.mag, state.heft = fresh, heft
	if not state.chambered then
		state.chambered = true
		state.mag -= 1
	end
	state.boltOpen = false
	return reload.kind
end

function GunState.cancelReload(state: State)
	state.reload = nil
end

function GunState.nextMode(gun: Types.Gun, state: State): Types.FireMode
	state.mode = state.mode % #gun.modes + 1
	return gun.modes[state.mode]
end

return GunState
