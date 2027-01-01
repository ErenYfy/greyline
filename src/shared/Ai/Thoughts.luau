--!strict
-- What goes on in an enemy's head, as plain data, and the small tools that Mind
-- and Natures both use.
local Characters = require("./Characters")
local Cover = require("./Cover")
local Kinds = require("./Kinds")
local Memory = require("./Memory")
local Places = require("./Places")
local Squad = require("./Squad")

export type World = Cover.Map & {
	now: number,
	random: () -> number,
	dark: boolean?, -- night outside
	-- A place to walk to while nothing is going on.
	patrol: () -> Vector3?,
	-- A body close by that nobody is busy with and this one hasn't searched yet.
	body: () -> Vector3?,
	-- Doors, windows and stairs on this floor, nearest first.
	places: ((at: Vector3, reach: number) -> { Places.Place })?,
	-- Whether nothing but a thin door is between two places.
	thin: ((from: Vector3, to: Vector3) -> boolean)?,
	-- What can be seen of someone in view: only for eyes that are on them.
	sight: ((who: any) -> Sight?)?,
	-- Places where they spend their time when nothing is wrong (Outings).
	haunts: ((at: Vector3, reach: number) -> { Haunt })?,
}

export type Haunt = {
	kind: "fire" | "search" | "iron" | "bed",
	at: Vector3, -- its foot; beside a bed, where one gets in
	way: Vector3?, -- flat, its front
	high: number, -- studs up to where the hands go
	lies: CFrame?, -- in a bed: the middle of a body (View/BodyPose.bed)
	by: any?, -- the squad that is there
	till: number?,
	done: number?, -- nobody goes there again before
}

-- Where they look, whether their hands are busy, and whether they have a lamp on.
export type Sight = { look: Vector3, busy: boolean, lamp: boolean }

-- Somewhere to stand and something to watch from there.
export type Post = { at: Vector3, look: Vector3, place: Places.Place?, till: number }

-- How the enemy itself is doing.
export type Body = {
	position: Vector3, -- feet
	look: Vector3,
	health: number, -- 0 to 1
	bleeding: boolean,
	heals: number, -- patches left
	rounds: number, -- in the gun
	magSize: number,
	spares: boolean, -- has another magazine
	reloading: boolean,
	healing: boolean,
	blind: boolean, -- by a flash
	grenades: { [string]: boolean }, -- which sorts it has: frag, flash, smoke
	stuck: boolean, -- can't get where it was told to go
	armed: boolean, -- has a gun; a blade is all the others have
	shut: number?, -- seconds it has been seeing someone it can't hit, the gun being lower than the eyes
	swung: number?, -- seconds since its last swing began
	reach: number?, -- studs from which on it holds its fire: the gun is no good further off
}

export type Pace = "walk" | "jog" | "run"

-- `sort` is frag, flash or smoke. The server finds out whether it can get there.
export type Throw = { sort: string, at: Vector3 }

-- "contact" tells friends where someone is, "call" asks for help on the radio,
-- "charge" sends one forward, "rage" is for a dead brother, "down" for any other
-- friend it saw die or finds dead.
-- "here" answers the Foreman (Rollcall), with a knock instead of a word.
-- "lost" and "clear" are in Tells.
-- "there" points at who was just seen, "go" waves a friend on.
export type Words =
	"contact"
	| "there"
	| "go"
	| "surrender"
	| "flee"
	| "call"
	| "charge"
	| "rage"
	| "down"
	| "here"
	| "lost"
	| "clear"
	| "ready"
	| "bomb"
	| "lostAlone"
	| "clearAlone"

-- What it does with itself while it waits. Only for show.
export type Idle =
	"look"
	| "lean"
	| "wall"
	| "talk"
	| "gun"
	| "crouch"
	| "road"
	| "warm"
	| "search"
	| "strike"
	| "sit"
	| "eat"
	| "sleep"
	| "bed"

export type Order = {
	state: string,
	move: Vector3?,
	pace: Pace,
	look: Vector3?, -- nil looks where it walks
	crouch: boolean,
	lean: Vector3?, -- leans over that way, from behind something
	target: Memory.Contact?, -- shoot at this one
	blind: boolean, -- shoot where it thinks they are, to keep their head down
	reload: boolean,
	heal: boolean,
	throw: Throw?,
	say: Words?, -- shouts this
	strike: boolean, -- swings its blade
	warns: boolean?, -- the first round goes past: they don't expect one from there
	near: boolean?, -- the way is a step or two: straight there, no path
	loot: Vector3?, -- searches the body lying here
	dark: boolean, -- puts the lamp on its hat out
	idle: Idle?,
	sweep: boolean?, -- turns slowly, so that its light wanders
	lights: boolean?, -- shines its light about
	eats: string?, -- the food in its hands
	opens: Vector3?, -- the cupboard it goes through
	lies: CFrame?, -- in this bed
	strikes: Vector3?, -- the iron it hits, once
	hurries: boolean?, -- and fast
}

export type Fight = {
	who: any,
	since: number,
	spot: Cover.Spot?,
	phase: "go" | "hide" | "peek",
	till: number, -- when the phase ends
	under: boolean?, -- this time it stays crouched for it
	empty: number, -- peeks in a row without seeing anyone
	role: ("hold" | "flank" | "push")?,
	straight: boolean, -- close enough to leave its lane and go right at them
	roleTill: number,
	goal: Vector3?,
	post: Post?, -- where it waits for them
	nextCover: number,
	nextBlind: number,
	step: Vector3?,
	side: Vector3?, -- which way the last step went -- side-step in the open
	stepTill: number,
	hits: number, -- taken behind this cover
	peeks: number, -- since it last changed its place
	bad: { Vector3 }, -- cover that turned out to be none
	dry: boolean, -- was out of rounds a moment ago
	way: { Vector3 }?, -- round to their side, the next place first
	waited: number?, -- since when it waits for a friend to shoot before it goes
	free: Vector3?, -- where it can hit who it only sees from here
	freeTill: number, -- until it tries another place
	saw: Vector3?, -- where it stood when it last saw them
}

-- A moment in which it can't think straight.
export type Shock = { till: number, look: Vector3, dead: boolean }

-- Killing time at a place of its own.
export type Pause = { what: Idle, at: Vector3, look: Vector3, till: number }

-- Where someone would come into view, asked for again now and then.
export type Aim = { of: Vector3, from: Vector3, at: Vector3 }

export type Bomb = { position: Vector3, since: number, to: Vector3?, told: boolean? }

-- Lost its courage: hands up, or as far away as it can get.
export type Broken = {
	up: boolean,
	till: number,
	hurtAt: number,
	to: Vector3?,
	way: Vector3?, -- it came this way
	tries: number,
}

export type Search = {
	around: Vector3,
	places: { Vector3 },
	stand: Vector3?, -- where whoever goes along with them stands
	waitTill: number,
	turn: number,
	sweep: { at: Vector3, till: number, done: { Vector3 } }?, -- Sweep
	running: Vector3, -- how they were moving
	seen: { Vector3 }, -- looked into already
	round: number,
	with: any?, -- the friend it goes along with, to watch their back
}

-- Under fire from somebody it can't see (Pinned).
export type Pin = {
	from: Vector3, -- where it thinks they are
	shotAt: number,
	spot: Cover.Spot?,
	phase: "go" | "down" | "look",
	till: number,
	since: number, -- when it got down
	looked: boolean, -- round the corner, since it got here
}

export type Mind = {
	kind: Kinds.Kind,
	character: Characters.Character,
	home: Vector3,
	memory: Memory.Memory,
	squad: Squad.Squad,
	fight: Fight?,
	search: Search?,
	running: Cover.Spot?, -- breaking off to patch up
	runTill: number,
	broken: Broken?,
	tested: boolean, -- its courage, once in its life
	bomb: Bomb?, -- a live grenade it knows of
	flashedFor: any?, -- someone it already threw a flash at
	hurtAt: number,
	wary: number, -- until when it's on edge
	shouted: number,
	does: string?, -- the state of its last order
	patrolTo: Vector3?,
	restTill: number,
	lane: Vector3, -- how far beside its friends it walks when all go the same way
	glance: Vector3?,
	glanceTill: number,
	post: Post?, -- while it rests or holds a room
	listened: number, -- when it last waited for a noise to come closer
	-- What only some natures use (Natures).
	charge: { till: number, on: boolean, lit: boolean? }?,
	litAt: number?, -- since when the lamp is on in a fight
	screened: number, -- the alarm at which it last went between him and them
	slip: { spot: Vector3, till: number, there: boolean }?,
	nextSlip: number,
	calls: number, -- for help, left
	nextCall: number,
	rage: boolean,
	toll: { at: Vector3, watch: Vector3?, tries: number, till: number? }?, -- where someone died
	body: { at: Vector3, since: number }?, -- one it goes to search
	nextBody: number,
	fallen: Vector3?, -- where a friend died just now
	shock: Shock?,
	seat: Idle?, -- sits, eats or sleeps
	seatAt: number,
	rise: number, -- when it is up and awake again
	gazed: number, -- when it last looked into a fire
	frozen: boolean, -- or not, the first time it was shot at in this fight
	fury: number, -- until when it comes for whoever killed a friend
	low: number, -- until when it stays down after that
	left: boolean, -- has thought about going home
	firedAt: number, -- when it last had somebody to shoot at
	shotAt: number, -- when a round last left its gun
	loads: boolean, -- puts a new magazine in right now
	needs: number, -- until when friends should cover it
	pause: Pause?,
	nextPause: number,
	idleAt: number, -- when it last had nothing to do
	beside: Vector3?, -- where it walks to beside a friend
	lets: boolean?, -- a leader who comes their way go past
	aim: Aim?,
	stalk: any?, -- how its hunt goes (Stalk)
	pressed: number, -- how often it gave way in this fight
	gives: { spot: Vector3, till: number, back: boolean }?, -- to the next corner (Natures)
	nextGive: number,
	nextCreep: number,
	guards: number?, -- which side of the one it shields
	blocked: boolean, -- somebody stands where it wanted to go (Apart)
	aside: { at: Vector3, till: number }?, -- makes room
	nextAside: number,
	pinned: Pin?,
	beat: { to: Vector3, angle: number, till: number, rest: number? }?, -- walks alone (Rollcall)
}

local Thoughts = {}

Thoughts.REACH = Vector3.new(0, 1.2, 0) -- a chest seen from the feet up, for looking
Thoughts.ARRIVE = 3.5
Thoughts.HURT = 2.5 -- seconds a hit keeps it wanting cover

function Thoughts.flat(a: Vector3, b: Vector3): number
	return ((a - b) * Vector3.new(1, 0, 1)).Magnitude
end

function Thoughts.plain(state: string): Order
	return {
		state = state,
		move = nil,
		pace = "walk",
		look = nil,
		crouch = false,
		target = nil,
		blind = false,
		reload = false,
		heal = false,
		throw = nil,
		say = nil,
		strike = false,
		loot = nil,
		dark = false,
		idle = nil,
	}
end

function Thoughts.about(w: World, at: Vector3, far: number): Vector3
	local angle, distance = w.random() * 2 * math.pi, math.sqrt(w.random()) * far
	return at + Vector3.new(math.cos(angle), 0, math.sin(angle)) * distance
end

function Thoughts.between(w: World, low: number, high: number): number
	return low + (high - low) * w.random()
end

function Thoughts.leashed(m: Mind, to: Vector3, within: number?): boolean
	return m.kind.leash ~= nil and Thoughts.flat(to, m.home) > m.kind.leash :: number - (within or 0)
end

return Thoughts
