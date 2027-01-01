--!strict
-- Worn things that also have a light model (the shelf WearLite): the same pieces,
-- size and pictures with a third of the triangles. Somebody a few steps away wears
-- that one (client/Nearby), up close everybody has the full one.
local LIGHT: { [string]: boolean } = {
	helmet_miner = true,
	helmet_miner_or = true,
	helmet_miner_gn = true,
	helmet_mine4 = true,
	helmet_nightshift = true,
	uniform_miner = true,
	uniform_miner_or = true,
	uniform_miner_br = true,
	uniform_cordon_coat = true,
	uniform_cordon_coat_gy = true,
}

return LIGHT
