--!nonstrict
-- 영업 구역의 푸드트럭 생성과 소유권 배정, 주방 출입 (GDD 5장, 6장)
-- 접속 시 빈 차량을 배정한다. 이후 주차 위치와 차량 ID는 독립적이다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared.Config.World)
local Net = require(Shared.Constants.Net)
local Localize = require(Shared.Localization.Localize)
local Palette = require(Shared.Config.Palette)
local TruckBuilder = require(script.Parent.Parent.World.TruckBuilder)
local Feedback = require(script.Parent.Parent.Util.Feedback)
local WorldPrompt = require(script.Parent.Parent.World.WorldPrompt)

local PlotService = {}

PlotService.trucks = {} -- [truckId] = refs (TruckBuilder 결과 + owner)
PlotService.order = {}

local KITCHEN_WALK_SPEED = 10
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
	Players.PlayerRemoving:Connect(function(player)
		self:release(player)
	end)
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
	self.S.PlayerDataService:load(player)
	if not player.Parent then
		-- 로드 중에 나간 경우
		self.S.PlayerDataService.profiles[player] = nil
		return
	end
	player:SetAttribute("InKitchen", false)
	player:SetAttribute("Held", "")
	player:SetAttribute("StoreOpen", false)

	player.CharacterAdded:Connect(function()
		-- 리스폰 시 주방 상태 초기화
		if player:GetAttribute("InKitchen") then
			player:SetAttribute("InKitchen", false)
		end
	end)

	for _, id in self.order do
		local refs = self.trucks[id]
		if refs.owner == nil then
			refs.owner = player
			player:SetAttribute("TruckId", id)
			refs.ownerTag.Text.Text = Localize.get(player.LocaleId, "ui.truck", { name = player.DisplayName })
			refs.ownerTag.Enabled = true
			task.delay(2, function()
				Feedback.notify(player, "notify.truckAssigned", { zone = Localize.get(player.LocaleId, refs.zone.nameKey) }, "good")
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
			self.S.OrderService:clearOwner(player.UserId)
			self.S.VehicleService:returnTruck(id)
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

function PlotService:onEnterPrompt(player: Player, refs)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not WorldPrompt.near(root, refs.enterPrompt.Parent) then return end
	if refs.owner ~= player then
		return Feedback.notify(player, "notify.notYourTruck", nil, "bad")
	end
	self:enterKitchen(player)
end

function PlotService:enterKitchen(player: Player)
	local refs = self:getTruck(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not refs or not humanoid or humanoid.Health <= 0 or player:GetAttribute("Driving")
		or player:GetAttribute("InKitchen") or humanoid.SeatPart then
		return
	end
	character:PivotTo(refs.standCFrame)
	humanoid.WalkSpeed = KITCHEN_WALK_SPEED
	player:SetAttribute("InKitchen", true)
	self.S.OrderService:broadcast(player.UserId)
end

function PlotService:exitKitchen(player: Player)
	local refs = self:getTruck(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	player:SetAttribute("InKitchen", false)
	if refs and character then
		character:PivotTo(refs.exitCFrame)
	end
	if humanoid then
		humanoid.WalkSpeed = NORMAL_WALK_SPEED
	end
end

return PlotService
