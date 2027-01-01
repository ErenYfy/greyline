--!strict
-- Owns every gun: who holds what, how many rounds, and where each bullet lands.
-- Clients only ask; every ask is checked here.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ballistics = require(ReplicatedStorage.Shared.Guns.Ballistics)
local Carry = require("./Carry")
local GunState = require(ReplicatedStorage.Shared.Guns.GunState)
local GunLoad = require(ReplicatedStorage.Shared.Inventory.GunLoad)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Items = require(ReplicatedStorage.Shared.Items)
local Lamps = require(ReplicatedStorage.Shared.Guns.Lamps)
local Loading = require(ReplicatedStorage.Shared.Guns.Loading)
local Mastery = require(ReplicatedStorage.Shared.Progress.Mastery)
local Near = require("./Near")
local Net = require(ReplicatedStorage.Shared.Net)
local Pierce = require(ReplicatedStorage.Shared.Guns.Pierce)
local Projectile = require(ReplicatedStorage.Shared.Guns.Projectile)
local Punch = require(ReplicatedStorage.Shared.Guns.Punch)
local Progress = require("./Progress")
local Rewind = require("./Rewind")
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require("./Saves")
local Validate = require(ReplicatedStorage.Shared.Core.Validate)
local Wear = require(ReplicatedStorage.Shared.Guns.Wear)

export type Hit = {
	by: Model, -- the character that fired, player or enemy
	shooter: Player?,
	gun: Guns.Gun,
	ammo: Items.Def, -- the round that was fired
	result: RaycastResult,
	direction: Vector3,
	speed: number,
}

-- The state counts rounds; the item says which rounds they are.
type Holder = {
	gun: Guns.Gun,
	whole: boolean, -- has every part it needs to fire
	look: string,
	state: GunState.State,
	item: Items.Item,
	person: Items.Item,
	up: number, -- when it was up after it was taken
	busy: number, -- until when a magazine from the inventory is still going in
}
type Flight = {
	by: Model,
	shooter: Player?,
	gun: Guns.Gun,
	ammo: Items.Def,
	bullet: Projectile.Projectile,
	params: RaycastParams,
	through: number, -- things it went through so far
	eye: Vector3, -- where it started
	back: number, -- seconds ago the shooter saw the others
}

local GunServer = {}

local DRAW_TIME = 0.25 -- seconds before a gun that was just taken up can fire
local MUZZLE_REACH = 6 -- studs from the head, more than any gun plus a laggy step
local LATE = 0.25 -- seconds the second press of a fast reload may come late over the network
local BESIDE = 3 -- studs the muzzle may be off the line from the head; further, it shoots from the head
-- Seconds after somebody died in which a shot of theirs may still come in: fired
-- before they knew, and only late because of the network. Without it, whoever has
-- the faster connection wins every time two shoot at once.
local LAST = 0.15
-- Seconds a shot waits when it comes before the gun can fire again. One lost packet
-- holds up a whole burst, and then all of it arrives together: every round still
-- goes, but never faster than the gun.
local WAITS = 0.6
local QUIET = 0.6 -- seconds without a shot or a reload until they are told how the gun is
local holders: { [Player]: Holder } = {}
local asks: { [Player]: { count: number, at: number, told: boolean } } = {}
local lines: { [Player]: number } = {} -- until when the shots that wait take
local fallen: { [Player]: { holder: Holder, character: Model, eye: Vector3, till: number } } = {}
local flights: { Flight } = {}
local listeners: { (hit: Hit) -> () } = {}
local pathListeners: { (from: Vector3, to: Vector3) -> () } = {}
local users: { (player: Player, dropped: Items.Item?) -> () } = {}
local shotListeners: { (by: Model, gun: Guns.Gun, origin: Vector3, direction: Vector3, loud: number) -> () } =
	{}
local askListeners: { (player: Player, direction: Vector3) -> () } = {}
local lowered: { [Player]: boolean } = {}
-- How hot and worn each gun was when it was last held.
local wears: { [Items.Item]: Wear.Wear } = setmetatable({}, { __mode = "k" }) :: any
-- Where the selector of each gun was left.
local modes: { [Items.Item]: number } = setmetatable({}, { __mode = "k" }) :: any
-- The lights and lasers each gun was left with.
local lamps: { [Items.Item]: Lamps.Mode } = setmetatable({}, { __mode = "k" }) :: any
-- The magazine each gun was last seen with in somebody's hands.
local fitted: { [Items.Item]: string } = setmetatable({}, { __mode = "k" }) :: any
local limits = {
	fire = RateLimiter.new(25, 10),
	other = RateLimiter.new(6, 6),
}
local scatter = Random.new()

-- Called for everything a bullet hits, the board it went through and then
-- whoever stood behind it. Health, targets and lamps all use this.
function GunServer.onHit(listener: (hit: Hit) -> ())
	table.insert(listeners, listener)
end

-- Called for every piece of a bullet's way, for things rays don't hit.
function GunServer.onPath(listener: (from: Vector3, to: Vector3) -> ())
	table.insert(pathListeners, listener)
end

-- `heard` is how much of what they did with it is in there, see settle.
local function tell(player: Player, heard: number?)
	local holder = holders[player]
	if holder == nil then
		Net.event("GunState"):FireClient(player, nil, nil, nil, nil, heard)
		return
	end
	local reload = holder.state.reload
	local now = os.clock()
	local left = if reload then math.max(0, reload.endsAt - now) else nil
	local state = GunState.copy(holder.state)
	state.wear.heat = Wear.heat(state.wear, now) -- their clock isn't ours
	state.nextShotAt = math.max(0, holder.busy - now) -- and here only what is left of it
	Net.event("GunState"):FireClient(player, holder.gun.id, state, left, holder.item.uid, heard)
end

-- Called when shooting or reloading changed what someone carries. `dropped` is
-- a magazine that had no place to go back to or was let go, or a round that was
-- cleared out.
function GunServer.onUse(listener: (player: Player, dropped: Items.Item?) -> ())
	table.insert(users, listener)
end

local function used(player: Player, dropped: Items.Item?)
	for _, listener in users do
		task.spawn(listener, player, dropped)
	end
end

-- The gun with what its parts do, and whether it can fire.
local function build(item: Items.Item): (Guns.Gun, boolean)
	local def = Items.get(item.id)
	local base = assert(def and def.gun and Guns.get(def.gun), `{item.id} is no gun`)
	local built = Gunsmith.gun(item)
	return built or base, built ~= nil
end

-- Everyone sees the lamps of the gun in the hands, if it still has them.
local function shine(player: Player, holder: Holder?)
	if player.Character == nil then
		return
	end
	local mode: Lamps.Mode? = if holder then lamps[holder.item] else nil
	if holder and mode and table.find(Lamps.modes(Lamps.of(holder.item, holder.gun)), mode) == nil then
		mode = nil
	end
	player.Character:SetAttribute("Lamps", if mode ~= "off" then mode else nil)
end

-- A magazine put in from the inventory takes as long as a reload, so nobody is
-- faster with the mouse than with the key. Seconds the gun can't fire.
local function newMagazine(holder: Holder, chambered: boolean): number
	local magazine = GunLoad.magazine(holder.item)
	local now, before = if magazine then magazine.uid else "", fitted[holder.item]
	fitted[holder.item] = now
	if before == nil or before == now or magazine == nil then
		return 0
	end
	local kind: Guns.ReloadKind = if chambered then "loaded" else "empty"
	return Loading.length(holder.gun.reloadTime, kind, holder.state.heft) * holder.state.skill
end

-- Puts a gun in someone's hands. The item has to be somewhere on the person.
function GunServer.hold(player: Player, person: Items.Item, item: Items.Item)
	local gun, whole = build(item)
	local state = GunLoad.state(gun, person, item, nil)
	state.mode = modes[item] or state.mode
	state.nextShotAt = os.clock() + DRAW_TIME
	local progress = Progress.of(player)
	state.skill = Mastery.time(progress and progress.record, item.id)
	local wear = wears[item]
	if wear then
		wear.condition = state.wear.condition
		wear.jammed = if state.chambered then wear.jammed else nil
		state.wear = wear
	else
		Wear.roll(state.wear, scatter:NextNumber(), scatter:NextNumber())
		wears[item] = state.wear
	end
	holders[player] = {
		gun = gun,
		whole = whole,
		look = Gunsmith.look(item),
		item = item,
		person = person,
		state = state,
		up = state.nextShotAt,
		busy = 0,
	}
	local wait = newMagazine(holders[player], state.chambered)
	if wait > 0 then
		holders[player].busy = os.clock() + wait
		state.nextShotAt = math.max(state.nextShotAt, holders[player].busy)
	end
	lines[player] = nil
	if player.Character then
		Carry.arm(player.Character, item)
		player.Character:SetAttribute("Holding", item.id)
	end
	shine(player, holders[player])
	tell(player)
end

-- Someone moved things around in their inventory: count again.
function GunServer.refresh(player: Player)
	local holder = holders[player]
	if holder then
		local look = Gunsmith.look(holder.item)
		if look ~= holder.look then
			holder.look = look
			holder.gun, holder.whole = build(holder.item)
			if player.Character then
				Carry.arm(player.Character, holder.item)
			end
			shine(player, holder)
		end
		local chambered = holder.state.chambered
		holder.state = GunLoad.state(holder.gun, holder.person, holder.item, holder.state)
		local wait = newMagazine(holder, chambered)
		if wait > 0 then
			holder.busy = os.clock() + wait
			holder.state.nextShotAt = math.max(holder.state.nextShotAt, holder.busy)
		end
		tell(player)
	end
end

function GunServer.busy(player: Player): boolean
	return lowered[player] == true
end

function GunServer.held(player: Player): Items.Item?
	local holder = holders[player]
	return holder and holder.item
end

-- Hands are busy with something else, so no shooting or reloading.
function GunServer.lower(player: Player, down: boolean)
	lowered[player] = if down then true else nil
	local holder = holders[player]
	if down and holder and holder.state.reload then
		GunState.cancelReload(holder.state)
		tell(player)
	end
end

local function finishReload(player: Player, holder: Holder, now: number, early: number?)
	local kind = GunState.finishReload(holder.gun, holder.state, now, early)
	if kind == nil then
		return
	end
	local dropped: { Items.Item } = {}
	for _, round in GunLoad.clear(holder.item, kind) do
		if Items.get(round) then
			local out = Inventory.new(round, Saves.newUid())
			out.issued = holder.item.issued
			table.insert(dropped, out)
		end
	end
	local old = GunLoad.finish(kind, holder.person, holder.item)
	local magazine = GunLoad.magazine(holder.item)
	fitted[holder.item] = if magazine then magazine.uid else ""
	if old then
		table.insert(dropped, old)
	end
	holder.state = GunLoad.state(holder.gun, holder.person, holder.item, holder.state)
	used(player, dropped[1])
	for i = 2, #dropped do
		used(player, dropped[i])
	end
end

-- Everybody sees which move it is and how long this one takes.
local function showReload(character: Model, reload: GunState.Reload?)
	if reload then
		character:SetAttribute("ReloadTime", math.round((reload.endsAt - reload.startedAt) * 100) / 100)
	end
	character:SetAttribute("Reloading", if reload then reload.kind else nil)
end
GunServer.showReload = showReload

-- They died with this gun in their hands.
function GunServer.fall(player: Player)
	local holder, character = holders[player], player.Character
	local eye = character and character:FindFirstChild("Head") :: BasePart?
	if holder and character and eye and not lowered[player] then
		fallen[player] = {
			holder = holder,
			character = character,
			eye = eye.Position,
			till = os.clock() + math.min(LAST, player:GetNetworkPing() + 0.03),
		}
	end
	GunServer.take(player)
end

function GunServer.take(player: Player)
	if holders[player] then
		holders[player] = nil
		if player.Character then
			player.Character:SetAttribute("Holding", nil)
			player.Character:SetAttribute("Lamps", nil)
			player.Character:SetAttribute("Reloading", nil)
		end
		tell(player)
	end
end

local function head(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character == nil or humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("Head") :: BasePart?
end

-- A little random error inside the gun's own accuracy.
local function spread(direction: Vector3, degrees: number): Vector3
	local angle = math.rad(degrees) * math.sqrt(scatter:NextNumber())
	local around = scatter:NextNumber() * 2 * math.pi
	local frame = CFrame.lookAt(Vector3.zero, direction)
		* CFrame.Angles(0, 0, around)
		* CFrame.Angles(angle, 0, 0)
	return frame.LookVector
end

-- Sends one bullet on its way and lets everyone see and hear it.
local function launch(
	by: Model,
	shooter: Player?,
	gun: Guns.Gun,
	ammo: Items.Def,
	origin: Vector3,
	direction: Vector3,
	wide: number,
	back: number
)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	-- Bodies are looked up in Rewind. There the root part, which stays upright over
	-- somebody who lies down, stops nothing.
	local ignored: { Instance } = Rewind.bodies()
	table.insert(ignored, by)
	params.FilterDescendantsInstances = ignored
	local pellets = if ammo.ammo then ammo.ammo.pellets or 1 else 1
	local scatters = gun.spread * wide + (if ammo.ammo then ammo.ammo.scatter or 0 else 0)
	local aim = spread(direction, gun.spread * wide)
	local share = if ammo.ammo then ammo.ammo.speed else 1
	local speed = gun.muzzleSpeed * share
	local drag = Ballistics.drag(gun, speed)
	local loud = Ballistics.loud(gun, share)
	for _ = 1, pellets do
		table.insert(flights, {
			by = by,
			shooter = shooter,
			gun = gun,
			ammo = ammo,
			bullet = Projectile.new(
				origin,
				if pellets == 1 then aim else spread(direction, scatters),
				speed,
				drag
			),
			params = params,
			through = 0,
			eye = origin,
			back = back,
		})
	end
	for _, other in Players:GetPlayers() do
		local ear = if other ~= shooter then Near.position(other) else nil
		local from = ear and Near.shot(gun, loud, origin, aim, ear)
		if from then
			Net.event("GunFire"):FireClient(other, by, gun.id, from, aim, loud, speed, ammo.id, gun.device)
		end
	end
	for _, listener in shotListeners do
		task.spawn(listener, by, gun, origin, aim, loud)
	end
end

-- One shot from someone who isn't a player.
function GunServer.shoot(by: Model, gun: Guns.Gun, ammoId: string, origin: Vector3, direction: Vector3)
	launch(by, nil, gun, assert(Items.get(ammoId), `no ammo {ammoId}`), origin, direction, 1, 0)
end

-- Called after every shot, from players and enemies.
function GunServer.onShot(listener: (
	by: Model,
	gun: Guns.Gun,
	origin: Vector3,
	direction: Vector3,
	loud: number
) -> ())
	table.insert(shotListeners, listener)
end

-- Called with every shot a player fires, as their client aimed it.
function GunServer.onAsk(listener: (player: Player, direction: Vector3) -> ())
	table.insert(askListeners, listener)
end

local function shoot(
	player: Player,
	character: Model,
	holder: Holder,
	eye: Vector3,
	start: Vector3,
	aim: Vector3,
	back: number
)
	local now = os.clock()
	-- The reload may be done on the player's side a moment before it is here.
	finishReload(player, holder, now, GunState.EARLY)
	if not GunState.fire(holder.gun, holder.state, now, GunState.EARLY) then
		tell(player)
		return
	end
	local ammo = assert(GunLoad.fire(holder.item), "the gun and its item don't agree")
	holder.item.durability = holder.state.wear.condition
	if holder.state.wear.jammed then
		-- Tells them when the next one comes, too.
		Wear.roll(holder.state.wear, scatter:NextNumber(), scatter:NextNumber())
		tell(player)
	end
	used(player, nil)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	if workspace:Raycast(eye, start - eye, params) then
		return -- the muzzle is on the other side of a wall
	end
	-- Nobody shoots round a corner they stand behind.
	local out = start - eye
	if (out - aim * out:Dot(aim)).Magnitude > BESIDE then
		start = eye
	end
	for _, listener in askListeners do
		task.spawn(listener, player, aim)
	end
	launch(character, player, holder.gun, ammo, start, aim, Wear.spread(holder.state.wear, now), back)
end

-- `seen` is who they aimed at and `place` where their screen drew that body.
local function onFire(player: Player, origin: unknown, direction: unknown, seen: unknown, place: unknown)
	local now = os.clock()
	if not limits.fire:allow(player, now) then
		return
	end
	local holder, from = holders[player], head(player)
	local character, seat: Vector3? = player.Character :: Model, if from then from.Position else nil
	local last = fallen[player]
	-- The dead finish no reload, or what they let fall would be lost.
	if last and holder == nil and now <= last.till and last.holder.state.reload == nil then
		holder, character, seat = last.holder, last.character, last.eye
	end
	if holder == nil or seat == nil or lowered[player] or not holder.whole then
		return
	end
	local eye = seat :: Vector3
	if not Validate.position(origin, eye, MUZZLE_REACH) or not Validate.direction(direction) then
		return
	end
	local start, aim = origin :: Vector3, direction :: Vector3
	local back = Rewind.back(player, seen, place)
	local due = math.max(holder.state.nextShotAt, lines[player] or 0) - GunState.EARLY
	local drawing = holder.state.nextShotAt == holder.up
	if due <= now or drawing or due > now + WAITS or holder.state.reload ~= nil then
		shoot(player, character, holder, eye, start, aim, back)
		return
	end
	lines[player] = due + GunState.EARLY + 60 / holder.gun.rpm
	task.delay(due - now, function()
		if holders[player] ~= holder or player.Character ~= character or lowered[player] then
			return
		end
		-- Nobody empties a gun out of cover by sending all of it at once.
		local waited = os.clock() - now
		if waited > Rewind.FAIR and Rewind.hidden(character, start) then
			tell(player)
			return
		end
		shoot(player, character, holder, eye, start, aim, Rewind.later(back, waited))
	end)
end

-- `jammed` is what the player saw: racking a gun and reloading it aren't the
-- same. "stop" closes a gun that is being loaded round by round, "fast" lets the
-- magazine fall that is being changed.
local function onReload(player: Player, jammed: unknown)
	local now = os.clock()
	local holder = holders[player]
	if holder == nil or head(player) == nil or lowered[player] or not limits.other:allow(player, now) then
		return
	end
	if jammed == "stop" then
		GunState.stop(holder.gun, holder.state, now)
		tell(player)
		return
	end
	if jammed == "fast" then
		GunState.hurry(holder.gun, holder.state, now, LATE)
		tell(player)
		return
	end
	if
		(holder.state.wear.jammed ~= nil) ~= (jammed == true)
		or GunState.startReload(holder.gun, holder.state, now) == nil
	then
		tell(player)
	end
end

local function onMode(player: Player)
	local holder = holders[player]
	if holder == nil or head(player) == nil then
		return
	end
	if not limits.other:allow(player, os.clock()) or holder.state.reload ~= nil then
		tell(player)
		return
	end
	GunState.nextMode(holder.gun, holder.state)
	modes[holder.item] = holder.state.mode
end

local function onLamps(player: Player, mode: unknown)
	local holder = holders[player]
	if holder == nil or head(player) == nil or not limits.other:allow(player, os.clock()) then
		return
	end
	if type(mode) == "string" and #mode < 10 then
		lamps[holder.item] = mode :: any -- one the gun hasn't got counts as off
		shine(player, holder)
	end
end

-- People always stop a bullet, whatever they wear or carry.
local function someone(part: Instance): boolean
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if model:FindFirstChildOfClass("Humanoid") then
			return true
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return false
end

-- Where it comes out of what it hit and goes on slower, if it does.
local function pierce(flight: Flight, result: RaycastResult, direction: Vector3): boolean
	local round, bullet = flight.ammo.ammo, flight.bullet
	if round == nil or flight.through >= Pierce.MOST then
		return false
	end
	local speed = math.clamp(bullet.velocity.Magnitude / (flight.gun.muzzleSpeed * round.speed), 0, 1)
	local way = Punch.through(result, direction, round.penetration, speed)
	if way == nil then
		return false
	end
	flight.through += 1
	Projectile.leave(bullet, way.out.Position + direction * 0.02, way.share)
	return true
end

local function fly(flight: Flight, dt: number): boolean
	local left = dt
	while left > 0 do
		local step = math.min(left, Projectile.STEP)
		left -= step
		local from, move = Projectile.step(flight.bullet, step)
		local result: RaycastResult? =
			Rewind.cast(flight.by, flight.eye, from, move, flight.back, flight.params) :: any
		local to = if result then result.Position else from + move
		for _, listener in pathListeners do
			listener(from, to)
		end
		if result then
			local hit: Hit = {
				by = flight.by,
				shooter = flight.shooter,
				gun = flight.gun,
				ammo = flight.ammo,
				result = result,
				direction = move.Unit,
				speed = flight.bullet.velocity.Magnitude,
			}
			-- Asked first: whoever dies of it may be gone right after.
			local body = someone(result.Instance)
			for _, listener in listeners do
				task.spawn(listener, hit)
			end
			if body or not pierce(flight, result, move.Unit) then
				return false
			end
		end
	end
	return not Projectile.spent(flight.bullet)
end

-- Their screen shows a shot or a reload before it is here, and what was said
-- meanwhile knew nothing of it. So once it is quiet, they are told how it really
-- is, with the count of all they asked for: if more is on its way, it's old again.
local function listen(name: "GunFire" | "GunReload" | "GunMode")
	Net.event(name).OnServerEvent:Connect(function(player: Player)
		local ask = asks[player] or { count = 0, at = 0, told = false }
		asks[player] = ask
		ask.count, ask.at, ask.told = ask.count + 1, os.clock(), false
	end)
end

local function settle(player: Player, now: number)
	local ask, holder = asks[player], holders[player]
	if ask == nil or ask.told or now - ask.at < QUIET then
		return
	elseif
		holder and (holder.state.reload or now < math.max(holder.state.nextShotAt, lines[player] or 0))
	then
		return -- or the move on their screen would jump
	end
	ask.told = true
	tell(player, ask.count)
end

function GunServer.start()
	for _, name in { "GunFire", "GunReload", "GunMode" } :: { any } do
		listen(name)
	end
	Net.event("GunFire").OnServerEvent:Connect(onFire)
	Net.event("GunReload").OnServerEvent:Connect(onReload)
	Net.event("GunMode").OnServerEvent:Connect(onMode)
	Net.event("GunLamps").OnServerEvent:Connect(onLamps)
	Players.PlayerRemoving:Connect(function(player)
		holders[player] = nil
		fallen[player], lines[player], asks[player] = nil, nil, nil
		lowered[player] = nil
		limits.fire:forget(player)
		limits.other:forget(player)
	end)
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for player, holder in holders do
			-- What the dead let go of would be lost.
			if head(player) then
				finishReload(player, holder, now)
			end
			if player.Character then
				showReload(player.Character, holder.state.reload)
			end
		end
		for player in asks do
			settle(player, now)
		end
		for i = #flights, 1, -1 do
			if not fly(flights[i], dt) then
				table.remove(flights, i)
			end
		end
	end)
end

return GunServer
