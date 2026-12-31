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

type Person = { at: any, look: any, gun: string, worn: { string }, stance: string, kind: string? }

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
local W = Vector3.new(-1, 0, 0)
local BOSS = "uniform_foreman+helmet_mine4+armor_minecart+pack_rescue4+head_foreman"
local SHIFT = "uniform_nightshift+helmet_nightshift+rig_haul4_bk+head_miner_"

local function one(kind: string, x: number, z: number, gun: string, stance: string, worn: string): Person
	local new = person(x, z, W, gun, stance, worn)
	new.kind = kind
	return new
end

local scenes: { [string]: any } = {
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
local squad = arena.squad(a)
if name == "foreman" then
	squad.roll =
		{ next = 0.5, phase = "off", till = 0, strokes = 0, beat = 0, heard = {}, at = 0, missed = 0 }
end
local foe = if scene.foe then a:add({ side = "a", at = Vector3.new(0, 0, -900), brain = false }) else nil
if foe then
	foe.health = math.huge
end
local bodies = {}
for i, p in scene.people do
	local mind = a:add({
		side = "b",
		kind = p.kind,
		torch = scene.torch,
		at = p.at,
		look = p.look,
		squad = squad,
		patrol = scene.patrol or { p.at },
	})
	if name == "search" then
		mind.mind.kind = setmetatable({ loots = true }, { __index = mind.mind.kind })
	end
	local motion, reflex = BodyMotion.new(), Reflex.new(i * 7.31, p.stance)
	motion.seed = i * 7.31
	bodies[i] = {
		person = mind,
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
	if order.eats then
		body.meal = body.meal or a.now
		pose = ActPose.use("taste", a.now - body.meal)
	else
		body.meal = nil
	end
	if pose == nil and body.waves then
		pose = ActPose.signal("wave", a.now - body.waves)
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
		stow = free or pose ~= nil,
		act = pose,
		limp = 0,
		mood = Mood.of(order),
	}, STEP)
	Reflex.step(body.reflex, {
		speed = body.motion.velocity.Magnitude,
		phase = body.motion.phase,
		prone = false,
		low = calm,
		busy = pose ~= nil,
		calm = calm,
		hurt = 0,
		glance = body.motion.glance,
		idle = order.idle,
		near = 1,
		rig = gun.rig,
	}, solved, STEP)
	body.solved = solved
	body.act = pose
	if order.opens then
		opened = opened or a.now
	end
end

local doors, swings = {}, {}
local foeShots: { number } = {}
local EYE = Vector3.new(0, 4.6, 0)
for frame = 1, math.floor(SECONDS * FPS) do
	local now = frame / FPS
	while a.now < now do
		if scene.noise and a.now >= scene.noise.at then
			a:noise({ side = "a", name = "x" }, scene.noise.from, 90)
			scene.noise = nil
		end
		if foe and a.now >= scene.foe.at then
			foe.position, foe.lamp = scene.foe.from, not scene.foe.fires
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
	end
	for _, body in bodies do
		for _ = 1, SUB do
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
			flash = body.flash ~= nil and now - body.flash < 0.05,
			item = if body.act and body.act.item
				then numbers(
					CFrame.new(root * placed.RightHand * Vector3.new(0, -0.15, 0))
						* (root * placed.UpperTorso * body.solved.look).Rotation
						* body.act.item
						* CFrame.new(
							if body.meal
								then Vector3.new(0, -0.2, 0)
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
		shots = shots,
		iron = pieces,
		foe = foeShots,
		scene = name,
		fps = FPS,
	})
)
