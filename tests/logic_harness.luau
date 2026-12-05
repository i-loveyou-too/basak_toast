-- BASAK TOAST 로직 테스트 하네스 (Studio 밖에서 실행)
-- 최소 Roblox 목(mock)으로 순수 로직 모듈을 실행하는 테스트 하네스
local ROOT = ...
local readFile, compile = __readFile, __compile
local G = {}
local BASE = getfenv(1)

-- Color3 / Vector3 / Random 목
local Color3 = {}
Color3.__index = Color3
function Color3.new(r, g, b) return setmetatable({ R = r, G = g, B = b }, Color3) end
function Color3.fromRGB(r, g, b) return Color3.new(r / 255, g / 255, b / 255) end
function Color3.fromHex(h)
	return Color3.new(tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255)
end
function Color3:Lerp(o, a) return Color3.new(self.R + (o.R - self.R) * a, self.G + (o.G - self.G) * a, self.B + (o.B - self.B) * a) end
G.Color3 = Color3

local RandomMT = {}
RandomMT.__index = RandomMT
local seed = 1
function RandomMT:NextNumber(a, b)
	seed = (seed * 1103515245 + 12345) % 2147483648
	local x = seed / 2147483648
	if a then return a + (b - a) * x end
	return x
end
G.Random = { new = function() return setmetatable({}, RandomMT) end }

-- 가상 인스턴스 트리: 파일 경로 → 모듈
local function node(path, parent, name)
	local n = { __path = path, Parent = parent, Name = name, __children = {} }
	return setmetatable(n, {
		__index = function(t, k)
			local c = rawget(t, "__children")[k]
			if c then return c end
			-- 지연 생성: 폴더 또는 .luau 파일
			local child = node(path .. "/" .. k, t, k)
			rawget(t, "__children")[k] = child
			return child
		end,
	})
end

local cache = {}
local function vrequire(n)
	local p = rawget(n, "__path") .. ".luau"
	if cache[p] ~= nil then return cache[p] end
	local src = readFile(p)
	assert(src, "module not found: " .. p)
	local fn = compile(src, p)
	local env = setmetatable({ script = n, require = vrequire, game = G.game, workspace = G.workspace,
		Color3 = Color3, Random = G.Random, Vector3 = G.Vector3, CFrame = G.CFrame, Enum = G.Enum, task = G.task }, { __index = BASE })
	setfenv(fn, env)
	local result = fn()
	cache[p] = result
	return result
end

local shared = node(ROOT .. "/src/shared", nil, "Shared")
local serverRoot = node(ROOT .. "/src/server", nil, "Server")

-- game 목
local serverTime = 1000
G.workspace = { GetServerTimeNow = function() return serverTime end }
local services = {
	ReplicatedStorage = { WaitForChild = function(_, name) assert(name == "Shared"); return shared end },
	Players = { GetPlayerByUserId = function() return nil end, PlayerRemoving = { Connect = function() end } },
	RunService = { IsServer = function() return true end },
}
G.game = { GetService = function(_, name) return services[name] or {} end }
G.task = { delay = function() end }

local passed, failed = 0, 0
local function check(name, cond, detail)
	if cond then passed += 1 else failed += 1; print("FAIL: " .. name .. (detail and (" -> " .. tostring(detail)) or "")) end
end

-------------------------------------------------- Driving and parking boundaries
local Driving = vrequire(shared.Util.Driving)
check("axis accepts analog and endpoints", Driving.validAxis(-1) and Driving.validAxis(0.25) and Driving.validAxis(1))
check("axis rejects forged values", not Driving.validAxis(0/0) and not Driving.validAxis(math.huge)
	and not Driving.validAxis("1") and not Driving.validAxis(1.001))
check("gas eases from rest", Driving.speed(0, 1, 0.5) == 9.5)
check("forward speed capped", Driving.speed(0, 1, 15) == Driving.MaxSpeed)
check("reverse speed capped", Driving.speed(0, -1, 15) == -Driving.ReverseSpeed)
check("neutral brakes in both directions", Driving.speed(9, 0, 0.3) == 0 and Driving.speed(-9, 0, 0.3) == 0)
check("slow aligned approach", Driving.canPark(2, -5, 3.5, Driving.ParkAlignment))
check("moving too fast", not Driving.canPark(2.1, 0, 0, 1) and not Driving.canPark(-2.1, 0, 0, 1))
check("out of bay on both axes", not Driving.canPark(0, -5.1, 0, 1) and not Driving.canPark(0, 0, -3.6, 1))
check("backwards and sideways rejected", not Driving.canPark(0, 0, 0, -1) and not Driving.canPark(0, 0, 0, 0))
G.CFrame = { new = function(x, y, z) return { Position = { X = x, Y = y, Z = z } } end }
local World = vrequire(shared.Config.World)
for _, bay in World.Bays do
	check("bay uses its declared region " .. bay.id, World.regionAt(bay.cf.Position) == bay.region)
	check("bay indexed uniquely " .. bay.id, World.BayById[bay.id] == bay)
end
check("camper has matching home", World.BayById[World.CamperHomeBayId].kind == "Camper")
check("region seam does not leave a gap", World.regionAt({ X = -108.01, Z = 20 }) == "PineCamp"
	and World.regionAt({ X = -108, Z = 20 }) == "Town")
check("out of bounds blocked", World.regionAt({ X = 225, Z = 20 }) == nil and World.regionAt({ X = 0, Z = -50 }) == nil)

-------------------------------------------------- Doneness
local Doneness = vrequire(shared.Util.Doneness)
local bread = Doneness.profile("Bread", "a")
check("bread raw", Doneness.state(0, bread) == "Raw")
check("bread under", Doneness.state(2, bread) == "Undercooked")
check("bread perfect @5s", Doneness.state(5, bread) == "Perfect")
check("bread over", Doneness.state(8, bread) == "Overcooked")
check("bread burnt", Doneness.state(11, bread) == "Burnt")
check("egg side b profile", Doneness.profile("Egg", "b").perfectStart == 2.5)
local c0, c5, c12 = Doneness.color("Bread", 0, bread), Doneness.color("Bread", 5, bread), Doneness.color("Bread", 12, bread)
check("bread darkens", c0.R > c5.R and c5.R > c12.R, string.format("%.2f %.2f %.2f", c0.R, c5.R, c12.R))

-------------------------------------------------- Localize
local Localize = vrequire(shared.Localization.Localize)
check("ko lang", Localize.lang("ko-kr") == "ko")
check("en lang", Localize.lang("en-us") == "en")
check("args", Localize.get("ko-kr", "notify.orderTaken", { menu = "바삭 햄치즈" }) == "바삭 햄치즈 주문 접수!")
check("en fallback key", Localize.get("en-us", "menu.BasakEgg") == "Basak Egg")
check("money", Localize.money(1234567) == "1,234,567", Localize.money(1234567))
check("money small", Localize.money(300) == "300", Localize.money(300))
check("money neg", Localize.money(-12500) == "-12,500", Localize.money(-12500))
check("stars", Localize.stars(3) == "★★★☆☆")
-- 모든 en 키가 ko에도 있는지 / 반대도
local Strings = vrequire(shared.Localization.Strings)
for k in Strings.ko do check("en has " .. k, Strings.en[k] ~= nil) end
for k in Strings.en do check("ko has " .. k, Strings.ko[k] ~= nil) end

-------------------------------------------------- Menu
local Menu = vrequire(shared.Recipes.Menu)
local rng = G.Random.new()
local seen = {}
for _ = 1, 300 do seen[Menu.pickRandom(rng)] = true end
check("menu picks enabled only", seen.BasakBacon == nil)
check("menu picks both enabled", seen.BasakEgg and seen.BasakHamCheese)
local unlockedMenus = { BasakEgg = true, BasakHamCheese = true }
local newlyUnlocked = Menu.applyServedUnlocks(5, unlockedMenus)
check("bacon unlock at five sales", #newlyUnlocked == 1 and newlyUnlocked[1] == "BasakBacon" and unlockedMenus.BasakBacon)
check("unlock is one time", #Menu.applyServedUnlocks(6, unlockedMenus) == 0)
local unlockedSeen = {}
for _ = 1, 300 do unlockedSeen[Menu.pickRandom(rng, unlockedMenus)] = true end
check("unlocked menu enters orders", unlockedSeen.BasakBacon == true)
for id, item in Menu.Items do
	check("menu " .. id .. " bread ends", item.layers[1] == "Bread" and item.layers[#item.layers] == "Bread")
	check("menu " .. id .. " name key", Strings.ko[item.nameKey] ~= nil)
end

-------------------------------------------------- OrderService 정산
local OrderService = vrequire(serverRoot.Services.OrderService)
local earned = {}
local fakeData = { stats = { perfectToasts = 0 } }
OrderService:Init({
	EconomyService = { earnSale = function(_, p, pay, tip) table.insert(earned, { pay, tip }) end },
	PlayerDataService = { get = function() return fakeData end },
})
local player = { UserId = 7 }
check("lcs", OrderService._lcs({ "a", "b", "c", "d" }, { "a", "c", "d" }) == 3)

local function toast(kinds, q)
	local layers = {}
	for _, k in kinds do table.insert(layers, { kind = k, quality = q }) end
	return { kind = "WrappedToast", layers = layers }
end
local hc = Menu.Items.BasakHamCheese.layers

local t1 = OrderService:create(7, 1, "BasakHamCheese", serverTime + 60, 60)
check("ticket waiting", t1.status == "Waiting" and t1.number == 1)
check("cannot serve before accept", OrderService:serve(player, t1, toast(hc, 1)) == nil)
OrderService:accept(t1, serverTime + 120, 120)
serverTime += 30
local r1 = OrderService:serve(player, t1, toast(hc, 1))
check("perfect pay", r1 and r1.pay == 3200, r1 and r1.pay)
check("perfect tip", r1 and r1.tip == 1280, r1 and r1.tip)
check("perfect stars", r1 and r1.stars == 5)
check("double serve blocked", OrderService:serve(player, t1, toast(hc, 1)) == nil)
check("paid once", #earned == 1)

local t2 = OrderService:create(7, 2, "BasakHamCheese", serverTime + 60, 60)
OrderService:accept(t2, serverTime + 120, 120)
local r2 = OrderService:serve(player, t2, toast({ "Bread", "Egg", "Bread" }, 0.6))
check("wrong order flagged", r2 and not r2.correct, r2 and r2.accuracy)
check("wrong order reduced pay", r2 and r2.pay < 3200 and r2.pay % 100 == 0, r2 and r2.pay)
check("wrong order no tip", r2 and r2.tip == 0)

local t3 = OrderService:create(7, 3, "BasakEgg", serverTime + 60, 60)
OrderService:accept(t3, serverTime + 120, 120)
local other = { UserId = 99 }
check("other player cannot serve", OrderService:serve(other, t3, toast(Menu.Items.BasakEgg.layers, 1)) == nil)
OrderService:cancel(t3)
check("cancelled cannot serve", OrderService:serve(player, t3, toast(Menu.Items.BasakEgg.layers, 1)) == nil)
check("unwrapped rejected", (function()
	local t4 = OrderService:create(7, 4, "BasakEgg", serverTime + 60, 60)
	OrderService:accept(t4, serverTime + 120, 120)
	local raw = toast(Menu.Items.BasakEgg.layers, 1); raw.kind = "Toast"
	return OrderService:serve(player, t4, raw) == nil
end)())

-------------------------------------------------- EconomyService shift settlement
local EconomyService = vrequire(serverRoot.Services.EconomyService)
local financeData = {
	cash = 10000,
	stats = { served = 0, revenue = 0, tips = 0, ingredientsSpent = 0, netProfit = 0, shifts = 0 },
}
EconomyService:Init({
	PlayerDataService = {
		get = function() return financeData end,
		markDirty = function() end,
	},
})
EconomyService:beginShift(player)
EconomyService:earnSale(player, 3200, 800)
check("shift ingredient cost", EconomyService:spend(player, 500, "ingredient"))
EconomyService:recordWaste(player)
local shift = EconomyService:closeShift(player)
check("shift net is sales plus tips less food", shift and shift.net == 3500, shift and shift.net)
check("shift counters saved", financeData.stats.shifts == 1 and financeData.stats.tips == 800 and financeData.stats.ingredientsSpent == 500)
check("shift waste saved", financeData.stats.lastShift.wasted == 1)
check("shift cannot settle twice", EconomyService:closeShift(player) == nil)
EconomyService:beginShift(player)
check("new shift starts empty", EconomyService:netProfit(player) == 0)

print(string.format("logic tests: %d passed, %d failed", passed, failed))
return failed
