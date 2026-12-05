--!nonstrict
-- 작은 마을 테스트 환경 (Phase 0). 공원/학교 앞 영업 구역, 상점가, 캠핑 공간 자리.
-- 모든 소품은 같은 둥근 비율과 팔레트를 따른다. 최종 아트는 Blender 모델로 교체.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Shapes = require(Shared.Visuals.Shapes)
local Palette = require(Shared.Config.Palette)
local World = require(Shared.Config.World)
local TownDetails = require(script.Parent.TownDetails)

local WorldBuilder = {}

local rng = Random.new(20261205)

local function pick(list)
	return list[rng:NextInteger(1, #list)]
end

---------------------------------------------------------------- 조명: 따뜻한 오후, 부드러운 그림자, 과한 후처리 금지
function WorldBuilder.setupLighting()
	Lighting.ClockTime = 14.6
	Lighting.GeographicLatitude = 36
	Lighting.Brightness = 2.3
	Lighting.Ambient = Color3.fromRGB(118, 104, 96)
	Lighting.OutdoorAmbient = Color3.fromRGB(156, 142, 130)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 238, 214)
	Lighting.ColorShift_Bottom = Color3.fromRGB(0, 0, 0)
	Lighting.EnvironmentDiffuseScale = 0.55
	Lighting.EnvironmentSpecularScale = 0.25
	Lighting.GlobalShadows = true
	pcall(function()
		Lighting.ShadowSoftness = 0.35
	end)

	for _, name in { "BasakAtmosphere", "BasakColor", "BasakBloom" } do
		local old = Lighting:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "BasakAtmosphere"
	atmosphere.Density = 0.27
	atmosphere.Offset = 0.15
	atmosphere.Color = Color3.fromRGB(245, 235, 221)
	atmosphere.Decay = Color3.fromRGB(230, 200, 160)
	atmosphere.Glare = 0.1
	atmosphere.Haze = 1.1
	atmosphere.Parent = Lighting

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "BasakColor"
	cc.Brightness = 0.02
	cc.Contrast = 0.03
	cc.Saturation = 0.06
	cc.TintColor = Color3.fromRGB(255, 250, 242)
	cc.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Name = "BasakBloom"
	bloom.Intensity = 0.25
	bloom.Size = 18
	bloom.Threshold = 1.7
	bloom.Parent = Lighting
end

---------------------------------------------------------------- 소품 빌더
local function tree(parent, pos: Vector3, scale: number)
	local m = Instance.new("Model")
	m.Name = "Tree"
	local trunkH = 3.2 * scale
	Shapes.cylinderY({ name = "Trunk", height = trunkH, diameter = 0.9 * scale, cf = CFrame.new(pos + Vector3.new(0, trunkH / 2, 0)), color = Palette.Trunk, parent = m })
	local top = pos + Vector3.new(0, trunkH, 0)
	local leaf = pick(Palette.Leaf)
	Shapes.ball({ name = "Canopy", size = Vector3.one * 4.6 * scale, cf = CFrame.new(top + Vector3.new(0, 1.6 * scale, 0)), color = leaf, parent = m })
	Shapes.ball({ name = "Canopy", size = Vector3.one * 3.2 * scale, cf = CFrame.new(top + Vector3.new(1.5 * scale, 0.7 * scale, 0.6 * scale)), color = leaf, parent = m })
	Shapes.ball({ name = "Canopy", size = Vector3.one * 2.9 * scale, cf = CFrame.new(top + Vector3.new(-1.3 * scale, 0.9 * scale, -0.8 * scale)), color = pick(Palette.Leaf), parent = m })
	m.Parent = parent
	return m
end

local function bush(parent, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = "Bush"
	local c = pick(Palette.Leaf)
	Shapes.ball({ size = Vector3.one * 2.2, cf = CFrame.new(pos + Vector3.new(0, 0.8, 0)), color = c, parent = m })
	Shapes.ball({ size = Vector3.one * 1.6, cf = CFrame.new(pos + Vector3.new(1.1, 0.55, 0.3)), color = c, parent = m })
	Shapes.ball({ size = Vector3.one * 1.4, cf = CFrame.new(pos + Vector3.new(-1.0, 0.5, -0.2)), color = c, parent = m })
	if rng:NextNumber() < 0.5 then
		for _ = 1, 3 do
			local o = Vector3.new(rng:NextNumber(-1, 1), 1.6, rng:NextNumber(-0.6, 0.6))
			Shapes.ball({ size = Vector3.one * 0.35, cf = CFrame.new(pos + o), color = pick(Palette.Flower), collide = false, parent = m })
		end
	end
	m.Parent = parent
end

local function bench(parent, cf: CFrame)
	local m = Instance.new("Model")
	m.Name = "Bench"
	Shapes.roundedSlab({ name = "Seat", size = Vector3.new(4.2, 0.3, 1.3), radius = 0.25, cf = cf * CFrame.new(0, 1.4, 0), color = Palette.Wood, parent = m })
	Shapes.roundedBoxX({ name = "Back", size = Vector3.new(4.2, 1.0, 0.25), radius = 0.12, cf = cf * CFrame.new(0, 2.3, 0.6), color = Palette.Wood, parent = m })
	for _, x in { -1.7, 1.7 } do
		Shapes.part({ name = "Leg", size = Vector3.new(0.25, 1.3, 1.1), cf = cf * CFrame.new(x, 0.65, 0), color = Palette.ToastBrown, parent = m })
	end
	m.Parent = parent
end

local function lamp(parent, pos: Vector3)
	local m = Instance.new("Model")
	m.Name = "Lamp"
	Shapes.cylinderY({ name = "Pole", height = 7, diameter = 0.35, cf = CFrame.new(pos + Vector3.new(0, 3.5, 0)), color = Palette.ToastBrown, parent = m })
	Shapes.cylinderY({ name = "Base", height = 0.4, diameter = 0.9, cf = CFrame.new(pos + Vector3.new(0, 0.2, 0)), color = Palette.ToastBrown, parent = m })
	local bulb = Shapes.ball({ name = "Bulb", size = Vector3.one * 1.1, cf = CFrame.new(pos + Vector3.new(0, 7.3, 0)), color = Palette.CreamLight, parent = m })
	Shapes.cylinderY({ name = "Cap", height = 0.25, diameter = 1.3, cf = CFrame.new(pos + Vector3.new(0, 7.85, 0)), color = Palette.ToastBrown, parent = m })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromHex("FFE2B0")
	light.Brightness = 0.6
	light.Range = 12
	light.Parent = bulb
	m.Parent = parent
end

-- 상점 건물: 정면(-Z)이 도로를 바라본다
local function building(parent, name: string, cf: CFrame, size: Vector3, wall: Color3, roof: Color3, signText: string)
	local m = Instance.new("Model")
	m.Name = name
	local hz = size.Z / 2
	Shapes.roundedBox({ name = "Body", size = size, radius = 1.0, cf = cf * CFrame.new(0, size.Y / 2, 0), color = wall, parent = m })
	Shapes.roundedBoxX({ name = "Roof", size = Vector3.new(size.X + 2, 1.6, size.Z + 2), radius = 0.8, cf = cf * CFrame.new(0, size.Y + 0.5, 0), color = roof, parent = m })
	Shapes.roundedSlab({ name = "Door", size = Vector3.new(3.2, 0.3, 5.2), radius = 1.2, cf = cf * CFrame.new(0, 2.5, -hz - 0.05) * CFrame.Angles(math.pi / 2, 0, 0), color = Palette.ToastBrown, parent = m })
	Shapes.ball({ name = "Knob", size = Vector3.one * 0.35, cf = cf * CFrame.new(1.0, 2.4, -hz - 0.3), color = Palette.ButterYellow, parent = m })
	for _, x in { -size.X / 2 + 3.4, size.X / 2 - 3.4 } do
		Shapes.roundedSlab({ name = "WindowFrame", size = Vector3.new(3.6, 0.25, 3.0), radius = 0.5, cf = cf * CFrame.new(x, size.Y * 0.5, -hz - 0.05) * CFrame.Angles(math.pi / 2, 0, 0), color = Palette.CreamLight, parent = m })
		Shapes.roundedSlab({ name = "Window", size = Vector3.new(3.0, 0.3, 2.4), radius = 0.4, cf = cf * CFrame.new(x, size.Y * 0.5, -hz - 0.05) * CFrame.Angles(math.pi / 2, 0, 0), color = Palette.Glass, reflect = 0.1, parent = m })
	end
	local stripes = 6
	local w = (size.X - 4) / stripes
	for i = 0, stripes - 1 do
		local x = -size.X / 2 + 2 + w * (i + 0.5)
		Shapes.part({ name = "Awning", size = Vector3.new(w, 0.15, 2.0), cf = cf * CFrame.new(x, size.Y * 0.5 + 2.3, -hz - 0.9) * CFrame.Angles(math.rad(-22), 0, 0), color = (i % 2 == 0) and roof or Palette.CreamLight, collide = false, parent = m })
	end
	local sign = Shapes.part({ name = "Sign", size = Vector3.new(math.min(size.X - 4, 12), 1.8, 0.3), cf = cf * CFrame.new(0, size.Y - 1.5, -hz - 0.2), color = Palette.CreamLight, parent = m })
	Shapes.label(sign, Enum.NormalId.Front, signText, Palette.ToastBrown, { ppu = 30, padding = 0.08 })
	m.Parent = parent
	return m
end

---------------------------------------------------------------- 지형
local function buildGround(parent)
	Shapes.part({ name = "Ground", size = Vector3.new(700, 2, 700), cf = CFrame.new(60, -1, 20), color = Palette.Grass, parent = parent })
	-- 도로
	Shapes.part({ name = "Road", size = Vector3.new(264, 0.1, 10), cf = CFrame.new(63, 0.05, 57), color = Palette.Road, parent = parent })
	for x = -59, 183, 9 do
		if math.abs(x + 63) > 8 and math.abs(x - 189) > 8 and math.abs(x + 48) > 4
			and math.abs(x - 60) > 4 and math.abs(x - 145) > 4 then
			Shapes.part({ name = "RoadLine", size = Vector3.new(4.5, 0.02, 0.35), cf = CFrame.new(x, 0.11, 57), color = Palette.MilkCream, collide = false, parent = parent })
		end
	end
	for _, z in { 49.5, 64.5 } do
		Shapes.part({ name = "Sidewalk", size = Vector3.new(264, 0.14, 4), cf = CFrame.new(63, 0.07, z), color = Palette.Path, parent = parent })
	end
	-- 손님 동선 (트럭 앞 산책로)
	Shapes.part({ name = "Promenade", size = Vector3.new(244, 0.08, 3.4), cf = CFrame.new(68, 0.04, 43), color = Palette.Path, parent = parent })
	-- 시작 광장
	Shapes.cylinderY({ name = "Plaza", height = 0.1, diameter = 18, cf = CFrame.new(World.SpawnCFrame.Position.X, 0.05, World.SpawnCFrame.Position.Z), color = Palette.Path, parent = parent })
	Shapes.cylinderY({ name = "PlazaRing", height = 0.12, diameter = 7, cf = CFrame.new(World.SpawnCFrame.Position.X, 0.06, World.SpawnCFrame.Position.Z), color = Palette.ButterYellow, parent = parent })
end

local function buildSpawn(parent)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Size = Vector3.new(6, 0.4, 6)
	spawn.CFrame = World.SpawnCFrame
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Color = Palette.ButterYellow
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Parent = parent
end

local function buildPark(parent)
	local park = Instance.new("Model")
	park.Name = "Park"
	park.Parent = parent
	-- 연못
	Shapes.cylinderY({ name = "PondEdge", height = 0.2, diameter = 22, cf = CFrame.new(-32, 0.1, 2), color = Palette.Path, parent = park })
	Shapes.cylinderY({ name = "Pond", height = 0.24, diameter = 19, cf = CFrame.new(-32, 0.1, 2), color = Palette.Water, reflect = 0.08, parent = park })
	-- 나무와 덤불: 트럭 뒤편과 양옆, 영업 공간은 비워 둔다
	for _ = 1, 26 do
		local x = rng:NextNumber(-70, 60)
		local z = rng:NextNumber(-45, 9)
		local nearPond = (Vector3.new(x, 0, z) - Vector3.new(-32, 0, -3)).Magnitude < 21
		if not nearPond then
			tree(park, Vector3.new(x, 0, z), rng:NextNumber(0.85, 1.3))
		end
	end
	for _ = 1, 18 do
		local x = rng:NextNumber(-65, 60)
		local z = rng:NextNumber(-35, 9)
		if (Vector3.new(x, 0, z) - Vector3.new(-32, 0, -3)).Magnitude > 21 then
			bush(park, Vector3.new(x, 0, z))
		end
	end
	bench(park, CFrame.new(-18, 0, 40) * CFrame.Angles(0, math.pi, 0))
	bench(park, CFrame.new(18, 0, 40) * CFrame.Angles(0, math.pi, 0))
	bench(park, CFrame.new(-32, 0, 16) * CFrame.Angles(0, math.pi, 0))
	-- 산책로 가로등
	for x = -45, 165, 30 do
		lamp(park, Vector3.new(x, 0, 46.5))
	end
	TownDetails.pondWalk(park)
end

local function buildTown(parent)
	local town = Instance.new("Model")
	town.Name = "Town"
	town.Parent = parent
	building(town, "Grocery", CFrame.new(-38, 0, 82), Vector3.new(22, 11, 14), Palette.MilkCream, Palette.SageGreen, "식재료 상점 · MARKET")
	building(town, "Bank", CFrame.new(-8, 0, 82), Vector3.new(20, 12, 14), Palette.CreamLight, Palette.ButterYellow, "바삭 금융 · BANK")
	building(town, "Garage", CFrame.new(24, 0, 84), Vector3.new(26, 10, 16), Palette.CreamShade, Palette.TomatoRed, "차량 정비 · GARAGE")
	-- 학교 (학교 앞 영업 구역 맞은편)
	local school = building(town, "School", CFrame.new(120, 0, 90), Vector3.new(44, 16, 18), Palette.CreamLight, Palette.TomatoRed, "새싹 학교 · SPROUT SCHOOL")
	Shapes.roundedBox({ name = "Tower", size = Vector3.new(6, 5, 5), radius = 0.8, cf = CFrame.new(120, 19.2, 86), color = Palette.CreamLight, parent = school })
	Shapes.roundedBoxX({ name = "TowerRoof", size = Vector3.new(7, 1.0, 6), radius = 0.45, cf = CFrame.new(120, 22.1, 86), color = Palette.TomatoRed, parent = school })
	Shapes.cylinderZ({ name = "Clock", length = 0.3, diameter = 3.2, cf = CFrame.new(120, 19.4, 83.35), color = Palette.CreamLight, parent = school })
	Shapes.cylinderZ({ name = "ClockRim", length = 0.3, diameter = 3.7, cf = CFrame.new(120, 19.4, 83.55), color = Palette.ToastBrown, parent = school })
	Shapes.part({ name = "ClockHand", size = Vector3.new(0.15, 1.1, 0.05), cf = CFrame.new(120, 19.85, 83.18), color = Palette.ToastBrown, parent = school })
	Shapes.part({ name = "ClockHand", size = Vector3.new(0.8, 0.15, 0.05), cf = CFrame.new(120.35, 19.4, 83.18), color = Palette.ToastBrown, parent = school })
	-- 학교 운동장 울타리
	for x = 96, 144, 3 do
		Shapes.part({ name = "Fence", size = Vector3.new(0.3, 2.0, 0.3), cf = CFrame.new(x, 1.0, 72), color = Palette.CreamLight, parent = town })
	end
	Shapes.part({ name = "FenceRail", size = Vector3.new(48, 0.25, 0.2), cf = CFrame.new(120, 1.6, 72), color = Palette.CreamLight, parent = town })
	for _, x in { 92, 148, 70, -60, 50 } do
		tree(town, Vector3.new(x, 0, 78 + rng:NextNumber(-3, 3)), rng:NextNumber(0.9, 1.2))
	end
	for x = -45, 165, 30 do
		lamp(town, Vector3.new(x + 15, 0, 67.5))
	end
end

-- 캠핑 공간 자리 (상세 기능은 Phase 3)
local function buildCamp(parent)
	local camp = Instance.new("Model")
	camp.Name = "Campsite"
	camp.Parent = parent
	local origin = CFrame.new(-154, 0, -19)
	Shapes.cylinderY({ name = "Ground", height = 0.1, diameter = 26, cf = origin * CFrame.new(0, 0.05, 0), color = Palette.Path, parent = camp })
	-- 텐트
	for i, color in { Palette.ButterYellow, Palette.TomatoRed } do
		local tcf = origin * CFrame.new(-6 + (i - 1) * 9, 0, -5) * CFrame.Angles(0, math.rad(15 * i), 0)
		Shapes.part({ name = "TentL", shape = "Wedge", size = Vector3.new(4, 3.4, 2.4), cf = tcf * CFrame.new(0, 1.7, -1.2) * CFrame.Angles(0, math.pi, 0), color = color, parent = camp })
		Shapes.part({ name = "TentR", shape = "Wedge", size = Vector3.new(4, 3.4, 2.4), cf = tcf * CFrame.new(0, 1.7, 1.2), color = color, parent = camp })
	end
	-- 모닥불
	Shapes.cylinderY({ name = "FireRing", height = 0.4, diameter = 2.6, cf = origin * CFrame.new(0, 0.2, 3), color = Palette.Steel, parent = camp })
	for i = 0, 2 do
		Shapes.cylinderX({ name = "Log", length = 2.0, diameter = 0.4, cf = origin * CFrame.new(0, 0.5, 3) * CFrame.Angles(0, i * math.pi / 3, 0), color = Palette.Trunk, parent = camp })
	end
	for _, a in { 0, 2.1, 4.2 } do
		Shapes.cylinderX({ name = "Stump", length = 1.0, diameter = 1.2, cf = origin * CFrame.new(math.cos(a) * 4, 0.5, 3 + math.sin(a) * 4) * Shapes.Y_AXIS, color = Palette.WoodDark, parent = camp })
	end
	for _ = 1, 8 do
		local a = rng:NextNumber(0, math.pi * 2)
		tree(camp, (origin * CFrame.new(math.cos(a) * 18, 0, math.sin(a) * 18)).Position, rng:NextNumber(1.0, 1.4))
	end
	TownDetails.restArea(camp, origin)
end

function WorldBuilder.build()
	local existing = workspace:FindFirstChild("BasakWorld")
	if existing then
		existing:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "BasakWorld"
	root.Parent = workspace

	-- Studio 기본 Baseplate가 있으면 숨긴다
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		baseplate.Transparency = 1
		baseplate.CanCollide = false
		baseplate.CanQuery = false
	end

	WorldBuilder.setupLighting()
	buildGround(root)
	TownDetails.roadAndBays(root)
	buildSpawn(root)
	buildPark(root)
	buildTown(root)
	TownDetails.storefronts(root)
	buildCamp(root)
	return root
end

return WorldBuilder
