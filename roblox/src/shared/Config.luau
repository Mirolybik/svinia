-- Общие настройки для сервера и клиента.
local Config = {}

Config.GameTitle = "Единорог-свинья: Семь кругов Ада"
Config.LevelTitle = "КРУГ 1 · ПРЕДДВЕРИЕ"
Config.LevelSubtitle = "Пустошь забытых сладостей"

-- Полёт (аналог полёта из Godot-версии): Shift — полёт, Пробел — вверх, Ctrl — вниз.
Config.Flight = {
	MaxStamina = 4.0,
	DrainPerSecond = 1.0,
	RegenPerSecond = 0.85,
	RegenDelay = 0.6,
	FlyUpSpeed = 34.0,
	FlyDownSpeed = -30.0,
	FlyHoverSpeed = 4.0,
	LowStaminaThreshold = 0.25,
}

Config.World = {
	FallY = 8.0, -- ниже этой высоты — падение в туман и возврат на чекпоинт
	SpawnPosition = Vector3.new(0, 24.5, 44),
	DescentPosition = Vector3.new(1, 19.5, -107),
	TotalRegularCandies = 7,
	TotalCircleCandies = 7,
}

Config.Character = {
	WalkSpeed = 16.0,
	JumpPower = 50.0,
}

Config.Palette = {
	Biscuit = Color3.fromRGB(104, 72, 48),
	BiscuitLight = Color3.fromRGB(132, 94, 62),
	Ginger = Color3.fromRGB(78, 46, 28),
	GingerDark = Color3.fromRGB(52, 30, 20),
	Wafer = Color3.fromRGB(140, 104, 70),
	Caramel = Color3.fromRGB(176, 98, 42),
	CaramelDark = Color3.fromRGB(96, 50, 24),
	Icing = Color3.fromRGB(206, 192, 204),
	CandyPink = Color3.fromRGB(226, 96, 148),
	CandyMint = Color3.fromRGB(110, 206, 170),
	CandyLilac = Color3.fromRGB(166, 126, 214),
	CandyGold = Color3.fromRGB(255, 198, 92),
	Mist = Color3.fromRGB(72, 48, 86),
	Fog = Color3.fromRGB(64, 34, 54),
	NeonPink = Color3.fromRGB(255, 96, 170),
}

return Config
