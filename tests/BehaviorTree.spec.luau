--!strict
local BT = require("../src/shared/BehaviorTree")
local T = require("./TestKit")

type Board = { status: BT.Status, log: string }
type Node = BT.Node<Board>

local function record(label: string, result: BT.Status?, onReset: (() -> ())?): Node
	return BT.action(function(bb: Board, _dt: number): BT.Status
		bb.log ..= label
		return result or bb.status
	end, onReset)
end

return {
	{
		name = "sequence resumes in order and starts over after success or failure",
		run = function()
			local bb: Board = { status = "running", log = "" }
			local resets = 0
			local middle = record("b", nil, function()
				resets += 1
			end)
			local tree: Node = BT.sequence({ record("a", "success"), middle, record("c", "success") })
			T.eq(tree:tick(bb, 0), "running")
			T.eq(bb.log, "ab")
			bb.status = "success"
			T.eq(tree:tick(bb, 0), "success")
			T.eq(bb.log, "abbc")
			bb.status = "failure"
			T.eq(tree:tick(bb, 0), "failure")
			T.eq(bb.log, "abbcab")
			T.eq(resets, 1)
			bb.status = "running"
			T.eq(tree:tick(bb, 0), "running")
			T.eq(bb.log, "abbcabab")
		end,
	},
	{
		name = "selector resumes the running child and falls through on failure",
		run = function()
			local bb: Board = { status = "running", log = "" }
			local tree = BT.selector({ record("a", "failure"), record("b"), record("c", "success") })
			T.eq(tree:tick(bb, 0), "running")
			T.eq(bb.log, "ab")
			bb.status = "failure"
			T.eq(tree:tick(bb, 0), "success")
			T.eq(bb.log, "abbc")
			bb.status = "success"
			T.eq(tree:tick(bb, 0), "success")
			T.eq(bb.log, "abbcab")
			T.eq(BT.selector({ record("x", "failure") }):tick(bb, 0), "failure")
		end,
	},
	{
		name = "reactive selector preempts a lower branch once on either running or success",
		run = function()
			local bb: Board = { status = "failure", log = "" }
			local resets = 0
			local low = record("l", "running", function()
				resets += 1
			end)
			local tree = BT.reactiveSelector({ record("h"), low })
			T.eq(tree:tick(bb, 0), "running")
			T.eq(tree:tick(bb, 0), "running")
			T.eq(bb.log, "hlhl")
			T.eq(resets, 0)
			bb.status = "running"
			T.eq(tree:tick(bb, 0), "running")
			T.eq(resets, 1)
			bb.status = "success"
			T.eq(tree:tick(bb, 0), "success")
			T.eq(resets, 1)
			bb.status = "failure"
			T.eq(tree:tick(bb, 0), "running")
			bb.status = "success"
			T.eq(tree:tick(bb, 0), "success")
			T.eq(resets, 2)
			T.eq(bb.log, "hlhlhhhlh")
		end,
	},
	{
		name = "reset clears the cursor and reaches nested and unticked children",
		run = function()
			local bb: Board = { status = "running", log = "" }
			local resets = 0
			local function reset()
				resets += 1
			end
			local tree = BT.sequence({
				record("a", "success", reset),
				BT.inverter(BT.succeeder(record("b", nil, reset))),
				BT.repeatUntilFail(record("c", nil, reset)),
			})
			T.eq(tree:tick(bb, 0), "running")
			tree:reset()
			T.eq(resets, 3)
			T.eq(tree:tick(bb, 0), "running")
			T.eq(bb.log, "abab")
		end,
	},
	{
		name = "conditions and decorators preserve the blackboard and running status",
		run = function()
			local ready = BT.condition(function(value: number): boolean
				return value > 0
			end)
			local inverted: BT.Node<number> = BT.inverter(ready)
			T.eq(inverted:tick(0, 0), "success")
			T.eq(inverted:tick(1, 0), "failure")
			local action = BT.action(function(value: number, dt: number): BT.Status
				T.eq(dt, 0.25)
				return if value == 0 then "running" else "failure"
			end)
			local tree = BT.succeeder(action)
			T.eq(tree:tick(0, 0.25), "running")
			T.eq(tree:tick(1, 0.25), "success")
		end,
	},
	{
		name = "cooldown starts only on success and expires at the accumulated duration",
		run = function()
			local bb: Board = { status = "failure", log = "" }
			local tree = BT.cooldown(1, record("a"))
			T.eq(tree:tick(bb, 1), "failure")
			bb.status = "running"
			T.eq(tree:tick(bb, 0), "running")
			bb.status = "success"
			T.eq(tree:tick(bb, 1), "success")
			T.eq(tree:tick(bb, 0.25), "failure")
			T.eq(tree:tick(bb, 0.5), "failure")
			T.eq(bb.log, "aaa")
			T.eq(tree:tick(bb, 0.25), "success")
			tree:reset()
			T.eq(tree:tick(bb, 0), "success")
			T.eq(bb.log, "aaaaa")
		end,
	},
	{
		name = "timeout counts consecutive running ticks and resets after exceeding the limit",
		run = function()
			local bb: Board = { status = "running", log = "" }
			local resets = 0
			local child = record("a", nil, function()
				resets += 1
			end)
			local tree = BT.timeout(1, child)
			T.eq(tree:tick(bb, 0.75), "running")
			bb.status = "success"
			T.eq(tree:tick(bb, 0.5), "success")
			bb.status = "running"
			T.eq(tree:tick(bb, 0.5), "running")
			T.eq(tree:tick(bb, 0.5), "running")
			T.eq(resets, 0)
			T.eq(tree:tick(bb, 0.01), "failure")
			T.eq(resets, 1)
			T.eq(tree:tick(bb, 1), "running")
			tree:reset()
			T.eq(resets, 2)
			T.eq(tree:tick(bb, 1), "running")
		end,
	},
	{
		name = "decimal ticks do not shift timing boundaries by a frame",
		run = function()
			local bb: Board = { status = "success", log = "" }
			local cooldown = BT.cooldown(1, record("a"))
			local timeout = BT.timeout(0.3, record("b", "running"))
			T.eq(cooldown:tick(bb, 0), "success")
			for _ = 1, 9 do
				T.eq(cooldown:tick(bb, 0.1), "failure")
			end
			T.eq(cooldown:tick(bb, 0.1), "success")
			for _ = 1, 3 do
				T.eq(timeout:tick(bb, 0.1), "running")
			end
			T.eq(timeout:tick(bb, 0.1), "failure")
		end,
	},
	{
		name = "repeatUntilFail restarts on success and finishes when the child fails",
		run = function()
			local bb: Board = { status = "success", log = "" }
			local resets = 0
			local child = record("a", nil, function()
				resets += 1
			end)
			local tree = BT.repeatUntilFail(child)
			T.eq(tree:tick(bb, 0), "running")
			T.eq(resets, 1)
			bb.status = "running"
			T.eq(tree:tick(bb, 0), "running")
			T.eq(resets, 1)
			bb.status = "failure"
			T.eq(tree:tick(bb, 0), "success")
			T.eq(bb.log, "aaa")
		end,
	},
}
