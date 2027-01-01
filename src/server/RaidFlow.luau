--!strict
-- One raid from beginning to end: waits until everyone has arrived, puts the
-- squads on the map, runs the clock and the ways out, and sends people back to
-- the lobby when they got out, died or ran out of time.
--
-- Where nobody can travel (Studio, or before publishing) everyone who joins is
-- in the raid, and going back means a new life in the same place.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ai = require("./Ai")
local Characters = require("./Characters")
local Collection = require(ReplicatedStorage.Shared.Progress.Collection)
local Doors = require("./Doors")
local Drifters = require("./Drifters")
local Extracts = require(ReplicatedStorage.Shared.Raid.Extracts)
local Fate = require(ReplicatedStorage.Shared.Raid.Fate)
local Haul = require(ReplicatedStorage.Shared.Raid.Haul)
local Health = require("./Health")
local Injuries = require("./Injuries")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require("./InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local Kills = require(ReplicatedStorage.Shared.Raid.Kills)
local Levels = require(ReplicatedStorage.Shared.Progress.Levels)
local Loot = require("./Loot")
local Map = require(ReplicatedStorage.Shared.Map)
local Marks = require("./Marks")
local Meets = require("./Meets")
local Near = require("./Near")
local Net = require(ReplicatedStorage.Shared.Net)
local Newcomer = require(ReplicatedStorage.Shared.Raid.Newcomer)
local Newcomers = require("./Newcomers")
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Queue = require(ReplicatedStorage.Shared.Raid.Queue)
local RaidLog = require("./RaidLog")
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Rosters = require("./Rosters")
local Rules = require(ReplicatedStorage.Shared.Raid.Rules)
local Saves = require("./Saves")
local Sleepers = require("./Sleepers")
local Spawns = require(ReplicatedStorage.Shared.Raid.Spawns)
local Standing = require(ReplicatedStorage.Shared.Raid.Standing)
local Story = require(ReplicatedStorage.Shared.Raid.Story)
local Town = require(ReplicatedStorage.Shared.Map.Marks)
local Train = require(ReplicatedStorage.Shared.Raid.Train)
local Travel = require("./Travel")
local Soldiers = require("./Soldiers")
local Uniforms = require("./Uniforms")
local Wear = require("./Wear")
local Weather = require("./Weather")

-- What everyone in the raid gets to know. Times are the server's clock.
export type State = {
	phase: "waiting" | "running" | "over",
	here: number,
	expected: number,
	startsAt: number?, -- the squads go in then
	at: Vector3?, -- and this is where yours will stand: what is there can be loaded
	endsAt: number?,
	exits: { { id: string, position: Vector3, open: boolean } },
	squad: { number }, -- user ids, yours included
	called: { string }?, -- what they are called, in the same order
	practice: boolean?, -- nobody else in there, and nothing of it counts
}

export type Exit = {
	id: string,
	status: Extracts.Status,
	changesAt: number?, -- when the pickup arrives, or leaves again
	leaveAt: number?, -- when you're out, if you keep standing there
	early: boolean?, -- leaving now would only be a run through
}

export type Outcome = "extracted" | "died" | "missing"

export type Result = {
	outcome: Outcome,
	exit: string?, -- name of the way out
	exitId: string?,
	time: number, -- seconds in the raid
	players: number, -- kills
	enemies: number,
	kills: { Kills.Kill }, -- and who they were, in order
	found: number, -- Marks worth of things found and brought out
	through: boolean?, -- out too early to count: nothing of it is "found in raid"
	haul: { Haul.Find }, -- and what they were
	new: { string }?, -- those they never brought out before
	loss: Haul.Loss?, -- what dying cost; not on a drifter run, those things aren't theirs
	place: string?, -- where on the map it ended, if that has a name
	backAt: number,
	mates: number, -- of the squad, still in the raid: they can be watched
	squad: { Fate.Fate }, -- what became of the others so far; news of it come as RaidSquad
	standing: number?, -- after a drifter run: what the drifters think of you
	practice: boolean?, -- nothing of it counts
	gaveUp: boolean?, -- their own wish, not the clock
}

type Runner = {
	-- waiting: not in the world yet · in: in the raid · out: it's over for them
	-- · gone: on the way back
	state: "waiting" | "in" | "out" | "gone",
	squad: number,
	home: string,
	drifter: boolean,
	startedAt: number,
	outAt: number,
	backAt: number?, -- when they are sent home, once it's over for them
	players: number,
	enemies: number,
	kills: { Kills.Kill },
	exit: string?, -- the way out they stand in
	since: number?, -- how long already
	told: string?, -- the last RaidExit they got
	shelter: { character: Model, from: Vector3, till: number }?, -- until they see the raid
	watching: Player?, -- the mate whose eyes they look through
	back: Sleepers.Sleeper?, -- their soldier was waiting for them; until they stand again
	queued: boolean?, -- their turn to go in comes in a moment
}

type Zone = { id: string, at: CFrame, size: Vector3, door: Vector3 }

local RaidFlow = {}

local TICK = 0.2
local CALM = 120 -- studs without enemies around somebody who comes later
local SHELTER_MOVES = 5 -- studs; whoever walks can see
local ABSENT = 10 -- seconds into the raid until a squad is told who never came
local LAST_LOOK = 20 -- seconds a watcher has at least to read how it ended, once nobody is left

local phase: "waiting" | "running" | "over" = "waiting"
local startedAt, endsAt = 0, 0
local firstAt: number? = nil -- when the first one was ready
local startsAt: number? = nil -- it is being counted down
local roster: Queue.Raid? = nil
local runners: { [Player]: Runner } = {}
local continued = false -- this raid was in another server before, see Rosters.claim
local waits: { [string]: string } = {} -- and who can still come from there, see Queue.Raid
local claiming = false
local closing = false -- the server goes down: nobody comes back into this one
local refused: { [Player]: boolean } = {} -- they have no place here
local finished: { [number]: boolean } = {} -- user ids whose raid is over
local places: { Spawns.Place } = {}
local starts: { number } = {} -- place of each squad
local markers: { [Vector3]: BasePart } = {} -- what marks a place in the world
local placed: { [Spawns.Place]: number } = {} -- how many stand at each place
local zones: { Zone } = {}
local exits: { [string]: Extracts.Exit } = {}
local localSquads = 0
local fates: { [number]: { Fate.Fate } } = {} -- of everybody who was put on the map, by squad
local random = Random.new()
local limit = RateLimiter.new(3, 5)
local watchLimit = RateLimiter.new(3, 5)
local startListeners: { () -> () } = {}
local outListeners: { (player: Player, result: Result) -> () } = {}

local function roll(): number
	return random:NextNumber()
end

local function now(): number
	return workspace:GetServerTimeNow() :: number
end

-- Runs when the squads go in.
function RaidFlow.onStart(listener: () -> ())
	table.insert(startListeners, listener)
end

-- Runs when it's over for someone, dead or alive, before they leave.
function RaidFlow.onOut(listener: (player: Player, result: Result) -> ())
	table.insert(outListeners, listener)
end

-- Seconds left, or nil when no raid is running.
function RaidFlow.left(): number?
	return if phase == "running" then math.max(0, endsAt - now()) else nil
end

-- When the train comes in this raid, for server/Train. Nobody else is told.
function RaidFlow.train(): Train.Plan?
	for _, exit in exits do
		if exit.plan and phase == "running" then
			return exit.plan
		end
	end
	return nil
end

function RaidFlow.sameSquad(a: Player, b: Player): boolean
	local one, two = runners[a], runners[b]
	return one ~= nil and two ~= nil and one.squad == two.squad
end

-- The same for somebody whose connection is gone.
function RaidFlow.mateOf(player: Player, id: number): boolean
	local runner = runners[player]
	return runner ~= nil and roster ~= nil and Queue.squadOf(roster, id) == runner.squad
end

local function readMap()
	Marks.lay()
	local points: { { at: CFrame, group: string? } } = {}
	for _, part in CollectionService:GetTagged("PlayerSpawn") do
		if part:IsA("BasePart") then
			local group = part:GetAttribute("Group")
			markers[part.Position] = part
			table.insert(points, { at = part.CFrame, group = if type(group) == "string" then group else nil })
		end
	end
	if #points == 0 then
		warn("[RaidFlow] the map has no PlayerSpawn, so everyone starts in the middle")
		points[1] = { at = CFrame.new(), group = nil }
	end
	places = Spawns.places(points)
	zones = {}
	for _, part in CollectionService:GetTagged("Extract") do
		local id = part:GetAttribute("Id")
		local def = Extracts.get(id :: any)
		if def and def.train and #CollectionService:GetTagged("ArmyTrain") == 0 then
			continue -- a map without the train itself has no such way out
		end
		if part:IsA("BasePart") and type(id) == "string" and def then
			local door = part:GetAttribute("Door")
			table.insert(zones, {
				id = id,
				at = part.CFrame,
				size = part.Size,
				door = if typeof(door) == "Vector3" then door else part.Position,
			})
		else
			warn(`[RaidFlow] {part.Name} is an extract without a known Id`)
		end
	end
end

local function newExits()
	exits = {}
	for _, zone in zones do
		if exits[zone.id] == nil then
			exits[zone.id] = Extracts.new(Extracts.get(zone.id) :: Extracts.Def, roll, startedAt)
		end
	end
end

local function isReady(player: Player): boolean
	return Saves.data(player) ~= nil
end

-- In Studio, where nobody comes from a lobby, an attribute says so.
local function practising(): boolean
	return if roster
		then roster.practice == true
		else not Travel.possible() and workspace:GetAttribute("TestPractice") == true
end

local function counts(): (number, number)
	local here, all = 0, 0
	for player in runners do
		all += 1
		here += if isReady(player) then 1 else 0
	end
	return here, if roster then Queue.players(roster) else math.max(1, all)
end

local function squadIds(runner: Runner): { number }
	if roster then
		return roster.squads[runner.squad].ids
	end
	local ids = {}
	for player, other in runners do
		if other.squad == runner.squad then
			table.insert(ids, player.UserId)
		end
	end
	return ids
end

local quietPlace: () -> number

-- Where a squad starts. One that came after a raid had left gets a quiet place. Where
-- people join as they like it is the next one in turn.
local function placeOf(runner: Runner): Spawns.Place
	local place = starts[runner.squad] or (if roster then quietPlace() else (runner.squad - 1) % #places + 1)
	starts[runner.squad] = place
	return places[place]
end

local function tell(player: Player, runner: Runner)
	local here, expected = counts()
	local list = {}
	local listed: { [string]: boolean } = {}
	for _, zone in zones do
		if phase == "running" and not listed[zone.id] then
			listed[zone.id] = true
			-- Whether a train comes at all is for them to find out.
			table.insert(list, { id = zone.id, position = zone.door, open = exits[zone.id].open })
		end
	end
	local state: State = {
		phase = phase,
		here = here,
		expected = expected,
		startsAt = startsAt,
		at = if startsAt and not runner.drifter then placeOf(runner)[1].Position else nil,
		endsAt = if phase == "running" then endsAt else nil,
		exits = list,
		squad = squadIds(runner),
		called = if roster then roster.squads[runner.squad].names else nil,
		practice = practising(),
	}
	Net.event("RaidState"):FireClient(player, state)
end

local function tellAll()
	for player, runner in runners do
		-- News of the raid would wipe the result off the screen.
		if runner.state == "waiting" or runner.state == "in" then
			tell(player, runner)
		end
	end
end

-- The ground under a point, so nobody starts inside a slope.
local function onGround(at: CFrame): CFrame
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris" -- passes through people
	local result = workspace:Raycast(at.Position + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), params)
	return if result then CFrame.new(result.Position) * at.Rotation else at
end

-- There, looking where nothing stands right in front of them.
local EYES = Vector3.new(0, 4.5, 0)
local function facing(at: CFrame): CFrame
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris"
	return Spawns.facing(at, function(way)
		local result = workspace:Raycast(at.Position + EYES, way * 60, params)
		return if result then result.Distance else 60
	end)
end

local deploy: (player: Player, runner: Runner) -> ()

local function goBack(player: Player, runner: Runner, why: Travel.Why?)
	if runner.state == "gone" or runners[player] ~= runner then
		return
	end
	runner.state = "gone"
	runner.watching, player.ReplicationFocus = nil, nil
	if Travel.possible() then
		-- Not before it is stored how it ended for them: this may be the last one here.
		task.spawn(function()
			Saves.settle(player)
			if player.Parent then
				Travel.toLobby(player, runner.home, why)
			end
		end)
		return
	end
	runner.state = "waiting" -- the clock below puts them back in
	finished[player.UserId] = nil
end

-- The squad mates that are still in the raid.
local function matesOf(player: Player, runner: Runner): { Player }
	local list: { Player } = {}
	for mate, other in runners do
		if mate ~= player and other.squad == runner.squad and other.state == "in" and mate.Character then
			table.insert(list, mate)
		end
	end
	table.sort(list, function(a: Player, b: Player): boolean
		return a.UserId < b.UserId
	end)
	return list
end

-- If getting out at this time counts for less. Drifters come late and own nothing
-- of what they brought, so for them it never does.
local function early(runner: Runner, time: number): boolean
	return not runner.drifter and Kills.through(runner.kills, time - runner.startedAt)
end

local function fatesFor(player: Player, runner: Runner): { Fate.Fate }
	local list: { Fate.Fate } = {}
	for _, fate in fates[runner.squad] or {} do
		if fate.id ~= player.UserId then
			table.insert(list, table.clone(fate))
		end
	end
	table.sort(list, function(x: Fate.Fate, y: Fate.Fate): boolean
		return x.id < y.id
	end)
	return list
end

-- What the pages after the raid say about the squad, for who reads them already.
local function tellFates(player: Player, runner: Runner)
	Net.event("RaidSquad"):FireClient(player, {
		squad = fatesFor(player, runner),
		mates = #matesOf(player, runner),
		backAt = runner.backAt,
	})
end

-- Writes down what became of somebody, and tells their squad.
local function note(squad: number, id: number, name: string, how: Fate.How, body: Model?)
	local list = fates[squad] or {}
	fates[squad] = list
	local mine: Fate.Fate? = nil
	for _, fate in list do
		mine = if fate.id == id then fate else mine
	end
	local before = mine and mine.how
	if mine then
		mine.how = how
	else
		table.insert(list, { id = id, name = name, how = how })
	end
	local news = Fate.news(name, before, how)
	local them = Players:GetPlayerByUserId(id)
	local lies = body or (them and them.Character)
	local root = lies and lies:FindFirstChild("HumanoidRootPart")
	local at = if root
			and root:IsA("BasePart")
			and (how == "died" or how == "lost")
		then root.Position
		else nil
	for mate, other in runners do
		if other.squad ~= squad or mate.UserId == id then
			continue
		elseif other.state == "out" then
			tellFates(mate, other)
		elseif other.state == "in" and news then
			Net.event("ProgressNews"):FireClient(mate, news)
			Net.event("SquadFate"):FireClient(mate, id, name, how, at)
		end
	end
end

-- Sends them home then, unless they watch somebody or it was put off.
local function homeAt(player: Player, runner: Runner, at: number)
	runner.backAt = at
	task.delay(at - now(), function()
		-- In Studio they may be in the next raid by now.
		local still: Runner = runner
		if still.state == "out" and still.backAt == at and still.watching == nil then
			goBack(player, runner)
		end
	end)
end

-- Moves on to the next squad mate. False when there is none.
local function watchNext(player: Player, runner: Runner): boolean
	local mates = matesOf(player, runner)
	local before = if runner.watching then table.find(mates, runner.watching) else nil
	local mate = mates[(before or 0) % math.max(1, #mates) + 1]
	runner.watching = mate
	-- The world around them has to be sent, not the one around the body.
	player.ReplicationFocus = if mate then Near.standing(mate) else nil
	Net.event("RaidWatch"):FireClient(player, mate and mate.UserId)
	return mate ~= nil
end

local function finish(
	player: Player,
	runner: Runner,
	outcome: Outcome,
	exit: Extracts.Def?,
	haul: { Haul.Find }?,
	fell: { loss: Haul.Loss?, at: Vector3 }?,
	how: Fate.How?, -- what the squad is told, when that isn't the outcome
	gaveUp: boolean?
)
	if runner.state ~= "in" then
		return
	end
	local time = now()
	runner.state, runner.outAt = "out", time
	finished[player.UserId] = true
	local fate: Fate.How = how or (if outcome == "extracted" then "out" else outcome)
	note(runner.squad, player.UserId, Story.player(player), fate)
	local data, through = Saves.data(player), outcome == "extracted" and early(runner, time)
	local result: Result = {
		outcome = outcome,
		exit = exit and exit.name,
		exitId = exit and exit.id,
		time = time - runner.startedAt,
		players = runner.players,
		enemies = runner.enemies,
		kills = runner.kills,
		found = if haul then Haul.worth(haul) else 0,
		haul = haul or {},
		through = through,
		-- Only what counts as found, and a drifter's things aren't theirs.
		new = if haul
				and data
				and not (through or runner.drifter or practising())
			then Collection.add(data.brought, haul)
			else nil,
		loss = fell and fell.loss,
		place = fell and (if Town.small() then Town.where(fell.at) else Map.where(fell.at)),
		backAt = time + Rules.RESULT,
		mates = #matesOf(player, runner),
		squad = fatesFor(player, runner),
		standing = Drifters.finish(player, outcome == "extracted"),
		practice = practising(),
		gaveUp = gaveUp,
	}
	Net.event("RaidResult"):FireClient(player, result)
	for _, listener in outListeners do
		task.spawn(listener, player, result)
	end
	homeAt(player, runner, time + Rules.RESULT)
end

-- Before the body is made: after that nothing of it is theirs.
local function lossOf(player: Player, runner: Runner): Haul.Loss?
	local person = InventoryServer.person(player)
	return if person
			and not runner.drifter
			and not practising()
		then Haul.loss(person, player.UserId)
		else nil
end

local function extract(player: Player, runner: Runner, exit: Extracts.Exit)
	local person = InventoryServer.person(player)
	local haul = if person then Haul.of(person) else nil
	RaidLog.note(player, `gets out, {exit.def.name}`, person)
	-- Before it is saved. What they found is still theirs, it only counts for less.
	if person and early(runner, now()) then
		Inventory.unfind(person)
	end
	InventoryServer.extract(player)
	-- Nothing of them may stay behind, or a body would drop when they leave.
	Characters.remove(player)
	finish(player, runner, "extracted", exit.def, haul)
end

-- The place to start that is furthest from everybody, and with no enemy beside it
-- if there is such a one.
function quietPlace(): number
	local best, room = 1, -math.huge
	local folder = workspace:FindFirstChild("Enemies")
	local enemies = if folder then folder:GetChildren() else {}
	for i, place in places do
		local nearest = math.huge
		for player, runner in runners do
			local character = if runner.state == "in" then player.Character else nil
			local root = character and character.PrimaryPart
			if root then
				nearest = math.min(nearest, (root.Position - place[1].Position).Magnitude)
			end
		end
		for _, start in if phase == "waiting" then starts else {} do
			nearest = math.min(nearest, (places[start][1].Position - place[1].Position).Magnitude)
		end
		for _, enemy in enemies do
			local root = enemy:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and (root.Position - place[1].Position).Magnitude < CALM then
				nearest = math.min(nearest, 10000) - 10000
				break
			end
		end
		if nearest > room then
			best, room = i, nearest
		end
	end
	return best
end

-- Where they start, for the first time in this raid.
local function firstPlace(runner: Runner): CFrame
	local place = if runner.drifter then places[quietPlace()] else placeOf(runner)
	placed[place] = (placed[place] or 0) + 1
	return Spawns.spot(place, (placed[place] - 1) % 16 + 1)
end

-- Whoever goes in sees nothing until the street is there (client/Curtain). Until
-- then nobody hurts them, as long as they stand still and not for long.
local function shelter(runner: Runner, character: Model, from: Vector3)
	runner.shelter = { character = character, from = from, till = now() + Rules.SHELTER }
	Health.shelter(character, true)
end

local function unshelter(runner: Runner)
	local one = runner.shelter
	if one then
		runner.shelter = nil
		Health.shelter(one.character, false)
	end
end

local function stepShelter(player: Player, runner: Runner, time: number)
	local one = runner.shelter
	local root = one and Near.standing(player)
	if one and (root == nil or time >= one.till or (root.Position - one.from).Magnitude > SHELTER_MOVES) then
		unshelter(runner)
	end
end

local function onSeen(player: Player)
	local runner = runners[player]
	if runner then
		unshelter(runner)
	end
end

function deploy(player: Player, runner: Runner)
	local back = runner.back
	runner.state = "in"
	if back == nil then
		runner.startedAt = now()
		runner.players, runner.enemies, runner.kills = 0, 0, {}
	end
	runner.exit, runner.since, runner.told = nil, nil, nil
	local at = if back then onGround(back.at) else facing(onGround(firstPlace(runner)))
	local character = Characters.spawn(player, at)
	player.ReplicationFocus = nil
	if runners[player] ~= runner then
		return
	elseif runner.state ~= "in" then
		Characters.remove(player) -- the time ran out before they were there
		return
	end
	local person: Items.Item?, uniform: string? = nil, nil
	if character and runner.drifter then
		person, uniform = Drifters.begin(player)
	elseif character and back then
		person, uniform = Saves.carried(player), Uniforms.of(player)
		Health.setBody(character, back.body)
	elseif character then
		Drifters.stop(player)
		if practising() then
			Saves.rehearse(player)
		end
		person, uniform = Saves.enter(player), Uniforms.of(player)
		Injuries.begin(player, character)
	end
	if character == nil or person == nil then
		runner.state = "waiting" -- the clock tries again
		return
	end
	local gear = person :: Items.Item
	RaidLog.note(
		player,
		if back then "is back in the raid" elseif runner.drifter then "goes in as a drifter" else "goes in",
		gear
	)
	if back then
		runner.back = nil
		Sleepers.done(player.UserId)
	end
	InventoryServer.wear(player, gear)
	Wear.follow(character, gear, uniform, if runner.drifter then nil else Soldiers.look(player))
	tell(player, runner)
	note(runner.squad, player.UserId, Story.player(player), "in")
	local humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
	if back == nil then
		shelter(runner, character, root.Position)
	end
	humanoid.Died:Once(function()
		local position = root.Position
		local fell = { loss = lossOf(player, runner), at = position }
		RaidLog.note(player, "dies", InventoryServer.person(player))
		local body = InventoryServer.die(player, function()
			if root.Parent then
				position = root.Position
			end
			return position
		end)
		if body then
			Wear.follow(character, body)
		end
		finish(player, runner, "died", nil, nil, fell)
	end)
end

-- Newcomers get the start of the draw that is nearest to a way out (Raid/Newcomer).
local function draw(squads: number): { number }
	local new: { boolean }, any = table.create(squads, false), false
	for player, runner in runners do
		if not runner.drifter and runner.squad <= squads and Newcomers.is(player) then
			new[runner.squad], any = true, true
		end
	end
	if not any then
		return Spawns.assign(places, squads, roll)
	end
	local draws = {}
	for i = 1, Newcomer.DRAWS do
		draws[i] = Spawns.assign(places, squads, roll)
	end
	return Newcomer.starts(draws, new, function(place)
		local least = math.huge
		for _, zone in zones do
			least = math.min(least, (zone.at.Position - places[place][1].Position).Magnitude)
		end
		return least
	end)
end

-- Everybody is here: a few seconds to get the hands on the keys, and for the
-- screens to load the street they will stand in.
local function countDown(time: number)
	startsAt = time + Rules.COUNT
	starts = draw(math.max(1, if roster then #roster.squads else localSquads))
	for player, runner in runners do
		if runner.state == "waiting" and not runner.drifter then
			player.ReplicationFocus = markers[placeOf(runner)[1].Position] -- or only the middle of the map is sent
		end
	end
	tellAll()
end

-- Tells every squad who of them isn't there, once it's clear that they won't just be
-- a moment late.
local function missing()
	local list = roster
	if list == nil or phase ~= "running" then
		return
	end
	for index, squad in list.squads do
		for i, id in if #squad.ids > 1 then squad.ids else {} do
			local player = Players:GetPlayerByUserId(id)
			local known = false
			for _, fate in fates[index] or {} do
				known = known or fate.id == id
			end
			if not known and (player == nil or runners[player] == nil) then
				note(index, id, if squad.names then squad.names[i] else "One of you", "absent")
			end
		end
	end
end

local function begin()
	phase, startsAt = "running", nil
	startedAt = now()
	endsAt = startedAt + Rules.LENGTH
	newExits()
	placed = {}
	fates = {}
	for _, listener in startListeners do
		task.spawn(listener)
	end
	if roster and not practising() then
		task.spawn(Rosters.running, roster.id, os.time() + Rules.LENGTH)
	end
	if roster then
		task.delay(ABSENT, missing)
	end
	tellAll()
	-- One after the other: a full server made in one frame holds up everybody.
	local queue = {}
	for player, runner in runners do
		if runner.state == "waiting" and isReady(player) then
			runner.queued = true
			table.insert(queue, { player = player, runner = runner })
		end
	end
	for i, one in queue do
		if i > 1 then
			task.wait()
		end
		one.runner.queued = nil
		if runners[one.player] == one.runner and one.runner.state == "waiting" and phase == "running" then
			task.spawn(deploy, one.player, one.runner)
		end
	end
end

local function standingIn(position: Vector3): string?
	for _, zone in zones do
		if Extracts.inside(zone.at, zone.size, position) then
			return zone.id
		end
	end
	return nil
end

-- How many of their squad are still in the raid, and how many of those stand at
-- the same way out.
local function together(runner: Runner): (number, number)
	local here, all = 0, 0
	for _, other in runners do
		if other.squad == runner.squad and other.state == "in" then
			all += 1
			here += if other.exit == runner.exit then 1 else 0
		end
	end
	return here, all
end

local function stepExit(player: Player, runner: Runner, time: number)
	local root = Near.standing(player)
	local id: string? = if root then standingIn(root.Position) else nil
	if id and Extracts.status(exits[id], player.UserId, time) == "away" then
		-- Where a train will stand, or stood. Whoever was on board when it left is
		-- out, also when the server didn't get to it in time.
		local plan = exits[id].plan
		if plan and runner.exit == id and time >= plan.leaves then
			extract(player, runner, exits[id])
			return
		end
		id = nil
	end
	if id ~= runner.exit then
		runner.exit, runner.since = id, nil
	end
	local exit = id and exits[id]
	if id == nil or exit == nil then
		if runner.told then
			runner.told = nil
			Net.event("RaidExit"):FireClient(player, nil)
		end
		return
	end
	local status, changesAt = Extracts.status(exit, player.UserId, time, together(runner))
	if status == "open" then
		runner.since = runner.since or time
	else
		runner.since = nil
	end
	local plan = exit.plan
	local leaveAt = if plan then plan.leaves else runner.since and runner.since + exit.def.stay
	if leaveAt and time >= leaveAt then
		if exit.def.together then
			-- All at once, or the last one would stand there alone.
			for mate, other in table.clone(runners) do
				if other.squad == runner.squad and other.state == "in" and other.exit == id then
					extract(mate, other, exit)
				end
			end
		else
			extract(player, runner, exit)
		end
		return
	end
	if plan and time < plan.leaves - Train.WHISTLE then
		leaveAt = nil -- they hear it when it is about to
	end
	-- Said before they are out, or it would only be a nasty surprise.
	local soon = early(runner, math.max(time, leaveAt or time))
	local told = `{id} {status} {changesAt} {leaveAt} {soon}`
	if told ~= runner.told then
		runner.told = told
		local message: Exit =
			{ id = id, status = status, changesAt = changesAt, leaveAt = leaveAt, early = soon }
		Net.event("RaidExit"):FireClient(player, message)
	end
end

-- Lets everybody out who is on board of a train that has left. Server/Train calls
-- it before anyone is run over.
function RaidFlow.depart()
	if phase ~= "running" then
		return
	end
	for player, runner in table.clone(runners) do
		local exit = runner.exit and exits[runner.exit]
		if runner.state == "in" and exit and exit.plan and now() >= exit.plan.leaves then
			stepExit(player, runner, now())
		end
	end
end

-- Lobbies may send one more squad while the raid is young, so they have to know who
-- is left. Only what changed is sent.
local AGAIN = 5 -- seconds
local reported, reporting = "", false
local function report(time: number)
	if roster == nil or practising() or continued or reporting or time - startedAt > Rules.LATE then
		return
	end
	local squads: { [number]: boolean }, n = {}, 0
	for _, runner in runners do
		local still = runner.state == "in" or runner.state == "waiting"
		if still and not runner.drifter and not squads[runner.squad] then
			squads[runner.squad] = true
			n += 1
		end
	end
	local out: { number } = {}
	for id in finished do
		table.insert(out, id)
	end
	local now = `{n} {#out}`
	if now == reported then
		return
	end
	reported, reporting = now, true
	task.spawn(function()
		if not Rosters.standing((roster :: Queue.Raid).id, n, out) then
			-- Once more in a moment: or whoever is out could be sent in again.
			task.wait(AGAIN)
			reported = ""
		end
		reporting = false
	end)
end

-- Whoever stays out there: what they carry lies where they were.
local function abandon(player: Player, runner: Runner, gaveUp: boolean?)
	local root = Near.standing(player)
	local position = if root then root.Position else Vector3.zero
	RaidLog.note(
		player,
		if gaveUp then "gives up" else "is still inside at the end",
		InventoryServer.person(player)
	)
	local fell = { loss = lossOf(player, runner), at = position }
	RaidLog.note(
		player,
		if gaveUp then "gives up" else "is still inside at the end",
		InventoryServer.person(player)
	)
	InventoryServer.die(player, function()
		return position
	end)
	Characters.remove(player)
	finish(player, runner, "missing", nil, nil, fell, nil, gaveUp)
end

-- Nobody comes to look for whoever is still out there.
local function runOut()
	phase = "over"
	for player, runner in table.clone(runners) do
		if runner.state == "in" then
			abandon(player, runner)
		end
	end
	Sleepers.over()
	if roster then
		task.spawn(Rosters.over, roster.id, nil)
	end
	tellAll()
end

local function stepWaiting(time: number)
	local here, expected = counts()
	if here == 0 then
		if startsAt then
			startsAt = nil
			tellAll()
		end
		return
	end
	firstAt = firstAt or time
	if startsAt == nil and (here >= expected or time - (firstAt :: number) >= Rules.ARRIVE) then
		countDown(time)
	end
	if startsAt and time >= startsAt then
		begin()
	end
end

-- The one they watched died or got out: on to the next, or home.
local function stepWatch(player: Player, runner: Runner)
	local mate = runner.watching
	local other = mate and runners[mate]
	if mate == nil or runner.state ~= "out" then
		return
	elseif other and other.state == "in" and Near.standing(mate) then
		return
	elseif not watchNext(player, runner) then
		homeAt(player, runner, math.max(runner.backAt or 0, now() + LAST_LOOK))
		tellFates(player, runner)
	end
end

local function step()
	local time = now()
	if phase == "waiting" then
		stepWaiting(time)
		return
	end
	if phase == "running" then
		for player, runner in table.clone(runners) do
			if runner.state == "in" then
				stepShelter(player, runner, time)
				stepExit(player, runner, time)
			end
		end
		report(time)
		if time >= endsAt then
			runOut()
		end
	end
	local over = phase == "over"
	local late = over or (Travel.possible() and time - startedAt > Rules.LATE)
	local tooLate = over or endsAt - time < Standing.LEAST
	local busy = false
	for player, runner in table.clone(runners) do
		local back = runner.back
		local missed = if runner.drifter then tooLate else late
		if back then
			missed = over or (isReady(player) and not back.awake)
		elseif continued then
			missed = over or isReady(player) -- they weren't in it
		end
		if runner.state == "waiting" and missed and Travel.possible() then
			local why: Travel.Why = if over or continued
				then "over"
				elseif isReady(player) then "late"
				else "slow"
			goBack(player, runner, why)
		elseif runner.state == "waiting" and not missed and isReady(player) and not runner.queued then
			task.spawn(deploy, player, runner)
		end
		stepWatch(player, runner)
		busy = busy or runner.state ~= "waiting"
	end
	-- In Studio the next raid starts when everyone has seen how this one ended.
	if phase == "over" and not busy and not Travel.possible() then
		phase, firstAt = "waiting", nil
		tellAll()
	end
end

local function onUse(player: Player)
	local runner, person = runners[player], InventoryServer.person(player)
	local exit = runner and runner.state == "in" and runner.exit and exits[runner.exit]
	if not exit or person == nil or Near.standing(player) == nil or not limit:allow(player, os.clock()) then
		return
	end
	if Extracts.use(exit, player.UserId, person, now()) then
		InventoryServer.touched(player)
		if exit.unlocked then
			for _, zone in zones do
				if zone.id == exit.def.id then
					Doors.gate(zone.id, zone.at.Position)
				end
			end
		end
	end
end

local function onWatch(player: Player)
	local runner = runners[player]
	if
		runner
		and runner.state == "out"
		and now() - runner.outAt >= Rules.RESULT_LEAST
		and watchLimit:allow(player, os.clock())
		and (runner.watching or #matesOf(player, runner) > 0)
	then
		watchNext(player, runner)
	end
end

-- `what` is "give up" while one is still in it.
local function onLeave(player: Player, what: unknown)
	local runner = runners[player]
	if what == "give up" then
		if runner and runner.state == "in" and phase == "running" and Near.standing(player) then
			unshelter(runner)
			abandon(player, runner, true)
		end
	elseif runner and runner.state == "out" and now() - runner.outAt >= Rules.RESULT_LEAST then
		goBack(player, runner)
	end
end

-- Goes on with a raid that everybody had lost the connection to. The time went on,
-- what there was to find is gone, and it works only once for each soldier: pulling
-- the plug must never be a way to more loot or out of a fight for good.
local function proceed(id: string): boolean
	while claiming do
		task.wait(TICK)
	end
	if roster then
		return continued and roster.id == id
	end
	claiming = true
	local raid = Rosters.claim(id)
	claiming = false
	local left = if raid and raid.endsAt then raid.endsAt - os.time() else 0
	if raid == nil or left <= 0 then
		return false
	end
	roster, continued, waits = raid, true, raid.waits or {}
	Weather.setLate(raid.late == true)
	Loot.empty()
	Ai.quiet()
	phase = "running"
	endsAt = now() + left
	startedAt = endsAt - Rules.LENGTH
	newExits()
	return true
end

-- Which squad this player belongs to, or nil when they have no place here.
-- and then why not.
local function admit(player: Player): (number?, string, boolean, Travel.Why?)
	if not Travel.possible() then
		localSquads += 1
		return localSquads, "", workspace:GetAttribute("TestDrifter") == true, nil
	end
	local ticket = Travel.ticket(player)
	if ticket == nil or finished[player.UserId] then
		return nil, "", false, if ticket then "over" else nil
	end
	local back = Sleepers.of(player.UserId)
	if back and roster and ticket == roster.id then
		return back.runner.squad, back.runner.home, false, nil
	end
	-- The first one with a real place decides which raid this server is.
	local raid: Queue.Raid?, reached = roster, true
	if raid == nil then
		raid, reached = Rosters.find(ticket)
	end
	raid = roster or raid -- someone else may have been faster
	if raid and roster and Queue.squadOf(raid, player.UserId) == nil then
		-- Drifters are added to the list while the raid runs.
		raid, reached = Rosters.find(ticket)
	end
	if not reached then
		return nil, "", false, "lists"
	end
	if raid == nil or raid.id ~= ticket or Queue.lost(raid, player.UserId) then
		return nil, "", false, "over"
	end
	local squad = Queue.squadOf(raid, player.UserId)
	local drifter = squad ~= nil and raid.squads[squad].drifter == true
	if squad and (continued or (roster == nil and raid.endsAt)) then
		-- It ran already, in a server that is gone. Only for who was in it.
		if drifter or not proceed(ticket) then
			return nil, "", false, "over"
		end
		return squad, raid.squads[squad].home, false, nil
	end
	if not drifter and os.time() > raid.leavesAt + Rules.TICKET then
		return nil, "", false, "late"
	end
	if squad then
		if roster == nil then
			Weather.setLate(raid.late == true)
		end
		roster = raid
		return squad, raid.squads[squad].home, drifter, nil
	end
	return nil, "", false, nil
end

local function join(player: Player)
	local squad, home, drifter, why = admit(player)
	if player.Parent == nil then
		return
	end
	if squad == nil then
		refused[player] = true
		Travel.toLobby(player, nil, why)
		return
	end
	local back = Sleepers.of(player.UserId)
	if back then
		local runner: Runner = table.clone(back.runner)
		runner.state, runner.back = "waiting", back
		runners[player] = runner
		return
	end
	runners[player] = {
		state = "waiting",
		squad = squad,
		home = home,
		drifter = drifter,
		startedAt = 0,
		outAt = 0,
		players = 0,
		enemies = 0,
		kills = {},
		exit = nil,
		since = nil,
		told = nil,
	}
	tellAll()
end

-- Whether the soldier of this save waits here for its player. Yields until they
-- are let in or not.
local function returning(player: Player, away: Saves.Away): boolean
	while runners[player] == nil and not refused[player] and player.Parent do
		task.wait(TICK)
	end
	local runner = runners[player]
	if runner == nil then
		return false
	end
	local back = Sleepers.of(player.UserId)
	if closing then
		return false
	end
	if back == nil and phase == "running" and waits[tostring(player.UserId)] == away.id then
		Sleepers.revive(player.UserId, away)
		back = Sleepers.of(player.UserId)
		if back then
			local new: Runner = table.clone(back.runner)
			new.state, new.back = "waiting", back
			runners[player], runner = new, new
		end
	end
	if back and back.id == away.id and runner.back == back and phase == "running" then
		return true
	end
	-- Killed in the last moment: there is nobody to come back to.
	finished[player.UserId] = true
	goBack(player, runner)
	return false
end

-- Their connection is gone in the middle of the raid. The soldier stays; the
-- save is told that they died, for as long as nobody comes back.
local function lose(player: Player): boolean
	local runner, raid = runners[player], roster
	if
		not Rules.RETURN
		or practising()
		or raid == nil
		or runner == nil
		or runner.drifter
		or phase ~= "running"
	then
		return false
	end
	local back = runner.back
	if not (if back then back.awake else runner.state == "in") then
		return false
	end
	unshelter(runner) -- nobody would end it while they are away
	local before: Runner = table.clone(runner)
	before.back, before.kills = nil, table.clone(runner.kills)
	local person = InventoryServer.person(player)
	local till = os.time() + math.ceil(endsAt - now())
	if not Sleepers.rest(player, raid.id, till, before, back) then
		return false
	end
	RaidLog.note(player, "lost the connection and can come back", person)
	runner.state = "in"
	finish(player, runner, "died", nil, nil, nil, "lost")
	runners[player], finished[player.UserId] = nil, nil
	return true
end

-- How a kill is told on the page after the raid.
local function killOf(killer: Player, runner: Runner, character: Model, death: Health.Death): Kills.Kill
	local other, kind = death.player, character:GetAttribute("Enemy")
	local soldier = death.sleeper ~= nil or (other ~= nil and not Drifters.is(other))
	local who = if soldier then "player" elseif type(kind) == "string" then kind else "drifter"
	local counts = not runner.drifter
		and not (other and RaidFlow.sameSquad(killer, other))
		and not (death.sleeper and RaidFlow.mateOf(killer, death.sleeper))
	local from, to = Near.standing(killer), character:FindFirstChild("HumanoidRootPart")
	local near = death.cause == "shot" or death.cause == "melee" or death.cause == "blast"
	return {
		name = if other
			then Story.player(other)
			elseif death.sleeper then Sleepers.name(death.sleeper)
			else Story.enemy(kind),
		who = who,
		player = other ~= nil or death.sleeper ~= nil,
		at = now() - runner.startedAt,
		weapon = death.weapon,
		zone = death.zone,
		metres = if near
				and from
				and to
				and to:IsA("BasePart")
			then math.floor((to.Position - from.Position).Magnitude / Story.METRE + 0.5)
			else nil,
		xp = if counts then Levels.kill(who, death.zone == "head") else 0,
	}
end

-- Start this last: the map and every other system have to be there.
function RaidFlow.start()
	readMap()
	Net.event("RaidUse").OnServerEvent:Connect(onUse)
	Net.event("RaidLeave").OnServerEvent:Connect(onLeave)
	Net.event("RaidSeen").OnServerEvent:Connect(onSeen)
	Net.event("RaidWatch").OnServerEvent:Connect(onWatch)
	Saves.onLoaded(function()
		if phase == "waiting" then
			tellAll()
		end
	end)
	Health.setLevel(function(player)
		local data = Saves.data(player)
		return if data and not Drifters.is(player) then Quests.level(data.progress) else nil
	end)
	Health.onDeath(function(character, death)
		if death.sleeper then
			finished[death.sleeper] = true
			for squad, list in fates do
				for _, fate in table.clone(list) do
					if fate.id == death.sleeper then
						note(squad, fate.id, fate.name, "died", character)
					end
				end
			end
		end
		local killer = death.by and Players:GetPlayerFromCharacter(death.by)
		local runner = killer and runners[killer]
		if runner and killer ~= death.player then
			if death.player or death.sleeper then
				runner.players += 1
			else
				runner.enemies += 1
			end
			table.insert(runner.kills, killOf(killer :: Player, runner, character, death))
		end
	end)
	Sleepers.start()
	Saves.onLosing(lose)
	Saves.setReturning(returning)
	Saves.onWoken(function(player)
		waits[tostring(player.UserId)] = nil
	end)
	game:BindToClose(function()
		if roster == nil or phase ~= "running" then
			return
		end
		closing = true
		local left = if continued then waits else Sleepers.waiting()
		Sleepers.over() -- first: from here on nobody can be killed any more
		for _, runner in runners do
			-- Whoever is still in it gets what they came with, as the server quit. The
			-- others can't go on then: they could have things of theirs.
			if runner.state == "in" or (runner.back and runner.back.awake) then
				Rosters.over(roster.id)
				return
			end
		end
		Rosters.close(roster.id, left)
	end)
	Travel.onFailed(function(player)
		player:Kick("Your gear is saved. Join again to get back to the menu.")
	end)
	Travel.start()
	Players.PlayerRemoving:Connect(function(player)
		local runner = runners[player]
		if runner and runner.state ~= "waiting" then
			finished[player.UserId] = true -- quitting in a raid is dying in it
			if runner.state == "in" then
				note(runner.squad, player.UserId, Story.player(player), "lost")
			end
		end
		if runner and runner.state == "out" then
			-- They closed the game instead of going home, so their squad needn't wait.
			task.spawn(Meets.forget, player.UserId)
		end
		runners[player], refused[player] = nil, nil
		limit:forget(player)
		watchLimit:forget(player)
		if phase == "waiting" then
			tellAll()
		end
	end)
	Players.PlayerAdded:Connect(join)
	for _, player in Players:GetPlayers() do
		task.spawn(join, player)
	end
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited >= TICK then
			waited = 0
			step()
		end
	end)
end

return RaidFlow
