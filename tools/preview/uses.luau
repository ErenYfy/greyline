--!strict
-- Plays the first-person moves with anything but a gun and writes every frame as
-- JSON for moves.py, straight from the code the game runs.
--
--   lune run tools/preview/uses.luau <item id> <rig.json> <out.json> <act,act,...> <fps>
--
-- Each frame also has the place of the eye for weight_scene.js, which shows a street.
-- Acts: use, throw, toss, quick, back, heavy, and unlock or take for the free hand.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local dress = require("./sleeves")
local shape = require("./shape")
local ArmPose = harness.shared("View/ArmPose")
local Contact = harness.shared("View/Contact")
local Grenades = harness.shared("Grenades")
local HandPose = harness.shared("View/HandPose")
local Items = harness.shared("Items")
local Kneel = harness.shared("View/Kneel")
local Melee = harness.shared("Melee")
local ReachPose = harness.shared("View/ReachPose")
local Spots = harness.shared("Progress/Spots")
local UsePose = harness.shared("View/UsePose")
local Using = harness.shared("Health/Using")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local id, rigFile, out, acts, FPS =
	process.args[1], process.args[2], process.args[3], process.args[4], tonumber(process.args[5]) :: number
local uniform = process.args[6]
local form = shape(serde.decode("json", fs.readFile(rigFile)))
-- As large as in the own hands.
local function grown(of: any, size: number): any
	local new = { size = of.size * size, pieces = {} }
	for name, piece in of.pieces do
		new.pieces[name] = { middle = piece.middle * size, size = piece.size * size }
	end
	return new
end
local frames: { any } = {}
local sounds: { any } = {}
local GONE = CFrame.new(0, -500, 0)
local EYE = CFrame.new(0, 4.6, -14)
local kneel = Kneel.new()

-- Colours of what's drawn as plain blocks, as in client/ItemView.
local CLOTH = {
	gauze = 0xeeeae0,
	olive = 0x757552,
	elastic = 0xb68c70,
	foam = 0xe0752c,
	black = 0x26262a,
	tan = 0xa98a5c,
	red = 0xd8362e,
	thread = 0x1c1c22,
	steel = 0x9a9da0,
	stew = 0x543220,
	fish = 0x96703e,
	oat = 0x805830,
	tablet = 0xf0f0ec,
	coated = 0xd0506c,
}
local forms: { [string]: any } = {}

-- Drawn larger, as in client/Melee.
local function larger(weapon: any): number
	return if weapon and not weapon.twoHands then 1.25 else 1
end

local function numbers(cf: any): { number }
	local list = { cf:GetComponents() }
	for i, n in list do
		list[i] = math.round(n * 1e5) / 1e5
	end
	return list
end

local function add(name: string, pose: any, size: number?)
	local blocks, parts, sleeves = {}, {}, {}
	for i, side in
		{
			{ pose.from or HandPose.LEFT, pose.left },
			{ pose.fromRight or HandPose.RIGHT, pose.right },
		}
	do
		if side[2] then
			local arm = ArmPose.solve(side[1].shoulder, side[2], side[1].pole)
			dress.arm(sleeves, uniform, if i == 1 then "Left" else "Right", arm)
			for _, piece in { arm.upper, arm.fore } do
				local size = { piece.size.X, piece.size.Y, piece.size.Z }
				table.insert(blocks, { cframe = numbers(piece.cframe), size = size })
			end
		end
	end
	if pose.leg then
		dress.leg(sleeves, uniform, pose.leg)
	end
	while #blocks < 4 do
		table.insert(blocks, { cframe = numbers(GONE), size = { 1, 1, 1 } })
	end
	for piece, at in pose.pieces or {} do
		parts[piece] = numbers(if at then pose.item:Inverse() * at else GONE)
	end
	for piece, at in pose.loose or {} do
		-- A grenade's pieces turn around their own middle.
		if form.pieces[piece] == nil then
			continue
		end
		local middle = CFrame.new(form.pieces[piece].middle * (size or 1))
		parts[piece] = numbers(if at then pose.item:Inverse() * at * middle:Inverse() else GONE)
	end
	local bits = {}
	for _, bit in pose.bits or {} do
		local size = { bit.size.X, bit.size.Y, bit.size.Z }
		local color, shade = CLOTH[bit.kind], bit.shade or 1
		color = math.floor(color / 65536) * shade // 1 * 65536
			+ math.floor(color / 256) % 256 * shade // 1 * 256
			+ color % 256 * shade // 1
		table.insert(bits, { cframe = numbers(bit.at), size = size, color = color, round = bit.round })
	end
	local given = nil
	if pose.given then
		local other = Using.get(id, true).gives[pose.given.which]
		local file = string.gsub(rigFile, `{id}/rig.json`, `{other}/rig.json`)
		forms[other] = forms[other] or shape(serde.decode("json", fs.readFile(file)))
		local size, main = forms[other].size, forms[other].pieces
		local core = Using.core(other)
		local middle = if core then main[core].middle else Vector3.new(0, size.Y / 2, 0)
		given = {
			size = Using.size(other),
			id = other,
			core = core,
			at = numbers(pose.given.at * CFrame.new(-middle * Using.size(other))),
		}
	end
	local head = pose.head or Vector3.zero
	local turn, sinks = Kneel.step(kneel, pose.kneel or 0, 0, 0, 1 / FPS)
	head += Vector3.new(turn, 0, 0)
	local eye = EYE * CFrame.new(0, -sinks, 0) * CFrame.Angles(head.X, 0, head.Z)
	table.insert(frames, {
		camera = numbers(eye),
		bits = if #bits > 0 then bits else nil,
		given = given,
		head = { head.X, head.Y, head.Z },
		name = name,
		fov = 70,
		gun = numbers(pose.item),
		size = size,
		parts = parts,
		blocks = blocks,
		sleeves = sleeves,
		brass = {},
		climb = 0,
		flash = false,
	})
end

local function play(name: string, seconds: number, at: (now: number) -> any, size: number?)
	for i = 0, math.ceil(seconds * FPS) do
		add(name, at(i / FPS), size)
	end
end

local def, grenade, weapon = Items.get(id), Grenades.get(id), Melee.get(id)
for _, act in string.split(acts, ",") do
	local zone = string.match(act, "^use_(.+)$") -- the wound, as in use_leftLeg
	if act == "use" or zone then
		local use = Using.get(id, true)
		local seconds = if def.medical
			then def.medical.time
			elseif def.food then def.food.time
			elseif use.move == "photo" then Spots.PHOTO
			else Spots.TIME
		local size = Using.size(id)
		local own_form = grown(form, size)
		for _, beat in UsePose.beats(use, seconds, own_form) do
			if beat.sound then
				table.insert(sounds, { at = beat.at, file = beat.sound })
			end
		end
		play(act, seconds, function(now)
			return UsePose.solve(use, now, seconds, own_form, zone)
		end, size)
	elseif ReachPose.TIMES[act] then
		play(act, ReachPose.TIMES[act], function(now)
			local spot = Vector3.new(0.1, if act == "take" then -2.5 else -0.8, -3)
			local pose = ReachPose.solve(act, now, ReachPose.AWAY, spot)
			local item = if pose.item then pose.item * ReachPose.held(act, form.size) else GONE
			return { item = item, left = pose.hand }
		end)
	elseif act == "throw" or act == "toss" then
		local wait = Grenades.wait(grenade)
		play("pull", wait, function(now)
			return HandPose.ready(grenade, now / wait)
		end, HandPose.LARGER)
		local length = Grenades.RELEASE / HandPose.RELEASE
		play(act, length, function(now)
			local pose = HandPose.throw(now / length, grenade.middle, act == "toss")
			if now > Grenades.RELEASE then
				local since = now - Grenades.RELEASE
				pose.item = CFrame.new(0, 3 * since, -22 * since) * pose.item
			end
			return pose
		end, HandPose.LARGER)
	else
		-- quick_person, heavy_hard: what the blow hits.
		local how, kind = string.match(act, "^(%a+)_(%a+)$")
		act = how or act
		local attack = if act == "back" then table.clone(weapon.quick) else weapon[act]
		attack.move = if act == "back" then "back" else attack.move
		local lands = Melee.IMPACT * attack.time
		local size, points = larger(weapon), {}
		for name, value in weapon.points do
			points[name] = value * size
		end
		play(act, attack.time + Contact.HOLDS[kind or "air"], function(now)
			local hit = if now > lands
				then Contact.solve(kind or "air", attack.move, now - lands, attack.time)
				else nil
			local at = if hit then hit.at else now / attack.time
			local pose = HandPose.swing(attack.move, at, points, weapon.twoHands, hit)
			if hit and pose.head then
				pose.head += hit.head
			end
			return pose
		end, size)
	end
end
fs.writeFile(
	out,
	serde.encode("json", {
		fps = FPS,
		pivot = { 0, 0, 0 },
		muzzle = { 0, 0, 0 },
		sounds = sounds,
		frames = frames,
	})
)
print(`{id}: {#frames} frames`)
