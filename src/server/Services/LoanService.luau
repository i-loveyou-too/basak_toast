--!nonstrict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage:WaitForChild("Shared").Constants.Net)

local LoanService = {}

function LoanService:Init(S)
	self.S = S
end

function LoanService:Start()
	local remote = Net.get("Bank")
	local counter = workspace.BasakWorld.Town.Bank.LoanCounter
	local prompt = counter.ProximityPrompt

	local function atBank(player)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		return root and (root.Position - counter.Position).Magnitude <= prompt.MaxActivationDistance + 2
			and not player:GetAttribute("InKitchen")
	end

	local function sendState(player, result)
		local data = self.S.PlayerDataService:get(player)
		if not data then return end
		local loan = data.loan
		remote:FireClient(player, result, loan and loan.principal or 0, loan and loan.repaid or 0)
	end

	prompt.Triggered:Connect(function(player)
		if atBank(player) then sendState(player, "open") end
	end)

	remote.OnServerEvent:Connect(function(player, amount, expectedRepaid)
		if not atBank(player) then
			sendState(player, "tooFar")
			return
		end
		sendState(player, self.S.EconomyService:repayLoan(player, amount, expectedRepaid))
	end)
end

return LoanService
