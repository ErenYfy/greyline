--!strict
-- The sorts of enemies. Everything that makes one different from another is here.
local Senses = require("./Senses")

export type Skill = {
	reaction: number, -- seconds from seeing someone to the first shot
	wild: number, -- degrees off when it first brings the gun up
	steady: number, -- degrees off once settled
	settle: number, -- seconds to get most of the way from one to the other
	kick: number, -- degrees added per shot
	turn: number, -- degrees per second
	burst: number, -- most rounds in one go
	pause: number, -- seconds between bursts
	head: number, -- how often it goes for the head, 0 to 1
}

export type Kind = {
	id: string,
	skills: { string }, -- from the quiet edge of the map to the dangerous middle
	eyes: Senses.Eyes,
	bold: number, -- 0 stays back, 1 keeps coming
	nerve: number, -- share of health at which it breaks off
	breaks: number, -- how often that is the end of its courage: it gives up or runs, 0 to 1
	curious: number, -- studs it will go to look at a noise
	leash: number?, -- never further than this from home
	heals: number, -- times it can patch itself up
	guns: { string },
	uniforms: { string },
	grenades: { number }, -- how many it carries on average, quiet to dangerous
	price: { number }, -- what its gear is worth, quiet to dangerous
}

local skills: { [string]: Skill } = {
	rookie = {
		reaction = 1,
		wild = 7,
		steady = 1.7,
		settle = 1.1,
		kick = 0.55,
		turn = 170,
		burst = 3,
		pause = 1.1,
		head = 0.04,
	},
	regular = {
		reaction = 0.75,
		wild = 5.5,
		steady = 1.15,
		settle = 0.9,
		kick = 0.4,
		turn = 220,
		burst = 4,
		pause = 0.85,
		head = 0.08,
	},
	veteran = {
		reaction = 0.55,
		wild = 4.2,
		steady = 0.8,
		settle = 0.7,
		kick = 0.28,
		turn = 280,
		burst = 5,
		pause = 0.65,
		head = 0.15,
	},
}

local kinds: { [string]: Kind } = {
	drifter = {
		id = "drifter",
		skills = { "rookie", "regular", "veteran" },
		eyes = { range = 360, angle = 120, close = 7, ears = 1 },
		bold = 0.4,
		nerve = 0.35,
		breaks = 0.5,
		curious = 320,
		heals = 1,
		guns = { "ar556_sentry" },
		uniforms = { "uniform_drifter_hoodie", "uniform_drifter_tracksuit", "uniform_drifter_work" },
		grenades = { 0.15, 1 },
		price = { 8000, 60000 },
	},
	guard = {
		id = "guard",
		skills = { "regular", "veteran" },
		eyes = { range = 420, angle = 130, close = 9, ears = 1.1 },
		bold = 0.35,
		nerve = 0.2,
		breaks = 0,
		curious = 160,
		leash = 170,
		heals = 1,
		guns = { "ar556_sentry" },
		uniforms = { "uniform_drifter_work" },
		grenades = { 0.8, 1.2 },
		price = { 60000, 90000 },
	},
	foreman = {
		id = "foreman",
		skills = { "veteran" },
		eyes = { range = 420, angle = 130, close = 11, ears = 1.2 },
		bold = 1,
		nerve = 0.15,
		breaks = 0,
		curious = 160,
		leash = 230,
		heals = 3,
		guns = { "ar556_sentry" },
		uniforms = { "uniform_combat_black" },
		grenades = { 3, 3 },
		price = { 160000, 160000 },
	},
}

local Kinds = {}

Kinds.skills = skills
Kinds.all = kinds

function Kinds.get(id: string): Kind
	return assert(kinds[id], `no enemy kind {id}`)
end

-- More dangerous places have better shots, with some luck either way.
function Kinds.skill(kind: Kind, danger: number, random: () -> number): Skill
	local place = math.clamp(danger + (random() - 0.5) * 0.5, 0, 0.999)
	return skills[kind.skills[math.floor(place * #kind.skills) + 1]]
end

return Kinds
