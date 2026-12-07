--!nonstrict
-- 영업 구역의 푸드트럭 생성과 소유권 배정, 주방 출입 (GDD 5장, 6장)
-- Phase 1: 구역마다 트럭 한 대. 접속한 플레이어에게 빈 트럭을 배정한다.
-- Phase 2에서 차량 운전/주차가 들어오면 "주차된 트럭에서만 영업 시작" 규칙으로 바뀐다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared.Config.World)
local Net = require(Shared.Constants.Net)
local Localize = require(Shared.Localization.Localize)
local Palette = require(Shared.Config.Palette)
local TruckBuilder = require(script.Parent.Parent.World.TruckBuilder)
local Feedback = require(script.Parent.Parent.Util.Feedback)

local PlotService = {}

PlotService.trucks = {} -- [truckId] = refs (TruckBuilder 결과 + owner)
PlotService.order = {}

local KITCHEN_WALK_SPEED = 0
local NORMAL_WALK_SPEED = 16

function PlotService:Init(S)
	self.S = S
	local folder = Instance.new("Folder")
	folder.Name = "Trucks"
	folder.Parent = workspace
	for _, zone in World.Zones do
		local refs = TruckBuilder.build(zone.id, zone.truckCFrame, folder)
		refs.zone = zone
		refs.owner = nil
		self.trucks[zone.id] = refs
		table.insert(self.order, zone.id)
		self:makeOwnerSign(refs)
	end
end

function PlotService:Start()
	for _, refs in self.trucks do
		refs.enterPrompt.Triggered:Connect(function(player)
			self:onEnterPrompt(player, refs)
		end)
		refs.exitPrompt.Triggered:Connect(function(player)
			if refs.owner == player then
				self:exitKitchen(player)
			end
		end)
	end

	Net.get("Kitchen").OnServerEvent:Connect(function(player, action)
		if action == "exit" and player:GetAttribute("InKitchen") then
			self:exitKitchen(player)
		elseif action == "enter" and not player:GetAttribute("InKitchen") then
			-- HUD의 "주방 들어가기" 버튼: 자기 트럭이면 어디서든 바로 입장
			self:enterKitchen(player)
		end
	end)

	Players.PlayerAdded:Connect(function(player)
		self:onPlayerAdded(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(function()
			self:onPlayerAdded(player)
		end)
	end
end

function PlotService:makeOwnerSign(refs)
	local anchor = refs.model.Body:FindFirstChild("RoofSign")
	local gui = Instance.new("BillboardGui")
	gui.Name = "OwnerTag"
	gui.Adornee = anchor
	gui.Size = UDim2.fromOffset(260, 40)
	gui.StudsOffset = Vector3.new(0, 2.4, 0)
	gui.MaxDistance = 120
	gui.Enabled = false
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundColor3 = Palette.CreamLight
	label.BackgroundTransparency = 0.1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Palette.ToastBrown
	label.TextScaled = true
	label.Parent = gui
	Instance.new("UICorner", label).CornerRadius = UDim.new(1, 0)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = label
	refs.ownerTag = gui
end

function PlotService:onPlayerAdded(player: Player)
	local profile = self.S.PlayerDataService:load(player)
	if not player.Parent then
		-- 로드 중에 나간 경우
		self.S.PlayerDataService.profiles[player] = nil
		return
	end
	player:SetAttribute("InKitchen", false)
	player:SetAttribute("Held", "")
	player:SetAttribute("StoreOpen", false)

	player.CharacterAdded:Connect(function(character)
		-- 리스폰 시 주방 상태 초기화 후 내 트럭 뒷문 앞에서 시작
		if player:GetAttribute("InKitchen") then
			player:SetAttribute("InKitchen", false)
		end
		self:placeAtTruck(player, character)
	end)

	for _, id in self.order do
		local refs = self.trucks[id]
		if refs.owner == nil then
			refs.owner = player
			self.S.CookingService:applyEquipment(id, profile.data.unlocks.equipment)
			player:SetAttribute("TruckId", id)
			refs.ownerTag.Text.Text = Localize.get((player:GetAttribute("Language") or "ko"), "ui.truck", { name = player.DisplayName })
			refs.ownerTag.Enabled = true
			if player.Character then
				self:placeAtTruck(player, player.Character)
			end
			task.delay(2, function()
				Feedback.notify(player, "notify.truckAssigned", { zone = Localize.get((player:GetAttribute("Language") or "ko"), refs.zone.nameKey) }, "good")
			end)
			return
		end
	end
	task.delay(2, function()
		Feedback.notify(player, "notify.noTruck", nil, "bad")
	end)
end

function PlotService:release(player: Player)
	for id, refs in self.trucks do
		if refs.owner == player then
			self.S.CustomerService:clearTruck(id)
			self.S.CookingService:resetTruck(id)
			self.S.CookingService:applyEquipment(id, nil)
			self.S.OrderService:clearOwner(player.UserId)
			refs.owner = nil
			refs.ownerTag.Enabled = false
		end
	end
	self.S.EconomyService:clear(player)
end

function PlotService:getTruck(player: Player)
	local id = player:GetAttribute("TruckId")
	local refs = id and self.trucks[id]
	if refs and refs.owner == player then
		return refs
	end
	return nil
end

-- 접속/리스폰 직후 넓은 마을을 헤매지 않도록 내 트럭 뒷문 앞으로 옮긴다
function PlotService:placeAtTruck(player: Player, character: Model)
	task.spawn(function()
		local root = character:WaitForChild("HumanoidRootPart", 10)
		local refs = self:getTruck(player)
		if root and refs and character.Parent then
			task.wait(0.2)
			-- 뒷문을 바라보는 방향으로 (exitCFrame은 트럭 반대쪽을 본다)
			character:PivotTo(refs.exitCFrame * CFrame.Angles(0, math.pi, 0))
		end
	end)
end

function PlotService:onEnterPrompt(player: Player, refs)
	if refs.owner ~= player then
		return -- 다른 트럭의 프롬프트가 동기화 지연으로 잠깐 보이더라도 내 트럭 입장을 방해하지 않는다.
	end
	self:enterKitchen(player)
end

function PlotService:enterKitchen(player: Player)
	local refs = self:getTruck(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not refs or not humanoid or humanoid.Health <= 0 then
		return
	end
	character:PivotTo(refs.standCFrame)
	-- 조리 중에는 제자리에 고정 (WASD가 시점 이동에 쓰이고, 몸이 밀려 카메라가 흔들리지 않게)
	local root = character:FindFirstChild("HumanoidRootPart")
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = true
	end
	humanoid.WalkSpeed = KITCHEN_WALK_SPEED
	humanoid.JumpHeight = 0
	humanoid.JumpPower = 0
	player:SetAttribute("InKitchen", true)
	self.S.OrderService:broadcast(player.UserId)
end

function PlotService:exitKitchen(player: Player)
	local refs = self:getTruck(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	player:SetAttribute("InKitchen", false)
	player:SetAttribute("SauceReady", false)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if refs and character then
		character:PivotTo(refs.exitCFrame)
	end
	if root then
		root.Anchored = false
	end
	if humanoid then
		humanoid.WalkSpeed = NORMAL_WALK_SPEED
		humanoid.JumpHeight = 7.2
		humanoid.JumpPower = 50
	end
end

return PlotService
