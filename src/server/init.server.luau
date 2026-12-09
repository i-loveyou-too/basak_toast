--!nonstrict
-- BASAK TOAST 서버 진입점
-- 순서: 월드 생성 → 리모트 생성 → 서비스 Init (의존성 연결) → 서비스 Start (이벤트 연결)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Constants.Net)
local WorldBuilder = require(script.World.WorldBuilder)

local Services = script.Services

WorldBuilder.build()
Net.setup()

local S = {
	PlayerDataService = require(Services.PlayerDataService),
	EconomyService = require(Services.EconomyService),
	ProgressionService = require(Services.ProgressionService),
	LoanService = require(Services.LoanService),
	EquipmentService = require(Services.EquipmentService),
	ItemService = require(Services.ItemService),
	PlotService = require(Services.PlotService),
	ShopService = require(Services.ShopService),
	StaffService = require(Services.StaffService),
	OrderService = require(Services.OrderService),
	CookingService = require(Services.CookingService),
	CustomerService = require(Services.CustomerService),
	ShiftService = require(Services.ShiftService),
	InteractionService = require(Services.InteractionService),
	CoachService = require(Services.CoachService),
	CosmeticService = require(Services.CosmeticService),
	StudioDevService = require(Services.StudioDevService),
}

local ORDER = {
	"PlayerDataService",
	"EconomyService",
	"ProgressionService",
	"LoanService",
	"ItemService",
	"PlotService", -- 트럭 생성 (CookingService/CustomerService가 Start에서 사용)
	"ShopService",
	"OrderService",
	"CookingService",
	"CustomerService",
	"ShiftService",
	"StaffService",
	"EquipmentService",
	"InteractionService",
	"CoachService",
	"CosmeticService",
	"StudioDevService",
}

for _, name in ORDER do
	S[name]:Init(S)
end
for _, name in ORDER do
	if name ~= "PlotService" then
		S[name]:Start()
	end
end
-- 플레이어 접속 처리는 다른 서비스가 모두 준비된 뒤 시작한다
S.PlotService:Start()

print("[BASAK TOAST] 서버 준비 완료")
