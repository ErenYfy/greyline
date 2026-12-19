--!strict
local WeaponAnim = require("../src/shared/WeaponAnim")
local Weapons = require("../src/shared/Weapons")
local T = require("./TestKit")

local function near(actual: number, expected: number, tolerance: number, label: string?)
	if math.abs(actual - expected) > tolerance then
		error(`{label or "value"}: expected {expected}, got {actual}`, 2)
	end
end

local function phaseNames(plan: WeaponAnim.Plan): string
	local names = {}
	for _, p in plan.phases do
		table.insert(names, p.name)
	end
	return table.concat(names, ",")
end

return {
	{
		name = "reload plans fill exactly the server's time, phases back to back",
		run = function()
			for _, kind in { "tactical", "empty", "rack" } :: { WeaponAnim.ReloadKind } do
				local plan = WeaponAnim.reloadPlan(kind, 2.9, 0.5)
				near(plan.total, 2.9, 1e-9, `{kind} total`)
				near(plan.phases[1].from, 0, 1e-9, `{kind} starts at 0`)
				near(plan.phases[#plan.phases].to, 2.9, 1e-9, `{kind} ends at total`)
				for i = 2, #plan.phases do
					near(plan.phases[i].from, plan.phases[i - 1].to, 1e-9, `{kind} gap before phase {i}`)
				end
			end
		end,
	},
	{
		name = "tactical skips the rack, empty racks for chamberTime, rack-only only racks",
		run = function()
			T.eq(
				phaseNames(WeaponAnim.reloadPlan("tactical", 2.4, 0.5)),
				"raise,grab,pull,fetch,insert,tug,stow,lower"
			)
			local empty = WeaponAnim.reloadPlan("empty", 2.9, 0.5)
			T.eq(phaseNames(empty), "raise,release,fetch,insert,tug,rack,lower")
			near(empty.phases[6].to - empty.phases[6].from, 0.5, 1e-9, "rack length")
			T.eq(phaseNames(WeaponAnim.reloadPlan("rack", 0.5, 0.5)), "raise,rack,lower")
		end,
	},
	{
		name = "rifle reload follows the 3 s study: up by ~0.3 s, mag seated ~1.5-2.0 s",
		run = function()
			local plan = WeaponAnim.reloadPlan("empty", 3.0, 0.5)
			near(plan.phases[1].to, 0.25, 1e-6, "raise end")
			local seat: number? = nil
			for _, e in plan.events do
				if e.name == "magSeat" then
					seat = e.at
				end
			end
			T.truthy(seat ~= nil and (seat :: number) > 1.5 and (seat :: number) < 2.0, `seat at {seat}`)
		end,
	},
	{
		name = "empty reload: the mag drops, a new one rides the hand up and is seated, then the rack",
		run = function()
			local plan = WeaponAnim.reloadPlan("empty", 3, 0.5)
			local start = WeaponAnim.sampleReload(plan, 0.01)
			T.eq(start.oldMag, "gun", "still in at the start")
			local release = plan.phases[2]
			local after = WeaponAnim.sampleReload(plan, release.to - 0.01)
			T.eq(after.oldMag, "dropped", "dropped by the end of the release")
			T.truthy((after.hand.pouch or 0) > 0.9, "hand heading for the rig")
			local fetch = plan.phases[3]
			local back = WeaponAnim.sampleReload(plan, fetch.to - 0.01)
			T.eq(back.newMag, "hand", "new mag in hand")
			T.truthy((back.hand.below or 0) > 0.9, "back under the magwell")
			local insert = plan.phases[4]
			T.eq(WeaponAnim.sampleReload(plan, insert.to - 0.01).newMag, "well", "seated")
			local rack = plan.phases[6]
			local slap = WeaponAnim.sampleReload(plan, rack.from + (rack.to - rack.from) * 0.5)
			T.eq(slap.phase, "rack")
			T.truthy((slap.hand.catch or 0) > 0.9, "palm on the bolt catch")
			local done = WeaponAnim.sampleReload(plan, 3.01)
			T.eq(done.phase, nil)
			near(done.raise, 0, 1e-9, "back at the hip")
		end,
	},
	{
		name = "tactical reload keeps the old mag: pulled in hand, both held, stowed after the seat",
		run = function()
			local plan = WeaponAnim.reloadPlan("tactical", 2.4, 0.5)
			local seenAside, seenGone, dropped = false, false, false
			local seatAt, stowAt = 0, 0
			for _, e in plan.events do
				if e.name == "magSeat" then
					seatAt = e.at
				elseif e.name == "stow" then
					stowAt = e.at
				elseif e.name == "magDrop" then
					dropped = true
				end
			end
			T.falsy(dropped, "never dropped")
			T.truthy(seatAt > 0 and stowAt > seatAt, "stowed after the new mag is in")
			for i = 0, 240 do
				local f = WeaponAnim.sampleReload(plan, i / 100)
				T.truthy(f.oldMag ~= "dropped", "old mag never dropped")
				if f.oldMag == "hand" and f.newMag == "hand" then
					seenAside = seenAside or f.oldAside > 0.9
				end
				seenGone = seenGone or f.oldMag == "gone"
			end
			T.truthy(seenAside, "both mags in hand")
			T.truthy(seenGone, "old mag stowed")
		end,
	},
	{
		name = "events are sorted, inside the reload, and the seat lands inside the insert",
		run = function()
			for _, kind in { "tactical", "empty", "rack" } :: { WeaponAnim.ReloadKind } do
				local plan = WeaponAnim.reloadPlan(kind, 2.7, 0.6)
				local last = 0
				for _, e in plan.events do
					T.truthy(e.at >= last and e.at < plan.total, `{kind} {e.name} at {e.at}`)
					last = e.at
					if e.name == "magSeat" then
						local p = WeaponAnim.phaseAt(plan, e.at)
						T.eq(p and p.name, "insert", "seat inside insert")
					end
				end
			end
		end,
	},
	{
		name = "curves stay in 0..1 and end at rest",
		run = function()
			for i = 0, 100 do
				local u = i / 100
				local lift, travel, hand = WeaponAnim.boltCycle(u)
				for _, v in { lift, travel, hand, WeaponAnim.pumpCycle(u), WeaponAnim.rackTravel(u, false) } do
					T.truthy(v >= 0 and v <= 1, `curve in range at {u}`)
				end
				local down, port, push = WeaponAnim.shellCycle(u)
				T.truthy(
					down >= 0 and down <= 1 and port >= 0 and port <= 1 and push >= 0 and push <= 1,
					"shell"
				)
			end
			local lift, travel, hand = WeaponAnim.boltCycle(1)
			T.eq(lift + travel + hand, 0)
			near(WeaponAnim.rackTravel(1, false), 0, 1e-9, "handle home")
			near(WeaponAnim.rackTravel(0.3, true), 1, 1e-9, "locked slide stays back")
			near(WeaponAnim.rackTravel(1, true), 0, 1e-9, "released slide home")
		end,
	},
	{
		name = "bolt travels only while lifted",
		run = function()
			for i = 1, 99 do
				local lift, travel = WeaponAnim.boltCycle(i / 100)
				if travel > 0.01 then
					T.truthy(lift > 0.5, `bolt lifted while back at {i / 100}`)
				end
			end
		end,
	},
	{
		name = "slide kicks back and returns, or locks open when dry",
		run = function()
			near(WeaponAnim.slideKick(0.07, 0.07, false), 0, 1e-9, "home")
			near(WeaponAnim.slideKick(0.0245, 0.07, false), 1, 1e-6, "fully back a third of the way in")
			near(WeaponAnim.slideKick(0.5, 0.07, true), 1, 1e-9, "locked")
		end,
	},
	{
		name = "every weapon has an anim style",
		run = function()
			local expected = {
				p9_warden = "pistol",
				ar556_sentry = "rifle",
				m12_harrow = "shotgun",
				k45_bramble = "smg",
				sr308_longrun = "battle",
				b338_ridge = "bolt",
			}
			for id, style in expected do
				local stats = Weapons.get(id)
				T.truthy(stats ~= nil, id)
				T.eq(WeaponAnim.styleOf(stats :: any), style, id)
			end
			T.eq(WeaponAnim.styleOf({ internalMag = true, reloadTime = 0.5 }), "shotgun")
			T.eq(WeaponAnim.styleOf({ fireModes = { "bolt" }, reloadTime = 3 }), "bolt")
		end,
	},
	{
		name = "server kind wins; otherwise the chamber decides",
		run = function()
			T.eq(WeaponAnim.kindFor("rack", false), "rack")
			T.eq(WeaponAnim.kindFor(nil, true), "tactical")
			T.eq(WeaponAnim.kindFor(nil, false), "empty")
			T.eq(WeaponAnim.kindFor("shell", true), "tactical")
		end,
	},
	{
		name = "draw, holster, inspect and mag check start and end at rest",
		run = function()
			near(WeaponAnim.drawAway(0, 0.4), 1, 1e-9, "draw starts away")
			near(WeaponAnim.drawAway(0.4, 0.4), 0, 1e-9, "drawn")
			near(WeaponAnim.holsterAway(0.3, 0.3), 1, 1e-9, "holstered")
			local s = WeaponAnim.INSPECT_SECONDS
			near((WeaponAnim.inspect(0, s)), 0, 1e-9, "inspect start")
			near((WeaponAnim.inspect(s / 2, s)), 1, 1e-9, "inspect held")
			near((WeaponAnim.inspect(s, s)), 0, 1e-9, "inspect end")
			local tilt, hand, pull = WeaponAnim.magCheck(0.6, WeaponAnim.MAG_CHECK_SECONDS)
			T.truthy(tilt > 0.9 and hand > 0.9 and pull > 0.5, "mag check midway")
		end,
	},
	{
		name = "dropped pieces fall at real-world gravity",
		run = function()
			near(WeaponAnim.fall(0, 0), 0, 1e-9)
			near(WeaponAnim.fall(0.5, 0), -0.5 * WeaponAnim.GRAVITY * 0.25, 1e-9)
			T.truthy(WeaponAnim.fall(0.1, 5) > 0, "thrown up first")
		end,
	},
	{
		name = "third-person pose raises the gun while reloading and rests otherwise",
		run = function()
			local r0, l0, i0 = WeaponAnim.bodyPose(nil, 1, 2)
			T.eq(r0 + l0 + i0, 0)
			local r = WeaponAnim.bodyPose("tactical", 1.2, 2.4)
			T.truthy(r > 40, "right arm up mid reload")
			local lowest = math.huge
			for i = 0, 100 do
				local _, left = WeaponAnim.bodyPose("tactical", 2.4 * i / 100, 2.4)
				lowest = math.min(lowest, left)
			end
			T.truthy(lowest < -15, "left arm down at the rig")
			local r1, l1, s1, roll1 = WeaponAnim.bodyPose("empty", 3.5, 3)
			T.eq(r1 + l1 + s1 + roll1, 0, "rests after the reload")
		end,
	},
	{
		name = "springs settle on the target; underdamped ones overshoot first",
		run = function()
			local soft = WeaponAnim.spring(4, 0.4)
			local stiff = WeaponAnim.spring(4, 1.0)
			local peakSoft, peakStiff = 0, 0
			for _ = 1, 120 do
				peakSoft = math.max(peakSoft, WeaponAnim.springStep(soft, 1, 1 / 60))
				peakStiff = math.max(peakStiff, WeaponAnim.springStep(stiff, 1, 1 / 60))
			end
			T.truthy(peakSoft > 1.05, `soft spring overshoots ({peakSoft})`)
			T.truthy(peakStiff <= 1 + 1e-6, `critically damped doesn't ({peakStiff})`)
			near(soft.x, 1, 0.01, "soft settled")
			near(stiff.x, 1, 0.01, "stiff settled")
			-- A kick swings away and comes back.
			local k = WeaponAnim.spring(8, 0.35)
			WeaponAnim.springKick(k, 1)
			local peak = 0
			for _ = 1, 180 do
				peak = math.max(peak, WeaponAnim.springStep(k, 0, 1 / 60))
			end
			T.truthy(peak > 0.3, "kick moved it")
			near(k.x, 0, 0.01, "kick settled")
			-- A huge frame doesn't blow it up.
			local big = WeaponAnim.spring(12, 0.3)
			WeaponAnim.springStep(big, 1, 5)
			T.truthy(math.abs(big.x) < 3, "stable on a long frame")
		end,
	},
	{
		name = "curves: overshoot and anticipation start at 0, end at 1, and go past on the way",
		run = function()
			near(WeaponAnim.overshoot(0, 1.7), 0, 1e-9, "overshoot start")
			near(WeaponAnim.overshoot(1, 1.7), 1, 1e-9, "overshoot end")
			local peak, dip = 0, 0
			for i = 0, 100 do
				peak = math.max(peak, WeaponAnim.overshoot(i / 100, 1.7))
				dip = math.min(dip, WeaponAnim.anticipate(i / 100, 0.4))
			end
			T.truthy(peak > 1.05, "goes past")
			T.truthy(dip < -0.01, "counter-move first")
			near(WeaponAnim.anticipate(1, 0.4), 1, 1e-9, "anticipate end")
			near(WeaponAnim.wobble(0, 4, 8), 0, 1e-9, "wobble starts at rest")
			T.truthy(math.abs(WeaponAnim.wobble(2, 4, 8)) < 1e-3, "wobble dies out")
			near(WeaponAnim.thumbFlick(0), 0, 1e-9, "flick start")
			near(WeaponAnim.thumbFlick(WeaponAnim.THUMB_FLICK_SECONDS), 0, 1e-9, "flick end")
			T.truthy(WeaponAnim.thumbFlick(WeaponAnim.THUMB_FLICK_SECONDS * 0.3) > 0.95, "flick out")
			near(WeaponAnim.triggerTwitch(WeaponAnim.DRY_FIRE_SECONDS), 0, 1e-9, "twitch end")
			local tilt, hand, pull = WeaponAnim.chamberCheck(
				WeaponAnim.CHAMBER_CHECK_SECONDS * 0.5,
				WeaponAnim.CHAMBER_CHECK_SECONDS
			)
			T.truthy(tilt > 0.9 and hand > 0.9, "chamber check holds the action")
			near(pull, WeaponAnim.CHAMBER_PULL, 1e-6, "pulled only a little")
			local a, b, c =
				WeaponAnim.chamberCheck(WeaponAnim.CHAMBER_CHECK_SECONDS, WeaponAnim.CHAMBER_CHECK_SECONDS)
			T.eq(a + b + c, 0)
		end,
	},
	{
		name = "every weapon has a valid reload profile in its data",
		run = function()
			for _, stats in Weapons.all() do
				T.truthy(WeaponAnim.validProfileFields(stats :: any), `{stats.itemId} profile fields`)
				local profile = WeaponAnim.profileOf(stats :: any)
				T.eq(profile.reload, (stats :: any).reloadStyle, stats.itemId)
				T.eq(profile.rack, (stats :: any).rackStyle, stats.itemId)
				T.eq(profile.release, (stats :: any).magReleaseStyle, stats.itemId)
				if stats.internalMag then
					T.eq(profile.reload, "tube", `{stats.itemId} tube`)
				end
				if table.find(stats.fireModes, "bolt") ~= nil then
					T.eq(profile.rack, "boltAction", `{stats.itemId} bolt`)
				end
			end
			-- Unknown values fall back to the style's.
			local p = WeaponAnim.profileOf({ animStyle = "pistol", rackStyle = "nope", reloadTime = 1.8 })
			T.eq(p.rack, "slideRelease")
			for _, style in
				{ "pistol", "smg", "rifle", "battle", "bolt", "shotgun", "lmg" } :: { WeaponAnim.Style }
			do
				T.truthy(WeaponAnim.DEFAULT_PROFILES[style] ~= nil, style)
			end
		end,
	},
	{
		name = "every weapon, profile and kind: phases fill the server time back to back, hands sum to 1",
		run = function()
			local profiles: { WeaponAnim.Profile } = {}
			for _, stats in Weapons.all() do
				table.insert(profiles, WeaponAnim.profileOf(stats :: any))
			end
			for _, reload in WeaponAnim.RELOAD_STYLES do
				for _, rack in WeaponAnim.RACK_STYLES do
					for _, release in WeaponAnim.RELEASE_STYLES do
						table.insert(profiles, { reload = reload, rack = rack, release = release })
					end
				end
			end
			for _, profile in profiles do
				for _, kind in { "tactical", "empty", "rack" } :: { WeaponAnim.ReloadKind } do
					for _, locked in { false, true } do
						for _, seconds in { 0.4, 1.8, 3.2, 6.5 } do
							local label = `{profile.reload}/{profile.rack}/{profile.release} {kind} {seconds}`
							local plan = WeaponAnim.reloadPlan(kind, seconds, 0.6, profile, locked)
							near(plan.phases[1].from, 0, 1e-9, label)
							near(plan.phases[#plan.phases].to, seconds, 1e-9, label)
							local sum = 0
							for i, ph in plan.phases do
								T.truthy(ph.to >= ph.from, `{label} phase {ph.name} length`)
								sum += ph.to - ph.from
								if i > 1 then
									near(ph.from, plan.phases[i - 1].to, 1e-9, `{label} gap`)
								end
							end
							near(sum, seconds, 1e-9, `{label} sum`)
							T.eq(plan.phases[#plan.phases].name, "lower", label)
							for i = 0, 50 do
								local f = WeaponAnim.sampleReload(plan, seconds * i / 50)
								local w = 0
								for _, v in f.hand do
									w += v
								end
								near(w, 1, 1e-6, `{label} hand weights`)
								T.truthy(f.rack >= -0.01 and f.rack <= 1.08, `{label} rack {f.rack}`)
							end
						end
					end
				end
			end
		end,
	},
	{
		name = "per-gun choreography: hook and bolt lock open first, pistols slide-release or rack overhand",
		run = function()
			local function names(id: string, kind: WeaponAnim.ReloadKind, locked: boolean?): string
				local stats = Weapons.get(id) :: any
				local plan = WeaponAnim.reloadPlan(
					kind,
					stats.reloadTime + stats.chamberTime,
					stats.chamberTime,
					WeaponAnim.profileOf(stats),
					locked
				)
				return phaseNames(plan)
			end
			T.eq(names("k45_bramble", "empty"), "lock,raise,release,fetch,insert,tug,rack,lower")
			T.eq(names("b338_ridge", "empty"), "lock,raise,release,fetch,insert,tug,rack,lower")
			T.eq(names("ar556_sentry", "empty"), "raise,release,fetch,insert,tug,rack,lower")
			T.eq(names("m12_harrow", "empty"), "raise,rack,lower")
			-- Hook: the handle stays back between the lock and the slap.
			local k45 = Weapons.get("k45_bramble") :: any
			local plan = WeaponAnim.reloadPlan("empty", 2.55, 0.45, WeaponAnim.profileOf(k45))
			local fetch = plan.phases[4]
			near(WeaponAnim.sampleReload(plan, (fetch.from + fetch.to) / 2).rack, 1, 1e-9, "handle held open")
			-- Bolt: open (lifted) through the swap, closed at the end.
			local b338 = Weapons.get("b338_ridge") :: any
			local bolt = WeaponAnim.reloadPlan("empty", 4.3, 1.1, WeaponAnim.profileOf(b338))
			local mid = WeaponAnim.sampleReload(bolt, (bolt.phases[4].from + bolt.phases[4].to) / 2)
			T.truthy(mid.boltLift > 0.99 and mid.rack > 0.99, "bolt open during the swap")
			local closed = WeaponAnim.sampleReload(bolt, bolt.phases[7].to - 0.01)
			near(closed.boltLift + closed.rack, 0, 1e-6, "bolt closed")
			-- Pistol: slide stop (thumb) when locked back, overhand otherwise.
			local p9 = WeaponAnim.profileOf(Weapons.get("p9_warden") :: any)
			local locked = WeaponAnim.reloadPlan("empty", 2.2, 0.4, p9, true)
			local rack = locked.phases[6]
			local f = WeaponAnim.sampleReload(locked, rack.from + (rack.to - rack.from) * 0.3)
			T.truthy(f.thumb > 0.5, "thumb on the slide stop")
			T.truthy((f.hand.rest or 0) > 0.9, "support hand stays on the grip")
			local open = WeaponAnim.reloadPlan("rack", 0.4, 0.4, p9, false)
			local g = WeaponAnim.sampleReload(open, 0.2)
			T.truthy((g.hand.top or 0) > 0.9 and g.rack > 0.5, "overhand rack")
			-- Paddle: the support hand is on the mag when it lets go.
			local paddle = WeaponAnim.reloadPlan("empty", 2.55, 0.45, WeaponAnim.profileOf(k45))
			for _, e in paddle.events do
				if e.name == "magRelease" then
					local h = WeaponAnim.sampleReload(paddle, e.at)
					T.truthy((h.hand.mag or 0) > 0.9, "hand on the paddle")
				end
			end
		end,
	},
	{
		name = "belt-fed: lid opens, box swaps, belt laid, lid slapped shut",
		run = function()
			local profile = WeaponAnim.DEFAULT_PROFILES.lmg
			local plan = WeaponAnim.reloadPlan("tactical", 6.5, 0.8, profile)
			T.eq(phaseNames(plan), "raise,lidOpen,release,fetch,insert,belt,lidClose,lower")
			local belt = plan.phases[6]
			near(WeaponAnim.sampleReload(plan, (belt.from + belt.to) / 2).lid, 1, 1e-9, "lid up")
			local lower = plan.phases[8]
			near(WeaponAnim.sampleReload(plan, lower.from + 0.01).lid, 0, 1e-9, "lid shut")
			local slap = false
			for _, e in plan.events do
				slap = slap or e.name == "lidSlap"
			end
			T.truthy(slap, "lid slap event")
		end,
	},
	{
		name = "heavier and clumsier guns have more inertia: softer pose springs",
		run = function()
			local pistol = WeaponAnim.inertia(0.7, 82)
			local rifle = WeaponAnim.inertia(2.9, 55)
			local sniper = WeaponAnim.inertia(6, 30)
			T.truthy(pistol < rifle and rifle < sniper, "ordered")
			local fp = WeaponAnim.poseSpring(pistol)
			local fs, ds = WeaponAnim.poseSpring(sniper)
			T.truthy(fp > fs, "sniper slower")
			T.truthy(ds < 0.62, "sniper swings more")
		end,
	},
}
