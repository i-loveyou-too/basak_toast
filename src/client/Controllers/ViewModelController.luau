--!nonstrict
-- 1인칭 손과 뒤집개, 손에 든 재료 표시 (GDD 7장: 손과 조리도구를 자연스럽게 표시)
-- 서버가 ReplicatedStorage.HeldItems/<UserId> 에 둔 모델을 복제해 화면 앞에 붙인다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Shapes = require(Shared.Visuals.Shapes)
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

-- 작업대 아랫부분의 트레이 세 칸을 손과 들고 있는 음식이 가리지 않게 한다.
local OFFSET_RIGHT = CFrame.new(1.75, -1.75, -2.0) * CFrame.Angles(math.rad(8), math.rad(-12), math.rad(6))
local OFFSET_LEFT = CFrame.new(-1.75, -1.75, -2.0) * CFrame.Angles(math.rad(8), math.rad(14), 0)
local OFFSET_HELD = CFrame.new(-0.75, -1.75, -1.9) * CFrame.Angles(math.rad(22), 0, 0)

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
		local holding = heldClone ~= nil
		rightHand:PivotTo(base * OFFSET_RIGHT * poke)
		-- 무언가를 들고 있으면 왼손이 아래에서 받친다
		local leftOffset = holding and (CFrame.new(-1.35, -1.8, -1.95) * CFrame.Angles(math.rad(30), math.rad(20), 0)) or OFFSET_LEFT
		leftHand:PivotTo(base * leftOffset)
		if heldClone then
			heldClone:PivotTo(base * OFFSET_HELD * CFrame.new(0, 0, -0.25 * p))
		end
	end)
end

return ViewModelController
