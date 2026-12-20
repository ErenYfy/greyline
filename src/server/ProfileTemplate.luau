--!strict
-- Shape of a saved player profile. ProfileStore reconciles missing keys from
-- this template, so new fields can be added without a migration.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Trading = require(ReplicatedStorage.Shared.Trading)
local Types = require(ReplicatedStorage.Shared.Types)

export type SavedGrid = Types.GridState

export type Loadout = {
	primary: Types.ItemInstance?,
	-- Second primary, slung on the back. Starts empty (nil), so older profiles
	-- need no reconcile; PlayerData checks slot contents on every load.
	primary2: Types.ItemInstance?,
	holster: Types.ItemInstance?,
	backpack: Types.ItemInstance?,
	helmet: Types.ItemInstance?,
	armor: Types.ItemInstance?,
	rig: Types.ItemInstance?,
	-- Worn kit slots (EquipSlots). Like primary2 they start empty, so older
	-- profiles load unchanged.
	headset: Types.ItemInstance?,
	faceCover: Types.ItemInstance?,
	eyewear: Types.ItemInstance?,
	armband: Types.ItemInstance?,
	melee: Types.ItemInstance?,
	-- Battle/duty belt (starts empty like the worn kit). Fitted pouches and
	-- helmet parts live in each shell's `mods` (GearMods).
	belt: Types.ItemInstance?,
	pockets: SavedGrid,
	-- Quick-use keys ("4".."9") bound to item uids the player carries.
	quickSlots: { [string]: string },
}

export type ProfileData = {
	dataVersion: number,
	marks: number,
	level: number,
	xp: number,
	stashUpgradeLevel: number,
	nextUid: number,
	stash: SavedGrid,
	secure: SavedGrid,
	loadout: Loadout,
	starterKitGiven: boolean,
	-- Reputation, spending and stock bought per trader id (Trading.luau).
	-- Entries are created on first visit, so older profiles need no migration.
	traders: { [string]: Trading.TraderState },
	-- Set while the player is inside a raid. If they show up in the hideout with
	-- this still set, the raid ended without a clean extract (crash, disconnect).
	activeRaid: string?,
	stats: {
		raids: number,
		extracts: number,
		deaths: number,
	},
}

local template: ProfileData = {
	dataVersion = Config.DataVersion,
	marks = Config.Economy.StartingMarks,
	level = 1,
	xp = 0,
	stashUpgradeLevel = 0,
	nextUid = 1,
	stash = { width = Config.Stash.Width, height = Config.Stash.BaseHeight, entries = {} },
	secure = { width = Config.SecureContainer.Width, height = Config.SecureContainer.Height, entries = {} },
	loadout = { pockets = { width = 4, height = 1, entries = {} }, quickSlots = {} },
	starterKitGiven = false,
	traders = {},
	stats = { raids = 0, extracts = 0, deaths = 0 },
}

return template
