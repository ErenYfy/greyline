--!strict
-- The gunsmith's bottom panel: a damage-vs-distance graph (one curve per
-- armor class, from Gunsmith.curves) and the stat rows with thin bars. When a
-- build is compared against the installed one, changed rows read "A > B" with
-- B in green (better) or red (worse). All numbers come from the pure
-- Gunsmith module; this file only draws.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local Theme = require(script.Parent.Theme)

export type Stats = {
	root: Frame,
	set: (self: Stats, rows: { Gunsmith.Row }, graph: Gunsmith.Graph) -> (),
}

-- One colour per armor class curve (validated as a set on the dark panel).
local CURVE_COLORS = {
	Color3.fromHex("#338ced"),
	Color3.fromHex("#e76624"),
	Color3.fromHex("#00a888"),
	Color3.fromHex("#d28e05"),
}

local GRAPH_W = 330
local PLOT_X, PLOT_Y = 58, 44 -- plot's top-left inside the graph block
local PLOT_W, PLOT_H = 256, 150
local ROW_H = 30
local GRID = Color3.fromRGB(52, 56, 60)

local GunsmithStats = {}

-- A straight line from a to b (pixels) inside `parent`.
local function line(parent: Instance, a: Vector2, b: Vector2, color: Color3, thickness: number, z: number)
	local d = b - a
	local length = d.Magnitude
	if length < 0.5 then
		return
	end
	Theme.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2),
		Size = UDim2.fromOffset(length + thickness * 0.5, thickness),
		Rotation = math.deg(math.atan2(d.Y, d.X)),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z,
		Parent = parent,
	})
end

function GunsmithStats.new(parent: Instance, z: number): Stats
	local root = Theme.make("Frame", {
		Name = "Stats",
		BackgroundColor3 = Color3.fromRGB(17, 19, 22),
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		ZIndex = z,
		Parent = parent,
	}) :: Frame
	Theme.stroke(root, Color3.fromRGB(44, 48, 52))

	local graphBox = Theme.make("Frame", {
		Name = "Graph",
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.new(0, GRAPH_W, 1, -16),
		BackgroundTransparency = 1,
		ZIndex = z,
		Parent = root,
	}) :: Frame
	local rowsBox = Theme.make("Frame", {
		Name = "Rows",
		Position = UDim2.fromOffset(GRAPH_W + 24, 10),
		Size = UDim2.new(1, -(GRAPH_W + 36), 1, -20),
		BackgroundTransparency = 1,
		ZIndex = z,
		Parent = root,
	}) :: Frame

	local function drawGraph(graph: Gunsmith.Graph)
		for _, c in graphBox:GetChildren() do
			c:Destroy()
		end
		local zz = z + 1
		-- Legend: swatch, class, expected damage of one shot.
		for i, curve in graph.curves do
			local x = PLOT_X + (i - 1) * 66
			Theme.make("Frame", {
				Position = UDim2.fromOffset(x, 8),
				Size = UDim2.fromOffset(10, 3),
				BackgroundColor3 = CURVE_COLORS[i] or Theme.Colors.Text,
				BorderSizePixel = 0,
				ZIndex = zz,
				Parent = graphBox,
			})
			Theme.label(curve.label, 10, {
				Position = UDim2.fromOffset(x + 14, 2),
				Size = UDim2.fromOffset(52, 12),
				TextColor3 = Theme.Colors.TextDim,
				ZIndex = zz,
				Parent = graphBox,
			})
			Theme.label(tostring(math.floor(curve.damage + 0.5)), 13, {
				Position = UDim2.fromOffset(x, 16),
				Size = UDim2.fromOffset(60, 16),
				FontFace = Theme.Mono,
				ZIndex = zz,
				Parent = graphBox,
			})
		end
		local plot = Theme.make("Frame", {
			Name = "Plot",
			Position = UDim2.fromOffset(PLOT_X, PLOT_Y),
			Size = UDim2.fromOffset(PLOT_W, PLOT_H),
			BackgroundTransparency = 1,
			ZIndex = zz,
			Parent = graphBox,
		}) :: Frame
		Theme.stroke(plot, GRID)
		local top = math.max(1, math.ceil(graph.top))
		local range = math.max(1, graph.range)
		-- Grid and tick labels.
		for i, v in Gunsmith.ticks(top, 3) do
			local y = PLOT_H * (1 - (i - 1) / 3)
			if i > 1 and i < 4 then
				line(plot, Vector2.new(0, y), Vector2.new(PLOT_W, y), GRID, 1, zz)
			end
			Theme.label(tostring(math.floor(v + 0.5)), 10, {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.fromOffset(PLOT_X - 4, PLOT_Y + y),
				Size = UDim2.fromOffset(30, 12),
				FontFace = Theme.Mono,
				TextColor3 = Theme.Colors.TextDim,
				TextXAlignment = Enum.TextXAlignment.Right,
				ZIndex = zz,
				Parent = graphBox,
			})
		end
		for i, v in Gunsmith.ticks(range, 5) do
			local x = PLOT_W * (i - 1) / 5
			if i > 1 and i < 6 then
				line(plot, Vector2.new(x, 0), Vector2.new(x, PLOT_H), GRID, 1, zz)
			end
			Theme.label(tostring(math.floor(v + 0.5)), 10, {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromOffset(PLOT_X + x, PLOT_Y + PLOT_H + 3),
				Size = UDim2.fromOffset(40, 12),
				FontFace = Theme.Mono,
				TextColor3 = Theme.Colors.TextDim,
				TextXAlignment = Enum.TextXAlignment.Center,
				ZIndex = zz,
				Parent = graphBox,
			})
		end
		Theme.label("DISTANCE (M)", 10, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromOffset(PLOT_X + PLOT_W / 2, PLOT_Y + PLOT_H + 17),
			Size = UDim2.fromOffset(120, 12),
			TextColor3 = Theme.Colors.TextDim,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = zz,
			Parent = graphBox,
		})
		Theme.label("DAMAGE (HP)", 10, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(10, PLOT_Y + PLOT_H / 2),
			Size = UDim2.fromOffset(100, 12),
			Rotation = -90,
			TextColor3 = Theme.Colors.TextDim,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = zz,
			Parent = graphBox,
		})
		-- Curves, strongest armor first so the bare-flesh curve sits on top.
		for i = #graph.curves, 1, -1 do
			local curve = graph.curves[i]
			local prev: Vector2? = nil
			for _, p in curve.points do
				local fx, fy = Gunsmith.plot(p, range, top)
				local here = Vector2.new(fx * PLOT_W, fy * PLOT_H)
				if prev ~= nil then
					line(plot, prev, here, CURVE_COLORS[i] or Theme.Colors.Text, 2, zz + 1)
				end
				prev = here
			end
		end
	end

	local function drawRows(rows: { Gunsmith.Row })
		for _, c in rowsBox:GetChildren() do
			c:Destroy()
		end
		local perColumn = math.ceil(#rows / 2)
		for i, r in rows do
			local column = if i <= perColumn then 0 else 1
			local index = if column == 0 then i - 1 else i - 1 - perColumn
			local holder = Theme.make("Frame", {
				Name = r.key,
				Position = UDim2.new(column * 0.5, if column == 1 then 10 else 0, 0, index * ROW_H),
				Size = UDim2.new(0.5, -10, 0, ROW_H),
				BackgroundTransparency = 1,
				ZIndex = z + 1,
				Parent = rowsBox,
			})
			Theme.label(string.upper(r.label), 12, {
				Size = UDim2.new(0.45, 0, 0, ROW_H - 6),
				TextColor3 = Theme.Colors.Text,
				TextTruncate = Enum.TextTruncate.AtEnd,
				ZIndex = z + 1,
				Parent = holder,
			})
			local value = Theme.label("", 12, {
				Position = UDim2.fromScale(0.45, 0),
				Size = UDim2.new(0.55, 0, 0, ROW_H - 6),
				RichText = true,
				TextColor3 = Theme.Colors.TextDim,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextTruncate = Enum.TextTruncate.AtEnd,
				ZIndex = z + 1,
				Parent = holder,
			})
			local good = r.good
			if r.before ~= nil then
				local color = if good == nil
					then Theme.Colors.Text
					elseif good then Theme.Colors.Good
					else Theme.Colors.Bad
				value.Text = `A {r.before}  &gt;  B <font color="#{color:ToHex()}">{r.text}</font>`
			else
				value.Text = r.text
			end
			-- Thin baseline, and the value bar on it.
			Theme.make("Frame", {
				Position = UDim2.new(0, 0, 1, -4),
				Size = UDim2.new(1, 0, 0, 1),
				BackgroundColor3 = GRID,
				BorderSizePixel = 0,
				ZIndex = z + 1,
				Parent = holder,
			})
			local fraction = r.fraction
			if fraction ~= nil then
				Theme.make("Frame", {
					Position = UDim2.new(0, 0, 1, -5),
					Size = UDim2.new(fraction, 0, 0, 2),
					BackgroundColor3 = if good == nil
						then Theme.Colors.Text
						elseif good then Theme.Colors.Good
						else Theme.Colors.Bad,
					BorderSizePixel = 0,
					ZIndex = z + 2,
					Parent = holder,
				})
			end
		end
	end

	local stats = {} :: any
	stats.root = root
	function stats.set(_self: Stats, rows: { Gunsmith.Row }, graph: Gunsmith.Graph)
		drawGraph(graph)
		drawRows(rows)
	end
	return stats :: Stats
end

return GunsmithStats
