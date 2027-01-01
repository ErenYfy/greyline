--!strict
-- Every message between client and server, by name. The server makes them, the
-- client waits for them; nothing else creates remotes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = {}

export type Name =
	"GunFire" -- client: muzzle, direction, who it was aimed at and where the screen drew them · server to others: character, gun id, muzzle, direction, loudness, speed, round id, what is on the muzzle
	| "GunReload" -- client asks · server to owner: refused
	| "GunMode" -- client: next fire mode
	| "GunLamps" -- client: what the gun's lights should be, see Guns/Lamps.Mode
	| "GunState" -- server to owner: the true state after something didn't match
	| "Stance" -- client: "stand", "crouch" or "prone", leaning -1, 0 or 1, how deep the crouch is, a step aside -1, 0 or 1
	| "Climb" -- client: where the left hand goes, see Climb.Way, the kind, seconds up and seconds for all of it, so others see it
	| "MapPencil" -- client: x, z and kind, without a kind to rub out, with nothing to see it · server: a list of Raid/Pencil.Sheet
	| "SquadCall" -- client: kind and where, see Raid/Calls · server to the squad: kind, user id, position
	| "SquadFate" -- server to the squad in the raid: user id, name, what became of them (Raid/Fate), and where they lie or stand
	| "Look" -- client: degrees up or down, so others see it
	| "HealthState" -- server to owner: the whole body, damage of a blow just taken, which way that went, where it landed, whether armor stopped it
	| "HealthUse" -- client: item uid or nil for the best one, zone or nil · server to owner: item id, seconds and the zone it treats, or nil when it stops
	| "HealthCancel" -- client: stop using it
	| "HealthDied" -- server to owner: cause, zone, weapon, and the Story of it
	| "HitHeard" -- server to those nearby: "flesh", "stab", "plate" or "helmet", position, which way the blow went (nil for a fall and such), true for whoever did it
	| "IronStruck" -- server to everyone: where the Foreman struck his piece of rail, see Ai/Rollcall
	| "GrenadePick" -- client: next kind, or an item id for that kind · server to owner: item id and how many are left
	| "GrenadePull" -- client: pull the pin · server to owner: item id in the hand, or nil when it's gone
	| "GrenadeThrow" -- client: direction, a short toss or not
	| "GrenadeFly" -- server: number, item id, position, velocity
	| "GrenadeBang" -- server: number, item id, position
	| "Tripwire" -- client: item id to hang on a wire, a wire to take down, nil to stop · server to owner: item in the hands and seconds, nil when over, and what is wrong
	| "MeleeSwing" -- client: heavy or not · server to owner: weapon id and heavy
	| "MeleeStrike" -- client: direction, who it was meant for and where the screen drew them, when the swing lands
	| "WearSwing" -- client: "nightVision" or "visor", down or up again; "headLight", on or off
	| "Uniform" -- client: the id I want · server to owner: the id they have
	| "Soldier" -- client in the lobby: the name and look I made, see Wear/Looks · server to owner: whether they have a soldier, and what is wrong with the name
	| "InventoryAsk" -- client: a number if the answer should name it, action name and its arguments (see InventoryServer)
	| "InventoryRoot" -- server to viewers: root uid, what's in it now (nil when closed), is it mine, does more of the answer follow
	| "InventoryDone" -- server to owner: the number of the last thing asked that is in what was sent, or of one that was refused and why
	| "InventoryRound" -- server to owner, at home: root uid, magazine, the stack a round came from or went to, and where that stack is when it went in
	| "InventoryNo" -- server to owner: action name, why it didn't work
	| "RaidState" -- server to everyone in the raid: see RaidFlow.State
	| "RaidExit" -- server to owner: the extract they stand in and what it says, nil when outside
	| "RaidUse" -- client: open, pay or call at the extract I stand in
	| "RaidResult" -- server to owner: how it ended, see RaidFlow.Result
	| "RaidSquad" -- server to owner: after RaidResult, what became of the others since
	| "RaidWatch" -- client: see the raid through the eyes of the next squad mate · server to owner: whose (user id), nil when nobody is left
	| "RaidSeen" -- client: the raid is on the screen now, see client/Curtain
	| "RaidLeave" -- client: done with the result, back to the lobby; with "give up": out of the raid one is still in
	| "TravelNews" -- server to owner: what holds up the loading screen or the way, { text, try?, of? }, nil when it is over
	| "LobbyState" -- server to owner: squad, invites, others here, see Lobby.View
	| "PersonCard" -- server to who asked with "look": how somebody here has done, see Progress/Card
	| "LobbyAsk" -- client: action name and one argument (see Lobby)
	| "RaidReturn" -- server to owner: until when (Unix time) their soldier waits in a raid, nil when that is settled · client: true to go back, false to give up
	| "LobbyNo" -- server to owner: why it didn't work, ready to show
	| "TraderAsk" -- client: action name and its arguments (see TraderServer)
	| "TraderState" -- server to owner: what you traded so far, by trader, and the time it is
	| "TraderNo" -- server to owner: why it didn't work
	| "ProgressState" -- server to owner: experience and quests, see Quests.Progress
	| "ProgressNews" -- server to owner: one line to show for a moment
	| "ProgressAsk" -- client in the lobby: take, give or finish, the quest id, and which gun goes
	| "ParcelState" -- server to owner: parcels on the way or waiting, see Economy/Parcels, and gear of mates they have, see Economy/Belongings
	| "InsuranceAsk" -- client in the lobby: insure and a list of item ids (nil for all), collect and a parcel id, or giveBack and the user id of a mate
	| "HideoutState" -- server to owner: rooms, work and power, see Hideout.State
	| "HideoutAsk" -- client in the lobby: build, finish, collect, fuel or switch with a room id, make with a recipe id, all (take out what is finished), errand with room/<id> or make/<id>
	| "MarketAsk" -- client in the lobby: look (shelf, item id or nil, page, Market.How), buy (shelf, offer id, price), sell (uid, price, how many or nil for all) or close (offer id), lately (item id)
	| "MarketLately" -- server, answer to lately: item id, Economy/Lately.Seen or nil
	| "MarketRows" -- server, answer to look: shelf, item id or nil, Market.Found
	| "MarketCounts" -- server: how many offers lie on each shelf
	| "MarketMine" -- server: the offers you have up
	| "Injuries" -- client in the lobby: treat me, or only this part (string?) · server: what still hurts, see Health/Injuries, and how fast it heals
	| "Boards" -- client in the lobby: show me · server: rows by board, see Progress/Boards
	| "Thunder" -- server, to all: a flash now, and the seconds until it is heard
	| "Dog" -- server to those near: a dog barks here, because someone moved
	| "DoorUse" -- client: opens, closes or unlocks this door model; "ease" moves it slowly until "stop"
	| "MainsThrow" -- client: throws the town's main switch
	| "KnownItems" -- server to owner: the kinds of items they have examined
	| "Brought" -- server to owner: the kinds of items they have brought out of raids
	| "Wanted" -- client: an item id for their wanted list, or off it · server to owner: the list, and what the hideout still takes
	| "QuickKeys" -- client: a key from "4" to "9" and an item id · server to owner: what is on every key
	| "Models" -- owner to server: models they need, "shelf/id" (server/Shelf); server to owner: which of them don't exist
	| "LootNear" -- server to owner: things to find that came near (uid, item id, place, its furniture, and the hands it just fell out of), and uids that are gone or far
	| "ContainerShows" -- server to those near: a piece of furniture that stands open, and what one sees in it
	| "DoorNo" -- server to one player: this door is locked
	| "MineClick" -- server, to all: where somebody stepped on a mine
	| "TestNote" -- client: a list of { kind, text } for the notes of the private test place, see Shared/Notes
	| "Settings" -- client: all my settings · server to owner: what was saved
	| "Callout" -- client: id of what I say, see Callouts · server to those in earshot: user id, line id, position
	| "QuestTake" -- client: spot id, to take the thing a quest wants from there
	| "QuestPlace" -- client: spot id to leave something there, nil to stop · server to owner: when it's done, how long it takes and what is in the hands, nil when it stopped
	| "Mail" -- client: whose letters I read · server to owner: all letters, and what was read by who wrote
	| "Outfits" -- client: "save", "over" number, "forget" number, "wear" number, may buy, "fill" magazines, "mend" what is worn, "again" as last raid, "care" and "spare" for what is missing · server to owner: all sets, what was in the way, what they wore last raid
	| "GunBuilds" -- client: "save" gun uid, "forget" number, "put" number, gun uid, may buy · server to owner: all builds, and what was in the way

local NAMES: { Name } = {
	"GunFire",
	"GunReload",
	"GunMode",
	"GunLamps",
	"GunState",
	"Stance",
	"Climb",
	"Look",
	"SquadCall",
	"SquadFate",
	"MapPencil",
	"HealthState",
	"HealthUse",
	"HealthCancel",
	"HealthDied",
	"HitHeard",
	"IronStruck",
	"GrenadePick",
	"GrenadePull",
	"GrenadeThrow",
	"GrenadeFly",
	"GrenadeBang",
	"Tripwire",
	"MeleeSwing",
	"MeleeStrike",
	"WearSwing",
	"Uniform",
	"Soldier",
	"InventoryAsk",
	"InventoryRoot",
	"InventoryDone",
	"InventoryRound",
	"InventoryNo",
	"RaidState",
	"RaidExit",
	"RaidUse",
	"RaidResult",
	"RaidSeen",
	"RaidLeave",
	"RaidSquad",
	"TravelNews",
	"RaidWatch",
	"LobbyState",
	"PersonCard",
	"LobbyAsk",
	"LobbyNo",
	"RaidReturn",
	"TraderAsk",
	"TraderState",
	"TraderNo",
	"ProgressState",
	"ProgressNews",
	"ProgressAsk",
	"QuestPlace",
	"QuestTake",
	"TestNote",
	"Settings",
	"Callout",
	"ParcelState",
	"InsuranceAsk",
	"HideoutState",
	"HideoutAsk",
	"MarketAsk",
	"MarketRows",
	"MarketLately",
	"MarketCounts",
	"MarketMine",
	"Boards",
	"Injuries",
	"Thunder",
	"Dog",
	"Models",
	"LootNear",
	"ContainerShows",
	"DoorNo",
	"MineClick",
	"KnownItems",
	"Brought",
	"QuickKeys",
	"Wanted",
	"GunBuilds",
	"Outfits",
	"Mail",
	"DoorUse",
	"MainsThrow",
}

-- What a client ever sends. Anything else that comes from one was sent by a
-- cheat; see server/Guard.
local FROM_CLIENT: { [Name]: boolean } = {
	GunFire = true,
	GunReload = true,
	GunMode = true,
	GunLamps = true,
	Stance = true,
	Climb = true,
	Look = true,
	SquadCall = true,
	MapPencil = true,
	HealthUse = true,
	HealthCancel = true,
	GrenadePick = true,
	GrenadePull = true,
	GrenadeThrow = true,
	Tripwire = true,
	MeleeSwing = true,
	MeleeStrike = true,
	WearSwing = true,
	Uniform = true,
	Soldier = true,
	InventoryAsk = true,
	RaidUse = true,
	RaidSeen = true,
	RaidLeave = true,
	RaidWatch = true,
	RaidReturn = true,
	Boards = true,
	Injuries = true,
	LobbyAsk = true,
	TraderAsk = true,
	ProgressAsk = true,
	QuestPlace = true,
	QuestTake = true,
	InsuranceAsk = true,
	HideoutAsk = true,
	MarketAsk = true,
	QuickKeys = true,
	Wanted = true,
	GunBuilds = true,
	Outfits = true,
	Mail = true,
	DoorUse = true,
	MainsThrow = true,
	TestNote = true,
	Settings = true,
	Callout = true,
	Models = true,
}

local folder: Folder

if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = "Remotes"
	for _, name in NAMES do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

function Net.event(name: Name): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

Net.names = NAMES
Net.fromClient = FROM_CLIENT

return Net
