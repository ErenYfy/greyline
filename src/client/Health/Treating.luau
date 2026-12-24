--!strict
-- The player's own hands while they use medicine, food or drink, or set
-- something down for a quest.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GunController = require("../GunController")
local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local ItemView = require("../ItemView")
local Sfx = require("../Sfx")
local UsePose = require(ReplicatedStorage.Shared.View.UsePose)
local Using = require(ReplicatedStorage.Shared.Health.Using)

local Treating = {}

type Hand = {
	view: ItemView.ItemView,
	use: Using.Use,
	shape: UsePose.Shape,
	since: number,
	takes: number,
	quiet: () -> (),
}

local hand: Hand? = nil

function Treating.stop()
	if hand then
		hand.quiet()
		hand.view:destroy()
		hand = nil
		GunController.stow("health", false)
	end
end

-- `placed` things are set down instead of used up.
function Treating.begin(id: string, takes: number, placed: boolean?)
	Treating.stop()
	local use = Using.get(id, placed)
	local view = ItemView.held(id)
	hand = {
		view = view,
		use = use,
		shape = view:shape(),
		since = os.clock(),
		takes = takes,
		quiet = Sfx.at((HandSounds :: any)[use.sound], workspace.CurrentCamera.CFrame.Position, 0.6, 60),
	}
	GunController.stow("health", true)
end

function Treating.start()
	RunService:BindToRenderStep("Treating", Enum.RenderPriority.Camera.Value + 2, function()
		if hand and next(hand.shape.pieces) == nil then
			hand.shape = hand.view:shape() -- its model came late
		end
		if hand and next(hand.shape.pieces) then
			hand.view:use(UsePose.solve(hand.use, os.clock() - hand.since, hand.takes, hand.shape))
		end
	end)
end

return Treating
