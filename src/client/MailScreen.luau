--!strict
-- The messages page of the lobby. Progress/MailLayout decides what it looks like,
-- server/MailDesk writes the letters.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Deals = require(ReplicatedStorage.Shared.Traders.Deals)
local HomeClient = require("./HomeClient")
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Mail = require(ReplicatedStorage.Shared.Progress.Mail)
local MailLayout = require(ReplicatedStorage.Shared.Progress.MailLayout)
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Net = require(ReplicatedStorage.Shared.Net)
local Parcels = require(ReplicatedStorage.Shared.Economy.Parcels)
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local MailScreen = {}

local list: { Mail.Letter } = {}
local read: { [string]: number } = {}
local parcels: { Parcels.Parcel } = {}
local records: { [string]: Deals.Record } = {}
local open = false
local from: string? = nil
local seen = 0 -- what is newer than this keeps its mark while the page is open
local up = 0
local layout: MailLayout.Out? = nil

function MailScreen.unread(): number
	return Mail.unread({ list = list, read = read })
end

-- Looks at what this one wrote: it's read from now on.
local function look(who: string?)
	from, up = who, 0
	if who == nil then
		return
	end
	seen = read[who] or 0
	if Mail.unread({ list = list, read = read }, who) > 0 then
		read[who] = list[#list].n
		Net.event("Mail"):FireServer(who)
	end
end

function MailScreen.open(who: string?): string?
	open = true
	local order = MailLayout.senders(list)
	local first = order[1]
	for i = #order, 1, -1 do -- the newest that wasn't read
		if Mail.unread({ list = list, read = read }, order[i].from) > 0 then
			first = order[i]
		end
	end
	look(who or (first and first.from))
	Net.event("TraderAsk"):FireServer("look")
	return nil
end

function MailScreen.close()
	open, layout = false, nil
end

function MailScreen.solve(width: number, height: number, notes: { [string]: string }?): Sheet.Sheet
	local stash = InventoryClient.stash()
	local now = MailLayout.solve({
		width = width,
		height = height,
		unix = math.floor(workspace:GetServerTimeNow()),
		list = list,
		read = read,
		seen = seen,
		from = from,
		up = up,
		parcels = parcels,
		progress = ProgressClient.get(),
		traders = records,
		help = HomeClient.help("reward"),
		marks = if stash then Money.has(stash) else nil,
		notes = notes,
		news = ProgressClient.news(),
	})
	up = math.clamp(up, 0, now.most)
	layout = now
	return now.sheet
end

-- The tunnel without anybody in it.
function MailScreen.soldier(): (Set.Shot?, boolean?)
	return Set.MENU, true
end

function MailScreen.click(action: Sheet.Action)
	if action.name == "who" then
		look(action.arg)
	elseif action.name == "collect" then
		Net.event("InsuranceAsk"):FireServer("collect", action.arg)
	end
end

function MailScreen.start()
	Net.event("Mail").OnClientEvent:Connect(function(new: { Mail.Letter }, already: { [string]: number })
		list, read = Mail.shown(new), already
		if open then
			if from == nil then
				look(list[#list] and list[#list].from)
			elseif Mail.unread({ list = list, read = read }, from) > 0 then
				local before = seen
				look(from) -- it comes in right before their eyes
				seen = before
			end
		end
	end)
	Net.event("ParcelState").OnClientEvent:Connect(function(new: { Parcels.Parcel })
		parcels = new
	end)
	Net.event("TraderState").OnClientEvent:Connect(function(new: { [string]: Deals.Record })
		records = new
	end)
	Pointer.onScrolled(function(pixels)
		local now = layout
		if not open or now == nil or Input.inMenu() then
			return false
		end
		local at, box = Pointer.onPage(), now.list
		if at.X < box.x or at.X > box.x + box.w or at.Y < box.y or at.Y > box.y + box.h then
			return false
		end
		local before = up
		up = math.clamp(up - pixels, 0, now.most)
		return up ~= before
	end)
end

return MailScreen
