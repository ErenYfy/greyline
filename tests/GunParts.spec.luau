--!strict
local GunParts = require("../src/shared/GunParts")
local WeaponArt = require("../src/shared/WeaponArt")
local Weapons = require("../src/shared/Weapons")
local T = require("./TestKit")

local function near(actual: number, expected: number, label: string, tolerance: number?)
	if math.abs(actual - expected) > (tolerance or 1e-9) then
		error(`{label}: expected {expected}, got {actual}`, 2)
	end
end

local WeaponAnim = require("../src/shared/WeaponAnim")

-- The detail rework's six guns (they carry the MagWell and Port points).
local GUNS = { "ar556_sentry", "p9_warden", "k45_bramble", "sr308_longrun", "b338_ridge", "m12_harrow" }
-- Every gun with imported art (assets/Weapons/<id>.rbxm).
local ART_GUNS = GunParts.artIds()

local function setOf(list: { string }): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, v in list do
		out[v] = true
	end
	return out
end

local function art(id: string): GunParts.ArtRig
	local a = GunParts.art(id)
	assert(a ~= nil, `{id} has art data`)
	return a
end

return {
	{
		name = "roles match exact mesh names only",
		run = function()
			for _, r in GunParts.ROLES do
				T.eq(GunParts.roleOf(r), r, r)
			end
			for _, name in
				{ "Mag", "magazine", "MagRelease_2", "Magazine_Poly", "MagWell", "TriggerGuard", "Port" }
			do
				T.eq(GunParts.roleOf(name), nil, name)
			end
		end,
	},
	{
		name = "every art gun's moving part is a mesh of its art, with a role and a motion",
		run = function()
			for _, gun in ART_GUNS do
				local a = art(gun)
				local meshes = setOf(a.meshes)
				for _, r in a.moving do
					T.eq(GunParts.roleOf(r), r, `{gun} {r}`)
					T.truthy(meshes[r], `{gun}: moving {r} is no mesh of its art`)
					if r ~= "Magazine" then
						T.truthy(GunParts.motion(gun, r), `{gun} {r} motion`)
					end
				end
				-- Every mesh named after a role moves (or is listed as fixed).
				local moving = setOf(a.moving)
				for _, mesh in a.meshes do
					local r = GunParts.roleOf(mesh)
					if r ~= nil and not GunParts.fixedOnGun(gun, r) then
						T.truthy(moving[mesh], `{gun}: {mesh} has a role but is not listed as moving`)
					end
				end
			end
		end,
	},
	{
		name = "art data covers every gun with a weapon rig, and only those",
		run = function()
			local rigs = setOf(WeaponArt.weaponIds())
			for _, id in ART_GUNS do
				T.truthy(rigs[id], `{id}: art data but no WeaponArt rig`)
			end
			local arts = setOf(ART_GUNS)
			for id in rigs do
				T.truthy(arts[id], `{id}: WeaponArt rig but no GunParts art data`)
			end
			T.eq(#ART_GUNS, 13, "6 detailed + 4 batch-2 guns + BX-P57, ZS-9, VD-54")
		end,
	},
	{
		name = "rig groups name meshes the art has",
		run = function()
			for _, id in ART_GUNS do
				local meshes = setOf(art(id).meshes)
				for mesh in (WeaponArt.get(id) :: WeaponArt.Rig).groups or {} do
					T.truthy(meshes[mesh], `{id}: group mesh {mesh} not in the art`)
				end
			end
		end,
	},
	{
		name = "working the action moves a part of the art on every gun",
		run = function()
			for _, id in ART_GUNS do
				local stats = Weapons.get(id)
				assert(stats ~= nil, `{id} has stats`)
				local profile = WeaponAnim.profileOf(stats :: any)
				local moving = setOf(art(id).moving)
				local ok
				if profile.rack == "slideRelease" then
					ok = moving.Slide
				elseif profile.rack == "boltAction" then
					ok = moving.BoltHandle and moving.Bolt
				elseif profile.rack == "pump" then
					ok = moving.Pump
				else
					ok = moving.ChargingHandle or moving.Bolt
				end
				T.truthy(ok, `{id} ({profile.rack}) has nothing to rack`)
			end
		end,
	},
	{
		name = "the Bolt mesh follows its gun's action",
		run = function()
			for _, id in ART_GUNS do
				local a = art(id)
				local hasBolt = table.find(a.meshes, "Bolt") ~= nil
				T.eq(a.carrier ~= nil, hasBolt, `{id}: carrier driver iff a Bolt mesh`)
			end
			-- AR, SR, DU-45 and the AK-style VKs: handle and shots; the VK
			-- carrier is one piece with its right-side handle, so equal travel.
			for _, id in { "ar556_sentry", "sr308_longrun", "k45_bramble", "vk74_stray", "vk47_bastion" } do
				T.eq(GunParts.carrierDriver(id), "handle", id)
				near(GunParts.travel(id, "carrier"), GunParts.travel(id, "handle"), id)
			end
			T.eq(GunParts.carrierDriver("m12_harrow"), "pump", "M12 bolt rides the action bars")
			T.eq(GunParts.carrierDriver("b338_ridge"), "bolt", "B-338 bolt goes with its handle")
			T.eq(GunParts.carrierDriver("nope"), "handle", "default")
			-- Bolts and the bolt-action bolt both cycle as "Bolt".
			T.eq(GunParts.moveKind("Bolt"), "Bolt")
		end,
	},
	{
		name = "VK dust cover stays on the receiver",
		run = function()
			for _, id in { "vk74_stray", "vk47_bastion" } do
				T.truthy(table.find(art(id).meshes, "DustCover"), `{id} has a DustCover`)
				T.eq(table.find(art(id).moving, "DustCover" :: any), nil, `{id} dust cover moves`)
				T.eq((WeaponArt.get(id) :: WeaponArt.Rig).groups.DustCover, "dustcover", `{id} group`)
			end
			T.eq(GunParts.roleOf("DustCover"), nil)
			T.eq(GunParts.moveKind("DustCover"), nil)
		end,
	},
	{
		name = "batch-2 imports' pivots sit at the model origin: not trusted",
		run = function()
			for _, id in { "vk74_stray", "vk47_bastion", "t9_hornet", "p9c_ember" } do
				T.eq(GunParts.artPivots(id), false, id)
			end
			for _, id in GUNS do
				T.eq(GunParts.artPivots(id), true, id)
			end
			T.eq(GunParts.artPivots(nil), true, "no data: trust the import")
		end,
	},
	{
		name = "M12: tube stays, cross-bolt safety pushes left, action release rocks",
		run = function()
			T.truthy(GunParts.fixedOnGun("m12_harrow", "Magazine"), "tube")
			T.eq(GunParts.fixedOnGun("ar556_sentry", "Magazine"), false)
			local safety = GunParts.motion("m12_harrow", "Selector") :: GunParts.Motion
			T.eq(safety.kind, "slide")
			T.eq(safety.axis, "X")
			T.truthy(safety.amount < 0, "pushed towards the left")
			near(GunParts.selectorTurn("m12_harrow", "pump"), safety.amount, "fire position")
			local release = GunParts.motion("m12_harrow", "ActionRelease") :: GunParts.Motion
			T.eq(release.kind, "turn")
			T.eq(release.axis, "X")
			T.eq(GunParts.roleOf("ActionRelease"), "ActionRelease")
		end,
	},
	{
		name = "action pieces move back along the bore (+Z in handle space)",
		run = function()
			for _, r in { "ChargingHandle", "Bolt", "Slide", "Pump" } :: { GunParts.Role } do
				local m = GunParts.motion("ar556_sentry", r) :: GunParts.Motion
				T.eq(m.kind, "slide", `{r} kind`)
				T.eq(m.axis, "Z", `{r} axis`)
				T.truthy(m.amount > 0, `{r} goes back`)
			end
		end,
	},
	{
		name = "trigger and selector turn about the axis across the gun",
		run = function()
			local trigger = GunParts.motion("ar556_sentry", "Trigger") :: GunParts.Motion
			T.eq(trigger.kind, "turn")
			T.eq(trigger.axis, "X")
			-- A point below the pin (0, -1, 0) turned by a about X lands at
			-- z = -sin(a): the blade's foot swings back (+Z) for a < 0.
			T.truthy(-math.sin(trigger.amount) > 0, "trigger foot goes back")
			T.truthy(math.abs(trigger.amount) < math.rad(15), "a few degrees")
			local selector = GunParts.motion("ar556_sentry", "Selector") :: GunParts.Motion
			T.eq(selector.axis, "X")
			-- The front of the slide stop (0, 0, -1) lifts: y = sin(a) > 0.
			local stop = GunParts.motion("p9_warden", "SlideStop") :: GunParts.Motion
			T.truthy(math.sin(stop.amount) > 0, "slide stop lifts")
			-- The bolt catch rocks about the bore.
			T.eq((GunParts.motion("ar556_sentry", "BoltCatch") :: GunParts.Motion).axis, "Z")
		end,
	},
	{
		name = "mag release presses towards the gun's left; the DU-45 paddle turns",
		run = function()
			local button = GunParts.motion("ar556_sentry", "MagRelease") :: GunParts.Motion
			T.eq(button.kind, "slide")
			T.eq(button.axis, "X")
			T.truthy(button.amount < 0, "towards -X (art +Y, the left)")
			local paddle = GunParts.motion("k45_bramble", "MagRelease") :: GunParts.Motion
			T.eq(paddle.kind, "turn")
		end,
	},
	{
		name = "move kinds: BoltHandle cycles as the bolt",
		run = function()
			T.eq(GunParts.moveKind("Slide"), "Slide")
			T.eq(GunParts.moveKind("Bolt"), "Bolt")
			T.eq(GunParts.moveKind("Pump"), "Pump")
			T.eq(GunParts.moveKind("BoltHandle"), "Bolt")
			T.eq(GunParts.moveKind("ChargingHandle"), nil)
			T.eq(GunParts.moveKind("Magazine"), nil)
		end,
	},
	{
		name = "travel per gun, defaults for unknown guns",
		run = function()
			for _, kind in { "handle", "carrier", "slide", "bolt", "pump" } :: { GunParts.TravelKind } do
				near(GunParts.travel("nope", kind), GunParts.DEFAULT_TRAVEL[kind], kind)
				near(GunParts.travel(nil, kind), GunParts.DEFAULT_TRAVEL[kind], kind)
				for _, gun in ART_GUNS do
					local v = GunParts.travel(gun, kind)
					T.truthy(v > 0 and v < 0.5, `{gun} {kind} travel {v}`)
				end
			end
			-- The carrier rides with the handle.
			for _, gun in { "ar556_sentry", "sr308_longrun", "k45_bramble" } do
				near(GunParts.travel(gun, "carrier"), GunParts.travel(gun, "handle"), gun)
			end
			T.truthy(GunParts.travel("sr308_longrun", "handle") > GunParts.travel("ar556_sentry", "handle"))
			-- Long-stroke AK carrier beats the AR's; the compact slide is shorter.
			T.truthy(GunParts.travel("vk47_bastion", "carrier") > GunParts.travel("ar556_sentry", "carrier"))
			T.truthy(GunParts.travel("p9c_ember", "slide") < GunParts.travel("p9_warden", "slide"))
		end,
	},
	{
		name = "selector positions per fire mode",
		run = function()
			local step = (GunParts.motion("ar556_sentry", "Selector") :: GunParts.Motion).amount
			near(GunParts.selectorTurn("ar556_sentry", "safe"), 0, "safe")
			near(GunParts.selectorTurn("ar556_sentry", "semi"), step, "semi")
			near(GunParts.selectorTurn("ar556_sentry", "auto"), 2 * step, "auto")
			near(GunParts.selectorTurn("ar556_sentry", nil), 0, "none")
			-- Manual actions: one step off safe.
			local boltStep = (GunParts.motion("b338_ridge", "Selector") :: GunParts.Motion).amount
			near(GunParts.selectorTurn("b338_ridge", "bolt"), boltStep, "bolt")
			T.truthy(math.abs(boltStep) < math.abs(step), "bolt safety: a short throw")
			local pistolStep = (GunParts.motion("p9_warden", "Selector") :: GunParts.Motion).amount
			near(GunParts.selectorTurn("p9_warden", "semi"), pistolStep, "pistol safety")
			T.truthy(
				GunParts.selectorTurn("k45_bramble", "auto") ~= GunParts.selectorTurn("ar556_sentry", "auto")
			)
		end,
	},
	{
		name = "timed moves start and end at rest and peak at 1",
		run = function()
			local curves: { { f: (number) -> number, s: number, label: string } } = {
				{ f = GunParts.triggerPull, s = GunParts.TRIGGER_SECONDS, label = "trigger" },
				{ f = GunParts.press, s = GunParts.PRESS_SECONDS, label = "press" },
			}
			for _, c in curves do
				near(c.f(0), 0, `{c.label} start`)
				near(c.f(c.s), 0, `{c.label} end`)
				near(c.f(-1), 0, `{c.label} before`)
				local peak = 0
				for i = 0, 100 do
					local v = c.f(c.s * i / 100)
					T.truthy(v >= 0 and v <= 1, `{c.label} in range`)
					peak = math.max(peak, v)
				end
				near(peak, 1, `{c.label} peak`, 1e-6)
			end
			near(GunParts.selectorBlend(0), 0, "selector start")
			near(GunParts.selectorBlend(GunParts.SELECTOR_SECONDS), 1, "selector end")
			near(GunParts.slam(0), 1, "slam starts back")
			near(GunParts.slam(GunParts.SLAM_SECONDS), 0, "slam home")
			T.truthy(GunParts.slam(GunParts.SLAM_SECONDS / 2) < 1, "slam moving")
		end,
	},
	{
		name = "rig points MagWell and Port become Handle attachments",
		run = function()
			for _, point in GunParts.POINTS do
				T.eq(WeaponArt.ATTACHMENTS[point], point, point)
			end
			local rig = WeaponArt.get("ar556_sentry")
			T.truthy(rig, "AR rig")
			local points = (rig :: WeaponArt.Rig).points
			T.truthy(points.MagWell and points.Port, "AR has the rework points")
			-- Port on the right (Blender -Y), MagWell under the bore, both inside the box.
			T.truthy(points.Port[2] < 0, "port on the right")
			local r = rig :: WeaponArt.Rig
			for _, name in { "MagWell", "Port" } do
				for axis = 1, 3 do
					local v = points[name][axis]
					T.truthy(
						v >= r.bboxMin[axis] - 1e-6 and v <= r.bboxMax[axis] + 1e-6,
						`{name} axis {axis} in box`
					)
				end
			end
			-- Every reworked gun carries both points.
			for _, id in GUNS do
				local own = WeaponArt.get(id) :: WeaponArt.Rig
				T.truthy(own.points.MagWell ~= nil and own.points.Port ~= nil, `{id} MagWell and Port`)
			end
		end,
	},
	{
		name = "rig groups name a real slot of their gun",
		run = function()
			-- Every weapon rig, so new art is covered as soon as its entry lands.
			for _, id in WeaponArt.weaponIds() do
				local rig = WeaponArt.get(id) :: WeaponArt.Rig
				local stats = Weapons.get(id)
				T.truthy(stats ~= nil, `{id} has stats`)
				local names: { [string]: boolean } = {}
				for _, slot in (stats :: Weapons.WeaponStats).slots do
					names[slot.name] = true
				end
				for mesh, path in rig.groups or {} do
					local top = string.split(path, "/")[1]
					local ok = path == "irons" or path == "muzzleDevice" or names[top] == true
					T.truthy(ok, `{id}: {mesh} -> {path} names no slot`)
				end
			end
		end,
	},
}
