--!strict
-- The bar along the top of the lobby's pages, with a tab for each. A click asks
-- LobbyScreen to go there.
local Sheet = require("./Sheet")
local Widgets = require("./Widgets")

local LobbyBar = {}

-- `page` is the page's name in client/LobbyScreen; "raid" is the lobby itself.
local TABS: { { page: string, text: string } } = {
	{ page = "raid", text = "RAID" },
	{ page = "stash", text = "STASH" },
	{ page = "traders", text = "TRADERS" },
	{ page = "guns", text = "GUNSMITH" },
	{ page = "hideout", text = "HIDEOUT" },
	{ page = "market", text = "MARKET" },
	{ page = "quests", text = "QUESTS" },
	{ page = "player", text = "PLAYER" },
	{ page = "insurance", text = "INSURANCE" },
	{ page = "uniform", text = "UNIFORM" },
	{ page = "settings", text = "SETTINGS" },
}

-- `notes`, by page, are small words for what waits there, such as "2 ready".
function LobbyBar.draw(
	sheet: Sheet.Sheet,
	width: number,
	s: number,
	page: string,
	money: number?,
	notes: { [string]: string }?
)
	local tabs: { Widgets.Tab } = {}
	local active = 0
	for i, tab in TABS do
		if tab.page == page then
			active = i
		end
		table.insert(tabs, {
			text = tab.text,
			action = if tab.page == page then nil else { name = "go", arg = tab.page },
			note = if notes then notes[tab.page] else nil,
		})
	end
	Widgets.bar(sheet, width, s, tabs, active, if money then Sheet.number(money) else nil)
end

return LobbyBar
