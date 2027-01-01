--!strict
-- What is only true of one gun: where its weight sits, how heavy its bolt is, how
-- high it lies over the hand. Shares of what its kind and its action do (Feel), 1
-- where nothing is said. Two guns that fire the same round from the same weight
-- would feel the same without it, which is why only such twins have a line.
-- Nothing is free: whoever is better at one thing is worse at another, and climb
-- and side together stay about what they were, so nobody wins more fights by it
-- (tests/manners.spec).
export type Manner = {
	climb: number?, -- the view up
	side: number?, -- and to the sides
	kick: number?, -- the gun back
	tilt: number?, -- the gun up
	pace: number?, -- how quickly the gun comes back
	home: number?, -- how quickly the view does
	aim: number?, -- time to bring it up; also how heavy it is to turn
	load: number?, -- time for a magazine
}

local manners: { [string]: Manner } = {
	-- Short and light at the front: it jumps, and is back at once.
	kx556_vigil = { climb = 1.08, side = 0.9, kick = 0.85, tilt = 1.35, pace = 1.25, aim = 0.99 },
	-- A piston and a heavy barrel: a hard, dry push that stays flat.
	dw556_lancer = { climb = 0.93, side = 1.04, kick = 1.35, tilt = 0.75, pace = 1.15, aim = 1.01 },
	-- All plastic and soft springs: gentle, but it wallows.
	dw36_granit = { climb = 0.94, side = 1.1, kick = 0.75, tilt = 1.1, pace = 0.72, home = 0.9 },
	-- All its weight is at the shoulder: the muzzle stays down, the butt thumps.
	cm85_rampart = { climb = 0.93, side = 1.02, kick = 1.4, tilt = 0.62, pace = 0.8, aim = 1.01 },
	-- The other one like that, light and lively: back on target at once.
	dg556_falke = { climb = 1.07, side = 0.97, kick = 0.85, tilt = 0.8, pace = 1.2, aim = 0.985, load = 1.03 },
	-- A long soft push, and the view is home first.
	sw20_tanager = { climb = 1.06, side = 0.92, kick = 1.1, tilt = 0.85, pace = 0.85, home = 1.25 },
	-- Nearly half a kilo of bolt at a slow beat: every round is a blow of its own.
	hn16_meridian = { climb = 1.1, side = 0.84, kick = 1.45, tilt = 1.25, pace = 0.75, home = 1.1 },
	-- Heavy parts on a long way, made like a watch: it rolls rather than knocks.
	tg55_alder = { climb = 1.02, side = 0.88, kick = 0.85, tilt = 0.72, pace = 0.8, aim = 1.015, load = 0.97 },
	-- The one with the wooden stock and the long barrel: slower, calmer.
	vs9_hush = { climb = 0.95, side = 1.05, kick = 1.2, tilt = 0.75, pace = 0.8, aim = 1.02 },
	ov762_verdict = { climb = 0.97, side = 1.05, kick = 0.8, tilt = 0.75, pace = 0.85, aim = 1.02 },

	-- The heaviest round and the heaviest gun: a long shove straight back, then a wait.
	b338_ridge = { climb = 0.97, side = 1.04, kick = 1.4, tilt = 0.72, pace = 0.75, home = 0.85, load = 1.04 },
	-- Lighter, with less round: it jumps at the front and shoves less.
	hn300_sable = { climb = 1.03, side = 0.96, kick = 0.85, tilt = 1.3, pace = 1.2, aim = 1.01 },

	-- Pistols. Little slide above the barrel: light, quick, a little loose.
	cs9_linnet = { climb = 0.97, side = 1.15, kick = 0.75, tilt = 0.9, pace = 1.2 },
	-- Lies deep in the hand. Its magazine has to be pulled out.
	hn9_regent = { climb = 0.96, side = 1.05, kick = 1.25, tilt = 0.8, pace = 1.1, load = 1.06 },
	-- High over the hand: flips straight up and comes straight down.
	k9r_harrier = { climb = 1.08, side = 0.84, kick = 0.9, tilt = 1.4, pace = 0.85, load = 0.97 },
	-- All steel, the slide runs inside the frame: the flattest, and slow to bring up.
	tn75_heron = { climb = 0.94, side = 1.05, kick = 1.1, tilt = 0.68, pace = 1.25, aim = 1.03 },
	-- A big slow bullet shoves, a small gun snaps.
	dw45p_obsidian = { climb = 0.98, side = 1.05, kick = 1.3, tilt = 0.8, pace = 0.72 },
	p9c_ember = { climb = 1.03, side = 0.9, kick = 0.85, tilt = 1.15, pace = 1.3, load = 1.03 },
}

return manners
