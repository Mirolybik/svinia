-- Хелперы для процедурной сборки мира из примитивов Roblox.
local WorldBuilder = {}

local SMOOTH = Enum.SurfaceType.Smooth

-- Платформа: topY — высота верхней (проходимой) поверхности.
function WorldBuilder.plat(parent, topY, cx, cz, sx, sz, color, material, props)
	local thick = 2
	if props and props.thickness then
		thick = props.thickness
	end
	local p = Instance.new("Part")
	p.Name = (props and props.name) or "Platform"
	p.Size = Vector3.new(sx, thick, sz)
	p.Position = Vector3.new(cx, topY - thick * 0.5, cz)
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = SMOOTH
	p.BottomSurface = SMOOTH
	p.Anchored = true
	if props then
		for k, v in pairs(props) do
			if k ~= "thickness" and k ~= "name" then
				p[k] = v
			end
		end
	end
	p.Parent = parent
	return p
end

-- Вертикальный цилиндр (в Roblox цилиндр лежит вдоль оси X, поэтому поворачиваем на 90°).
function WorldBuilder.cyl(parent, pos, height, diameter, color, material, rot, props)
	local p = Instance.new("Part")
	p.Name = "Cylinder"
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(height, diameter, diameter)
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = SMOOTH
	p.BottomSurface = SMOOTH
	p.Anchored = true
	p.CFrame = CFrame.new(pos) * (rot or CFrame.Angles(0, 0, math.rad(90)))
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end

function WorldBuilder.ball(parent, pos, diameter, color, material, props)
	local p = Instance.new("Part")
	p.Name = "Ball"
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(diameter, diameter, diameter)
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end

function WorldBuilder.box(parent, pos, size, color, material, rot, props)
	local p = Instance.new("Part")
	p.Name = "Box"
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = SMOOTH
	p.BottomSurface = SMOOTH
	p.Anchored = true
	p.CFrame = CFrame.new(pos) * (rot or CFrame.new())
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end

-- Табличка с текстом (SurfaceGui на лицевой стороне, yaw = 0 смотрит в -Z, yaw = math.pi — в +Z).
function WorldBuilder.sign(parent, pos, size, text, bgColor, textColor, yaw)
	local board = Instance.new("Part")
	board.Name = "Sign"
	board.Anchored = true
	board.Size = size
	board.Color = bgColor
	board.Material = Enum.Material.SmoothPlastic
	board.TopSurface = SMOOTH
	board.BottomSurface = SMOOTH
	board.CFrame = CFrame.new(pos) * CFrame.Angles(0, yaw or 0, 0)
	board.Parent = parent

	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.Parent = board

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.SourceSansBold
	label.TextColor3 = textColor
	label.TextWrapped = true
	label.Parent = gui
	return board
end

-- Декоративная деталь: не мешает движению и не ловит касания.
function WorldBuilder.decor(part)
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	return part
end

-- Мёртвое дерево из ствола и трёх кривых ветвей.
function WorldBuilder.deadTree(parent, x, baseY, z, height, color, seed)
	height = height or 11
	color = color or Color3.fromRGB(42, 30, 32)
	local rng = Random.new(seed or 1)
	local trunk = WorldBuilder.cyl(parent, Vector3.new(x, baseY + height * 0.5, z), height, 1.15, color, Enum.Material.Wood)
	WorldBuilder.decor(trunk)
	for i = 1, 3 do
		local side = (i % 2 == 0) and 1 or -1
		local cz = math.rad(side == 1 and 52 or 128)
		local dir = Vector3.new(math.cos(cz), math.sin(cz), 0)
		local bl = height * (0.42 - i * 0.05)
		local by = baseY + height * (0.56 + i * 0.11)
		local branch = WorldBuilder.cyl(parent, Vector3.new(x, by, z) + dir * (bl * 0.5), bl, 0.5, color, Enum.Material.Wood, CFrame.Angles(0, (rng:NextNumber() - 0.5) * 1.2, cz))
		WorldBuilder.decor(branch)
	end
	return trunk
end

return WorldBuilder
