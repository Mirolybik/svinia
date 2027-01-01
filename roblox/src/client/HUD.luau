-- Интерфейс: счётчик конфет, круговые конфеты, шкала полёта, подсказки, тосты, экран финиша.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local FONT = Enum.Font.SourceSansBold

local HUD = {}

local gui = nil
local completeFrame = nil
local toastLabel = nil
local toastTween = nil
local labels = {}

local function newLabel(parent, text, sizePx, color, pos, size, anchor, rightAlign)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = text
	l.Font = FONT
	l.TextSize = sizePx
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.35
	l.TextStrokeColor3 = Color3.fromRGB(28, 14, 34)
	l.AnchorPoint = anchor or Vector2.new(0, 0)
	l.Position = pos
	l.Size = size
	if rightAlign then
		l.TextXAlignment = Enum.TextXAlignment.Right
	end
	l.Parent = parent
	return l
end

function HUD.init(state)
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	gui = Instance.new("ScreenGui")
	gui.Name = "PigHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 10
	gui.Parent = playerGui

	-- ===== Счётчик конфет (слева сверху) =====
	local candyBox = Instance.new("Frame")
	candyBox.BackgroundTransparency = 1
	candyBox.Position = UDim2.new(0, 24, 0, 16)
	candyBox.Size = UDim2.new(0, 300, 0, 110)
	candyBox.Parent = gui
	newLabel(candyBox, "КОНФЕТКИ", 18, Color3.fromRGB(255, 216, 242), UDim2.new(0, 0, 0, 0), UDim2.new(0, 280, 0, 22), nil, false)
	labels.candyValue = newLabel(candyBox, "0 / " .. Config.World.TotalRegularCandies, 40, Color3.fromRGB(252, 246, 250), UDim2.new(0, 0, 0, 20), UDim2.new(0, 280, 0, 48), nil, false)
	labels.circleRow = newLabel(candyBox, "", 24, Color3.fromRGB(255, 255, 255), UDim2.new(0, 0, 0, 70), UDim2.new(0, 280, 0, 30), nil, false)
	labels.circleRow.RichText = true
	labels.circleRow.TextStrokeTransparency = 1

	-- ===== Название круга (по центру сверху) =====
	newLabel(gui, Config.LevelTitle, 24, Color3.fromRGB(255, 220, 236), UDim2.new(0.5, 0, 0, 14), UDim2.new(0, 640, 0, 30), Vector2.new(0.5, 0), false)
	newLabel(gui, Config.LevelSubtitle, 17, Color3.fromRGB(208, 186, 224), UDim2.new(0.5, 0, 0, 44), UDim2.new(0, 640, 0, 24), Vector2.new(0.5, 0), false)

	-- ===== Шкала полёта (справа сверху) =====
	local flyBox = Instance.new("Frame")
	flyBox.BackgroundTransparency = 1
	flyBox.AnchorPoint = Vector2.new(1, 0)
	flyBox.Position = UDim2.new(1, -24, 0, 14)
	flyBox.Size = UDim2.new(0, 320, 0, 110)
	flyBox.Parent = gui
	newLabel(flyBox, "ПОЛЁТ · SHIFT", 18, Color3.fromRGB(255, 216, 242), UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0, 22), nil, true)

	local barBg = Instance.new("Frame")
	barBg.Name = "StaminaBar"
	barBg.BackgroundColor3 = Color3.fromRGB(32, 18, 46)
	barBg.BackgroundTransparency = 0.2
	barBg.BorderSizePixel = 0
	barBg.Position = UDim2.new(0, 0, 0, 26)
	barBg.Size = UDim2.new(1, 0, 0, 24)
	barBg.ClipsDescendants = true
	barBg.Parent = flyBox
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = barBg

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = Color3.fromRGB(255, 110, 176)
	fill.BorderSizePixel = 0
	fill.Size = UDim2.new(1, 0, 1, 0)
	fill.Parent = barBg
	labels.fill = fill

	labels.status = newLabel(flyBox, "Готово", 16, Color3.fromRGB(255, 236, 246), UDim2.new(0, 0, 0, 54), UDim2.new(1, 0, 0, 22), nil, true)
	labels.wind = newLabel(flyBox, "ВЕТЕР!", 18, Color3.fromRGB(255, 196, 120), UDim2.new(0, 0, 0, 78), UDim2.new(1, 0, 0, 24), nil, true)
	labels.wind.Visible = false

	-- ===== Подсказка по управлению (внизу) =====
	newLabel(
		gui,
		"WASD — движение  ·  Пробел — прыжок / вверх в полёте  ·  Shift — полёт  ·  Ctrl — вниз в полёте  ·  R — заново",
		17,
		Color3.fromRGB(232, 220, 242),
		UDim2.new(0.5, 0, 1, -12),
		UDim2.new(0, 1120, 0, 24),
		Vector2.new(0.5, 1),
		false
	)

	-- ===== Тост =====
	toastLabel = newLabel(gui, "", 30, Color3.fromRGB(255, 232, 240), UDim2.new(0.5, 0, 0, 88), UDim2.new(0, 960, 0, 44), Vector2.new(0.5, 0), false)
	toastLabel.TextTransparency = 1

	-- ===== Экран «Круг 1 пройден» =====
	completeFrame = Instance.new("Frame")
	completeFrame.Name = "CompleteOverlay"
	completeFrame.BackgroundColor3 = Color3.fromRGB(12, 5, 20)
	completeFrame.BackgroundTransparency = 0.35
	completeFrame.BorderSizePixel = 0
	completeFrame.Size = UDim2.fromScale(1, 1)
	completeFrame.Visible = false
	completeFrame.Parent = gui

	newLabel(completeFrame, "КРУГ 1 ПРОЙДЕН", 68, Color3.fromRGB(255, 214, 110), UDim2.new(0.5, 0, 0.34, 0), UDim2.new(0, 900, 0, 84), Vector2.new(0.5, 0.5), false)
	newLabel(completeFrame, Config.LevelSubtitle, 26, Color3.fromRGB(226, 204, 240), UDim2.new(0.5, 0, 0.34, 66), UDim2.new(0, 900, 0, 36), Vector2.new(0.5, 0.5), false)
	labels.completeStats = newLabel(completeFrame, "", 30, Color3.fromRGB(255, 240, 248), UDim2.new(0.5, 0, 0.34, 126), UDim2.new(0, 900, 0, 44), Vector2.new(0.5, 0.5), false)
	newLabel(completeFrame, "Впереди — Круг 2: «Вихрь карамельных бурь».  R — пройти круг заново", 20, Color3.fromRGB(200, 182, 216), UDim2.new(0.5, 0, 0.34, 182), UDim2.new(0, 900, 0, 30), Vector2.new(0.5, 0.5), false)

	-- ===== Обновление данных из атрибутов игрока =====
	local function refreshCandies()
		local c = player:GetAttribute("Candies") or 0
		labels.candyValue.Text = string.format("%d / %d", c, Config.World.TotalRegularCandies)
	end

	local function refreshCircle()
		local cc = player:GetAttribute("CircleCandies") or 0
		local parts = {}
		for i = 1, Config.World.TotalCircleCandies do
			if i <= cc then
				table.insert(parts, '<font color="#ffd166">✦</font>')
			else
				table.insert(parts, '<font color="#5a4668">✦</font>')
			end
		end
		labels.circleRow.Text = table.concat(parts, " ")
	end

	refreshCandies()
	refreshCircle()
	player:GetAttributeChangedSignal("Candies"):Connect(refreshCandies)
	player:GetAttributeChangedSignal("CircleCandies"):Connect(refreshCircle)

	-- ===== Шкала полёта каждый кадр =====
	RunService.RenderStepped:Connect(function()
		local ratio = math.clamp(state.stamina / state.maxStamina, 0, 1)
		labels.fill.Size = UDim2.new(ratio, 0, 1, 0)
		if ratio < Config.Flight.LowStaminaThreshold then
			labels.fill.BackgroundColor3 = Color3.fromRGB(255, 96, 96)
		elseif state.flying then
			labels.fill.BackgroundColor3 = Color3.fromRGB(255, 128, 208)
		else
			labels.fill.BackgroundColor3 = Color3.fromRGB(255, 110, 176)
		end

		local caption
		if state.flying then
			caption = "Летим!"
		elseif ratio < Config.Flight.LowStaminaThreshold then
			caption = "Полёт почти иссяк — приземлись"
		elseif ratio < 0.999 then
			caption = "Восстанавливается..."
		else
			caption = "Готово"
		end
		labels.status.Text = caption
		labels.wind.Visible = state.inWind == true
	end)
end

function HUD.toast(text, duration)
	if not gui or not toastLabel then return end
	duration = duration or 1.8
	toastLabel.Text = tostring(text)
	toastLabel.TextTransparency = 0
	if toastTween then
		toastTween:Cancel()
	end
	toastTween = TweenService:Create(
		toastLabel,
		TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, duration),
		{ TextTransparency = 1 }
	)
	toastTween:Play()
end

function HUD.showComplete(candies, totalCandies, circleCandies, totalCircleCandies)
	if not completeFrame then return end
	labels.completeStats.Text = string.format("Конфеты: %d / %d   ·   Круговых конфет: %d / %d", candies, totalCandies, circleCandies, totalCircleCandies)
	completeFrame.Visible = true
end

function HUD.hideComplete()
	if completeFrame then
		completeFrame.Visible = false
	end
end

return HUD
