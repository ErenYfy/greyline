--!strict
-- Several enemies in peace (Ai/Outings, Ai/Quiet) as a film: they think with the
-- game's own code in tests/arena, and their bodies move with View/BodyMotion and
-- View/Reflex. Writes JSON for crowd.py.
--
--   lune run tools/preview/crowd.luau <out.json> <scene> <seconds> <seed>
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local arena = require("../../tests/arena")
local harness = require("../../tests/harness")
local BodyMotion = harness.shared("View/BodyMotion")
local BodyPose = harness.shared("View/BodyPose")
local Fit = harness.shared("Wear/Fit")
local GunParts = harness.shared("View/GunParts")
local Guns = harness.shared("Guns")
local Mood = harness.shared("Ai/Mood")
local Reflex = harness.shared("View/Reflex")
local Size = harness.shared("Guns/Size")
local Soldier = harness.shared("Wear/Soldier")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local out, name = process.args[1], process.args[2]
local SECONDS, SEED = tonumber(process.args[3]) :: number, tonumber(process.args[4]) or 1
local FPS, SUB = 30, 4
local STEP = 1 / FPS / SUB

type Person = { at: any, look: any, gun: string, worn: { string }, stance: string }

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
	round = {
		people = {
			person(34, 0, W, "vk47_bastion", "worker", ORANGE),
			person(35, -5, W, "ar556_sentry", "loose", OLIVE),
		},
		boxes = {},
		patrol = { Vector3.new(-60, 0, 0) },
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
local bodies = {}
for i, p in scene.people do
	local mind =
		a:add({ side = "b", at = p.at, look = p.look, squad = squad, patrol = scene.patrol or { p.at } })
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
		stow = free,
		limp = 0,
		mood = Mood.of(order),
	}, STEP)
	Reflex.step(body.reflex, {
		speed = body.motion.velocity.Magnitude,
		phase = body.motion.phase,
		prone = false,
		low = calm,
		busy = false,
		calm = calm,
		hurt = 0,
		glance = body.motion.glance,
		idle = order.idle,
		near = 1,
		rig = gun.rig,
	}, solved, STEP)
	body.solved = solved
	if order.opens then
		opened = opened or a.now
	end
end

local doors = {}
for frame = 1, math.floor(SECONDS * FPS) do
	local now = frame / FPS
	while a.now < now do
		if scene.noise and a.now >= scene.noise.at then
			a:noise({ side = "a", name = "x" }, scene.noise.from, 90)
			scene.noise = nil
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
			magazine = numbers(held * CFrame.new(body.gun.rig.pivots.Magazine)),
			doing = `{body.person.order and body.person.order.state} {body.person.order and body.person.order.idle or ""}`,
		})
	end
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
local sizes = {}
for part, size in Soldier.SIZES do
	sizes[part] = { size.X, size.Y, size.Z }
end
fs.writeFile(
	out,
	serde.encode(
		"json",
		{ body = sizes, scale = Size.SCALE, people = people, doors = doors, scene = name, fps = FPS }
	)
)
