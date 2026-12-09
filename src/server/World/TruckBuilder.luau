--!nonstrict
-- 소형 중고 푸드트럭 + 내부 주방 (Phase 0 원본 디자인, 코드 생성 그레이박스)
-- 로컬 좌표계: +X = 운전석, +Z = 영업창(손님 쪽), y = 0 지면
-- 주요 치수: 바닥 상판 y=1.4, 조리대·영업창 하단 y=4.2, 철판 상판 y=4.57

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Shapes = require(Shared.Visuals.Shapes)
local Skin = require(Shared.Visuals.AssetSkin)
local ItemVisuals = require(Shared.Visuals.ItemVisuals)
local Palette = require(Shared.Config.Palette)
local Cooking = require(Shared.Config.Cooking)
local Equipment = require(Shared.Config.Equipment)
local Menu = require(Shared.Recipes.Menu)
local Localize = require(Shared.Localization.Localize)

local TruckBuilder = {}

local FLOOR_TOP = 1.4
local COUNTER_TOP = 4.2
local GRIDDLE_TOP = 4.57
local ORDER_STEP_TOP = 1.1 -- 손님 발판 윗면 (OrderStep)
local WINDOW_WIDTH = 12.6
local WINDOW_TOP = 9.0
local WINDOW_HEIGHT = WINDOW_TOP - COUNTER_TOP
local SHUTTER_Z = 4.6
local WALL_WIDTH = 17.6
local WALL_BOTTOM = 1.2
local WALL_TOP = 9.35
local WALL_HEIGHT = WALL_TOP - WALL_BOTTOM
local WALL_CENTER = (WALL_TOP + WALL_BOTTOM) / 2
local ROOF_LIFT = WALL_TOP - 8.6
local AWNING_WIDTH = WINDOW_WIDTH + 0.3
local AWNING_BOTTOM = 9.05
local AWNING_DEPTH = 2.6
local AWNING_Z = 5.6

function TruckBuilder.build(id: string, origin: CFrame, parent: Instance, storefront: boolean?)
	local model = Instance.new("Model")
	model.Name = (storefront and "Shop_" or "FoodTruck_") .. id
	model:SetAttribute("TruckId", id)

	local function L(x, y, z)
		return origin * CFrame.new(x, y, z)
	end

	local function folder(name, p)
		local f = Instance.new("Model")
		f.Name = name
		f.Parent = p or model
		return f
	end

	local body = folder("Body")
	local interior = folder("Interior")
	local stationsFolder = folder("Stations")
	local items = Instance.new("Folder")
	items.Name = "Items"
	items.Parent = model

	local function P(t)
		t.parent = t.parent or body
		return Shapes.part(t)
	end

	local function fit(parent, asset, cf, x, y, z, names, options)
		return Skin.attach(parent, asset, cf, Vector3.new(x, y, z), Skin.named(parent, names), options)
	end

	local door
	if storefront then
		door = P({ name = "StaffDoor", size = Vector3.new(0.25, 6, 2.9), cf = L(-10.75, 4.4, 0), color = Palette.SageGreen })
	else
		---------------------------------------------------------------- 차대와 바퀴
		Shapes.roundedBoxX({ name = "Chassis", size = Vector3.new(22.6, 0.5, 8.4), radius = 0.2, cf = L(2, 1.0, 0), color = Palette.BrownDeep, parent = body })
		for _, x in { -5.4, 10.6 } do
			for _, z in { -4.05, 4.05 } do
				Shapes.cylinderZ({ name = "Tire", length = 0.95, diameter = 1.95, cf = L(x, 0.975, z), color = Palette.Tire, parent = body })
				Shapes.cylinderZ({ name = "Hub", length = 1.0, diameter = 1.0, cf = L(x, 0.975, z), color = Palette.CreamLight, parent = body })
				-- 바퀴 덮개 (둥근 펜더)
				Shapes.cylinderZ({ name = "Fender", length = 0.5, diameter = 2.5, cf = L(x, 1.35, z + (z > 0 and 0.1 or -0.1)), color = Palette.ToastBrown, parent = body })
			end
		end

		---------------------------------------------------------------- 적재함(주방) 외벽
		local wallColor = Palette.MilkCream
		local pillarWidth = (WALL_WIDTH - WINDOW_WIDTH) / 2
		local pillarX = (WINDOW_WIDTH + pillarWidth) / 2
		local windowCenter = (COUNTER_TOP + WINDOW_TOP) / 2
		-- 뒷벽 (z-)
		P({ name = "WallBack", size = Vector3.new(WALL_WIDTH, WALL_HEIGHT, 0.4), cf = L(0, WALL_CENTER, -4.3), color = wallColor })
		-- 앞벽 (z+, 영업창)
		P({ name = "WallFrontLow", size = Vector3.new(WALL_WIDTH, COUNTER_TOP - WALL_BOTTOM, 0.4),
			cf = L(0, (COUNTER_TOP + WALL_BOTTOM) / 2, 4.3), color = wallColor })
		P({ name = "WallFrontTop", size = Vector3.new(WALL_WIDTH, WALL_TOP - WINDOW_TOP, 0.4),
			cf = L(0, (WALL_TOP + WINDOW_TOP) / 2, 4.3), color = wallColor })
		P({ name = "PillarL", size = Vector3.new(pillarWidth, WINDOW_HEIGHT, 0.4), cf = L(-pillarX, windowCenter, 4.3), color = wallColor })
		P({ name = "PillarR", size = Vector3.new(pillarWidth, WINDOW_HEIGHT, 0.4), cf = L(pillarX, windowCenter, 4.3), color = wallColor })
		-- 옆벽
		P({ name = "WallEndRear", size = Vector3.new(0.4, WALL_HEIGHT, 8.2), cf = L(-8.8, WALL_CENTER, 0), color = wallColor })
		P({ name = "WallEndFront", size = Vector3.new(0.4, WALL_HEIGHT, 8.2), cf = L(8.8, WALL_CENTER, 0), color = wallColor })
		-- 둥근 세로 모서리
		for _, x in { -8.8, 8.8 } do
			for _, z in { -4.3, 4.3 } do
				Shapes.cylinderY({ name = "Corner", height = WALL_HEIGHT, diameter = 0.9, cf = L(x, WALL_CENTER, z), color = wallColor, parent = body })
			end
		end
		-- 버터색 하단 띠 (밖에서 보이는 브랜드 컬러)
		P({ name = "BandBack", size = Vector3.new(17.6, 2.2, 0.06), cf = L(0, 2.3, -4.53), color = Palette.ButterYellow, collide = false })
		P({ name = "BandFront", size = Vector3.new(17.6, 2.2, 0.06), cf = L(0, 2.3, 4.53), color = Palette.ButterYellow, collide = false })
		P({ name = "BandRear", size = Vector3.new(0.06, 2.2, 8.2), cf = L(-9.03, 2.3, 0), color = Palette.ButterYellow, collide = false })
		P({ name = "TrimFront", size = Vector3.new(17.6, 0.16, 0.08), cf = L(0, 3.45, 4.54), color = Palette.ToastBrown, collide = false })
		P({ name = "TrimBack", size = Vector3.new(17.6, 0.16, 0.08), cf = L(0, 3.45, -4.54), color = Palette.ToastBrown, collide = false })
		-- 지붕
		Shapes.roundedBoxX({ name = "Roof", size = Vector3.new(18.6, 0.8, 9.6), radius = 0.4,
			cf = L(0, 8.95 + ROOF_LIFT, 0), color = Palette.ButterYellow, parent = body })
		-- 바닥
		P({ name = "Floor", size = Vector3.new(17.2, 0.2, 8.2), cf = L(0, FLOOR_TOP - 0.1, 0), color = Palette.Wood, parent = interior })

		---------------------------------------------------------------- 운전석 (장난감 같은 둥근 캡)
		Shapes.roundedBox({ name = "CabLower", size = Vector3.new(4.4, 3.4, 8.4), radius = 0.7, cf = L(11.1, 2.9, 0), color = Palette.ButterYellow, parent = body })
		Shapes.roundedBox({ name = "CabUpper", size = Vector3.new(3.2, 2.8, 8.0), radius = 0.7, cf = L(10.4, 5.6, 0), color = Palette.MilkCream, parent = body })
		P({ name = "Windshield", size = Vector3.new(0.1, 1.7, 6.4), cf = L(12.02, 5.75, 0), color = Palette.Glass, reflect = 0.15, alpha = 0.1 })
		for _, z in { -4.02, 4.02 } do
			P({ name = "SideWindow", size = Vector3.new(2.0, 1.4, 0.06), cf = L(10.4, 5.9, z), color = Palette.Glass, reflect = 0.15 })
		end
		for _, z in { -2.9, 2.9 } do
			Shapes.ball({ name = "Headlight", size = Vector3.new(0.8, 0.8, 0.8), cf = L(13.2, 3.4, z), color = Palette.CreamLight, parent = body })
			Shapes.cylinderX({ name = "HeadlightRim", length = 0.2, diameter = 0.95, cf = L(13.1, 3.4, z), color = Palette.ToastBrown, parent = body })
		end
		Shapes.roundedBoxX({ name = "Bumper", size = Vector3.new(0.6, 0.6, 8.6), radius = 0.25, cf = L(13.35, 1.55, 0), color = Palette.ToastBrown, parent = body })
		Shapes.roundedBoxX({ name = "BumperRear", size = Vector3.new(0.6, 0.6, 8.6), radius = 0.25, cf = L(-9.3, 1.3, 0), color = Palette.ToastBrown, parent = body })
		-- 그릴 (미소처럼 보이는 가로줄)
		for i = 0, 2 do
			P({ name = "Grille", size = Vector3.new(0.08, 0.12, 2.4 - i * 0.5), cf = L(13.32, 2.6 - i * 0.25, 0), color = Palette.ToastBrown, collide = false })
		end

		---------------------------------------------------------------- 뒷문 + 발판
		door = P({ name = "RearDoor", size = Vector3.new(0.15, 4.8, 2.6), cf = L(-9.05, 3.8, 0), color = Palette.ToastBrown })
		P({ name = "RearDoorWindow", size = Vector3.new(0.06, 1.2, 1.6), cf = L(-9.15, 4.9, 0), color = Palette.Glass, collide = false })
		Shapes.ball({ name = "Knob", size = Vector3.new(0.3, 0.3, 0.3), cf = L(-9.2, 3.6, 0.9), color = Palette.ButterYellow, parent = body })
		Shapes.roundedSlab({ name = "Step", size = Vector3.new(1.4, 0.4, 2.8), radius = 0.2, cf = L(-10.0, 0.6, 0), color = Palette.Wood, parent = body })

	end

	local enterPrompt = Instance.new("ProximityPrompt")
	enterPrompt.Name = "EnterPrompt"
	enterPrompt.ActionText = Localize.get("ko", "ui.enterKitchen")
	enterPrompt.ObjectText = "BASAK TOAST"
	enterPrompt.KeyboardKeyCode = Enum.KeyCode.E
	enterPrompt.HoldDuration = 0
	enterPrompt.MaxActivationDistance = 10
	enterPrompt.RequiresLineOfSight = false
	enterPrompt.Parent = door

	local sign
	if storefront then
		sign = P({ name = "RoofSign", size = Vector3.new(10, 1.8, 0.25), cf = L(0, 11.2, 4.6), color = Palette.CreamLight, collide = false })
		Shapes.label(sign, Enum.NormalId.Back, "BASAK TOAST", Palette.ToastBrown, { ppu = 40 })
	else
		---------------------------------------------------------------- 차양 (버터/크림 줄무늬) + 지붕 간판
		local stripeW = AWNING_WIDTH / 8
		local slope = math.rad(14)
		local awningY = AWNING_BOTTOM + 0.22 + AWNING_DEPTH / 2 * math.sin(slope)
		local edgeZ = AWNING_Z + AWNING_DEPTH / 2 * math.cos(slope)
		for i = 0, 7 do
			local x = -AWNING_WIDTH / 2 + stripeW * (i + 0.5)
			local color = (i % 2 == 0) and Palette.ButterYellow or Palette.CreamLight
			P({ name = "Awning", size = Vector3.new(stripeW, 0.12, AWNING_DEPTH),
				cf = L(x, awningY, AWNING_Z) * CFrame.Angles(slope, 0, 0), color = color, collide = false, query = false })
			Shapes.ball({ name = "Scallop", size = Vector3.new(stripeW * 0.95, 0.32, 0.30),
				cf = L(x, AWNING_BOTTOM + 0.16, edgeZ), color = color, collide = false, query = false, parent = body })
		end
		local armX = AWNING_WIDTH / 2 - 0.08
		for _, x in { -armX, armX } do
			P({ name = "AwningArm", size = Vector3.new(0.12, 0.12, AWNING_DEPTH),
				cf = L(x, awningY - 0.13, AWNING_Z) * CFrame.Angles(slope, 0, 0),
				color = Palette.ToastBrown, collide = false, query = false })
		end

		sign = P({ name = "RoofSign", size = Vector3.new(8.4, 1.9, 0.4), cf = L(0.6, 10.55 + ROOF_LIFT, 0.6), color = Palette.CreamLight })
		Shapes.label(sign, Enum.NormalId.Back, "BASAK TOAST", Palette.ToastBrown, { ppu = 40, padding = 0.06 })
		Shapes.label(sign, Enum.NormalId.Front, "BASAK TOAST", Palette.ToastBrown, { ppu = 40, padding = 0.06, name = "LabelBack" })
		P({ name = "SignFrame", size = Vector3.new(8.7, 2.2, 0.3), cf = L(0.6, 10.55 + ROOF_LIFT, 0.6), color = Palette.ToastBrown })
		-- 간판 왼쪽 토스트 아이콘
		local iconCFrame = L(-4.6, 10.6 + ROOF_LIFT, 0.6) * CFrame.Angles(math.pi / 2, 0, 0)
		local icon = Shapes.roundedSlab({ name = "ToastIcon", size = Vector3.new(2.0, 0.5, 1.9), radius = 0.5,
			cf = iconCFrame, color = Cooking.Colors.Bread.perfect, parent = body })
		icon:SetAttribute("Decor", true)
		Shapes.roundedSlab({ name = "ToastIconEgg", size = Vector3.new(1.3, 0.56, 1.2), radius = 0.3,
			cf = iconCFrame, color = Palette.ButterYellow, parent = body })
		for _, x in { -2.6, 3.8 } do
			Shapes.cylinderY({ name = "SignPost", height = 1.4, diameter = 0.25,
				cf = L(x, 9.6 + ROOF_LIFT, 0.6), color = Palette.ToastBrown, parent = body })
		end

		-- 바깥 선반 + 메뉴판
		Shapes.roundedSlab({ name = "Ledge", size = Vector3.new(11.4, 0.2, 1.0), radius = 0.2, cf = L(0, COUNTER_TOP, 4.95), color = Palette.Wood, parent = body })
		local menuBoard = P({ name = "MenuBoard", size = Vector3.new(2.6, 2.6, 0.1), cf = L(7.15, 5.85, 4.56), color = Palette.CreamLight, collide = false })
		local lines = {}
		for _, menuId in Menu.DisplayOrder do
			local item = Menu.Items[menuId]
			if item.enabled then
				table.insert(lines, Localize.get("ko", item.nameKey) .. "  " .. Localize.money(item.price))
			end
		end
		Shapes.label(menuBoard, Enum.NormalId.Back, "메뉴\n" .. table.concat(lines, "\n"), Palette.ToastBrown, { ppu = 50, padding = 0.08, font = Enum.Font.GothamBold })

	end

	if not storefront then
		fit(body, "truck_cab", L(11.1, 1.2, 0) * CFrame.Angles(0, math.pi, 0), 4.85, 5.7, 8.45,
			{ "CabLower", "CabUpper", "Windshield", "SideWindow", "Headlight", "HeadlightRim", "Bumper", "Grille" })
		fit(body, "truck_wheels", L(2.6, 0, 0), 17.95, 2, 9,
			{ "Tire", "Hub", "Fender" })
		fit(body, "truck_roof", L(0, 8.55 + ROOF_LIFT, 0), 18.6, 0.85, 9.6, { "Roof" })
		fit(body, "truck_wall", L(0, WALL_BOTTOM, -4.3), WALL_WIDTH, WALL_HEIGHT, 0.41,
			{ "WallBack", "BandBack", "TrimBack" }, { cosmeticSlot = "Truck" })
		fit(body, "truck_awning", L(0, AWNING_BOTTOM, AWNING_Z), AWNING_WIDTH, 0.78, AWNING_DEPTH,
			{ "Awning", "Scallop", "AwningArm" })
		fit(body, "truck_sign", L(0.15, 9.25 + ROOF_LIFT, 0.59), 11.1, 2.42, 0.52,
			{ "SignFrame", "ToastIcon", "ToastIconEgg", "SignPost" })
	end

	---------------------------------------------------------------- 롤업 셔터 (영업창 개폐, GDD 6.1)
	local shutterTop = storefront and 7.4 or WINDOW_TOP
	local function shutterPose(height)
		return { size = Vector3.new(WINDOW_WIDTH, height, 0.12), cf = L(0, shutterTop - height / 2, SHUTTER_Z) }
	end
	local shutterClosed = shutterPose(shutterTop - COUNTER_TOP)
	local shutterOpen = shutterPose(0.22)
	local shutter = P({ name = "Shutter", collide = not storefront, size = shutterClosed.size,
		cf = shutterClosed.cf, color = Palette.ButterYellow })
	shutter:SetAttribute("Interact", "Window")
	shutter:SetAttribute("TruckId", id)
	local shutterGui = Shapes.label(shutter, Enum.NormalId.Back, "준비 중", Palette.ToastBrown, { ppu = 30, padding = 0.25, name = "ClosedLabel" })
	local shutterHandle
	if not storefront then
		P({ name = "ShutterHousing", size = Vector3.new(WINDOW_WIDTH + 0.26, 0.3, 0.32),
			cf = L(0, WINDOW_TOP + 0.15, SHUTTER_Z), color = Palette.ButterYellow, collide = false, query = false })
		-- 열린 창을 통과하는 손님 클릭을 막지 않도록 기둥 안쪽에 개폐 손잡이를 둔다.
		local handleX = WINDOW_WIDTH / 2 + 0.34
		local handleY = (COUNTER_TOP + WINDOW_TOP) / 2
		Shapes.cylinderZ({ name = "ShutterHandleBase", length = 0.12, diameter = 0.62, cf = L(handleX, handleY, 4.05),
			color = Palette.ToastBrown, collide = false, query = false, parent = body })
		shutterHandle = Shapes.cylinderZ({ name = "ShutterHandle", length = 0.16, diameter = 0.46,
			cf = L(handleX, handleY, 3.94), color = Palette.ButterYellow, collide = false, parent = body })
		shutterHandle:SetAttribute("Interact", "Window")
		shutterHandle:SetAttribute("TruckId", id)
	end

	---------------------------------------------------------------- 실내: 조리대
	-- 앞 조리대 (영업창 아래, 철판 포함)
	local cabinetWidth, cabinetX = 17.2, 0
	if storefront then cabinetWidth, cabinetX = 16.3, 0.45 end
	P({ name = "FrontCabinet", size = Vector3.new(cabinetWidth, 2.6, 3.6), cf = L(cabinetX, FLOOR_TOP + 1.3, 2.3), color = Palette.CreamShade, parent = interior })
	Shapes.roundedSlab({ name = "FrontTop", size = Vector3.new(cabinetWidth, 0.2, 3.9), radius = 0.15, cf = L(cabinetX, COUNTER_TOP - 0.1, 2.2), color = Palette.Wood, parent = interior })
	for i = -3, 3 do
		P({ name = "CabinetLine", size = Vector3.new(0.06, 2.0, 0.04), cf = L(i * 2.4, FLOOR_TOP + 1.3, 0.49), color = Palette.BrownSoft, collide = false, parent = interior })
	end
	-- 후면 수납장을 벽 쪽으로 얕게 붙여 중앙 통로를 확보한다.
	P({ name = "BackCabinet", size = Vector3.new(12.0, 2.6, 0.75), cf = L(-0.5, FLOOR_TOP + 1.3, -3.78), color = Palette.CreamShade, parent = interior })
	Shapes.roundedSlab({ name = "BackTop", size = Vector3.new(12.0, 0.2, 0.95), radius = 0.15, cf = L(-0.5, COUNTER_TOP - 0.1, -3.75), color = Palette.Wood, parent = interior })
	-- 냉장고
	Shapes.roundedBox({ name = "Fridge", size = Vector3.new(2.0, 5.8, 1.8), radius = 0.3, cf = L(7.6, FLOOR_TOP + 2.9, -3.3), color = Palette.CreamLight, parent = interior })
	P({ name = "FridgeHandle", size = Vector3.new(0.12, 1.4, 0.12), cf = L(6.9, FLOOR_TOP + 3.6, -2.35), color = Palette.ToastBrown, parent = interior })
	-- 선반 + 작은 화분 (분위기 소품)
	Shapes.roundedSlab({ name = "Shelf", size = Vector3.new(3.6, 0.15, 0.9), radius = 0.1, cf = L(-4.4, 6.9, -3.65), color = Palette.Wood, parent = interior })
	for i, x in { -5.6, -4.8, -4.0 } do
		Shapes.cylinderY({ name = "Jar", height = 0.7, diameter = 0.55, cf = L(x, 7.33, -3.65), color = (i == 2) and Palette.ButterYellow or Palette.CreamLight, parent = interior })
	end
	Shapes.cylinderY({ name = "Pot", height = 0.5, diameter = 0.6, cf = L(-3.1, 7.23, -3.65), color = Palette.TomatoRed, parent = interior })
	Shapes.ball({ name = "Plant", size = Vector3.new(0.9, 0.9, 0.9), cf = L(-3.1, 7.75, -3.65), color = Palette.SageGreen, parent = interior })
	-- 전시용 모델은 기존 재료 선택 대상 및 새 레시피에 포함되지 않는다.
	if storefront then
		Skin.attach(interior, "display_case", L(1.0, COUNTER_TOP, -3.72), Vector3.new(2.1, 2.3, 0.9), {})
		Skin.attach(interior, "sandwich", L(3.0, COUNTER_TOP, -3.72), Vector3.new(1.3, 0.74, 0.86), {})
		Skin.attach(interior, "lettuce", L(4.1, COUNTER_TOP, -3.72), Vector3.new(0.69, 0.08, 0.64), {})
		Skin.attach(interior, "tomato", L(4.7, COUNTER_TOP, -3.72), Vector3.new(0.49, 0.09, 0.49), {})
	end
	-- 조명
	local lampY = storefront and 8.45 or 8.45 + ROOF_LIFT
	local lampPart = Shapes.cylinderY({ name = "CeilingLamp", height = 0.2, diameter = 1.4,
		cf = L(0, lampY, 0), color = Palette.CreamLight, collide = false, parent = interior })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromHex("FFE9C4")
	light.Brightness = 0.75
	light.Range = 14
	light.Shadows = false
	light.Parent = lampPart
	-- 실내 출구
	local exitPad = Shapes.roundedSlab({ name = "ExitMat", size = Vector3.new(1.4, 0.05, 2.2), radius = 0.3, cf = L(-8.0, FLOOR_TOP + 0.03, 0), color = Palette.TomatoRed, parent = interior })
	local exitPart = exitPad:FindFirstChildWhichIsA("BasePart")
	if storefront then
		exitPad:SetAttribute("Interact", "ExitKitchen")
		exitPad:SetAttribute("TruckId", id)
	end
	local exitPrompt = Instance.new("ProximityPrompt")
	exitPrompt.Name = "ExitPrompt"
	exitPrompt.ActionText = Localize.get("ko", "ui.exitKitchen")
	exitPrompt.ObjectText = "BASAK TOAST"
	exitPrompt.KeyboardKeyCode = Enum.KeyCode.E
	exitPrompt.MaxActivationDistance = 6
	exitPrompt.RequiresLineOfSight = false
	exitPrompt.Enabled = false -- 주방 안에 있는 클라이언트만 로컬에서 켠다 (CameraController)
	exitPrompt.Parent = exitPart

	local cabinetFallback = Skin.named(interior, { "FrontCabinet", "FrontTop", "CabinetLine" })
	for unit = 1, 4 do
		local x = cabinetX + (unit - 2.5) * cabinetWidth / 4
		Skin.attach(interior, "prep_cabinet", L(x, FLOOR_TOP, 2.2) * CFrame.Angles(0, math.pi, 0),
			Vector3.new(cabinetWidth / 4, COUNTER_TOP - FLOOR_TOP, 3.9), unit == 1 and cabinetFallback or {})
	end
	fit(interior, "fridge", L(7.6, FLOOR_TOP, -3.3), 2.0, 5.8, 1.8, { "Fridge", "FridgeDoor", "FridgeHandle" })
	fit(interior, "bread_shelf", L(-4.4, 6.72, -3.70), 3.65, 1.28, 0.85, { "Shelf", "Jar", "Pot", "Plant" })

	---------------------------------------------------------------- 철판 (3x2 슬롯)
	local griddle = folder("Griddle", interior)
	local griddleBody = P({ name = "GriddleBody", size = Vector3.new(6.4, 0.35, 3.4), cf = L(0, COUNTER_TOP + 0.175, 2.3), color = Palette.SteelDark, parent = griddle })
	local griddlePlate = P({ name = "GriddlePlate", size = Vector3.new(6.2, 0.04, 3.2), cf = L(0, GRIDDLE_TOP - 0.02, 2.3), color = Palette.GriddleTop, reflect = 0.06, parent = griddle })
	local backsplash = P({ name = "Backsplash", size = Vector3.new(6.4, 0.35, 0.1), cf = L(0, GRIDDLE_TOP + 0.15, 4.0), color = Palette.Steel, parent = griddle })
	for i = -1, 1 do
		Shapes.cylinderZ({ name = "Knob", length = 0.2, diameter = 0.28, cf = L(i * 1.6, COUNTER_TOP + 0.17, 0.55), color = Palette.ButterYellow, parent = griddle })
	end
	local griddleSkin = fit(griddle, "griddle", L(0, COUNTER_TOP, 2.3) * CFrame.Angles(0, math.pi, 0),
		6.4, 0.454, 3.5, { "GriddleBody", "GriddlePlate", "Backsplash", "Knob" })
	local slots = {}
	for i = 1, Equipment.Items.Griddle.capacity do
		-- 7번은 앞줄, 8번은 뒷줄의 확장 슬롯이다.
		local backRow = (i >= 4 and i <= 6) or i == 8
		local slot = P({
			name = "Slot" .. i,
			size = Vector3.new(1.85, 0.02, 1.62),
			cf = L(((i - 1) % 3 - 1) * 2, GRIDDLE_TOP + 0.01, backRow and 3.15 or 1.45),
			color = Color3.fromHex("575250"),
			reflect = 0.05,
			collide = false,
			alpha = i > Equipment.Items.Griddle.starter and 1 or 0,
			query = i <= Equipment.Items.Griddle.starter,
			parent = griddle,
		})
		slot:SetAttribute("Interact", "GriddleSlot")
		slot:SetAttribute("SlotIndex", i)
		slot:SetAttribute("TruckId", id)
		slots[i] = slot
	end
	-- 철판 앞쪽 선반: 카메라 바로 아래에 있던 트레이를 철판 쪽으로 밀어
	-- 클릭 가능한 윗면 전체가 화면에 들어오게 한다.
	local holdingSlots = {}
	local trayShelf = P({ name = "HoldingTrayShelf", size = Vector3.new(6.5, 0.16, 1.25), cf = L(0, COUNTER_TOP - 0.11, -0.05), color = Palette.WoodDark, parent = interior })
	local trayBase = P({ name = "HoldingTrayBase", size = Vector3.new(6.3, 0.12, 1.05), cf = L(0, COUNTER_TOP + 0.06, -0.05), color = Palette.SteelDark, parent = interior })
	for i, x in { -2.0, 0, 2.0 } do
		local pad = P({ name = "HoldingSlot" .. i, size = Vector3.new(1.94, 0.05, 0.94), cf = L(x, COUNTER_TOP + 0.15, -0.05), color = Palette.CreamLight, parent = interior })
		pad:SetAttribute("Interact", "HoldingSlot")
		pad:SetAttribute("HoldingIndex", i)
		pad:SetAttribute("TruckId", id)
		pad:SetAttribute("BoardIndex", i)
		-- 위쪽 투명 클릭 영역은 뒤쪽 재료까지 가로챘다. 보이는 판과 음식 모델만 클릭한다.
		holdingSlots[i] = pad
	end

	local extraBoards = {}
	for i, x in { -3.75, 3.75 } do
		local extra = P({ name = "ExtraBoard" .. i, size = Vector3.new(1.65, 0.08, 1.0),
			cf = L(x, COUNTER_TOP + 0.16, -0.13), color = Palette.Wood, parent = interior,
			alpha = 1, query = false, collide = false })
		extra:SetAttribute("Interact", "Board")
		extra:SetAttribute("TruckId", id)
		extra:SetAttribute("BoardIndex", #holdingSlots + i)
		Skin.attach(interior, "board", L(x, COUNTER_TOP + 0.12, -0.13), extra.Size, { extra })
		extraBoards[i] = extra
	end

	---------------------------------------------------------------- 스테이션
	local stations = {}
	local function station(kind: string, name: string?)
		local m = Instance.new("Model")
		m.Name = name or kind
		m:SetAttribute("Interact", kind)
		m:SetAttribute("TruckId", id)
		m.Parent = stationsFolder
		stations[name or kind] = m
		return m
	end

	-- 배치 원칙 (한 화면 안에 모든 작업대):
	--   왼쪽 = 재료(식빵·햄·버터 / 계란 틀·베이컨·계란물), 가운데 = 철판, 오른쪽 = 조립·포장·소스·치즈·쓰레기통
	--   앞줄(z≈1.2)은 손에 가까운 자주 쓰는 것, 뒷줄(z≈3.0)은 영업창 쪽
	-- 식빵 통
	do
		local m = station("BreadBin")
		Shapes.roundedSlab({ name = "Box", size = Vector3.new(1.8, 0.55, 1.5), radius = 0.25, cf = L(-6.7, COUNTER_TOP + 0.28, 1.2), color = Palette.WoodDark, parent = m })
		for i = 0, 3 do
			Shapes.roundedSlab({
				name = "Slice",
				size = Vector3.new(1.2, 0.12, 1.15),
				radius = 0.25,
				cf = L(-7.2 + i * 0.34, COUNTER_TOP + 0.76, 1.2) * CFrame.Angles(0, 0, math.rad(78)),
				color = Cooking.Colors.Bread.raw,
				parent = m,
			})
		end
		Skin.attach(m, "bread_bin", L(-6.7, COUNTER_TOP, 1.2), Vector3.new(1.8, 1.12, 1.5), m:GetChildren())
	end
	-- 햄 트레이
	do
		local m = station("HamTray")
		Shapes.roundedSlab({ name = "Tray", size = Vector3.new(1.4, 0.1, 1.3), radius = 0.2, cf = L(-5.05, COUNTER_TOP + 0.05, 1.2), color = Palette.CreamLight, parent = m })
		for i = 0, 3 do
			Shapes.cylinderY({ name = "Ham", height = 0.06, diameter = 1.0, cf = L(-5.15 + i * 0.07, COUNTER_TOP + 0.14 + i * 0.065, 1.2), color = Cooking.Colors.Ham.raw, parent = m })
		end
		Skin.attach(m, "ham_tray", L(-5.05, COUNTER_TOP, 1.2), Vector3.new(1.4, 0.34, 1.3), m:GetChildren())
	end
	-- 버터 접시
	do
		local m = station("ButterDish")
		Shapes.cylinderY({ name = "Plate", height = 0.1, diameter = 1.0, cf = L(-3.85, COUNTER_TOP + 0.05, 1.1), color = Palette.CreamLight, parent = m })
		Shapes.roundedSlab({ name = "Butter", size = Vector3.new(0.65, 0.35, 0.45), radius = 0.1, cf = L(-3.85, COUNTER_TOP + 0.28, 1.1), color = Palette.ButterYellow, parent = m })
		Skin.attach(m, "butter", L(-3.85, COUNTER_TOP, 1.1), Vector3.new(1.0, 0.47, 1.0), m:GetChildren())
	end
	-- 계란 틀 거치대
	do
		local m = station("MoldRack")
		Shapes.roundedSlab({ name = "Base", size = Vector3.new(1.8, 0.12, 1.8), radius = 0.2, cf = L(-6.7, COUNTER_TOP + 0.06, 3.1), color = Palette.SteelDark, parent = m })
		for i = 1, Equipment.Items.EggMolds.capacity do
			local mold = ItemVisuals.build("EggMold")
			mold.Name = "Mold" .. i
			mold:PivotTo(L(-6.95, COUNTER_TOP + 0.12 + (i - 1) * 0.36, 3.1))
			for _, d in mold:GetDescendants() do
				if d:IsA("BasePart") then
					d.CanQuery = true
				end
			end
			mold.Parent = m
		end
	end
	-- 베이컨 트레이
	do
		local m = station("BaconTray")
		Shapes.roundedSlab({ name = "Tray", size = Vector3.new(1.4, 0.1, 1.3), radius = 0.2, cf = L(-5.05, COUNTER_TOP + 0.05, 3.0), color = Palette.CreamLight, parent = m })
		for i = 0, 2 do
			Shapes.roundedSlab({ name = "Strip", size = Vector3.new(1.15, 0.05, 0.32), radius = 0.1, cf = L(-5.05, COUNTER_TOP + 0.13 + i * 0.055, 2.7 + i * 0.3), color = Cooking.Colors.Bacon.raw, parent = m })
		end
	end
	-- 계란물 통 자리
	do
		local m = station("PitcherHome")
		Shapes.cylinderY({ name = "Coaster", height = 0.08, diameter = 1.1, cf = L(-3.85, COUNTER_TOP + 0.04, 3.0), color = Palette.ToastBrown, parent = m })
		local pitcher = ItemVisuals.build("EggPitcher")
		pitcher.Name = "Pitcher"
		pitcher:PivotTo(L(-3.85, COUNTER_TOP + 0.08, 3.0) * CFrame.Angles(0, math.rad(200), 0))
		pitcher.Parent = m
	end
	-- 조립용 도마
	local board = P({ name = "Board", size = Vector3.new(2.4, 0.15, 2.0), cf = L(4.75, COUNTER_TOP + 0.075, 1.4), color = Palette.Wood, parent = stationsFolder })
	board:SetAttribute("Interact", "Board")
	board:SetAttribute("BoardIndex", 0)
	board:SetAttribute("TruckId", id)
	stations.Board = board
	Skin.attach(stationsFolder, "board", L(4.75, COUNTER_TOP, 1.4), board.Size, { board })

	-- 포장대
	do
		local m = station("WrapStation")
		Shapes.roundedSlab({ name = "PaperStack", size = Vector3.new(2.2, 0.18, 1.2), radius = 0.15, cf = L(4.75, COUNTER_TOP + 0.09, 3.3), color = Palette.MilkCream, parent = m })
		Shapes.roundedSlab({ name = "PaperBand", size = Vector3.new(2.22, 0.05, 0.4), radius = 0.05, cf = L(4.75, COUNTER_TOP + 0.2, 3.3), color = Palette.ButterYellow, parent = m })
		Skin.attach(m, "wrap_station", L(4.75, COUNTER_TOP, 3.3), Vector3.new(2.2, 0.48, 1.2), m:GetChildren())
	end
	-- 소스통
	do
		local m = station("SauceBottle")
		Shapes.cylinderY({ name = "Bottle", height = 1.0, diameter = 0.55, cf = L(6.6, COUNTER_TOP + 0.5, 0.95), color = Palette.TomatoRed, parent = m })
		Shapes.ball({ name = "Shoulder", size = Vector3.new(0.55, 0.55, 0.55), cf = L(6.6, COUNTER_TOP + 1.0, 0.95), color = Palette.TomatoRed, parent = m })
		Shapes.cylinderY({ name = "Cap", height = 0.3, diameter = 0.3, cf = L(6.6, COUNTER_TOP + 1.35, 0.95), color = Palette.CreamLight, parent = m })
		Shapes.cylinderY({ name = "Nozzle", height = 0.25, diameter = 0.1, cf = L(6.6, COUNTER_TOP + 1.6, 0.95), color = Palette.CreamLight, parent = m })
		Skin.attach(m, "sauce_bottle", L(6.6, COUNTER_TOP, 0.95), Vector3.new(0.6, 1.72, 0.6), m:GetChildren())
	end
	-- 치즈 트레이
	do
		local m = station("CheeseTray")
		Shapes.roundedSlab({ name = "Tray", size = Vector3.new(1.4, 0.1, 1.3), radius = 0.2, cf = L(6.75, COUNTER_TOP + 0.05, 2.3), color = Palette.CreamLight, parent = m })
		for i = 0, 3 do
			Shapes.roundedSlab({
				name = "Slice",
				size = Vector3.new(1.0, 0.05, 1.0),
				radius = 0.06,
				cf = L(6.75, COUNTER_TOP + 0.13 + i * 0.055, 2.3) * CFrame.Angles(0, math.rad(45 + i * 4), 0),
				color = Color3.fromHex("F5C653"),
				parent = m,
			})
		end
		Skin.attach(m, "cheese_tray", L(6.75, COUNTER_TOP, 2.3), Vector3.new(1.4, 0.34, 1.3), m:GetChildren())
	end
	-- 왼쪽 바닥 쓰레기통: 조리대 뒤쪽 통로 가장자리라 손과 재료를 가리지 않는다.
	-- 보이는 본체와 큰 뚜껑 전체가 클릭 대상이며, 충돌은 꺼서 이동을 막지 않는다.
	do
		local m = station("Trash")
		local x, z = 4.6, -1.0
		Shapes.cylinderY({ name = "Bin", height = 3.0, diameter = 2.0, cf = L(x, FLOOR_TOP + 1.5, z), color = Palette.SageGreen, collide = false, parent = m })
		Shapes.cylinderY({ name = "Rim", height = 0.18, diameter = 2.25, cf = L(x, FLOOR_TOP + 3.07, z), color = Palette.CreamLight, collide = false, parent = m })
		Shapes.cylinderY({ name = "Opening", height = 0.04, diameter = 1.75, cf = L(x, FLOOR_TOP + 3.18, z), color = Palette.BrownDeep, collide = false, parent = m })
		Skin.attach(m, "bin", L(x, FLOOR_TOP, z), Vector3.new(2.2, 3.2, 2.0), m:GetChildren())
		local sign = P({ name = "TrashSign", size = Vector3.new(1.3, 0.48, 0.08), cf = L(x, FLOOR_TOP + 2.1, z - 1.02), color = Palette.CreamLight, collide = false, parent = m })
		Shapes.label(sign, Enum.NormalId.Front, Localize.get("ko", "ui.trashBin"), Palette.ToastBrown, { ppu = 32, padding = 0.05 })
	end

	-- 조리 카메라 기준점: 뒤쪽 위에서 조리대 전체와 영업창 밖 손님까지 한 화면에 담는다
	local cameraPoint = P({
		name = "KitchenCamera",
		size = Vector3.new(0.2, 0.2, 0.2),
		cf = CFrame.lookAt(L(0, 7.5, -3.3).Position, L(0, 4.45, 2.4).Position),
		color = Palette.MilkCream,
		alpha = 1,
		collide = false,
		query = false,
		shadow = false,
		parent = interior,
	})

	---------------------------------------------------------------- 손님 쪽: 데크, 줄 서는 위치, 동선
	local queue = {}
	if not storefront then
		Shapes.roundedSlab({ name = "Deck", size = Vector3.new(18.0, 0.1, 5.2), radius = 0.6, cf = L(-3.0, 0.05, 8.0), color = Palette.Path, parent = body })
		-- 주문 발판: 손님이 1 stud 높이에 서서 조리 시점에서도 영업창 위로 얼굴과 어깨가 보인다.
		Shapes.roundedSlab({ name = "OrderStep", size = Vector3.new(9.0, 1.0, 4.0), radius = 0.3, cf = L(-2.6, 0.6, 7.7), color = Palette.Wood, parent = body })
		for i = 0, Cooking.Customer.MaxQueue - 1 do
			-- 손님은 트럭 쪽(-Z)을 바라본다
			queue[i + 1] = L(-i * 2.6, ORDER_STEP_TOP, 6.9 + i * 0.8)
		end

		-- 정면 화분과 A형 입간판
		for _, x in { -11.8, 7.4 } do
			Shapes.cylinderY({ name = "Planter", height = 0.9, diameter = 1.3, cf = L(x, 0.45, 9.8), color = Palette.TomatoRed, parent = body })
			Shapes.ball({ name = "Bush", size = Vector3.new(1.6, 1.6, 1.6), cf = L(x, 1.3, 9.8), color = Palette.SageGreen, parent = body })
		end

	end

	model.Parent = parent

	return {
		id = id,
		model = model,
		ownerSignAnchor = sign,
		origin = origin,
		itemsFolder = items,
		slots = slots,
		griddleParts = { griddleBody, griddlePlate, backsplash },
		griddleSkin = griddleSkin,
		trayParts = { trayShelf, trayBase },
		extraBoards = extraBoards,
		holdingSlots = holdingSlots,
		stations = stations,
		board = board,
		boardTop = L(4.75, COUNTER_TOP + 0.15, 1.4),
		wrapPoint = L(4.75, COUNTER_TOP + 0.2, 3.3),
		shutter = shutter,
		shutterHandle = shutterHandle,
		shutterGui = shutterGui,
		shutterOpen = shutterOpen,
		shutterClosed = shutterClosed,
		standCFrame = L(0, FLOOR_TOP + 3.0, -2.4) * CFrame.Angles(0, math.pi, 0),
		cameraPoint = cameraPoint,
		rearDoor = door,
		exitCFrame = L(-12.0, 3.0, 0) * CFrame.Angles(0, math.pi / 2, 0),
		enterPrompt = enterPrompt,
		exitPrompt = exitPrompt,
		queue = queue,
		laneZ = 13,
		walkIn = L(-44, 0.1, 13),
		walkOut = L(44, 0.1, 13),
		local_ = L,
	}
end

return TruckBuilder
