--!nonstrict
-- 카메라 시스템 (GDD 7장): 이동/여행은 3인칭, 조리/매장 운영은 1인칭

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Constants.Net)

local player = Players.LocalPlayer

local CameraController = {}

local KITCHEN_FOV = 74
local WORLD_FOV = 70

-- 주방 안에서는 "들어가기", 밖에서는 "나가기" 프롬프트를 이 클라이언트에서만 숨긴다
local function updatePrompts(inKitchen: boolean)
	local trucks = workspace:FindFirstChild("Trucks")
	if not trucks then
		return
	end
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

local function apply()
	local inKitchen = player:GetAttribute("InKitchen") == true
	local camera = workspace.CurrentCamera
	updatePrompts(inKitchen)
	if inKitchen then
		player.CameraMode = Enum.CameraMode.LockFirstPerson
		TweenService:Create(camera, TweenInfo.new(0.3), { FieldOfView = KITCHEN_FOV }):Play()
		-- 텔레포트 직후 영업창 쪽을 바라보게 한다
		task.defer(function()
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local head = character and character:FindFirstChild("Head")
			if root and head then
				local eye = head.Position + Vector3.new(0, 0.4, 0)
				camera.CFrame = CFrame.lookAt(eye, eye + root.CFrame.LookVector - Vector3.new(0, 0.55, 0))
			end
		end)
	else
		player.CameraMode = Enum.CameraMode.Classic
		-- 1인칭에서 빠져나올 때 적당한 거리로 줌 아웃
		player.CameraMinZoomDistance = 12
		task.delay(0.15, function()
			player.CameraMinZoomDistance = 0.5
		end)
		TweenService:Create(camera, TweenInfo.new(0.3), { FieldOfView = WORLD_FOV }):Play()
	end
end

function CameraController.init()
	player.CameraMaxZoomDistance = 40
	player:GetAttributeChangedSignal("InKitchen"):Connect(apply)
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

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q and player:GetAttribute("InKitchen") then
			Net.get("Kitchen"):FireServer("exit")
		end
	end)
end

return CameraController
