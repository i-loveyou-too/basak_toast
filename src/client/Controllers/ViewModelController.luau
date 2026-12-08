--!nonstrict
-- 1인칭 손과 뒤집개, 손에 든 재료 표시 (GDD 7장: 손과 조리도구를 자연스럽게 표시)
-- 서버가 ReplicatedStorage.HeldItems/<UserId> 에 둔 모델을 복제해 화면 앞에 붙인다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Shapes = require(Shared.Visuals.Shapes)
local Skin = require(Shared.Visuals.AssetSkin)
local Palette = require(Shared.Config.Palette)

local player = Players.LocalPlayer

local ViewModelController = {}

local SKIN = Color3.fromHex("F3D3B8")
local SLEEVE = Palette.ButterYellow
local GLOVE = Color3.fromHex("DDF4F2")

local vm: Model
local rightHand: Model
local leftHand: Model
local heldClone: Model? = nil
local pokeT = 0
local bobT = 0
local heldFolder

-- ▼ 손/도구 위치 튜닝값 (카메라 기준, -Z가 앞). 세로 FOV 70도 기준으로 잡은 값이다.
-- 조리 시점이 34도 내려다보므로 화면 아래쪽은 바닥 통로라, 손은 아래 양 구석에 두고
-- 뒤집개 날과 들고 있는 재료만 화면 아래 가장자리로 올라오게 해 철판·트레이를 가리지 않는다.
local VIEWMODEL_REF_FOV = 70
local OFFSET_RIGHT = CFrame.new(1.65, -1.6, -2.0) * CFrame.Angles(math.rad(8), math.rad(-12), math.rad(6))
local OFFSET_LEFT = CFrame.new(-1.65, -1.6, -2.0) * CFrame.Angles(math.rad(8), math.rad(14), 0)
local OFFSET_LEFT_HOLDING = CFrame.new(-1.15, -1.6, -1.95) * CFrame.Angles(math.rad(30), math.rad(20), 0)
local OFFSET_HELD = CFrame.new(-0.65, -1.5, -1.9) * CFrame.Angles(math.rad(22), 0, 0)

-- FOV가 바뀌어도(태블릿 등) 손이 화면의 같은 자리에 보이도록 좌우·상하 위치만 비례 조정
local REF_HALF_TAN = math.tan(math.rad(VIEWMODEL_REF_FOV) / 2)
local function fitToFov(offset: CFrame, scale: number): CFrame
	local p = offset.Position
	return CFrame.new(p.X * scale, p.Y * scale, p.Z) * offset.Rotation
end

local function vmPart(t)
	t.collide = false
	t.query = false
	t.shadow = false
	return t
end

-- 둥근 장갑 손 + 유니폼 소매 (기준: 손목이 원점, -Z가 앞)
local function buildHand(name: string, withSpatula: boolean)
	local m = Instance.new("Model")
	m.Name = name
	local root = Shapes.part(vmPart({ name = "Root", size = Vector3.one * 0.1, cf = CFrame.identity, color = SKIN, alpha = 1 }))
	root.Parent = m
	m.PrimaryPart = root
	Shapes.part(vmPart({ shape = "Cylinder", name = "Sleeve", size = Vector3.new(1.5, 0.75, 0.75), cf = CFrame.new(0, 0, 0.85) * Shapes.Z_AXIS, color = SLEEVE, parent = m }))
	Shapes.part(vmPart({ shape = "Cylinder", name = "Cuff", size = Vector3.new(0.18, 0.8, 0.8), cf = CFrame.new(0, 0, 0.12) * Shapes.Z_AXIS, color = Palette.CreamLight, parent = m }))
	Shapes.ball(vmPart({ name = "Palm", size = Vector3.one * 0.72, cf = CFrame.new(0, 0, -0.25), color = SKIN, parent = m }))
	if name == "Left" then
		-- 왼손에만 반투명 비닐장갑을 씌운다. 오른손은 맨손으로 도구를 잡는다.
		Shapes.ball(vmPart({ name = "ClearGlove", size = Vector3.one * 0.77, cf = CFrame.new(0, 0, -0.25), color = GLOVE, alpha = 0.48, parent = m }))
	end
	Shapes.ball(vmPart({ name = "Thumb", size = Vector3.one * 0.32, cf = CFrame.new(name == "Right" and -0.3 or 0.3, 0.12, -0.38), color = SKIN, parent = m }))
	if withSpatula then
		Shapes.part(vmPart({ shape = "Cylinder", name = "SpatulaHandle", size = Vector3.new(0.9, 0.16, 0.16), cf = CFrame.new(0, 0.05, -0.6) * Shapes.Z_AXIS, color = Palette.ToastBrown, parent = m }))
		Shapes.part(vmPart({ name = "SpatulaNeck", size = Vector3.new(0.08, 0.04, 0.45), cf = CFrame.new(0, 0.02, -1.25) * CFrame.Angles(math.rad(-14), 0, 0), color = Palette.Steel, reflect = 0.15, parent = m }))
		Shapes.roundedSlab(vmPart({ name = "SpatulaBlade", size = Vector3.new(0.7, 0.03, 0.75), radius = 0.08, cf = CFrame.new(0, -0.05, -1.8), color = Palette.Steel, reflect = 0.15, parent = m }))
		Skin.attach(m, "spatula", CFrame.new(0, -0.07, -1.27), Vector3.new(0.72, 0.14, 1.8),
			Skin.named(m, { "SpatulaHandle", "SpatulaNeck", "SpatulaBlade" }), { noShadow = true })
	end
	m.WorldPivot = CFrame.identity
	return m
end

local function clearHeld()
	if heldClone then
		heldClone:Destroy()
		heldClone = nil
	end
end

local function rebuildHeld()
	clearHeld()
	local kind = player:GetAttribute("Held")
	if not kind or kind == "" then
		return
	end
	local src = heldFolder:FindFirstChild(tostring(player.UserId))
	if not src or not src:IsA("Model") then
		return
	end
	local clone = src:Clone()
	Shapes.forEachPart(clone, function(p)
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = false
		if p:GetAttribute("AssetId") then p:SetAttribute("NoShadow", true) end
	end)
	for _, d in clone:GetDescendants() do
		if d:IsA("ParticleEmitter") then
			d.Enabled = false
		end
	end
	pcall(function()
		clone:ScaleTo(0.68)
	end)
	clone.Parent = vm
	heldClone = clone
	pokeT = 0.6 -- 집는 순간 살짝 튀는 연출
end

function ViewModelController.poke()
	pokeT = 1
end

function ViewModelController.init()
	heldFolder = ReplicatedStorage:WaitForChild("HeldItems")
	vm = Instance.new("Model")
	vm.Name = "BasakViewModel"
	rightHand = buildHand("Right", true)
	rightHand.Parent = vm
	leftHand = buildHand("Left", false)
	leftHand.Parent = vm
	-- 1인칭 화면 아래에 보이는 앞치마 앞판. 의상색은 Palette에서 관리해 추후 선택형으로 확장 가능.
	local apron = Shapes.roundedSlab(vmPart({ name = "ApronBib", size = Vector3.new(1.65, 0.08, 1.15), radius = 0.18, cf = CFrame.new(0, -1.72, -2.05) * CFrame.Angles(math.rad(8), 0, 0), color = Palette.ButterYellow, parent = vm }))
	Shapes.roundedSlab(vmPart({ name = "ApronPocket", size = Vector3.new(0.6, 0.04, 0.27), radius = 0.06, cf = CFrame.new(0, -1.78, -2.62), color = Palette.CreamLight, parent = vm }))

	player:GetAttributeChangedSignal("HeldVersion"):Connect(function()
		task.defer(rebuildHeld)
	end)
	heldFolder.ChildAdded:Connect(function(child)
		if child.Name == tostring(player.UserId) then
			task.defer(rebuildHeld)
		end
	end)
	heldFolder.ChildRemoved:Connect(function(child)
		if child.Name == tostring(player.UserId) then
			task.defer(rebuildHeld)
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local camera = workspace.CurrentCamera
		if player:GetAttribute("InKitchen") ~= true then
			if vm.Parent then
				vm.Parent = nil
			end
			return
		end
		if vm.Parent ~= camera then
			vm.Parent = camera
		end

		-- 걷기 흔들림
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local moving = humanoid and humanoid.MoveDirection.Magnitude > 0.1
		bobT += dt * (moving and 9 or 2)
		local bobAmp = moving and 0.05 or 0.015
		local bob = CFrame.new(math.cos(bobT * 0.5) * bobAmp, math.sin(bobT) * bobAmp, 0)

		-- 클릭할 때 앞으로 내미는 동작
		pokeT = math.max(0, pokeT - dt * 5)
		local p = math.sin(pokeT * math.pi)
		local poke = CFrame.new(0, 0.05 * p, -0.35 * p) * CFrame.Angles(math.rad(-12) * p, 0, 0)

		local base = camera.CFrame * bob
		local scale = math.tan(math.rad(camera.FieldOfView) / 2) / REF_HALF_TAN
		local holding = heldClone ~= nil
		rightHand:PivotTo(base * fitToFov(OFFSET_RIGHT, scale) * poke)
		-- 무언가를 들고 있으면 왼손이 아래에서 받친다
		leftHand:PivotTo(base * fitToFov(holding and OFFSET_LEFT_HOLDING or OFFSET_LEFT, scale))
		if heldClone then
			heldClone:PivotTo(base * fitToFov(OFFSET_HELD, scale) * CFrame.new(0, 0, -0.25 * p))
		end
	end)
end

return ViewModelController
