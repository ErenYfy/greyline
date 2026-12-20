--!strict
-- Using items (meds, food, drink), quick slots, and the single timed-action
-- lock every timed action shares (healing here, mag loading in MagLoading).
-- Used by both places; healing is only allowed where `allowUse` is set.
--
-- Times passed to Health use os.clock(), the same clock RaidHealth uses.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GearMods = require(ReplicatedStorage.Shared.GearMods)
local Health = require(ReplicatedStorage.Shared.Health)
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)
local UseAnim = require(ReplicatedStorage.Shared.UseAnim)
local Validate = require(ReplicatedStorage.Shared.Validate)
local Inventory = require(script.Parent.Inventory)
local PlayerData = require(script.Parent.PlayerData)
local RateLimiter = require(script.Parent.RateLimiter)

export type Options = {
	pushInventory: (Player) -> (),
	-- The player's live Health.HealthState, or nil when they have none (hideout, dead).
	getHealth: (Player) -> any?,
	onHealthChanged: (Player) -> (),
	-- Whether meds, food and drink can be used in this place.
	allowUse: boolean,
}

type Action = {
	label: string,
	kind: string,
	startedAt: number,
	endsAt: number,
}

-- Item uses show an animation (UseAnim): the kind and hand prop.
type Look = { anim: UseAnim.Kind, prop: UseAnim.Prop }

local MAX_UID = 64
local MEDKIT_PER_USE = 85 -- most HP a medkit restores in one use
-- Every quick key is open (GearMods.quickKeyOpen only rejects unknown keys).
local QUICK_KEYS = GearMods.QUICK_KEYS
local PARTS: { string } = {
	"head",
	"thorax",
	"stomach",
	"leftArm",
	"rightArm",
	"leftLeg",
	"rightLeg",
}
local USABLE: { [Types.ItemCategory]: boolean } = { Medical = true, Food = true, Drink = true }

local ItemUse = {}

local actions: { [Player]: Action } = {}
local options: Options = {
	pushInventory = function(_player: Player) end,
	getHealth = function(_player: Player): any?
		return nil
	end,
	onHealthChanged = function(_player: Player) end,
	allowUse = false,
}

-- Action lock -------------------------------------------------------------

function ItemUse.busy(player: Player): boolean
	return actions[player] ~= nil
end

-- True while the player is applying a medical item (Movement slows them).
function ItemUse.usingMed(player: Player): boolean
	local action = actions[player]
	return action ~= nil and action.kind == "med"
end

-- True while the player has a med, food or drink in their hands (the gun is
-- lowered: firing or sprinting cancels instead, UseAnim.cancels).
function ItemUse.usingItem(player: Player): boolean
	local action = actions[player]
	return action ~= nil and (action.kind == "med" or action.kind == "consume")
end

-- Character attributes others read to show the use in third person
-- (UseAnims): "Using" = animation kind, "UseProp", "UseTime" seconds and
-- "UseStart" (Workspace:GetServerTimeNow()). Cleared when the use ends.
local function setLook(player: Player, look: Look?, seconds: number?)
	local character = player.Character
	if character == nil then
		return
	end
	character:SetAttribute("Using", if look then look.anim else nil)
	character:SetAttribute("UseProp", if look then look.prop else nil)
	character:SetAttribute("UseTime", if look then seconds else nil)
	character:SetAttribute("UseStart", if look then Workspace:GetServerTimeNow() else nil)
end

local function begin(
	player: Player,
	label: string,
	kind: string,
	seconds: number,
	onDone: () -> (),
	look: Look?
): boolean
	if actions[player] ~= nil or player.Parent ~= Players then
		return false
	end
	local now = os.clock()
	local action: Action = { label = label, kind = kind, startedAt = now, endsAt = now + seconds }
	actions[player] = action
	setLook(player, look, seconds)
	Net.fireClient(
		"ActionProgress",
		player,
		label,
		seconds,
		if look then look.anim else nil,
		if look then look.prop else nil
	)
	local function finish()
		if actions[player] ~= action then
			return -- cancelled or replaced
		end
		-- The effect needs the whole duration (UseAnim.completes); a cancel
		-- removes the action above. A timer that woke early waits the rest.
		local elapsed = os.clock() - action.startedAt
		if not UseAnim.completes(elapsed, seconds, false) then
			task.delay(seconds - elapsed, finish)
			return
		end
		actions[player] = nil
		if look ~= nil then
			setLook(player, nil)
		end
		local ok, err = pcall(onDone)
		if not ok then
			warn(`[ItemUse] action {label} failed for {player.UserId}: {err}`)
		end
		-- onDone may chain the next action (round-by-round loading); keep its bar.
		if actions[player] == nil and player.Parent == Players then
			Net.fireClient("ActionProgress", player, nil)
		end
	end
	task.delay(seconds, finish)
	return true
end

-- Starts a timed action if the player has none. `onDone` runs after `seconds`
-- unless cancelled first, and must re-check everything it relies on.
function ItemUse.beginAction(player: Player, label: string, seconds: number, onDone: () -> ()): boolean
	return begin(player, label, "action", seconds, onDone)
end

function ItemUse.cancel(player: Player)
	local action = actions[player]
	if action == nil then
		return
	end
	actions[player] = nil
	if action.kind == "med" or action.kind == "consume" then
		setLook(player, nil)
	end
	if player.Parent == Players then
		Net.fireClient("ActionProgress", player, nil)
	end
end

-- Using items --------------------------------------------------------------

local function deepClone<T>(t: T): T
	local copy = table.clone(t :: any)
	for k, v in copy do
		if type(v) == "table" then
			copy[k] = deepClone(v)
		end
	end
	return copy :: any
end

local function clearQuickSlots(data: PlayerData.ProfileData, uid: string)
	for key, bound in data.loadout.quickSlots do
		if bound == uid then
			data.loadout.quickSlots[key] = nil
		end
	end
end

-- Applies the item to `health`. Returns how much resource was used (0 = nothing to do).
local function apply(health: any, def: Types.ItemDef, item: Types.ItemInstance, part: Types.BodyPart?): number
	local med = def.med
	if med ~= nil then
		local left = item.resource or med.resource
		local budget = if med.kind == "medkit" then math.min(left, MEDKIT_PER_USE) else left
		return Health.useMed(health, med, budget, os.clock(), part)
	end
	Health.eat(health, def.energy or 0, def.hydration or 0)
	return 1
end

local function useItem(player: Player, uid: string, part: Types.BodyPart?): (boolean, string?)
	if not options.allowUse then
		return false, "You can't use that here."
	end
	local data = PlayerData.get(player)
	if data == nil then
		return false, nil
	end
	local item = Inventory.findOnPlayer(data, uid)
	local maybeDef = item and Items.get(item.defId)
	if item == nil or maybeDef == nil or not USABLE[maybeDef.category] then
		return false, "That item can't be used."
	end
	local def: Types.ItemDef = maybeDef
	local health = options.getHealth(player)
	if health == nil or health.dead then
		return false, nil
	end
	if ItemUse.busy(player) then
		return false, "Already busy."
	end
	-- Dry run on a copy so the player doesn't spend seconds on a med with nothing to treat.
	if def.med ~= nil and apply(deepClone(health), def, item, part) <= 0 then
		return false, "Nothing to treat."
	end
	local med = def.med
	local kind = if med ~= nil then "med" else "consume"
	local anim, prop = UseAnim.kindFor(def), UseAnim.propFor(def)
	local look: Look? = if anim ~= nil and prop ~= nil then { anim = anim, prop = prop } else nil
	local started = begin(player, def.shortName, kind, def.useTime or 3, function()
		local d = PlayerData.get(player)
		local current = d and Inventory.findOnPlayer(d, uid)
		local h = options.getHealth(player)
		if d == nil or current == nil or h ~= health or h.dead then
			return
		end
		local used = apply(h, def, current, part)
		if used <= 0 then
			return
		end
		if med ~= nil then
			local left = (current.resource or med.resource) - used
			current.resource = left
			if left <= 0 then
				Inventory.removeFromPlayer(d, uid)
				clearQuickSlots(d, uid)
			end
		else
			current.stack -= 1
			if current.stack <= 0 then
				Inventory.removeFromPlayer(d, uid)
				clearQuickSlots(d, uid)
			end
		end
		options.onHealthChanged(player)
		options.pushInventory(player)
	end, look)
	return started, if started then nil else "Already busy."
end

local function onUseItem(player: Player, rawUid: unknown, rawPart: unknown): (boolean, string?)
	local uid = Validate.string(rawUid, MAX_UID)
	if uid == nil then
		return false, nil
	end
	local part: Types.BodyPart? = nil
	if rawPart ~= nil then
		local valid = Validate.oneOf(rawPart, PARTS)
		if valid == nil then
			return false, nil
		end
		part = valid :: Types.BodyPart
	end
	return useItem(player, uid, part)
end

local function onUseQuickSlot(player: Player, rawKey: unknown)
	local key = Validate.oneOf(rawKey, QUICK_KEYS)
	local data = PlayerData.get(player)
	if key == nil or data == nil then
		return
	end
	local uid = data.loadout.quickSlots[key]
	if uid == nil then
		return
	end
	if not GearMods.quickKeyOpen(data.loadout :: any, key) then
		Net.fireClient("Notify", player, `Quick slot {key} needs more pouches on your gear.`)
		return
	end
	if Inventory.findOnPlayer(data, uid) == nil then
		data.loadout.quickSlots[key] = nil
		options.pushInventory(player)
		return
	end
	local ok, message = useItem(player, uid, nil)
	if not ok and message ~= nil then
		Net.fireClient("Notify", player, message)
	end
end

local function onSetQuickSlot(player: Player, rawKey: unknown, rawUid: unknown): boolean
	local key = Validate.oneOf(rawKey, QUICK_KEYS)
	local data = PlayerData.get(player)
	if key == nil or data == nil then
		return false
	end
	if rawUid == nil then
		data.loadout.quickSlots[key] = nil
		options.pushInventory(player)
		return true
	end
	local uid = Validate.string(rawUid, MAX_UID)
	local item = uid and Inventory.findOnPlayer(data, uid)
	local def = item and Items.get(item.defId)
	if uid == nil or def == nil or not USABLE[def.category] then
		return false
	end
	if not GearMods.quickKeyOpen(data.loadout :: any, key) then
		return false
	end
	-- One key per item.
	clearQuickSlots(data, uid)
	data.loadout.quickSlots[key] = uid
	options.pushInventory(player)
	return true
end

local function watchCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid ~= nil and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			ItemUse.cancel(player)
		end)
	end
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		watchCharacter(player, character)
	end)
	player.CharacterRemoving:Connect(function()
		ItemUse.cancel(player)
	end)
	if player.Character ~= nil then
		task.spawn(watchCharacter, player, player.Character)
	end
end

function ItemUse.start(opts: Options)
	options = opts
	Net.handle("UseItem", RateLimiter.new(2, 4), onUseItem)
	Net.handle("SetQuickSlot", RateLimiter.new(4, 8), onSetQuickSlot)
	Net.listen("UseQuickSlot", RateLimiter.new(3, 5), onUseQuickSlot)
	Net.listen("CancelAction", RateLimiter.new(4, 8), function(player: Player)
		ItemUse.cancel(player)
	end)
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		actions[player] = nil
	end)
end

return ItemUse
