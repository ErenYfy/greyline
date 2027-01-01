--!strict
-- The lights on helmets. On, one shows everybody where the wearer is.
local HeadLight = {}

export type Light = {
	angle: number, -- degrees, the soft light around the beam
	wide: number, -- how bright that is
	narrow: number, -- how bright the beam in the middle is
	seen: number, -- how lit up the wearer is to enemies, 0 to 1
	at: CFrame?, -- from the head, when it isn't on the side of the helmet
	-- A miner's: enemies have it on all the time, it stays with what they look at,
	-- and it shines through the mist so that others see where that is.
	work: boolean?,
}

HeadLight.kinds = {
	-- Soft and close, for looking through crates.
	hp_light_duo = { angle = 95, wide = 1, narrow = 0.3, seen = 0.5 },
	-- Reaches far, with little around it.
	hp_light_k1 = { angle = 48, wide = 0.9, narrow = 3.2, seen = 0.75 },
	-- As bright as the one on a gun.
	hp_light_surge = { angle = 75, wide = 1.7, narrow = 3.6, seen = 0.9 },
	-- Old and yellow, in the middle of the forehead.
	helmet_miner = {
		angle = 58,
		wide = 0.7,
		narrow = 3.4,
		seen = 0.75,
		at = CFrame.new(-0.015, 0.487, -0.94),
		work = true,
	},
} :: { [string]: Light }

HeadLight.AT = CFrame.new(-0.86, 0.39, -0.45) -- on the left of the helmet, from the head

-- The mine's other hats carry the same lamp.
for _, id in { "helmet_miner_or", "helmet_miner_gn", "helmet_nightshift", "helmet_mine4" } do
	HeadLight.kinds[id] = HeadLight.kinds.helmet_miner
end

-- The light among these worn items.
function HeadLight.of(worn: { string }): string?
	for _, id in worn do
		if HeadLight.kinds[id] then
			return id
		end
	end
	return nil
end

-- How lit up someone is with this one on. `on` is their HeadLight attribute.
function HeadLight.seen(on: unknown): number
	local light = if type(on) == "string" then HeadLight.kinds[on] else nil
	return if light then light.seen else 0
end

return HeadLight
