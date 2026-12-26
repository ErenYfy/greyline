--!strict
-- Making your soldier, the first time you come into the lobby (Menu/CreateLayout,
-- rules in Wear/Looks). What you pick is tried on right away, on this screen
-- only: the mannequin the server dressed (hideout/server/Mannequins) gets it here,
-- and client/Wear does the rest. The server saves it when you go on.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local CreateLayout = require(ReplicatedStorage.Shared.Menu.CreateLayout)
local Look = require(ReplicatedStorage.Shared.Menu.Look)
local Looks = require(ReplicatedStorage.Shared.Wear.Looks)
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")
local Pointer = require("./Pointer")
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local Worn = require(ReplicatedStorage.Shared.Wear.Worn)

local CreateScreen = {}

CreateScreen.needed = false -- the server says there is no soldier yet

local PATIENCE = 12 -- seconds until one may press the button again
local TURN = 0.4 -- degrees per pixel

local look: Looks.Look = table.clone(Looks.DEFAULT)
local problem: string? = nil
local sentAt = -math.huge
local turn = 0
local held: number? = nil -- where the mouse was when it took hold of the soldier
local gui: ScreenGui? = nil
local box: TextBox? = nil
local worn: string? = nil -- what the mannequin has on really
local dice = Random.new()

local function mannequin(): Model?
	local folder = ReplicatedStorage:FindFirstChild("Mannequins")
	local model = folder and folder:FindFirstChild(tostring(Players.LocalPlayer.UserId))
	return if model and model:IsA("Model") then model else nil
end

-- Only clothes, so nothing hides the face and the hair.
local function clothes(text: string): string
	local ids = {}
	for _, id in Worn.read(text) do
		if string.sub(id, 1, 8) == "uniform_" then
			table.insert(ids, id)
		end
	end
	return Worn.write(ids)
end

local function try()
	local model = mannequin()
	if model == nil then
		return
	end
	local on = model:GetAttribute("Worn")
	if type(on) == "string" and on ~= clothes(on) then
		worn = on -- also when the server dressed it again
		model:SetAttribute("Worn", clothes(on))
	end
	model:SetAttribute("Soldier", Looks.write(look))
end

local function field(): TextBox
	if box then
		return box
	end
	local screen = Own.screen("SoldierName", 20)
	local made = Instance.new("TextBox")
	made.BackgroundTransparency = 1
	made.ClearTextOnFocus = false
	made.PlaceholderText = "Type a name"
	made.PlaceholderColor3 = Color3.fromRGB(Look.dim[1], Look.dim[2], Look.dim[3])
	made.TextColor3 = Color3.fromRGB(Look.text[1], Look.text[2], Look.text[3])
	made.FontFace = Font.new(Look.font, Enum.FontWeight.Bold)
	made.TextXAlignment = Enum.TextXAlignment.Left
	made.Text = ""
	made:GetPropertyChangedSignal("Text"):Connect(function()
		problem = nil
		local long = utf8.len(made.Text)
		if long and long > Looks.LONGEST then
			made.Text = string.sub(made.Text, 1, (utf8.offset(made.Text, Looks.LONGEST + 1) :: number) - 1)
		end
	end)
	made.FocusLost:Connect(function()
		if made.Text ~= "" then
			local _, wrong = Looks.name(made.Text)
			problem = wrong
		end
	end)
	made.Parent = screen
	gui, box = screen, made
	return made
end

function CreateScreen.solve(width: number, height: number): Sheet.Sheet?
	if not CreateScreen.needed then
		return nil
	end
	try()
	local typed = field()
	local at, pan = CreateLayout.field(width, height), Pointer.pan()
	local s = CreateLayout.scale(width, height)
	typed.Position = UDim2.fromOffset(at.x + 18 * s - pan.X, at.y - pan.Y)
	typed.Size = UDim2.fromOffset(at.w - 36 * s, at.h)
	typed.TextSize = 32 * s;
	(gui :: ScreenGui).Enabled = true
	local grip = held
	if grip then
		local now = Pointer.at().X
		turn += (now - grip) * TURN
		held = now
	end
	return CreateLayout.solve({
		width = width,
		height = height,
		look = look,
		name = typed.Text,
		problem = problem,
		waiting = os.clock() - sentAt < PATIENCE,
	})
end

function CreateScreen.click(action: Sheet.Action)
	local arg = action.arg
	if action.name == "step" then
		local lists: { [string]: { Looks.Choice } } =
			{ face = Looks.faces, hair = Looks.hairs, beard = Looks.beards }
		local now: any = look
		now[arg.key] = Looks.step(lists[arg.key], now[arg.key], arg.by)
	elseif action.name == "colour" then
		(look :: any)[arg.key] = arg.to
	elseif action.name == "random" then
		look = Looks.random(function(most)
			return dice:NextInteger(1, most)
		end)
	elseif action.name == "make" then
		local name, wrong = Looks.name(field().Text)
		problem = wrong
		if name then
			sentAt = os.clock()
			Net.event("Soldier"):FireServer(name, Looks.write(look))
		end
	end
end

-- There is no way around it: Back does nothing here.
function CreateScreen.back(): boolean
	return true
end

function CreateScreen.turned(): number
	return turn
end

-- Took hold of the soldier.
function CreateScreen.grab()
	held = Pointer.at().X
end

function CreateScreen.close()
	held = nil
	if gui then
		gui.Enabled = false
	end
	local model = mannequin()
	if model and worn then
		model:SetAttribute("Worn", worn) -- the helmet back on
	end
	worn = nil
end

function CreateScreen.start()
	Net.event("Soldier").OnClientEvent:Connect(function(has: boolean, wrong: string?)
		CreateScreen.needed = not has
		problem, sentAt = wrong, -math.huge
	end)
	Pointer.onReleased(function()
		held = nil
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		held = nil
	end)
end

return CreateScreen
