--!strict
-- Owns every gun: who holds what, how many rounds, and where each bullet lands.
-- Clients only ask; every ask is checked here.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GunState = require(ReplicatedStorage.Shared.Guns.GunState)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Net = require(ReplicatedStorage.Shared.Net)
local Projectile = require(ReplicatedStorage.Shared.Guns.Projectile)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

export type Hit = { shooter: Player, gun: Guns.Gun, result: RaycastResult, direction: Vector3, speed: number }

type Holder = { gun: Guns.Gun, state: GunState.State }
type Flight = { shooter: Player, gun: Guns.Gun, bullet: Projectile.Projectile, params: RaycastParams }

local GunServer = {}

local MUZZLE_REACH = 6 -- studs from the head, more than any gun plus a laggy step
local holders: { [Player]: Holder } = {}
local flights: { Flight } = {}
local listeners: { (hit: Hit) -> () } = {}
local limits = {
	fire = RateLimiter.new(25, 10),
	other = RateLimiter.new(6, 6),
}
local scatter = Random.new()

-- Called for everything a bullet hits. Health, targets and glass all use this.
function GunServer.onHit(listener: (hit: Hit) -> ())
	table.insert(listeners, listener)
end

local function tell(player: Player)
	local holder = holders[player]
	if holder == nil then
		Net.event("GunState"):FireClient(player, nil)
		return
	end
	local reload = holder.state.reload
	local left = if reload then math.max(0, reload.endsAt - os.clock()) else nil
	Net.event("GunState"):FireClient(player, holder.gun.id, GunState.copy(holder.state), left)
end

function GunServer.give(player: Player, id: string, spareMags: number)
	local gun = assert(Guns.get(id), `no gun {id}`)
	holders[player] = { gun = gun, state = GunState.new(gun, spareMags) }
	tell(player)
end

function GunServer.take(player: Player)
	if holders[player] then
		holders[player] = nil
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

local function onFire(player: Player, origin: unknown, direction: unknown)
	local now = os.clock()
	if not limits.fire:allow(player, now) then
		return
	end
	local holder, from = holders[player], head(player)
	if holder == nil or from == nil then
		return
	end
	if not Validate.position(origin, from.Position, MUZZLE_REACH) or not Validate.direction(direction) then
		return
	end
	-- The reload may be done on the player's side a moment before it is here.
	GunState.finishReload(holder.gun, holder.state, now, GunState.EARLY)
	if not GunState.fire(holder.gun, holder.state, now, GunState.EARLY) then
		tell(player)
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: any }
	local start, aim = origin :: Vector3, direction :: Vector3
	if workspace:Raycast(from.Position, start - from.Position, params) then
		return -- the muzzle is on the other side of a wall
	end
	aim = spread(aim, holder.gun.spread)
	table.insert(flights, {
		shooter = player,
		gun = holder.gun,
		bullet = Projectile.new(start, aim, holder.gun.muzzleSpeed),
		params = params,
	})
	for _, other in Players:GetPlayers() do
		if other ~= player then
			Net.event("GunFire"):FireClient(other, player, holder.gun.id, start, aim)
		end
	end
end

local function onReload(player: Player)
	local now = os.clock()
	local holder = holders[player]
	if holder == nil or head(player) == nil or not limits.other:allow(player, now) then
		return
	end
	if GunState.startReload(holder.gun, holder.state, now) == nil then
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
end

local function fly(flight: Flight, dt: number): boolean
	local left = dt
	while left > 0 do
		local step = math.min(left, Projectile.STEP)
		left -= step
		local from, move = Projectile.step(flight.bullet, step)
		local result = workspace:Raycast(from, move, flight.params)
		if result then
			local hit: Hit = {
				shooter = flight.shooter,
				gun = flight.gun,
				result = result,
				direction = move.Unit,
				speed = flight.bullet.velocity.Magnitude,
			}
			for _, listener in listeners do
				task.spawn(listener, hit)
			end
			return false
		end
	end
	return not Projectile.spent(flight.bullet)
end

function GunServer.start()
	Net.event("GunFire").OnServerEvent:Connect(onFire)
	Net.event("GunReload").OnServerEvent:Connect(onReload)
	Net.event("GunMode").OnServerEvent:Connect(onMode)
	Players.PlayerRemoving:Connect(function(player)
		holders[player] = nil
		limits.fire:forget(player)
		limits.other:forget(player)
	end)
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for _, holder in holders do
			GunState.finishReload(holder.gun, holder.state, now)
		end
		for i = #flights, 1, -1 do
			if not fly(flights[i], dt) then
				table.remove(flights, i)
			end
		end
	end)
end

return GunServer
