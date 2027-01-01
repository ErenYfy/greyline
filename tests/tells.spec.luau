--!strict
-- What enemies tell each other, and the player who listens; and that they don't
-- stand inside each other while they look for that player.
local harness = require("./harness")
local arena = require("./arena")
local Cues = harness.shared("Cues")
local Guns = harness.shared("Guns")
local Mind = harness.shared("Ai/Mind")
local Squad = harness.shared("Ai/Squad")
local Vector3 = harness.Vector3

local QUIET = { patrol = true, follow = true, post = true }

-- Three of them (or fewer) see somebody step out from behind a wall, who then
-- goes back behind it or leaves for good. What they say, with the times.
local function seen(seed: number, many: number, leaves: boolean): any
	local a = arena.new({ { x0 = -14, x1 = 14, z0 = -1, z1 = 1, height = 9 } }, seed, 300)
	local player = a:add({ side = "p", at = Vector3.new(18, 0, -3), brain = false })
	local squad, list = Squad.new(), {}
	for i = 1, many do
		local at = Vector3.new(i * 8 - 16, 0, -60)
		table.insert(list, a:add({ side = "enemy", at = at, look = Vector3.new(0, 0, 1), squad = squad }))
	end
	local told: { any }, last: { [any]: any } = {}, {}
	local shot: number?, hid: number? = nil, nil
	for _ = 1, 20 * 120 do
		a:step()
		player.health = 1
		for _, e in list do
			local order = e.order
			if order and order ~= last[e] then
				last[e] = order
				if order.say then
					table.insert(told, { word = order.say, at = a.now, from = e })
				end
			end
			shot = shot or (if e.shots > 0 then a.now else nil)
		end
		if hid == nil and told[1] and a.now - told[1].at > 1.5 then
			hid = a.now
			player.position = if leaves then Vector3.new(0, 0, 900) else Vector3.new(0, 0, 6)
		end
	end
	local calm = true
	for _, e in list do
		calm = calm and QUIET[e.order.state] == true
	end
	return { told = told, shot = shot, hid = hid, calm = calm }
end

local function first(run: any, word: string): any?
	for _, one in run.told do
		if one.word == word then
			return one
		end
	end
	return nil
end

return {
	["whoever listens knows: seen, lost, and all clear only when they really gave up"] = function()
		for seed = 1, 4 do
			local run = seen(seed, 3, true)
			local there, lost, clear = first(run, "there"), first(run, "lost"), first(run, "clear")
			assert(there and run.shot and run.shot - there.at > 0.5, "shoots before anybody can hear it")
			assert(lost and lost.at - run.hid > 4 and lost.at - run.hid < 19, "doesn't say they are gone")
			assert(clear and clear.at > lost.at + 20, "gives up at once, or never says so")
			assert(run.calm, "says all clear and goes on")
			local shown = 0
			for _, one in run.told do
				shown += if one.word == "there" and one.at < lost.at then 1 else 0
			end
			assert(shown == 1, `{shown} knock at once`)
			local clears, from = 0, {}
			for _, one in run.told do
				if one.word == "clear" then
					clears += 1
					from[one.from] = true
				end
			end
			assert(clears == 2, `{clears} times all clear`)
			local people = 0
			for _ in from do
				people += 1
			end
			assert(people == 2, "answers himself")
		end
	end,
	["nobody says all clear while the player still sits there"] = function()
		for seed = 1, 4 do
			local run = seen(seed, 3, false)
			local clear = first(run, "clear")
			assert(clear == nil or run.calm, "a lie")
		end
	end,
	["somebody alone doesn't knock for friends"] = function()
		local run = seen(2, 1, true)
		assert(first(run, "lostAlone") and first(run, "clearAlone"), "not a sound")
		assert(not first(run, "lost") and not first(run, "clear") and not first(run, "there"), "to whom?")
		for _, word in { "lostAlone", "clearAlone", "contact" } do
			for _, cue in Cues.words[word] do
				assert(cue.name ~= "combat/clang", `{word} knocks`)
			end
		end
	end,
	["every sign has its recordings, with every gun, and no two are the same"] = function()
		local heard: { [string]: string } = {}
		for word, cues in Cues.words do
			local all = ""
			for _, cue in cues do
				all ..= `{cue.name} {cue.after} {cue.pitch or 1};`
				for _, gun in if cue.gun then Guns.list else { { sounds = "" } } do
					assert(
						#Cues.takes(cue, gun.sounds) > 0,
						`{word}: no {cue.name} for {gun.id or "anybody"}`
					)
				end
			end
			assert(heard[all] == nil, `{word} sounds like {heard[all]}`)
			heard[all] = word
		end
	end,
	["two groups in one small store room keep out of each other"] = function()
		local heap, inside = 0, 0
		for seed = 1, 6 do
			local function box(x0: number, x1: number, z0: number, z1: number, height: number)
				return { x0 = x0, x1 = x1, z0 = z0, z1 = z1, height = height }
			end
			local a = arena.new({
				box(-8, -7, -7, 7, 9),
				box(7, 8, -7, 7, 9),
				box(-8, 8, -7, -6, 9),
				box(-8, -2.5, 6, 7, 9),
				box(2.5, 8, 6, 7, 9),
				box(3, 7, -6, -1, 3),
			}, seed, 200)
			local one, two = Squad.new(), Squad.new()
			for i = 1, 5 do
				local at = Vector3.new(12 * i - 30, 0, 30 + i % 2 * 8)
				a:add({ side = "enemy", at = at, squad = if i < 4 then one else two })
			end
			for second = 1, 50 do
				if second % 8 == 1 then
					for _, p in a.people do
						Mind.hear(p.mind, a:world(p), nil, Vector3.new(-2, 0, -1), 0.8, p.position)
					end
				end
				a:run(1)
				for i, p in a.people do
					if math.abs(p.position.X) < 7 and math.abs(p.position.Z) < 6 then
						inside += 1
					end
					for j = i + 1, #a.people do
						local q = a.people[j]
						local still = p.velocity.Magnitude < 1 and q.velocity.Magnitude < 1
						if still and (p.position - q.position).Magnitude < 2.6 then
							heap += 1
						end
					end
				end
			end
		end
		assert(heap < 20, `{heap} seconds inside each other`) -- 60 before
		assert(inside > 100, `nobody looks in there: {inside}`)
	end,
}
