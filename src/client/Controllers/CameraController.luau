--!nonstrict
-- 카메라 시스템 (GDD 7장): 이동/여행은 Roblox 기본 3인칭, 조리는 1인칭 고정 시점.
-- 조리 시점은 트럭/매장 안 "KitchenCamera" 기준점보다 조금 높고 뒤에서, 약 27도 내려다보며
-- 철판·계란 틀·조립대·재료와 영업창 밖 손님까지 한 화면에 담는다. 커서는 자유롭게 움직이고,
-- 시점은 조금만 둘러볼 수 있다. 화면 비율이 달라도(PC·모바일·태블릿) 기본 구도가 같도록 FOV를 맞춘다.
--   PC: A/D 또는 ←/→ (누르고 있기), 우클릭 드래그, 트랙패드 두 손가락
--   모바일: 화면의 ◀ ▶ 버튼(HUD) 또는 빈 곳 드래그

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")

local AssetMeshController = require(script.Parent.AssetMeshController)
local Net = require(ReplicatedStorage:WaitForChild("Shared").Constants.Net)

local player = Players.LocalPlayer
local CameraController = {}

-- ▼ 조리 시점 튜닝값 (Studio에서 보며 조정)
-- 기준점(KitchenCamera, 트럭 좌표 0, 7.5, -3.3)에서 위로/뒤로 옮기는 거리(stud).
-- 트럭 천장 안쪽은 약 8.55, 뒷벽 안쪽 면은 -4.1이라 그보다 안쪽에 둔다. 벽에 닿으면 아래 레이캐스트가 당겨 준다.
-- 눈높이는 천장 바로 아래(약 8.15), 뒷벽 바로 앞(약 -3.75)으로 트럭 안에서 가장 높고 깊은 자리다.
local KITCHEN_EYE_RAISE = 0.65
local KITCHEN_EYE_BACK = 0.45
-- 27도: 앞쪽 보관 트레이부터 철판·도마·재료, 영업창 밖 손님 얼굴까지 한 화면에 들어온다.
-- (34도는 창 위쪽과 손님이 화면 맨 위로 밀려 주문 카드에 가렸다)
local KITCHEN_PITCH_DOWN = math.rad(27) -- 기본 내려다보는 각도 (요청 범위 25~40도)
-- 세로 FOV. 16:9 기준 가로 약 102도로 조리대 양 끝까지 담는다. (이전 78은 광각 왜곡이 컸다)
local KITCHEN_FOV = 70
local KITCHEN_REF_ASPECT = 16 / 9
-- 16:9보다 좁은 화면(태블릿, 좁은 창)은 가로 시야를 지키려고 세로 FOV를 키우되 이 값을 넘기지 않는다.
-- 더 넓은 화면(휴대폰 가로)은 세로 FOV를 그대로 두어 같은 구도에 양옆만 조금 더 보인다.
local KITCHEN_MAX_FOV = 84
local WALL_MARGIN = 0.35 -- 카메라와 벽/천장 사이 최소 거리
local CAMERA_BIND = "BasakKitchenCamera"
local KEY_ACTION = "BasakKitchenLook"
local MAX_YAW = math.rad(55)
local MIN_PITCH = math.rad(-14)
local MAX_PITCH = math.rad(18)
local KEY_YAW_SPEED = math.rad(85) -- 초당
local DRAG_SENSITIVITY = 0.004
local PAN_SENSITIVITY = 0.003

-- ▼ 조리 시점 단계 (설정 > 조리 시점, 마우스 휠, 두 손가락 오므리기/벌리기)
--   1 가까이: 손 앞 재료를 크게. 2 기본: 위 튜닝값 그대로.
--   3 넓게: 지붕 위 높은 사선 시점(오버쿡드처럼 주방 전체와 설비 상태가 한눈에). 시야를 가리는 벽·지붕은
--     투명하게 처리하므로 벽 레이캐스트로 당기지 않는다.
local ZOOM = {
	[1] = { raise = 0.35, back = 0.1, pitch = math.rad(31), fov = -6, clamp = true },
	[2] = { raise = KITCHEN_EYE_RAISE, back = KITCHEN_EYE_BACK, pitch = KITCHEN_PITCH_DOWN, fov = 0, clamp = true },
	[3] = { raise = 3.6, back = 3.0, pitch = math.rad(50), fov = -8, clamp = false },
}
-- 푸드트럭 확장 후(KitchenCamera 속성 Expanded): 넓어진 조리대를 한 화면에 담도록 1·2단계 시점을 높인다.
-- 천장보다 위라 지붕·뒷벽은 3단계처럼 반투명 처리한다.
local EXPANDED_ZOOM = {
	[1] = { raise = 1.1, back = 0.7, pitch = math.rad(35), fov = -4, clamp = false },
	[2] = { raise = 1.9, back = 1.4, pitch = math.rad(38), fov = 0, clamp = false },
}
local OCCLUDER_FADE = 0.82 -- 시야를 가리는 벽·지붕의 투명도
local zoomBlend = nil -- 단계 사이를 부드럽게 옮기기 위한 현재 값

local yaw, pitch = 0, 0 -- 목표값
local curYaw, curPitch = 0, 0 -- 부드럽게 따라가는 현재값
-- Input-space yaw is positive to the right; Roblox CFrame yaw is positive to the left.
local keyDir = 0
local buttonDir = 0
local rightDragging = false
local active = false
local saved = {}
local hiddenParts = {}
local hiddenDecals = {}
local avatarAddedConnection = nil
local touchInput
local touchPosition
local touchDragging = false
local TOUCH_DRAG_THRESHOLD = 10

local function settings()
	return player:GetAttribute("CameraSensitivity") or 1,
		player:GetAttribute("CameraInvertX") == true and -1 or 1,
		player:GetAttribute("CameraInvertY") == true and -1 or 1
end

local function rotate(dx, dy, scale)
	local sensitivity, xSign, ySign = settings()
	yaw = math.clamp(yaw + dx * scale * sensitivity * xSign, -MAX_YAW, MAX_YAW)
	pitch = math.clamp(pitch - dy * scale * sensitivity * ySign, MIN_PITCH, MAX_PITCH)
end

local function uiBlocked(): boolean
	return player:GetAttribute("RecipeBookOpen") == true or player:GetAttribute("CameraSettingsOpen") == true
		or player:GetAttribute("ProgressionOpen") == true
end

local function updatePrompts(inKitchen: boolean)
	local trucks = workspace:FindFirstChild("Trucks")
	if not trucks then
		return
	end
	for _, d in trucks:GetDescendants() do
		if d:IsA("ProximityPrompt") then
			if d.Name ~= "EnterPrompt" and d.Name ~= "ExitPrompt" then continue end
			local id = player:GetAttribute("TruckId")
			local own = id and (d:FindFirstAncestor("FoodTruck_" .. id) or d:FindFirstAncestor("Shop_" .. id))
			d.Enabled = own ~= nil and (inKitchen == (d.Name == "ExitPrompt"))
		end
	end
end

local function setLocalAvatarHidden(hidden: boolean)
	local character = player.Character
	if hidden and character then
		local function hide(part)
			if part:IsA("BasePart") then
				if hiddenParts[part] == nil then
					hiddenParts[part] = part.LocalTransparencyModifier
				end
				part.LocalTransparencyModifier = 1
			elseif part:IsA("Decal") or part:IsA("Texture") then
				if hiddenDecals[part] == nil then
					hiddenDecals[part] = part.Transparency
				end
				part.Transparency = 1
			end
		end
		for _, part in character:GetDescendants() do
			hide(part)
		end
		if avatarAddedConnection then
			avatarAddedConnection:Disconnect()
		end
		avatarAddedConnection = character.DescendantAdded:Connect(hide)
	else
		if avatarAddedConnection then
			avatarAddedConnection:Disconnect()
			avatarAddedConnection = nil
		end
		for part, old in hiddenParts do
			if part.Parent then
				part.LocalTransparencyModifier = old
			end
		end
		for part, old in hiddenDecals do
			if part.Parent then part.Transparency = old end
		end
		table.clear(hiddenParts)
		table.clear(hiddenDecals)
	end
end

-- 내 트럭의 조리 카메라 기준점
local function kitchenAnchor(): BasePart?
	local truckId = player:GetAttribute("TruckId")
	local trucks = workspace:FindFirstChild("Trucks")
	local truck = trucks and truckId and (trucks:FindFirstChild("FoodTruck_" .. truckId) or trucks:FindFirstChild("Shop_" .. truckId))
	local interior = truck and truck:FindFirstChild("Interior")
	local point = interior and interior:FindFirstChild("KitchenCamera")
	return point
end

local REF_HALF_TAN = math.tan(math.rad(KITCHEN_FOV) / 2)

-- 화면 비율에 맞춘 세로 FOV
local function kitchenFov(cam: Camera): number
	local size = cam.ViewportSize
	if size.X <= 1 or size.Y <= 1 then
		return KITCHEN_FOV
	end
	local aspect = size.X / size.Y
	if aspect >= KITCHEN_REF_ASPECT then
		return KITCHEN_FOV
	end
	local fov = math.deg(2 * math.atan(REF_HALF_TAN * KITCHEN_REF_ASPECT / aspect))
	return math.min(fov, KITCHEN_MAX_FOV)
end

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
wallParams.RespectCanCollide = true
wallParams.IgnoreWater = true

-- 기준점에서 눈 위치까지 막는 벽·천장이 있으면 그 앞에서 멈춘다 (벽 관통 방지)
local function clampEye(from: Vector3, eye: Vector3, cam: Camera): Vector3
	local offset = eye - from
	local dist = offset.Magnitude
	if dist < 1e-3 then
		return eye
	end
	local dir = offset / dist
	local ignore = { cam }
	if player.Character then
		table.insert(ignore, player.Character)
	end
	wallParams.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(from, dir * (dist + WALL_MARGIN), wallParams)
	if hit then
		return from + dir * math.max(0, hit.Distance - WALL_MARGIN)
	end
	return eye
end

local function onKey(_name, state, input)
	local k = input.KeyCode
	local dir = 0
	if k == Enum.KeyCode.A or k == Enum.KeyCode.Left then
		dir = -1
	elseif k == Enum.KeyCode.D or k == Enum.KeyCode.Right then
		dir = 1
	end
	if state == Enum.UserInputState.Begin then
		if dir ~= 0 then
			keyDir = dir
		end
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		if dir ~= 0 and keyDir == dir then
			keyDir = 0
		end
	end
	-- W/S/Space 등 이동 키는 주방에서 먹어 버려 캐릭터가 움직이지 않게 한다
	return Enum.ContextActionResult.Sink
end

local function beginKitchenCamera()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	if not active then
		saved = {
			cameraType = camera.CameraType,
			fov = camera.FieldOfView,
			cameraMode = player.CameraMode,
			minZoom = player.CameraMinZoomDistance,
			maxZoom = player.CameraMaxZoomDistance,
			mouseBehavior = UserInputService.MouseBehavior,
			mouseIcon = UserInputService.MouseIconEnabled,
		}
		active = true
	end
	yaw, pitch, curYaw, curPitch, keyDir, buttonDir = 0, 0, 0, 0, 0, 0
	player.CameraMode = Enum.CameraMode.Classic
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = kitchenFov(camera)
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = true
	setLocalAvatarHidden(true)

	ContextActionService:BindActionAtPriority(
		KEY_ACTION,
		onKey,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.A,
		Enum.KeyCode.D,
		Enum.KeyCode.Left,
		Enum.KeyCode.Right,
		Enum.KeyCode.W,
		Enum.KeyCode.S,
		Enum.KeyCode.Up,
		Enum.KeyCode.Down,
		Enum.KeyCode.Space
	)

	RunService:UnbindFromRenderStep(CAMERA_BIND)
	RunService:BindToRenderStep(CAMERA_BIND, Enum.RenderPriority.Camera.Value + 1, function(dt)
		if player:GetAttribute("InKitchen") ~= true then
			return
		end
		local cam = workspace.CurrentCamera
		local anchor = kitchenAnchor()
		if not cam or not anchor then
			return
		end
		local dir = keyDir ~= 0 and keyDir or buttonDir
		if dir ~= 0 and not uiBlocked() then
			local sensitivity, xSign = settings()
			yaw = math.clamp(yaw + dir * KEY_YAW_SPEED * dt * sensitivity * xSign, -MAX_YAW, MAX_YAW)
		end
		local alpha = 1 - math.exp(-dt * 12)
		curYaw += (yaw - curYaw) * alpha
		curPitch += (pitch - curPitch) * alpha
		if cam.CameraType ~= Enum.CameraType.Scriptable then
			cam.CameraType = Enum.CameraType.Scriptable
		end
		if UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
		-- 기본 카메라의 투명도 처리보다 뒤에서 매 프레임 본인 아바타만 숨긴다.
		for part in hiddenParts do
			if part.Parent then part.LocalTransparencyModifier = 1 end
		end
		-- 기준점의 좌우 방향(조리대 정면)만 쓰고, 높이·거리·내려다보는 각은 위 튜닝값으로 정한다.
		local base = anchor.CFrame
		local look = base.LookVector * Vector3.new(1, 0, 1)
		if look.Magnitude < 1e-3 then
			look = Vector3.new(0, 0, -1)
		end
		local heading = CFrame.lookAt(Vector3.zero, look.Unit)
		local level = player:GetAttribute("CameraZoom") or 2
		local preset = ZOOM[level] or ZOOM[2]
		if anchor:GetAttribute("Expanded") == true and EXPANDED_ZOOM[level] then preset = EXPANDED_ZOOM[level] end
		zoomBlend = zoomBlend or { raise = preset.raise, back = preset.back, pitch = preset.pitch, fov = preset.fov }
		local za = 1 - math.exp(-dt * 7)
		for key in zoomBlend do zoomBlend[key] += (preset[key] - zoomBlend[key]) * za end
		local eye = base.Position + heading:VectorToWorldSpace(Vector3.new(0, zoomBlend.raise, zoomBlend.back))
		if preset.clamp then eye = clampEye(base.Position, eye, cam) end
		cam.FieldOfView = kitchenFov(cam) + zoomBlend.fov
		cam.CFrame = CFrame.new(eye) * CFrame.Angles(0, -curYaw, 0) * heading * CFrame.Angles(curPitch - zoomBlend.pitch, 0, 0)
		CameraController.currentPitchDown = zoomBlend.pitch
		CameraController.updateOccluders(cam, anchor, not preset.clamp)
	end)
end

local function endKitchenCamera()
	if not active then
		return
	end
	active = false
	RunService:UnbindFromRenderStep(CAMERA_BIND)
	ContextActionService:UnbindAction(KEY_ACTION)
	keyDir, buttonDir, rightDragging = 0, 0, false
	touchInput = nil
	zoomBlend = nil
	CameraController.updateOccluders(nil, nil, false)
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = (saved.cameraType == Enum.CameraType.Scriptable or saved.cameraType == nil) and Enum.CameraType.Custom
			or saved.cameraType
		camera.FieldOfView = saved.fov or 70
	end
	player.CameraMode = saved.cameraMode or Enum.CameraMode.Classic
	UserInputService.MouseBehavior = saved.mouseBehavior or Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = saved.mouseIcon ~= false
	setLocalAvatarHidden(false)
	local oldMin = saved.minZoom or 0.5
	player.CameraMaxZoomDistance = saved.maxZoom or 40
	player.CameraMinZoomDistance = math.max(12, oldMin)
	task.delay(0.2, function()
		if player:GetAttribute("InKitchen") ~= true then
			player.CameraMinZoomDistance = oldMin
		end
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

-- HUD의 ◀ ▶ 버튼 (누르고 있는 동안 회전)
function CameraController.setButtonDirection(dir: number)
	buttonDir = dir
end

function CameraController.recenter()
	yaw, pitch = 0, 0
end

----------------------------------------------------------------------------- 시야 가림 처리

-- 넓게 보기에서는 카메라가 지붕 위에 있으므로, 카메라와 조리대 사이의 벽·지붕을 투명하게 만든다.
-- 상호작용 대상(설비·재료)은 절대 투명하게 하지 않는다.
local faded = {}
local occluderParams = RaycastParams.new()
occluderParams.FilterType = Enum.RaycastFilterType.Exclude
local lastOccluderScan = 0
local function interactive(part)
	local node = part
	while node and node ~= workspace do
		if node:GetAttribute("Interact") then return true end
		node = node.Parent
	end
	return false
end

function CameraController.updateOccluders(cam, anchor, enabled)
	if not enabled or not cam or not anchor then
		for part in faded do
			AssetMeshController.setOccluderFade(part, nil)
		end
		table.clear(faded)
		return
	end
	local t = os.clock()
	if t - lastOccluderScan < 0.15 then
		for part in faded do AssetMeshController.setOccluderFade(part, OCCLUDER_FADE) end
		return
	end
	lastOccluderScan = t
	local trucks = workspace:FindFirstChild("Trucks")
	local truckId = player:GetAttribute("TruckId")
	local venue = trucks and truckId and (trucks:FindFirstChild("FoodTruck_" .. truckId) or trucks:FindFirstChild("Shop_" .. truckId))
	local origin = cam.CFrame.Position
	local hits = {}
	local ignore = { cam }
	if player.Character then table.insert(ignore, player.Character) end
	local targets = { anchor.Position, anchor.Position + anchor.CFrame.LookVector * 2.5 - Vector3.new(0, 1, 0) }
	for _, offset in { Vector3.new(-3, -1, 0), Vector3.new(3, -1, 0) } do
		table.insert(targets, anchor.Position + anchor.CFrame:VectorToWorldSpace(offset))
	end
	for _, target in targets do
		local exclude = table.clone(ignore)
		for _ = 1, 5 do
			occluderParams.FilterDescendantsInstances = exclude
			local dir = target - origin
			local hit = workspace:Raycast(origin, dir, occluderParams)
			if not hit then break end
			local part = hit.Instance
			if interactive(part) then break end
			if venue and part:IsDescendantOf(venue) then hits[part] = true end
			table.insert(exclude, part)
		end
	end
	for part in faded do
		if not hits[part] then
			AssetMeshController.setOccluderFade(part, nil)
		end
	end
	for part in hits do
		AssetMeshController.setOccluderFade(part, OCCLUDER_FADE)
	end
	faded = hits
end

----------------------------------------------------------------------------- 시점 단계·대상 보여 주기

function CameraController.setZoom(level: number)
	level = math.clamp(math.floor(level), 1, #ZOOM)
	if player:GetAttribute("CameraZoom") ~= level then player:SetAttribute("CameraZoom", level) end
end

function CameraController.stepZoom(delta: number)
	CameraController.setZoom((player:GetAttribute("CameraZoom") or 2) + delta)
end

-- 튜토리얼이 대상을 보여 주려고 시점을 돌릴 때 위아래로는 이 범위만 움직인다.
-- (이전에는 손님을 비추려고 18도까지 들어 올려 천장이 보이고 조리대가 화면 아래로 밀렸다)
local FOCUS_MIN_PITCH = math.rad(-8)
local FOCUS_MAX_PITCH = math.rad(5)

-- 튜토리얼: 대상이 화면 밖(또는 가장자리)에 있으면 시점을 부드럽게 돌려 보여 준다.
function CameraController.focus(target: Instance?, force: boolean?)
	if not active or not target then return false end
	local cam = workspace.CurrentCamera
	local anchor = kitchenAnchor()
	if not cam or not anchor then return false end
	local position
	if target:IsA("Model") then
		position = target:GetBoundingBox().Position
	elseif target:IsA("BasePart") then
		position = target.Position
	else
		return false
	end
	local view, onScreen = cam:WorldToViewportPoint(position)
	local size = cam.ViewportSize
	local inside = onScreen and view.X > size.X * 0.12 and view.X < size.X * 0.88 and view.Y > size.Y * 0.18 and view.Y < size.Y * 0.85
	if inside and not force then return false end
	local look = anchor.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 1e-3 then look = Vector3.new(0, 0, -1) end
	local heading = CFrame.lookAt(Vector3.zero, look.Unit)
	local rel = heading:VectorToObjectSpace(position - cam.CFrame.Position)
	yaw = math.clamp(math.atan2(rel.X, -rel.Z), -MAX_YAW, MAX_YAW)
	local horizontal = math.sqrt(rel.X * rel.X + rel.Z * rel.Z)
	local elevation = math.atan2(rel.Y, math.max(horizontal, 0.1))
	pitch = math.clamp(elevation + (CameraController.currentPitchDown or KITCHEN_PITCH_DOWN), FOCUS_MIN_PITCH, FOCUS_MAX_PITCH)
	return true
end

function CameraController.init(pointerOverUI: (Vector2) -> boolean)
	if player:GetAttribute("CameraSensitivity") == nil then
		player:SetAttribute("CameraSensitivity", 1)
	end
	player.CameraMaxZoomDistance = 40
	player:GetAttributeChangedSignal("InKitchen"):Connect(apply)
	player:GetAttributeChangedSignal("TruckId"):Connect(function()
		updatePrompts(player:GetAttribute("InKitchen") == true)
	end)
	player.CharacterAdded:Connect(function()
		task.defer(apply)
	end)
	apply()
	task.spawn(function()
		local trucks = workspace:WaitForChild("Trucks", 30)
		if trucks then
			updatePrompts(player:GetAttribute("InKitchen") == true)
			trucks.DescendantAdded:Connect(function(d)
				if d:IsA("ProximityPrompt") then
					updatePrompts(player:GetAttribute("InKitchen") == true)
				end
			end)
		end
	end)

	UserInputService.InputChanged:Connect(function(input, processed)
		if processed or not active or uiBlocked() then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement and rightDragging then
			rotate(input.Delta.X, input.Delta.Y, DRAG_SENSITIVITY)
		end
	end)
	local lastWheel = 0
	UserInputService.PointerAction:Connect(function(wheel, pan, _pinch, processed)
		if processed or not active or uiBlocked() then
			return
		end
		if pan.Magnitude > 0 then
			rotate(-pan.X, -pan.Y, PAN_SENSITIVITY)
		end
		-- 마우스 휠: 시점 단계 (휠 아래 = 넓게)
		if wheel ~= 0 and os.clock() - lastWheel > 0.25 then
			lastWheel = os.clock()
			CameraController.stepZoom(wheel < 0 and 1 or -1)
		end
	end)
	-- 두 손가락 오므리기 = 넓게, 벌리기 = 가까이 (한 번의 동작에 한 단계)
	local pinchStepped = false
	UserInputService.TouchPinch:Connect(function(_positions, scale, _velocity, state, processed)
		if processed or not active or uiBlocked() then return end
		if state == Enum.UserInputState.Begin then
			pinchStepped = false
			touchInput = nil -- 핀치 중에는 한 손가락 회전을 멈춘다
		elseif not pinchStepped and (scale > 1.25 or scale < 0.8) then
			pinchStepped = true
			CameraController.stepZoom(scale > 1 and -1 or 1)
		end
	end)
	-- Track the finger that began in the world. A button hold or order scroll must not pan the camera.
	UserInputService.TouchStarted:Connect(function(input, processed)
		if processed or touchInput or not active or uiBlocked() then return end
		local point = Vector2.new(input.Position.X, input.Position.Y)
		if pointerOverUI(point) then return end
		touchInput, touchPosition, touchDragging = input, point, false
	end)
	UserInputService.TouchMoved:Connect(function(input)
		if input ~= touchInput then return end
		local point = Vector2.new(input.Position.X, input.Position.Y)
		if not active or uiBlocked() then
			touchInput = nil
			return
		end
		local delta = point - touchPosition
		if touchDragging or delta.Magnitude >= TOUCH_DRAG_THRESHOLD then
			touchPosition = point
			touchDragging = true
			rotate(delta.X, delta.Y, DRAG_SENSITIVITY)
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton2 and active then
			rightDragging = true
		end
		if input.KeyCode == Enum.KeyCode.Q and player:GetAttribute("InKitchen") then
			Net.get("Kitchen"):FireServer("exit")
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		touchInput, rightDragging = nil, false
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == touchInput then touchInput = nil end
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			rightDragging = false
		end
	end)
end

return CameraController
