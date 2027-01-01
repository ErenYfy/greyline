--!strict
-- You as a soldier for the menus: dressed as the server dressed you, posed by
-- Menu/Stand, with your gun in the hands. Every piece is anchored and set in
-- place here, so it works in the world and in a ViewportFrame alike.
--
-- In the raid it copies your character. The lobby has none, so there it copies
-- ReplicatedStorage.Mannequins.<user id>. Traders and squad mates come from
-- client/Keepers.
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunTypes = require(ReplicatedStorage.Shared.Guns.Types)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Heads = require("./Heads")
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Keepers = require("./Keepers")
local Models = require("./Models")
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)
local Size = require(ReplicatedStorage.Shared.Guns.Size)
local Soldier = require(ReplicatedStorage.Shared.Wear.Soldier)
local Stand = require(ReplicatedStorage.Shared.Menu.Stand)
local Written = require(ReplicatedStorage.Shared.Gunsmith.Written)

export type Figure = {
	side: number, -- studs beside its place
	back: number, -- and behind it
	model: Model?,
	unarmed: boolean, -- the gun is put away
	faint: boolean, -- as good as not there. Out of the world it would lose its pictures
	frame: (self: Figure, seconds: number, turn: number?) -> (), -- as often as it should move; degrees to their left
	changed: (self: Figure) -> boolean, -- it would look different now, apart from breathing
	show: (self: Figure, on: boolean) -> (),
	whole: (self: Figure) -> boolean, -- everything on them is there, with its pictures
	-- It was out of the world, and its pictures may be gone. `kept` ones are still there.
	away: (self: Figure, kept: boolean?) -> (),
	destroy: (self: Figure) -> (),
}

local Figure = {}
Figure.__index = Figure

local CLEAR = 0.97 -- how clear the clothes are that only fetch their pictures
local SOON, LATE = 0.6, 8 -- seconds new clothes wait at least and at most
local KEPT = 0.1 -- at least, when a copy of them was drawn all the while (client/Warm)

local function mannequin(): Instance?
	local folder = ReplicatedStorage:FindFirstChild("Mannequins")
	return folder and folder:FindFirstChild(tostring(Players.LocalPlayer.UserId))
end

local function subject(): Model?
	local model = Players.LocalPlayer.Character or mannequin()
	return if model and model:IsA("Model") then model else nil
end

-- The gun they have in the hands. After dying it's the one they had (client/Ending).
function Figure.held(trader: string?): (Items.Item?, GunTypes.Gun?)
	if trader then
		local item = Keepers.gun(trader)
		return item, if item then Guns.get(item.id) else nil
	end
	local person = InventoryClient.person()
	if person == nil then
		local old = mannequin()
		local text = old and old:GetAttribute("Gun")
		local item = if type(text) == "string" then Written.read(text) else nil
		return item, item and Guns.get(item.id)
	end
	local worn: { [string]: Items.Item } = person.parts or {}
	for _, slot in Written.HELD do
		local item = worn[slot]
		local gun = item and Guns.get(item.id)
		if gun then
			return item, gun
		end
	end
	return nil, nil
end

-- With `trader` it is one of client/Keepers: with empty hands they stand behind
-- their table, with a gun like a soldier. `patient` ones can't be seen until they
-- are whole.
function Figure.new(parent: Instance, trader: string?, patient: boolean?): Figure
	local self = setmetatable({
		parent = parent,
		trader = trader,
		waits = patient == true,
		patient = patient == true, -- still waiting
		asking = nil :: Model?, -- whose pictures are being fetched
		armed = nil :: string?, -- and with which gun
		came = nil :: number?, -- when they were all here
		began = nil :: number?,
		kept = false,
		side = 0,
		back = 0,
		unarmed = false,
		faint = false,
		shades = {} :: { [BasePart]: boolean }, -- which of them throw shadows when it isn't
		model = nil :: Model?,
		from = nil :: Model?, -- what it was copied from, and what that had on
		gear = nil :: Instance?,
		body = {} :: { [string]: BasePart },
		worn = {} :: { { part: BasePart, body: string, at: CFrame } },
		next = nil :: Instance?, -- what it changes into as soon as its pictures are here
		trial = nil :: Model?,
		tried = {} :: { any }, -- the pieces in it
		since = 0,
		bare = nil :: number?, -- since when the one it copies has had no gear
		here = false,
		gun = nil :: GunTypes.Gun?,
		gunNow = "",
		pieces = {} :: { { part: BasePart, at: CFrame } },
	}, Figure)
	return self :: any
end

local function still(part: BasePart)
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.LocalTransparencyModifier = 0 -- first person hides your own body
	for _, thing in part:GetChildren() do
		if thing:IsA("JointInstance") or thing:IsA("Constraint") or thing:IsA("Sound") then
			thing:Destroy()
		end
	end
end

type Piece = { part: BasePart, body: string, at: CFrame }

local function copies(gear: Instance?, to: Instance): { Piece }
	local list: { Piece } = {}
	for _, source in if gear then gear:GetChildren() else {} do
		local weld = source:FindFirstChildOfClass("Weld")
		local on = weld and weld.Part0
		if weld and on and source:IsA("BasePart") then
			local part = source:Clone()
			still(part)
			part.Parent = to
			table.insert(list, { part = part, body = on.Name, at = weld.C0 })
		end
	end
	return list
end

-- The body and what it wears.
local function dress(self: any, from: Model, gear: Instance?)
	if self.model then
		self.model:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "Figure"
	self.model, self.from, self.gear = model, from, gear
	self.body, self.worn, self.pieces, self.gunNow = {}, {}, {}, ""
	for name in Soldier.SIZES do
		local source = from:FindFirstChild(name)
		if source and source:IsA("BasePart") then
			source.Archivable = true
			local part = source:Clone()
			still(part)
			part.Parent = model
			self.body[name] = part
		end
	end
	if self.trial and self.next == gear then
		-- The very ones that have their pictures by now.
		self.worn = self.tried
		for _, piece in self.worn do
			piece.part.LocalTransparencyModifier = 0
			piece.part.CastShadow = piece.shadow
			piece.part.Parent = model
		end
	else
		self.worn = copies(gear, model)
	end
	if self.body.Head then
		Heads.plain(self.body.Head)
	end
	model.Parent = self.parent
end

-- Pictures of new clothes only come once something in view wears them, and until
-- then all of it is white. So they are worn over the old ones for a moment, nearly
-- clear, and as big as they will be: small ones only get the coarsest pictures.
local function ask(self: any, gear: Instance)
	if self.trial then
		self.trial:Destroy()
	end
	local trial = Instance.new("Model")
	trial.Name = "Trial"
	local pictures: { Instance } = {}
	self.tried = copies(gear, trial)
	for _, piece in self.tried do
		piece.shadow = piece.part.CastShadow
		piece.part.LocalTransparencyModifier = CLEAR
		piece.part.CastShadow = false
		table.insert(pictures, piece.part)
	end
	trial.Parent = self.parent
	self.trial, self.next, self.since, self.here = trial, gear, os.clock(), false
	task.spawn(function()
		ContentProvider:PreloadAsync(pictures)
		if self.trial == trial then
			self.here = true
		end
	end)
end

-- Whether the clothes in `gear` can be put on now.
local function ready(self: any, gear: Instance?): boolean
	if gear == nil then
		-- A mannequin made anew stands there bare until client/Wear has dressed it.
		self.bare = self.bare or os.clock()
		return self.model == nil or os.clock() - self.bare > LATE
	end
	self.bare = nil
	if self.model == nil or #self.worn == 0 then
		return true -- better white than nobody, or somebody without a head
	elseif self.next ~= gear then
		ask(self, gear)
		return false
	end
	local passed = os.clock() - self.since
	return self.here and passed > SOON or passed > LATE
end

local function needs(trader: string?): ({ string }, Items.Item?, GunTypes.Gun?)
	local item, gun = Figure.held(trader)
	return if item then Pieces.needs(item.id, item) else {}, item, gun
end

local function arm(self: any)
	local names, item, gun = needs(self.trader)
	local now = table.concat(names, " ")
	if now == self.gunNow then
		return
	end
	if not Models.here(names) then
		if self.asked ~= now then
			self.asked = now
			Models.with(names, function() end) -- there on one of the next frames
		end
		return
	end
	self.gunNow, self.gun = now, gun
	for _, piece in self.pieces do
		piece.part:Destroy()
	end
	self.pieces = {}
	for _, piece in if item then Pieces.of(Models.find, item.id, item) else {} do
		local part = piece.part:Clone()
		still(part)
		part.Size *= Size.SCALE
		part.Parent = self.model
		table.insert(self.pieces, { part = part, at = Size.at(piece.rest) })
	end
end

-- Nearly clear until their pictures are here: those only come for what is in view.
local function patience(self: any, gear: Instance?)
	local model: Model? = self.model
	if not self.patient or model == nil then
		return
	end
	self.began = self.began or os.clock()
	local armed = self.gunNow ~= "" or Figure.held(self.trader) == nil
	if gear and armed and (self.asking ~= model or self.armed ~= self.gunNow) then
		self.asking, self.armed, self.came = model, self.gunNow, nil
		local now = self.gunNow
		task.spawn(function()
			ContentProvider:PreloadAsync(model:GetChildren())
			if self.asking == model and self.armed == now then
				self.came = os.clock()
			end
		end)
	end
	if
		self.came and os.clock() - self.came > (if self.kept then KEPT else SOON)
		or os.clock() - self.began > LATE
	then
		self.patient, self.kept = false, false
	end
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if self.patient then CLEAR else 0
		end
	end
end

-- Nobody is seen, but all of it is still drawn.
local function fade(self: any)
	local model: Model? = self.model
	if self.faint and model then
		for _, part in model:GetChildren() do
			if part:IsA("BasePart") then
				if self.shades[part] == nil then
					self.shades[part] = part.CastShadow
					part.CastShadow = false
				end
				part.LocalTransparencyModifier = CLEAR
			end
		end
	elseif next(self.shades) then
		for part, shadow in self.shades do
			part.CastShadow = shadow
			part.LocalTransparencyModifier = if self.patient then CLEAR else 0
		end
		self.shades = {}
	end
end

function Figure.whole(self: any): boolean
	return self.model ~= nil and not self.patient
end

function Figure.away(self: any, kept: boolean?)
	self.kept = kept == true
	self.patient, self.asking, self.came, self.began = self.waits, nil, nil, nil
end

function Figure.frame(self: any, seconds: number, turn: number?)
	local from = if self.trader then Keepers.body(self.trader) else subject()
	if from == nil then
		return
	end
	-- New gear always comes as a new folder (client/Wear).
	local gear = from:FindFirstChild("Gear")
	if self.model == nil or from ~= self.from or gear ~= self.gear then
		if ready(self, gear) then
			dress(self, from, gear)
			if self.trial then
				self.trial:Destroy()
			end
			self.trial, self.next = nil, nil
		end
	end
	local pose
	if self.trader and Keepers.trades(self.trader) then
		pose = Stand.trade(seconds)
	else
		arm(self)
		pose = Stand.pose(if self.unarmed then nil else self.gun, seconds)
	end
	patience(self, gear)
	-- Beside its place, and turned on the spot.
	local aside = CFrame.new(self.side, 0, -self.back) * CFrame.Angles(0, math.rad(turn or 0), 0)
	aside = Stand.place * aside * Stand.place:Inverse()
	for name, part in self.body do
		part.CFrame = aside * pose.parts[name]
	end
	for _, list in { self.worn, if self.trial then self.tried else {} } do
		for _, each in list do
			each.part.CFrame = aside * pose.parts[each.body] * each.at
		end
	end
	for _, piece in self.pieces do
		if not self.patient then
			piece.part.LocalTransparencyModifier = if self.unarmed then 1 else 0
		end
	end
	fade(self)
	local gun = pose.gun
	if gun then
		for _, piece in self.pieces do
			piece.part.CFrame = aside * gun * piece.at
		end
	end
end

function Figure.changed(self: any): boolean
	local from = if self.trader then Keepers.body(self.trader) else subject()
	if from == nil then
		return false
	elseif self.model == nil or from ~= self.from or from:FindFirstChild("Gear") ~= self.gear then
		return true
	end
	return self.trader == nil and table.concat((needs(self.trader)), " ") ~= self.gunNow
end

function Figure.show(self: any, on: boolean)
	local model: Model? = self.model
	local to = if on then self.parent else nil
	if model and model.Parent ~= to then
		model.Parent = to
	end
end

function Figure.destroy(self: any)
	if self.trial then
		self.trial:Destroy()
		self.trial = nil
	end
	if self.model then
		self.model:Destroy()
		self.model = nil
	end
end

return Figure
