--!strict
-- What sort of person an enemy is: how it takes a shot, a dead friend, a wait.
-- Kinds says who has which. How well somebody shoots is a Skill; `react`, `wild`,
-- `burst` and `pause` are times that.
export type Character = {
	react: number,
	wild: number, -- how far off the first shots are
	burst: number,
	pause: number,
	freezes: number, -- how often it just crouches there when a fight starts with a shot at it, 0 to 1
	startled: number, -- seconds it stares at a friend who drops dead. 0 doesn't care
	-- And what then, shares of 1. Whoever does none of it fights on.
	runs: number,
	raves: number, -- goes straight for whoever did it
	hides: number, -- keeps its head down for a while
	leaves: number, -- how often it goes home when it's the last one, or they are too many
	switches: number, -- how often it comes up somewhere else than the last time, 0 to 1
	flinches: number, -- how often a near miss sends it back down
	reloads: number, -- share of a magazine below which it takes a new one behind cover. 0 forgets
	looks: number, -- places it looks into when it has lost someone
	rounds: number, -- times it starts that over, further out
	stalks: boolean, -- walks up to a corner slowly
	apart: number, -- how loosely it walks with friends; below 1 they bunch up
	calls: number, -- seconds between two shouts
	signs: number, -- with the hand, as nobody says a word: 0 none, 1 points at people, 2 also waves friends on
	-- What a player can learn about them (Natures): "crew" waits for a signal and
	-- comes all at once, "wary" gives way to whoever walks up to it.
	habit: ("crew" | "wary")?,
	idles: { [string]: number }, -- what it does while it waits, by how often (Idle)
}

local Characters = {}

local all: { [string]: Character } = {
	-- Knows how to shoot, and would rather live.
	ordinary = {
		react = 1,
		wild = 1,
		burst = 1,
		pause = 1,
		freezes = 0.08,
		startled = 0.7,
		runs = 0.2,
		raves = 0.15,
		hides = 0.3,
		leaves = 0.35,
		switches = 0.35,
		flinches = 0.12,
		reloads = 0.6,
		looks = 5,
		rounds = 1,
		stalks = true,
		apart = 1,
		calls = 6,
		signs = 1,
		habit = "wary",
		idles = { look = 4, lean = 3, talk = 3, gun = 2, crouch = 1, road = 2 },
	},
	-- Never shot at anybody before the mine closed.
	clumsy = {
		react = 1.3,
		wild = 1.35,
		burst = 1.4,
		pause = 1.15,
		freezes = 0.35,
		startled = 1.5,
		runs = 0.35,
		raves = 0.2,
		hides = 0.25,
		leaves = 0.5,
		switches = 0,
		flinches = 0.25,
		reloads = 0,
		looks = 3,
		rounds = 0,
		stalks = false,
		apart = 0.55,
		calls = 3.5,
		signs = 0,
		habit = "crew",
		idles = { look = 2, lean = 4, talk = 5, crouch = 3, road = 1 },
	},
	-- Has done this for years.
	trained = {
		react = 1,
		wild = 1,
		burst = 0.85,
		pause = 0.9,
		freezes = 0,
		startled = 0.3,
		runs = 0,
		raves = 0,
		hides = 0.1,
		leaves = 0,
		switches = 0.5,
		flinches = 0.05,
		reloads = 0.7,
		looks = 6,
		rounds = 1,
		stalks = true,
		apart = 1.2,
		calls = 4,
		signs = 2,
		idles = { look = 4, gun = 3, crouch = 2, road = 4 },
	},
	-- Somebody with a name, or paid by one. Nothing gets to them.
	firm = {
		react = 1,
		wild = 1,
		burst = 1,
		pause = 1,
		freezes = 0,
		startled = 0,
		runs = 0,
		raves = 0,
		hides = 0,
		leaves = 0,
		switches = 0.5,
		flinches = 0.1,
		reloads = 0.6,
		looks = 5,
		rounds = 1,
		stalks = true,
		apart = 1,
		calls = 6,
		signs = 2,
		idles = { look = 4, gun = 1, road = 2 },
	},
	-- Never says a word and never stands in the open for long.
	silent = {
		react = 1.15,
		wild = 1.2,
		burst = 0.8,
		pause = 1.1,
		freezes = 0,
		startled = 0,
		runs = 0,
		raves = 0,
		hides = 0,
		leaves = 0,
		switches = 1,
		flinches = 0.3,
		reloads = 0.6,
		looks = 6,
		rounds = 1,
		stalks = true,
		apart = 1.6,
		calls = 60,
		signs = 0,
		idles = { look = 2, crouch = 6 },
	},
}

Characters.all = all

function Characters.get(id: string?): Character
	return assert(all[id or "ordinary"], `no character {id}`)
end

return Characters
