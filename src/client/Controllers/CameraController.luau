--!nonstrict
-- 이동 중에는 Roblox 기본 카메라, 주방 안에서는 키와 무관한 조리 전용 오버헤드 카메라.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Constants.Net)

local player = Players.LocalPlayer
local CameraController = {}

local KITCHEN_FOV = 84
local WORLD_FOV = 70
local CAMERA_BIND = "BasakKitchenCamera"
local LOOK_SENSITIVITY = 0.0025
local PAN_SENSITIVITY = 0.0022
local WHEEL_SENSITIVITY = 0.045
local MIN_PITCH = math.rad(18)
local MAX_PITCH = math.rad(68)
-- PlotService의 주방 배치에 맞춰 카메라를 아바타 루트 기준으로 고정한다.
-- 기본 2.25 스터드 상승은 체형/키 변경과 무관하다.
local CAMERA_HEIGHT = 2.25
local CAMERA_FORWARD = 0.35

local yaw = 0
local pitch = math.rad(34)
local oldMouseBehavior = Enum.MouseBehavior.Default
local oldMouseIconEnabled = true
local kitchenCameraActive = false
local rightDragging = false
local hiddenParts = {}
local lastTouchPan = Vector2.zero

local function updatePrompts(inKitchen: boolean)
	local trucks = workspace:FindFirstChild("Trucks")
	if not trucks then return end
	for _, d in trucks:GetDescendants() do
		if d:IsA("ProximityPrompt") then
			if d.Name == "EnterPrompt" then
				d.Enabled = not inKitchen
			elseif d.Name == "ExitPrompt" then
				d.Enabled = inKitchen
			end
		end
	end
end

local function setLocalAvatarHidden(hidden: boolean)
	local character = player.Character
	if hidden and character then
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") then
				if hiddenParts[part] == nil then hiddenParts[part] = part.LocalTransparencyModifier end
				part.LocalTransparencyModifier = 1
			end
		end
	else
		for part, old in hiddenParts do
			if part.Parent then part.LocalTransparencyModifier = old end
		end
		table.clear(hiddenParts)
	end
end

local function beginKitchenCamera()
	local camera = workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not camera or not root then return end

	-- LockFirstPerson + CameraOffset는 기본 카메라의 머리 위치를 기준으로 삼으며
	-- 작은 아바타일수록 눈높이가 내려간다. Scriptable은 기본 카메라 갱신 자체를 끊는다.
	player.CameraMode = Enum.CameraMode.Classic
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = KITCHEN_FOV
	if not kitchenCameraActive then
		oldMouseBehavior = UserInputService.MouseBehavior
		oldMouseIconEnabled = UserInputService.MouseIconEnabled
		kitchenCameraActive = true
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = true
	setLocalAvatarHidden(true)

	local look = root.CFrame.LookVector
	yaw = math.atan2(look.X, look.Z)
	pitch = math.rad(34)
	RunService:UnbindFromRenderStep(CAMERA_BIND)
	RunService:BindToRenderStep(CAMERA_BIND, Enum.RenderPriority.Camera.Value + 1, function()
		if player:GetAttribute("InKitchen") ~= true then return end
		local currentCharacter = player.Character
		local currentRoot = currentCharacter and currentCharacter:FindFirstChild("HumanoidRootPart")
		if not currentRoot then return end
		-- Newly loaded accessories must also stay out of the local first-person view.
		setLocalAvatarHidden(true)
		if UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
		local position = currentRoot.Position + Vector3.new(0, CAMERA_HEIGHT, 0) + currentRoot.CFrame.LookVector * CAMERA_FORWARD
		local horizontal = math.cos(pitch)
		local direction = Vector3.new(math.sin(yaw) * horizontal, -math.sin(pitch), math.cos(yaw) * horizontal)
		local activeCamera = workspace.CurrentCamera
		if activeCamera then
			if activeCamera ~= camera then
				camera = activeCamera
				camera.CameraType = Enum.CameraType.Scriptable
				camera.FieldOfView = KITCHEN_FOV
			end
			if camera.CameraType ~= Enum.CameraType.Scriptable then
				camera.CameraType = Enum.CameraType.Scriptable
			end
			camera.CFrame = CFrame.lookAt(position, position + direction, Vector3.yAxis)
		end
	end)
end

local function endKitchenCamera()
	RunService:UnbindFromRenderStep(CAMERA_BIND)
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = WORLD_FOV
	end
	player.CameraMode = Enum.CameraMode.Classic
	if kitchenCameraActive then
		UserInputService.MouseBehavior = oldMouseBehavior
		UserInputService.MouseIconEnabled = oldMouseIconEnabled
		kitchenCameraActive = false
	end
	rightDragging = false
	setLocalAvatarHidden(false)
	-- 주방에서 나올 때 자연스럽게 기본 카메라 줌으로 복귀
	player.CameraMinZoomDistance = 12
	task.delay(0.15, function()
		player.CameraMinZoomDistance = 0.5
	end)
end

local function apply()
	local inKitchen = player:GetAttribute("InKitchen") == true
	updatePrompts(inKitchen)
	if inKitchen then
		beginKitchenCamera()
	else
		endKitchenCamera()
	end
end

function CameraController.init()
	player.CameraMaxZoomDistance = 40
	player:GetAttributeChangedSignal("InKitchen"):Connect(apply)
	player.CharacterAdded:Connect(function(character)
		task.defer(apply)
		task.spawn(function()
			character:WaitForChild("HumanoidRootPart", 10)
			if player:GetAttribute("InKitchen") == true then apply() end
		end)
	end)
	apply()
	task.spawn(function()
		local trucks = workspace:WaitForChild("Trucks", 30)
		if trucks then
			updatePrompts(player:GetAttribute("InKitchen") == true)
			trucks.DescendantAdded:Connect(function(d)
				if d:IsA("ProximityPrompt") then updatePrompts(player:GetAttribute("InKitchen") == true) end
			end)
		end
	end)

	UserInputService.InputChanged:Connect(function(input, processed)
		if processed or player:GetAttribute("InKitchen") ~= true or player:GetAttribute("RecipeBookOpen") == true then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement and rightDragging then
			yaw += input.Delta.X * LOOK_SENSITIVITY
			pitch = math.clamp(pitch + input.Delta.Y * LOOK_SENSITIVITY, MIN_PITCH, MAX_PITCH)
		end
	end)
	UserInputService.PointerAction:Connect(function(wheel, pan, _pinch, processed)
		if processed or player:GetAttribute("InKitchen") ~= true or player:GetAttribute("RecipeBookOpen") == true then return end
		yaw += pan.X * PAN_SENSITIVITY
		pitch = math.clamp(pitch + pan.Y * PAN_SENSITIVITY - wheel * WHEEL_SENSITIVITY, MIN_PITCH, MAX_PITCH)
	end)
	UserInputService.TouchPan:Connect(function(_positions, translation, _velocity, state, processed)
		if state == Enum.UserInputState.Begin then lastTouchPan = Vector2.zero end
		local delta = translation - lastTouchPan
		lastTouchPan = translation
		if processed or player:GetAttribute("InKitchen") ~= true or player:GetAttribute("RecipeBookOpen") == true then return end
		if state == Enum.UserInputState.Change then
			yaw += delta.X * PAN_SENSITIVITY
			pitch = math.clamp(pitch + delta.Y * PAN_SENSITIVITY, MIN_PITCH, MAX_PITCH)
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.UserInputType == Enum.UserInputType.MouseButton2 and player:GetAttribute("InKitchen") == true then
			rightDragging = true
		end
		if input.KeyCode == Enum.KeyCode.Q and player:GetAttribute("InKitchen") then
			Net.get("Kitchen"):FireServer("exit")
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then rightDragging = false end
	end)
end

return CameraController
