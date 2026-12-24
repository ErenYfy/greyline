--!strict
local harness = require("./harness")
local GunState = harness.shared("Guns/GunState")
local Guns = harness.shared("Guns")
local Projectile = harness.shared("Guns/Projectile")
local Recoil = harness.shared("View/Recoil")
local Vector3 = harness.Vector3

local gun = Guns.get("ar556_sentry")

local function auto()
	local state = GunState.new(gun, 3)
	state.mode = table.find(gun.modes, "auto")
	return state
end

return {
	["a full magazine and one in the chamber, then it locks open"] = function()
		local state, fired = auto(), 0
		for i = 1, 100 do
			if GunState.fire(gun, state, i) then
				fired += 1
			end
		end
		assert(fired == gun.magSize + 1, `{fired} shots`)
		assert(state.boltOpen and GunState.blocked(gun, state, 200) == "empty")
	end,
	["it fires at its own rate and no faster"] = function()
		local state, fired = auto(), 0
		state.mag = 1000
		for i = 0, 1999 do
			if GunState.fire(gun, state, i / 1000) then
				fired += 1
			end
		end
		harness.near(fired, 2 * gun.rpm / 60, 1)
	end,
	["shots sent early never add up to a faster gun"] = function()
		local state, fired = auto(), 0
		state.mag = 1000
		for i = 0, 4999 do
			if GunState.fire(gun, state, i / 1000, GunState.EARLY) then
				fired += 1
			end
		end
		local honest = 5 * gun.rpm / 60
		assert(fired <= honest + GunState.EARLY * gun.rpm / 60 + 1, `{fired} shots, honest is {honest}`)
	end,
	["safe means safe"] = function()
		local state = auto()
		state.mode = table.find(gun.modes, "safe")
		assert(not GunState.fire(gun, state, 1))
	end,
	["fire modes go round"] = function()
		local state, seen = auto(), {}
		for _ = 1, #gun.modes do
			seen[GunState.nextMode(gun, state)] = true
		end
		for _, mode in gun.modes do
			assert(seen[mode], mode)
		end
	end,
	["a loaded reload keeps the round in the chamber and the old magazine"] = function()
		local state = auto()
		for i = 1, 10 do
			GunState.fire(gun, state, i)
		end
		local before = GunState.rounds(state)
		local reload = GunState.startReload(gun, state, 20)
		assert(reload.kind == "loaded" and not GunState.fire(gun, state, 20.5))
		assert(not GunState.finishReload(state, 21))
		assert(GunState.finishReload(state, reload.endsAt))
		assert(GunState.rounds(state) == gun.magSize + 1)
		assert(#state.spares == 3 and table.find(state.spares, before - 1) ~= nil, "half-full magazine kept")
	end,
	["an empty reload chambers a round and drops the empty magazine"] = function()
		local state = auto()
		for i = 1, 40 do
			GunState.fire(gun, state, i)
		end
		local reload = GunState.startReload(gun, state, 50)
		assert(reload.kind == "empty" and GunState.finishReload(state, reload.endsAt))
		assert(GunState.rounds(state) == gun.magSize and state.chambered and not state.boltOpen)
		assert(#state.spares == 2)
	end,
	["no rounds appear out of nowhere"] = function()
		local state = auto()
		local function total()
			local n = GunState.rounds(state)
			for _, rounds in state.spares do
				n += rounds
			end
			return n
		end
		local start, fired, now = total(), 0, 0
		local random = 7
		while now < 600 do
			now += 0.1
			random = (random * 1103515245 + 12345) % 2147483648
			if random % 5 == 0 then
				GunState.startReload(gun, state, now)
			elseif GunState.fire(gun, state, now) then
				fired += 1
			end
			GunState.finishReload(state, now)
			assert(total() + fired == start, `{total()} + {fired} at {now}`)
		end
		assert(fired == start, "every round can be used")
		assert(not GunState.canReload(state))
	end,
	["a full gun doesn't reload"] = function()
		local state = GunState.new(gun, 3)
		assert(GunState.startReload(gun, state, 0) == nil)
	end,
	["bullets drop like real ones"] = function()
		local bullet = Projectile.new(Vector3.zero, Vector3.new(0, 0, -1), gun.muzzleSpeed)
		while bullet.position.Z > -300 * 3.57 do
			Projectile.step(bullet, Projectile.STEP)
		end
		-- 5.56 from a carbine falls about 60 to 90 cm over 300 m.
		local drop = -bullet.position.Y / 3.57
		assert(drop > 0.5 and drop < 1, `{drop} m`)
	end,
	["a bullet flies the same whatever the server's frame rate"] = function()
		local a = Projectile.new(Vector3.zero, Vector3.new(0, 0, -1), 3000)
		local b = Projectile.new(Vector3.zero, Vector3.new(0, 0, -1), 3000)
		for _ = 1, 60 do
			Projectile.step(a, 1 / 60)
		end
		for _ = 1, 240 do
			Projectile.step(b, 1 / 240)
		end
		harness.near((a.position - b.position).Magnitude, 0, 1)
	end,
	["recoil climbs, stays small and is the same every time"] = function()
		for _, any in Guns.list do
			local up = 0
			for i = 1, any.magSize do
				local kick, again =
					Recoil.shot(any.recoil, i, 0, "stand"), Recoil.shot(any.recoil, i, 0, "stand")
				assert(kick.climb == again.climb and kick.side == again.side)
				assert(kick.climb > 0 and math.deg(kick.climb) < 6 and math.abs(math.deg(kick.side)) < 3)
				assert(Recoil.shot(any.recoil, i, 1, "stand").climb < kick.climb, "aiming steadies the gun")
				assert(
					Recoil.shot(any.recoil, i, 0, "prone").climb
						< Recoil.shot(any.recoil, i, 0, "crouch").climb
				)
				up += kick.climb
			end
			assert(math.deg(up) < 45)
		end
	end,
}
