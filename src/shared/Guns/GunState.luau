--!strict
-- The rules of one gun in someone's hands: rounds, chamber, bolt, fire mode and
-- reload. The server owns the real one; the client runs the same code to show
-- the result without waiting. Times are passed in, so it runs in tests too.
local Types = require("./Types")
local Wear = require("./Wear")

export type Reload = { kind: Types.ReloadKind, startedAt: number, endsAt: number }

export type State = {
	mode: number, -- index into gun.modes
	mag: number, -- rounds in the magazine
	chambered: boolean,
	boltOpen: boolean, -- locked back after the last round
	spares: { number }, -- rounds in each spare magazine
	nextShotAt: number,
	reload: Reload?,
	wear: Wear.Wear,
}

local GunState = {}

-- How early a shot may arrive because the network bunched messages together.
GunState.EARLY = 0.12

function GunState.new(gun: Types.Gun, spareMags: number): State
	local mode = table.find(gun.modes, "semi" :: Types.FireMode) or 1
	return {
		mode = mode,
		mag = gun.magSize,
		chambered = true,
		boltOpen = false,
		spares = table.create(spareMags, gun.magSize),
		nextShotAt = 0,
		reload = nil,
		wear = Wear.new(),
	}
end

function GunState.copy(state: State): State
	local copy = table.clone(state)
	copy.spares = table.clone(state.spares)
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
	-- It's the next round that gets stuck, so there has to be one.
	if Wear.fired(state.wear, gun, now) and state.chambered then
		state.wear.jammed = true
	end
	return true
end

local function bestSpare(state: State): number?
	local best: number? = nil
	for i, rounds in state.spares do
		if rounds > 0 and (best == nil or rounds > state.spares[best]) then
			best = i
		end
	end
	return best
end

function GunState.canReload(state: State): boolean
	if state.wear.jammed then
		return state.reload == nil
	end
	local best = bestSpare(state)
	return state.reload == nil and best ~= nil and (not state.chambered or state.spares[best] > state.mag)
end

function GunState.startReload(gun: Types.Gun, state: State, now: number): Reload?
	if not GunState.canReload(state) then
		return nil
	end
	local kind: Types.ReloadKind = if state.wear.jammed
		then "jam"
		elseif state.chambered then "loaded"
		else "empty"
	local reload: Reload = { kind = kind, startedAt = now, endsAt = now + gun.reloadTime[kind] }
	state.reload = reload
	return reload
end

-- Swaps the magazines once the time is up. A half-full magazine goes back to the
-- pouch; an empty one is dropped. Says what kind of reload it was.
function GunState.finishReload(state: State, now: number, early: number?): Types.ReloadKind?
	local reload = state.reload
	if reload == nil or now + (early or 0) < reload.endsAt then
		return nil
	end
	state.reload = nil
	if reload.kind == "jam" then
		state.wear.jammed = false
		state.chambered = state.mag > 0
		state.boltOpen = not state.chambered
		state.mag = math.max(0, state.mag - 1)
		return "jam"
	end
	local best = bestSpare(state)
	if best == nil then
		return nil
	end
	local fresh = table.remove(state.spares, best) :: number
	if state.mag > 0 then
		table.insert(state.spares, state.mag)
	end
	state.mag = fresh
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
