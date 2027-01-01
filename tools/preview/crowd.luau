--!strict
-- Several enemies (Ai/Outings, Ai/Quiet, Ai/Rollcall) as a film: they think with the
-- game's own code in tests/arena, and their bodies move with View/BodyMotion and
-- View/Reflex. Writes JSON for crowd.py.
--
--   lune run tools/preview/crowd.luau <out.json> <scene> <seconds> <seed>
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local arena = require("../../tests/arena")
local harness = require("../../tests/harness")
local ActPose = harness.shared("View/ActPose")
local Cues = harness.shared("Cues")
local Throws = harness.shared("Ai/Throws")
local Grenades = harness.shared("Grenades")
local Collapse = harness.shared("Health/Collapse")
local Kinds = harness.shared("Ai/Kinds")
local Squads = harness.shared("Ai/Squad")
local BodyMotion = harness.shared("View/BodyMotion")
local BodyPose = harness.shared("View/BodyPose")
local Fit = harness.shared("Wear/Fit")
local GunParts = harness.shared("View/GunParts")
local Guns = harness.shared("Guns")
local Iron = harness.shared("Map/Iron")
local Melee = harness.shared("Melee")
local Mind = harness.shared("Ai/Mind")
local Mood = harness.shared("Ai/Mood")
local Reflex = harness.shared("View/Reflex")
local Size = harness.shared("Guns/Size")
local Soldier = harness.shared("Wear/Soldier")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local out, name = process.args[1], process.args[2]
local SECONDS, SEED = tonumber(process.args[3]) :: number, tonumber(process.args[4]) or 1
local FPS, SUB = 30, 4
local STEP = 1 / FPS / SUB

type Person = {
	at: any,
	look: any,
	gun: string,
	worn: { string },
	stance: string,
	kind: string?,
	team: string?,
}

local function person(x: number, z: number, look: any, gun: string, stance: string, worn: string): Person
	return {
		at = Vector3.new(x, 0, z),
		look = look,
		gun = gun,
		stance = stance,
		worn = string.split(worn, "+"),
	}
end

local MINER = "uniform_miner+helmet_miner+rig_miner+head_miner_1"
local ORANGE = "uniform_miner_or+helmet_miner_or+rig_strap+head_miner_2"
local OLIVE = "uniform_field_olive+hat_ushanka+rig_grimwald_t56+head_drifter_1"
local HOODIE = "uniform_drifter_hoodie_b+hat_watchcap+rig_bandolier+head_drifter_2"
local W, AHEAD = Vector3.new(-1, 0, 0), Vector3.zAxis
local YARD = {
	{ x0 = -12, x1 = 12, z0 = -1, z1 = 1, height = 9 },
	{ x0 = -40, x1 = -30, z0 = -30, z1 = -28, height = 9 },
	{ x0 = 28, x1 = 38, z0 = -34, z1 = -32, height = 9 },
	{ x0 = -20, x1 = -10, z0 = -62, z1 = -60, height = 9 },
	{ x0 = 8, x1 = 18, z0 = -66, z1 = -64, height = 9 },
	{ x0 = -6, x1 = 4, z0 = -92, z1 = -90, height = 9 },
}
local BOSS = "uniform_foreman+helmet_mine4+armor_minecart+pack_rescue4+head_foreman"
local SHIFT = "uniform_nightshift+helmet_nightshift+rig_haul4_bk+head_miner_"

local function one(kind: string, x: number, z: number, gun: string, stance: string, worn: string): Person
	local new = person(x, z, W, gun, stance, worn)
	new.kind = kind
	return new
end

local COAT = "uniform_cordon_coat+hat_cordon_hood+face_grimwald_gp5_smoke+rig_grimwald_lifchik"

-- Of the patrol, or of those it runs into.
local function team(
	side: string,
	kind: string,
	x: number,
	z: number,
	way: any,
	gun: string,
	stance: string,
	worn: string
)
	local new = person(x, z, way, gun, stance, worn)
	new.kind, new.team = kind, side
	return new
end

-- As server/Ai/Haunts makes it: the head to -x, in from the side of the door.
local function inBed(z: number): any
	local head, up = -Vector3.xAxis, Vector3.new(0, 2.65, 0)
	return {
		kind = "bed",
		at = Vector3.new(-9.75 - 0.45, 0, z - 2.95),
		way = -Vector3.zAxis,
		high = 2.15,
		lies = CFrame.fromMatrix(
			Vector3.new(-9.75, 0, z) + head * 1.25 + up,
			head:Cross(-Vector3.yAxis),
			head,
			-Vector3.yAxis
		),
	}
end

local scenes: { [string]: any } = {
	-- A patrol of the cordon runs into three people of the town (Ai/Clashes).
	clash = {
		people = {
			team("c", "cordon", -92, 9, -W, "ar556_sentry", "drilled", COAT),
			team("c", "cordon", -98, 7, -W, "ar556_sentry", "drilled", COAT),
			team("c", "cordon", -103, 11, -W, "ar556_sentry", "drilled", COAT),
			team("b", "drifter", 24, 0, W, "vk47_bastion", "worker", MINER),
			team("b", "drifter", 29, 4, W, "ar556_sentry", "loose", OLIVE),
			team("b", "drifter", 31, -5, W, "vk47_bastion", "loose", HOODIE),
		},
		boxes = {
			{ x0 = -130, x1 = 80, z0 = 14.5, z1 = 60, height = 14 },
			{ x0 = -58, x1 = -55, z0 = -70, z1 = 6, height = 11 }, -- they come through the gap
			{ x0 = -21, x1 = -16, z0 = -4, z1 = -1, height = 3.6 },
			{ x0 = -38, x1 = -33, z0 = 4, z1 = 7, height = 3.6 },
			{ x0 = 3, x1 = 13, z0 = 3, z1 = 8, height = 6.5 },
			{ x0 = 20, x1 = 25, z0 = -11, z1 = -8, height = 3.6 },
			{ x0 = 30, x1 = 34, z0 = 7, z1 = 10, height = 3.6 },
			{ x0 = -12, x1 = -8, z0 = -15, z1 = -12, height = 3.6 },
		},
		ways = {
			c = { Vector3.new(-50, 0, 10), Vector3.new(20, 0, 0) },
			b = { Vector3.new(-30, 0, -1), Vector3.new(24, 0, 0) },
		},
	},
	-- The bedroom upstairs in the station house, at night. Places as in the town,
	-- the floor at 0.
	beds = {
		dark = true,
		torch = true,
		people = {
			person(-10, 124, -Vector3.zAxis, "vk47_bastion", "worker", MINER),
			person(-9, 119, -Vector3.zAxis, "ar556_sentry", "loose", HOODIE),
		},
		boxes = {
			{ x0 = -15.2, x1 = -14.6, z0 = 142.6, z1 = 144.7, height = 10 },
			{ x0 = -15.2, x1 = -14.6, z0 = 129, z1 = 138.6, height = 10 },
			{ x0 = -7.2, x1 = -1.9, z0 = 130.8, z1 = 131.4, height = 10 },
			{ x0 = -14.6, x1 = -11.2, z0 = 130.8, z1 = 131.4, height = 10 },
			{ x0 = -7.1, x1 = -2.5, z0 = 133.1, z1 = 135, height = 8 },
			{ x0 = -1.9, x1 = -0.6, z0 = 126, z1 = 146, height = 10 },
			{ x0 = -23, x1 = -1.9, z0 = 144.7, z1 = 146, height = 10 },
			{ x0 = -13.9, x1 = -5.6, z0 = 135.6, z1 = 139, height = 2.15 },
			{ x0 = -13.9, x1 = -5.6, z0 = 139.5, z1 = 142.9, height = 2.15 },
		},
		haunts = { inBed(137.3) },
		noise = { at = 190, from = Vector3.new(-9, 0, 90) },
	},
	fire = {
		dark = true,
		people = {
			person(23, 6, W, "vk47_bastion", "worker", MINER),
			person(29, 9, W, "ar556_sentry", "loose", OLIVE),
			person(30, 3, W, "vk47_bastion", "worker", ORANGE),
			person(36, 7, W, "vk47_bastion", "loose", HOODIE),
		},
		boxes = { { x0 = -1.1, x1 = 1.1, z0 = -1.1, z1 = 1.1, height = 3.2 } },
		haunts = { { kind = "fire", at = Vector3.new(0, 0, 0), high = 2.75 } },
		noise = { at = 19, from = Vector3.new(-60, 0, 45) },
	},
	-- A camp at night, until somebody shoots at it out of the dark.
	night = {
		dark = true,
		torch = true,
		people = {
			person(8, 6, W, "vk47_bastion", "worker", MINER),
			person(10, 9, W, "ar556_sentry", "loose", OLIVE),
			person(12, 3, W, "vk47_bastion", "worker", ORANGE),
			person(14, 7, W, "vk47_bastion", "loose", HOODIE),
		},
		boxes = {
			{ x0 = -1.1, x1 = 1.1, z0 = -1.1, z1 = 1.1, height = 3.2 },
			{ x0 = -44, x1 = 16, z0 = 23, z1 = 25, height = 14 },
		},
		haunts = { { kind = "fire", at = Vector3.new(0, 0, 0), high = 2.75 } },
		foe = { at = 165, from = Vector3.new(-20, 0, -58), fires = true },
	},
	round = {
		people = {
			person(34, 0, W, "vk47_bastion", "worker", ORANGE),
			person(35, -5, W, "ar556_sentry", "loose", OLIVE),
		},
		boxes = {},
		patrol = { Vector3.new(-60, 0, 0) },
	},
	-- The Foreman calls his men, and then somebody shoots at them.
	foreman = {
		dark = true,
		people = {
			one("foreman", 11, 3, "vs12_brute", "boss", BOSS),
			one("guard", 5, 4.5, "vk47_bastion", "guard", SHIFT .. "1"),
			one("guard", 14, 3, "ar556_sentry", "guard", SHIFT .. "2"),
			one("guard", -34, -30, "vk47_bastion", "guard", SHIFT .. "3"),
		},
		boxes = {
			{ x0 = -60, x1 = 60, z0 = 6, z1 = 70, height = 14 },
			{ x0 = -17, x1 = -12, z0 = -6, z1 = -3, height = 3.6 },
			{ x0 = 20, x1 = 24, z0 = -9, z1 = -6, height = 3.6 },
			{ x0 = 10, x1 = 15.5, z0 = -5.5, z1 = -2, height = 7 },
		},
		haunts = { { kind = "iron", at = Vector3.new(0, 0, 0), way = Vector3.zAxis, high = 3.7 } },
		patrol = { Vector3.new(8, 0, 2), Vector3.new(-8, 0, 2) },
		noise = { at = 15, from = Vector3.new(4, 0, -104) },
		foe = { at = 15.1, from = Vector3.new(4, 0, -104) },
	},
	-- Somebody steps out from behind a wall and is gone again: what they tell each
	-- other (Ai/Tells, Cues).
	signs = {
		people = {
			person(0, 0, W, "vk47_bastion", "worker", MINER),
			person(7, 4, W, "ar556_sentry", "loose", OLIVE),
			person(12, -3, W, "vk47_bastion", "worker", ORANGE),
		},
		boxes = {
			{ x0 = -60, x1 = 60, z0 = 12, z1 = 70, height = 14 },
			{ x0 = -52, x1 = -48, z0 = -9, z1 = 3, height = 9 },
			{ x0 = -14, x1 = -9, z0 = 5, z1 = 8, height = 3.6 },
			{ x0 = -22, x1 = -18, z0 = -10, z1 = -7, height = 3.6 },
		},
		patrol = { Vector3.new(-20, 0, 1), Vector3.new(6, 0, 1) },
		foe = { at = 3, from = Vector3.new(-54, 0, 6), till = 5.2 },
	},
	-- Miners knock and come all at once to where somebody hides.
	crew = {
		habits = true,
		people = {
			person(-12, -64, AHEAD, "vk47_bastion", "worker", MINER),
			person(0, -67, AHEAD, "vk47_bastion", "worker", ORANGE),
			person(14, -68, AHEAD, "vk47_bastion", "worker", MINER),
		},
		boxes = YARD,
		foe = { at = 1, from = Vector3.new(16, 0, -2), till = 3, hides = Vector3.new(0, 0, 5) },
	},
	-- One soldier goes round to the side of somebody who hides (Ai/Around).
	around = {
		habits = true,
		people = {
			one("cordon", -10, -76, "ar556_sentry", "drilled", COAT),
			one("cordon", 0, -79, "ar556_sentry", "drilled", COAT),
			one("cordon", 10, -76, "ar556_sentry", "drilled", COAT),
		},
		boxes = {
			{ x0 = -90, x1 = 90, z0 = 7, z1 = 60, height = 14 }, -- the house, drawn a bit behind
			{ x0 = -12, x1 = 12, z0 = -1, z1 = 1, height = 9 },
			{ x0 = -46, x1 = -26, z0 = -50, z1 = -24, height = 12 },
			{ x0 = 28, x1 = 48, z0 = -50, z1 = -24, height = 12 },
			{ x0 = -20, x1 = -10, z0 = -62, z1 = -60, height = 9 },
			{ x0 = 8, x1 = 18, z0 = -66, z1 = -64, height = 9 },
			{ x0 = -6, x1 = 4, z0 = -48, z1 = -46, height = 3.6 },
		},
		foe = { at = 1, from = Vector3.new(13.5, 0, 3), till = 4, hides = Vector3.new(8, 0, 5) },
	},
	-- A drifter falls back from whoever walks up to him.
	wary = {
		habits = true,
		people = { person(4, -58, AHEAD, "vk47_bastion", "loose", OLIVE) },
		boxes = YARD,
		foe = { at = 1, from = Vector3.new(16, 0, 10), walks = 12 },
	},
	-- Shot at from far away by somebody he can't see (Ai/Pinned).
	pinned = {
		habits = true,
		people = { person(14, -84, AHEAD, "m12_harrow", "loose", OLIVE) },
		boxes = YARD,
		patrol = { Vector3.new(22, 0, -40), Vector3.new(14, 0, -84) },
		misses = { from = Vector3.new(24, 0, 110), at = { 2, 2.9, 3.7, 4.6 } },
	},
	-- A grenade comes flying over the wall: who sees it waves the others away.
	bomb = {
		habits = true,
		people = {
			person(-11, -66, AHEAD, "vk47_bastion", "worker", MINER),
			person(3, -71, AHEAD, "vk47_bastion", "worker", ORANGE),
			person(17, -70, Vector3.new(-1, 0, 0), "ar556_sentry", "worker", MINER),
		},
		boxes = YARD,
		flies = { at = 2, from = Vector3.new(16, 5, 2), to = Vector3.new(3, 0, -58) },
	},
	-- One of theirs, for somebody who stays behind a wall.
	toss = {
		habits = true,
		grenade = true,
		people = { person(4, -58, AHEAD, "vk47_bastion", "loose", OLIVE) },
		boxes = YARD,
		foe = { at = 1, from = Vector3.new(16, 0, -2), till = 3, hides = Vector3.new(11, 0, 5) },
	},
	search = {
		people = {
			person(9, -9, W, "vk47_bastion", "worker", MINER),
			person(12, -12, W, "vk47_bastion", "loose", HOODIE),
		},
		boxes = { { x0 = -2, x1 = 2, z0 = 0.2, z1 = 1.6, height = 4 } },
		haunts = { { kind = "search", at = Vector3.new(0, 0, 0.6), way = Vector3.new(0, 0, -1), high = 2.2 } },
	},
}
local scene = scenes[name]

-- Straight where nothing is in the way, or they would walk along a grid.
local grid = arena.path
arena.path = function(self: any, from: any, to: any): any
	local eye = Vector3.new(0, 1, 0)
	return if arena.clear(self, from + eye, to + eye) then { to } else grid(self, from, to)
end

local a = arena.new(scene.boxes, SEED, 300)
a.dark, a.haunts = scene.dark, scene.haunts
if name == "clash" then
	-- One of them searches a body, as on the server.
	local world, taker = arena.world, nil
	arena.world = function(self: any, p: any): any
		local w = world(self, p)
		w.body = function()
			if self.body and (taker == nil or taker == p) then
				taker = p
				return self.body
			end
			return nil
		end
		return w
	end
end
local squad = arena.squad(a)
squad.camps = name == "beds"
local teams: { [string]: any } = {}
if name == "foreman" then
	squad.roll =
		{ next = 0.5, phase = "off", till = 0, strokes = 0, beat = 0, heard = {}, at = 0, missed = 0 }
end
local foe = if scene.foe then a:add({ side = "a", at = Vector3.new(0, 0, -900), brain = false }) else nil
if foe then
	foe.health = math.huge
end
local bodies = {}
local rounds: { any } = {} -- when one sets off and is there, for choosing the cuts
for i, p in scene.people do
	local side = p.team or "b"
	if p.team then
		teams[side] = teams[side] or Squads.new()
		teams[side].strips, teams[side].nextOuting = true, math.huge
	end
	local mind = a:add({
		side = side,
		skill = if p.team == "c" then Kinds.drafted() else nil,
		kind = p.kind,
		uniform = if scene.habits then p.worn[1] else nil,
		torch = scene.torch,
		at = p.at,
		look = p.look,
		squad = teams[side] or squad,
		patrol = if scene.ways then scene.ways[side] else scene.patrol or { p.at },
	})
	if scene.grenade then
		mind.grenades.frag = "grenade_frag"
	end
	if name == "search" then
		mind.mind.kind = setmetatable({ loots = true }, { __index = mind.mind.kind })
	end
	local motion, reflex = BodyMotion.new(), Reflex.new(i * 7.31, p.stance)
	motion.seed = i * 7.31
	bodies[i] = {
		person = mind,
		seed = i,
		motion = motion,
		reflex = reflex,
		gun = Size.gun(assert(Guns.get(p.gun))),
		at = p.at,
		pace = Vector3.zero,
		facing = math.atan2(-p.look.X, -p.look.Z),
		frames = {},
	}
end

local function numbers(cf: any): { number }
	local list = { cf:GetComponents() }
	for i, n in list do
		list[i] = math.round(n * 1e4) / 1e4
	end
	return list
end

local opened: number? = nil
local rang: { number }, knocks: { number }, shots: { any } = {}, {}, {}
local falls: { any } = {}
local said: { any } = {} -- when, what, who
local SIGNS: { [string]: string } =
	{ there = "point", lost = "knock", clear = "knock", go = "wave", ready = "knock", bomb = "wave" } -- as client/Acts

local function triple(v: any): { number }
	return { v.X, v.Y, v.Z }
end

-- What falls.py needs to let him fall, from the pose he has now.
local function dies(body: any, frame: number)
	local own = CFrame.Angles(0, body.facing, 0)
	local killer = body.person.killer
	local push = if killer then (body.at - killer.position).Unit else Vector3.zAxis
	local plan = Collapse.plan({
		zone = "thorax",
		push = own:VectorToObjectSpace(push),
		velocity = own:VectorToObjectSpace(body.pace),
		crouched = body.person.crouched,
		prone = false,
		lean = 0,
		roll = (body.seed * 0.37) % 1,
	})
	local places, parts, starts, joints, limits = BodyPose.parts(body.solved), {}, {}, {}, {}
	for part, at in places do
		parts[part] = { at:GetComponents() }
		local fast, spin = Collapse.starts(plan, part, at.Position - Vector3.new(0, -1, 0))
		starts[part] = { speed = triple(fast), spin = triple(spin) }
	end
	for joint, of in BodyPose.JOINTS do
		joints[joint] = { upper = of[1], lower = of[2], from = triple(of[3]), to = triple(of[4]) }
	end
	for age = 0, Collapse.OPEN + 0.05, 0.05 do
		table.insert(
			limits,
			{ Hip = Collapse.limits(plan, "Hip", age), Knee = Collapse.limits(plan, "Knee", age) }
		)
	end
	table.insert(falls, {
		name = plan.name,
		parts = parts,
		starts = starts,
		joints = joints,
		stiff = plan.stiff,
		limits = limits,
		gun = { (places.UpperTorso * body.solved.gun):GetComponents() },
		struck = "thorax",
		push = triple(own:VectorToObjectSpace(push)),
		who = body.seed - 1,
		from = frame - 1,
		root = { (CFrame.new(body.at + Vector3.new(0, 3, 0)) * own):GetComponents() },
	})
end

local function step(body: any)
	local p, gun = body.person, body.gun
	local order = p.order or { state = "patrol", pace = "walk" }
	-- The arena knows no weight: catches up with it as a body would.
	local goal = p.position - body.at
	local want = p.velocity + goal * 2.5
	local change = want - body.pace
	body.pace += if change.Magnitude > 20 * STEP then change.Unit * 20 * STEP else change
	if want.Magnitude < 0.4 and body.pace.Magnitude < 0.4 then
		body.pace = Vector3.zero
	end
	-- In and out of bed, as on the server (Ai/Enemy).
	local bed = order.lies
	local laid = body.laid or 0
	if laid > 0 or bed and body.pace.Magnitude < 0.5 and p.look:Dot((order.look - p.position).Unit) > 0.9 then
		body.bed = bed or body.bed
		body.laid = math.clamp(laid + (if bed then STEP / 3.4 else -STEP / 1.3), 0, 1)
		body.pace = Vector3.zero
	end
	body.at += body.pace * STEP
	local calm = Reflex.CALM[order.state] == true
	local to = math.atan2(-p.look.X, -p.look.Z)
	local short = (to - body.facing + math.pi) % (2 * math.pi) - math.pi
	local quick = math.rad(if calm then 170 else 420) * STEP
	local turned = math.clamp(short * 20 * STEP, -quick, quick)
	body.facing += turned
	local own = CFrame.Angles(0, body.facing, 0)
	local pose, hammer = nil, Melee.get("melee_ram30")
	if order.strikes and body.struck ~= order then
		body.struck, body.swings = order, a.now
		body.hits = a.now + hammer.heavy.time * Melee.IMPACT
	end
	if order.idle == "strike" then
		local since = a.now - (body.swings or -9)
		pose = if since < hammer.heavy.time
			then ActPose.swing("rap", since / hammer.heavy.time, 0.5)
			else ActPose.swing("rap", 1, 0.5)
	end
	body.act = pose
	if body.hits and a.now >= body.hits then
		table.insert(rang, body.hits)
		body.hits = nil
	end
	local words = p.said.here or 0
	if words > (body.words or 0) then
		body.words, body.waves = words, a.now
		table.insert(knocks, a.now)
	end
	if order.say and order ~= body.told then
		body.told = order
		table.insert(said, { a.now, order.say, body.seed - 1 })
		body.signal, body.signals = SIGNS[order.say] or body.signal, a.now
		body.beats = Cues.knocks(order.say)
	end
	if order.eats then
		body.meal = body.meal or a.now
		pose = ActPose.use("taste", a.now - body.meal)
	else
		body.meal = nil
	end
	if p.pulled then
		body.pulls = body.pulls or a.now
		pose = ActPose.pull(a.now - body.pulls)
	elseif body.pulls then
		body.pulls, body.throws = nil, a.now
	end
	if body.throws and p.pulled == nil then
		pose = if a.now - body.throws < ActPose.THROW then ActPose.throw(a.now - body.throws, false) else nil
	end
	body.act = pose
	local stow = pose ~= nil
	if pose == nil and body.waves then
		pose = ActPose.signal("wave", a.now - body.waves)
	end
	if pose == nil and body.signal then
		pose = ActPose.signal(body.signal, a.now - body.signals, body.beats)
		body.signal = if pose then body.signal else nil
	end
	if p.shots > (body.shots or 0) then
		body.shots, body.flash = p.shots, a.now
		table.insert(shots, { a.now, body.gun.id })
		BodyMotion.shot(body.motion)
	end
	local free = order.idle ~= nil and Reflex.FREE[order.idle] == true
	local solved = BodyMotion.step(body.motion, {
		velocity = own:VectorToObjectSpace(body.pace),
		turned = turned,
		crouch = if p.crouched then 1 else 0,
		prone = false,
		lean = 0,
		aside = 0,
		pitch = math.asin(math.clamp(p.look.Y, -1, 1)),
		gun = gun,
		low = calm,
		stow = free or stow,
		act = pose,
		limp = if p.health < 0.7 then 0.75 else 0,
		mood = Mood.of(order),
	}, STEP)
	Reflex.step(body.reflex, {
		speed = body.motion.velocity.Magnitude,
		phase = body.motion.phase,
		prone = false,
		low = calm,
		busy = pose ~= nil,
		calm = calm,
		hurt = if p.health < 0.7 then 0.7 else 0,
		glance = body.motion.glance,
		idle = order.idle,
		near = 1,
		rig = gun.rig,
		laid = body.laid,
		bed = if body.bed
			then (CFrame.new(body.at + Vector3.new(0, 3, 0)) * own):ToObjectSpace(body.bed)
			else nil,
	}, solved, STEP)
	body.solved = solved
	body.act = pose
	if order.opens then
		opened = opened or a.now
	end
end

local doors, swings = {}, {}
local foeShots: { number } = {}
local bombs: { any }, bangs: { any }, live = {}, {}, {}
local EYE = Vector3.new(0, 4.6, 0)
for frame = 1, math.floor(SECONDS * FPS) do
	local now = frame / FPS
	while a.now < now do
		if scene.noise and a.now >= scene.noise.at then
			a:noise({ side = "a", name = "x" }, scene.noise.from, 90)
			scene.noise = nil
		end
		if scene.flies and a.now >= scene.flies.at then
			local f = scene.flies
			local kind = Grenades.get("grenade_frag")
			local plan = Throws.plan(kind, f.from, f.to, function(from: any, to: any): boolean
				return arena.clear(a, from, to)
			end)
			a:throw({ side = "a", name = "x", position = f.from }, kind.id, f.from, assert(plan).velocity)
			scene.flies = nil
		end
		local misses = scene.misses
		if misses and misses.at[1] and a.now >= misses.at[1] then
			table.remove(misses.at, 1)
			table.insert(foeShots, a.now)
			local p = bodies[1].person
			if arena.clear(a, misses.from + EYE, p.position + EYE) then
				Mind.nearMiss(p.mind, arena.world(a, p), "x", misses.from, p.position)
			end
		end
		if foe and a.now >= scene.foe.at then
			local gone = scene.foe.till and a.now > scene.foe.till
			foe.position = if gone then scene.foe.hides or Vector3.new(0, 0, -900) else scene.foe.from
			if scene.foe.walks then
				foe.health = 1
				local way = (bodies[1].at - (foe.way or scene.foe.from)) * Vector3.new(1, 0, 1)
				foe.velocity = if way.Magnitude > 16 then way.Unit * scene.foe.walks else Vector3.zero
				foe.way = (foe.way or scene.foe.from) + foe.velocity * (a.now - (foe.walked or a.now))
				foe.position, foe.walked = foe.way, a.now
			end
			foe.lamp = not scene.foe.fires
			if scene.foe.fires and a.now >= (foe.fires or 0) and #foeShots < 14 then
				foe.fires = a.now + (if #foeShots % 4 == 3 then 0.9 else 0.12)
				table.insert(foeShots, a.now)
				a:noise(foe, foe.position, 750)
				for _, body in bodies do
					local p = body.person
					Mind.flash(p.mind, a.now, foe, foe.position, p.position + EYE, p.look, 750)
				end
			end
		end
		a:step()
		local round = squad.round
		if round and rounds[#rounds] ~= round then
			table.insert(rounds, round)
			print("round", a.now)
		end
		for _, bomb in live do
			if not table.find(a.bombs, bomb) then
				table.insert(bangs, { a.now, triple(bomb.flight.position) })
			end
		end
		live = table.clone(a.bombs)
	end
	local flying = {}
	for i, bomb in live do
		flying[i] = triple(bomb.flight.position)
	end
	table.insert(bombs, flying)
	for _, body in bodies do
		if not body.person.alive and not body.dead then
			body.dead = true
			dies(body, frame)
			a.body = body.person.position
		end
		for _ = 1, if body.dead then 0 else SUB do
			step(body)
		end
		local root = CFrame.new(body.at + Vector3.new(0, 3, 0)) * CFrame.Angles(0, body.facing, 0)
		local placed, parts = BodyPose.parts(body.solved), {}
		for part, at in placed do
			parts[part] = numbers(root * at)
		end
		local who = body.person
		local held = root * placed.UpperTorso * body.solved.gun
		local moving = {}
		for part, cf in
			GunParts.solve(body.gun, {
				sinceShot = 10,
				boltOpen = false,
				trigger = 0,
				mode = body.gun.modes[1],
				boltCatch = 0,
				charge = 0,
				lift = 0,
				open = 0,
			})
		do
			moving[part] = numbers(cf)
		end
		table.insert(body.frames, {
			body = parts,
			gun = numbers(held),
			parts = moving,
			light = scene.torch
					and who.order ~= nil
					and not who.order.dark
					and (who.order.lights or not Reflex.CALM[who.order.state])
				or nil,
			lamp = not (body.person.order and body.person.order.dark),
			look = { body.person.look.X, body.person.look.Y, body.person.look.Z },
			flash = not body.dead and body.flash ~= nil and now - body.flash < 0.05,
			item = if body.act and body.act.item
				then numbers(
					CFrame.new(root * placed.RightHand * Vector3.new(0, -0.15, 0))
						* (root * placed.UpperTorso * body.solved.look).Rotation
						* body.act.item
						* CFrame.new(
							if scene.grenade
								then Vector3.zero
								elseif body.meal then Vector3.new(0, -0.2, 0)
								else -Melee.get("melee_ram30").points.grip
						)
				)
				else nil,
			magazine = numbers(held * CFrame.new(body.gun.rig.pivots.Magazine)),
			doing = `{body.person.order and body.person.order.state} {body.person.order and body.person.order.idle or ""}`,
		})
	end
	local last = rang[#rang]
	table.insert(swings, if last then Iron.swing(now - last) else 0)
	table.insert(doors, if opened then math.clamp((now - (opened :: number) - 0.2) / 0.8, 0, 1) else 0)
end

local people = {}
for i, p in scene.people do
	local worn, meshes = {}, {}
	for _, item in p.worn do
		if string.sub(item, 1, 5) ~= "head_" then
			table.insert(worn, item)
		end
	end
	for _, placed in Fit.solve(worn, {}) do
		table.insert(meshes, {
			item = placed.item,
			name = placed.name,
			body = placed.body,
			cframe = numbers(placed.offset),
			size = { placed.size.X, placed.size.Y, placed.size.Z },
		})
	end
	local pivot = bodies[i].gun.rig.pivots.Magazine
	people[i] = {
		gun = p.gun,
		wears = p.worn,
		worn = meshes,
		pivot = { pivot.X, pivot.Y, pivot.Z },
		frames = bodies[i].frames,
	}
end
local pieces = {}
for i, piece in Iron.pieces(4.9) do
	local c = piece.colour
	pieces[i] = {
		size = { piece.size.X, piece.size.Y, piece.size.Z },
		at = { piece.at.X, piece.at.Y, piece.at.Z },
		colour = { c.R, c.G, c.B },
	}
end
local sizes = {}
for part, size in Soldier.SIZES do
	sizes[part] = { size.X, size.Y, size.Z }
end
fs.writeFile(
	out,
	serde.encode("json", {
		body = sizes,
		scale = Size.SCALE,
		people = people,
		doors = doors,
		swings = swings,
		rang = rang,
		knocks = knocks,
		said = said,
		shots = shots,
		iron = pieces,
		boxes = scene.boxes,
		falls = falls,
		limits = Collapse.LIMITS,
		stiff = Collapse.STIFF,
		rests = Collapse.RESTS,
		pull = Collapse.PULL,
		heavy = Collapse.HEAVY,
		foe = foeShots,
		bombs = bombs,
		bangs = bangs,
		scene = name,
		fps = FPS,
	})
)
