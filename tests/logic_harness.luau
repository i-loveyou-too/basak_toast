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
		warn = print, Color3 = Color3, Random = G.Random, Vector3 = G.Vector3, CFrame = G.CFrame, Enum = G.Enum, task = G.task }, { __index = BASE })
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
local nextGuid = 0
local services = {
	HttpService = { GenerateGUID = function()
		nextGuid += 1
		return tostring(nextGuid)
	end },
	ReplicatedStorage = { WaitForChild = function(_, name) assert(name == "Shared"); return shared end },
	Players = { GetPlayerByUserId = function() return nil end, PlayerRemoving = { Connect = function() end } },
	RunService = { IsServer = function() return true end, IsStudio = function() return false end },
}
G.game = { GetService = function(_, name) return services[name] or {} end }
G.task = { delay = function() end }

local passed, failed = 0, 0
local function check(name, cond, detail)
	if cond then passed += 1 else failed += 1; print("FAIL: " .. name .. (detail and (" -> " .. tostring(detail)) or "")) end
end

-------------------------------------------------- Doneness
local Doneness = vrequire(shared.Util.Doneness)
local bread = Doneness.profile("Bread", "a")
check("bread raw", Doneness.state(0, bread) == "Raw")
check("bread under", Doneness.state(4, bread) == "Undercooked")
check("bread perfect @10s", Doneness.state(10, bread) == "Perfect")
check("bread over", Doneness.state(22, bread) == "Overcooked")
check("bread burnt", Doneness.state(33, bread) == "Burnt")
check("egg side b profile", Doneness.profile("Egg", "b").perfectStart == 3)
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
check("no menu unlocks at level 1", #Menu.applyLevelUnlocks(1, unlockedMenus) == 0)
local newlyUnlocked = Menu.applyLevelUnlocks(4, unlockedMenus)
check("level 4 unlocks ham egg then bacon in display order", #newlyUnlocked == 2 and newlyUnlocked[1] == "BasakHamEgg"
	and newlyUnlocked[2] == "BasakBacon" and unlockedMenus.BasakBacon and not unlockedMenus.BasakDeluxe)
check("unlock is one time", #Menu.applyLevelUnlocks(4, unlockedMenus) == 0)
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
local hcPrice = Menu.Items.BasakHamCheese.price
check("perfect pay", r1 and r1.pay == hcPrice, r1 and r1.pay)
check("perfect tip", r1 and r1.tip == math.floor(hcPrice * 0.4 / 10) * 10, r1 and r1.tip)
check("perfect stars", r1 and r1.stars == 5)
check("double serve blocked", OrderService:serve(player, t1, toast(hc, 1)) == nil)
check("paid once", #earned == 1)

local reordered = { "Bread", "Ham", "Cheese", "Egg", "Sauce", "Sauce", "Bread" }
check("reordered ingredients count as exact", Menu.accuracy(hc, reordered) == 1)
check("missing sauce lowers accuracy", Menu.accuracy(hc, { "Bread", "Ham", "Cheese", "Egg", "Sauce", "Bread" }) < 1)
local tOrder = OrderService:create(7, 20, "BasakHamCheese", serverTime + 60, 60)
OrderService:accept(tOrder, serverTime + 120, 120)
local rOrder = OrderService:serve(player, tOrder, toast(reordered, 1))
check("reordered ingredients receive full pay", rOrder and rOrder.accuracy == 1 and rOrder.pay == hcPrice)
do
	local Progression = vrequire(shared.Config.Progression)
	local tRaw = OrderService:create(7, 21, "BasakHamCheese", serverTime + 60, 60)
	OrderService:accept(tRaw, serverTime + 120, 120)
	local rRaw = OrderService:serve(player, tRaw, toast(hc, 0.2))
	check("raw or burnt toast earns less than a perfect one", rRaw and rRaw.pay < hcPrice
		and rRaw.pay == Progression.qualityPay(hcPrice, 0.2) and rRaw.pay >= hcPrice * Progression.QualityPay.Min - 10, rRaw and rRaw.pay)
	local tTut = OrderService:create(7, 22, "BasakEgg", nil, nil)
	tTut.tutorial = true
	OrderService:accept(tTut, nil, nil)
	local rTut = OrderService:serve(player, tTut, toast(Menu.Items.BasakEgg.layers, 0.2))
	check("tutorial order is never reduced by cooking quality", rTut and rTut.pay == Menu.Items.BasakEgg.price)
end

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

-------------------------------------------------- Equipment purchases and saved unlocks
do
	local Equipment = vrequire(shared.Config.Equipment)
	local EquipmentService = vrequire(serverRoot.Services.EquipmentService)
	local PlayerDataService = vrequire(serverRoot.Services.PlayerDataService)
	local attributes = {}
	local buyer = {
		UserId = 54,
		SetAttribute = function(_, k, v) attributes[k] = v end,
		GetAttribute = function(_, k) return attributes[k] end,
	}
	local saved = {
		schema = 3, cash = 30000, language = "en", stats = { served = 5 },
		unlocks = { menus = { BasakBacon = true }, eggMoldSlots = 1 },
		tutorial = { done = true },
	}
	PlayerDataService.store = {
		GetAsync = function() return saved end,
		UpdateAsync = function(_, _, apply) saved = apply() end,
	}
	local profile = PlayerDataService:load(buyer)
	check("schema 3 keeps progress and starts with stock equipment",
		profile.data.schema == 9 and profile.data.unlocks.menus.BasakBacon
		and profile.data.stats.served == 5 and profile.data.tutorial.done
		and attributes.EquipmentGriddle == false)
	check("older truck tutorial progress does not complete the shop tutorial",
		attributes.TutorialDone == true and attributes.ShopTutorialDone == false)
	local truck = { id = "Park" }
	local open, empty = false, true
	local applied = {}
	local S = {
		PlayerDataService = PlayerDataService,
		EconomyService = EconomyService,
		PlotService = { getTruck = function() return truck end },
		CustomerService = { isOpen = function() return open end },
		CookingService = {
			isGriddleEmpty = function() return empty end,
			applyEquipment = function(_, _, owned)
				for _, id in Equipment.Order do applied[id] = Equipment.capacity(owned, id) end
			end,
		},
	}
	EconomyService:Init(S)
	EquipmentService:Init(S)
	check("catalog rejects unknown or non-string gear", EquipmentService:buy(buyer, {}) == nil
		and EquipmentService:buy(buyer, "Fake") == nil)
	truck = nil
	check("purchase requires an assigned truck", EquipmentService:buy(buyer, "EggMolds") == nil)
	truck = { id = "Park" }
	open = true
	check("cannot buy during service", EquipmentService:buy(buyer, "EggMolds") == "storeOpen")
	open = false
	check("cannot buy with insufficient cash", EquipmentService:buy(buyer, "Griddle") == "noCash"
		and profile.data.cash == 30000)

	check("prep is charged before opening", EconomyService:spend(buyer, 650, "ingredient"))
	EconomyService:recordWaste(buyer)
	EconomyService:beginShift(buyer)
	EconomyService:earnSale(buyer, 3200, 1000)
	EconomyService:earnSale(buyer, 3200, 0)
	EconomyService:refund(buyer, 300)
	EconomyService:beginShift(buyer)
	local receipt = EconomyService:closeShift(buyer)
	check("receipt includes prep, refund, sales, tip and waste", receipt.revenue == 6400 and receipt.tips == 1000
		and receipt.ingredients == 350 and receipt.refunds == 300 and receipt.served == 2
		and receipt.wasted == 1 and receipt.net == 7050)
	check("receipt matches cash movement", profile.data.cash - 30000 == receipt.net)

	empty = false
	check("plate must be clear before resizing", EquipmentService:buy(buyer, "Griddle") == "emptyGriddle"
		and profile.data.cash == 37050 and not profile.data.unlocks.equipment.Griddle)
	empty = true
	check("trading profit pays for expanded plate", EquipmentService:buy(buyer, "Griddle") == "purchased"
		and profile.data.cash == 3050 and applied.Griddle == 8 and attributes.EquipmentGriddle)
	check("duplicate purchase never charges twice", EquipmentService:buy(buyer, "Griddle") == "owned"
		and profile.data.cash == 3050)

	local Reserve = vrequire(shared.Config.Economy).OperatingReserve
	profile.data.cash = 12000 + Reserve - 1
	check("optional purchase keeps the operating reserve", EquipmentService:buy(buyer, "EggMolds") == "noCash"
		and profile.data.cash == 12000 + Reserve - 1)
	check("ingredients may still use the last of the cash", EconomyService:spend(buyer, profile.data.cash, "ingredient")
		and profile.data.cash == 0)
	EconomyService:beginShift(buyer)
	EconomyService:closeShift(buyer)
	profile.data.cash = 30000 + Reserve
	empty = false
	check("equipment that preserves occupied slots installs independently",
		EquipmentService:buy(buyer, "EggMolds") == "purchased" and applied.EggMolds == 3
		and EquipmentService:buy(buyer, "Assembly") == "purchased" and applied.Assembly == 6)
	EconomyService:beginShift(buyer)
	check("equipment purchase is not an ingredient charge", EconomyService:closeShift(buyer).ingredients == 0)
	check("purchased equipment saves through player data", PlayerDataService:save(buyer))
	PlayerDataService.profiles[buyer] = nil
	local restored = PlayerDataService:load(buyer).data
	check("purchased equipment and balance restored", restored.cash == Reserve
		and attributes.EquipmentGriddle and attributes.EquipmentEggMolds and attributes.EquipmentAssembly)
	check("restored capacities", Equipment.capacity(restored.unlocks.equipment, "Griddle") == 8
		and Equipment.capacity(restored.unlocks.equipment, "EggMolds") == 3
		and Equipment.capacity(restored.unlocks.equipment, "Assembly") == 6)

	-- 실제 장비 설치·조리 루프에 필요한 파트/좌표만 모킹한다.
	local transform = { __mul = function(a, b) return { X = a.X + b.X } end }
	G.CFrame = {
		new = function(x) return setmetatable({ X = x }, transform) end,
		Angles = function() return {} end,
	}
	G.Vector3 = { new = function(x, y, z) return { X = x, Y = y, Z = z } end }
	G.Enum = { Material = { SmoothPlastic = 1 } }
	local CookingService = vrequire(serverRoot.Services.CookingService)
	local function part(x, enabled)
		return {
			CFrame = G.CFrame.new(x or 0), Size = G.Vector3.new(1, 1, 1), CanQuery = enabled == true,
			SetAttribute = function() end,
			GetAttribute = function() return 4 end,
		}
	end
	local stand = { FindFirstChild = function() return nil end }
	local ts = {
		slots = {}, molds = 1, moldCapacity = 2, butter = 0,
		refs = {
			griddleSkin = part(), griddleParts = { part(), part(), part() }, trayParts = { part(), part() },
			stations = { MoldRack = stand, PitcherHome = stand }, extraBoards = { part(), part() },
		},
	}
	CookingService.trucks.Park = ts
	for i = 1, 8 do
		local base = part(((i - 1) % 3 - 1) * 2, i <= 6)
		ts.slots[i] = { part = base, base = base.CFrame, enabled = i <= 6, sheen = part(), ts = ts }
	end
	ts.boards = { [4] = { part = ts.refs.extraBoards[1] } }
	local selectedBoard
	local useBoard = CookingService.useBoard
	CookingService.useBoard = function(_, _, _, board) selectedBoard = board end
	CookingService:handle(buyer, ts, ts.refs.extraBoards[1], "Board")
	check("locked assembly board refuses input", selectedBoard == nil)
	CookingService:applyEquipment("Park", restored.unlocks.equipment)
	check("wide plate grows and exposes cooking slots", ts.refs.griddleParts[2].Size.X > 6.2 and ts.refs.griddleSkin.Size.X == 7.04
		and ts.slots[7].part.CanQuery and ts.slots[8].part.CanQuery)
	check("rack adds an available mold while one is in use", ts.molds == 2 and ts.moldCapacity == 3)
	CookingService:handle(buyer, ts, ts.refs.extraBoards[1], "Board")
	check("installed assembly board uses existing board interaction", selectedBoard == ts.boards[4]
		and ts.refs.extraBoards[2].CanQuery)
	CookingService.useBoard = useBoard
	for _, slot in ts.slots do slot.item = { cook = { down = "a", a = 0 } } end
	CookingService:step(2)
	local cooking = 0
	for _, slot in ts.slots do
		if slot.enabled and slot.item.cook.a == 2 then cooking += 1 end
		slot.item = nil
	end
	check("eight installed slots cook independently at the same time", cooking == 8)
	CookingService:applyEquipment("Park", nil)
	check("next truck owner can start with stock geometry", not ts.slots[8].part.CanQuery
		and not ts.refs.extraBoards[1].CanQuery and ts.moldCapacity == 2)
	CookingService.trucks.Park = nil
end

-------------------------------------------------- Coach: 코치를 그대로 따라 하면 주문이 끝까지 완료되는지 시뮬레이션
do
	local Coach = vrequire(shared.Util.Coach)
	local Cooking = vrequire(shared.Config.Cooking)
	local COOK = { Bread = true, Egg = true, Ham = true, Bacon = true }
	local STACK = { Bread = true, Egg = true, Ham = true, Bacon = true, Cheese = true }

	local function simulate(menuId, opts)
		opts = opts or {}
		local st = { butter = 0, inKitchen = false, windowOpen = false, slots = {}, board = {}, molds = 2, pitcherOut = false,
			wrapWaiting = false, orders = {}, customers = {}, held = nil, served = nil, t = 0 }
		for i = 1, 6 do st.slots[i] = { index = i, butter = 0 } end
		local nextId, items, trace = 0, {}, {}
		local function newItem(kind)
			nextId += 1
			local it = { id = nextId, kind = kind, flips = 0 }
			if COOK[kind] then it.cook = { a = 0, b = 0, down = "a" } end
			items[nextId] = it
			return it
		end
		local function slotOf(it) for _, sl in st.slots do if sl.item == it then return sl end end end
		local function moldSlot(id) for _, sl in st.slots do if sl.moldId == id then return sl end end end
		local function state(it, side) return Doneness.state(it.cook[side], Doneness.profile(it.kind, side)) end
		local function burnt(it) return it.cook ~= nil and (state(it, "a") == "Burnt" or state(it, "b") == "Burnt") end
		local function snapshot()
			local s = { inKitchen = st.inKitchen, windowOpen = st.windowOpen, board = {}, slots = {}, orders = st.orders,
				customers = st.customers, molds = st.molds, pitcherOut = st.pitcherOut, wrapWaiting = st.wrapWaiting }
			for _, l in st.board do table.insert(s.board, l.kind) end
			for _, sl in st.slots do
				local e = { index = sl.index, butter = st.butter, moldId = sl.moldId }
				local it = sl.item
				if it then
					e.item = { id = it.id, kind = it.kind, flips = it.flips, downState = state(it, it.cook.down), inMold = it.inMold == true,
						set = it.kind ~= "Egg" or it.cook.a >= Cooking.EggSetTime, burnt = burnt(it) }
				end
				table.insert(s.slots, e)
			end
			local h = st.held
			if h then
				s.held = { kind = h.kind, fresh = (not h.cook) or (h.cook.a == 0 and h.cook.b == 0), burnt = burnt(h), layers = h.layers }
			end
			return s
		end
		local function tick(dt)
			st.t += dt
			for _, sl in st.slots do
				local it = sl.item
				if it and it.cook then it.cook[it.cook.down] += dt end
			end
		end
		local SRC = { BreadBin = "Bread", HamTray = "Ham", BaconTray = "Bacon", CheeseTray = "Cheese", ButterDish = "Butter" }
		local function act(a)
			local tg = a.targets[1]
			table.insert(trace, a.key .. (tg and tg.id and ("#" .. tg.id) or "") .. (st.held and ("[" .. st.held.kind .. "]") or ""))
			if not tg or a.passive then tick(0.5) return end
			local h = st.held
			if tg.kind == "door" then st.inKitchen = true
			elseif tg.kind == "window" then
				st.windowOpen = true
				table.insert(st.customers, { id = 1, state = "Ordering" })
			elseif tg.kind == "customer" then
				local c = st.customers[1]
				if c.state == "Ordering" then
					c.state = "Waiting"
					table.insert(st.orders, { id = 1, menuId = menuId, status = "Accepted", customerId = 1 })
				elseif h and h.kind == "WrappedToast" then
					st.served = h
					st.held = nil
				end
			elseif tg.kind == "station" then
				local n = tg.name
				if SRC[n] then
					if h and h.kind == SRC[n] then st.held = nil else assert(not h, "hands full at " .. n); st.held = newItem(SRC[n]) end
				elseif n == "PitcherHome" then
					if h then st.held = nil; st.pitcherOut = false else st.held = newItem("EggPitcher"); st.pitcherOut = true end
				elseif n == "MoldRack" then
					if h then st.held = nil; st.molds += 1 else st.held = newItem("EggMold"); st.molds -= 1 end
				elseif n == "SauceBottle" then table.insert(st.board, { kind = "Sauce", q = 1 })
				elseif n == "WrapStation" then
					if h and h.kind == "Toast" then h.kind = "WrappedToast" end
				elseif n == "Trash" then st.held = nil end
			elseif tg.kind == "slot" then
				local sl = st.slots[tg.index]
				if h.kind == "Butter" then st.butter = Cooking.ButterUses; st.held = nil
				elseif h.kind == "EggMold" then sl.moldId = h.id; st.held = nil
				elseif COOK[h.kind] then
					sl.item = h
					if h.kind == "Bread" and st.butter > 0 then h.buttered = true; st.butter -= 1 end
					st.held = nil
				end
			elseif tg.kind == "item" then
				local it = items[tg.id]
				if it.kind == "EggMold" then
					local sl = moldSlot(it.id)
					if h and h.kind == "EggPitcher" and not sl.item then
						local egg = newItem("Egg"); egg.inMold = true; sl.item = egg
						st.held = nil; st.pitcherOut = false -- 붓고 나면 계란물 통이 자동으로 제자리로
					else
						if sl.item then sl.item.inMold = false end
						sl.moldId = nil; st.molds += 1 -- 틀은 자동으로 거치대로
					end
				elseif it.flips == 0 then
					it.flips = 1; it.cook.down = it.cook.down == "a" and "b" or "a"
				else
					assert(not h, "pick with full hands")
					slotOf(it).item = nil; st.held = it
				end
			elseif tg.kind == "board" then
				if h and h.kind == "Toast" then return end
				if h and STACK[h.kind] then
					local q = 1
					if h.cook then
						q = (Doneness.score(state(h, "a")) + Doneness.score(state(h, "b"))) / 2
					end
					table.insert(st.board, { kind = h.kind, q = q }); st.held = nil
				elseif not h then
					local n = #st.board
					local breadCount = 0
					for _, layer in st.board do if layer.kind == "Bread" then breadCount += 1 end end
					if n >= 5 and st.board[1].kind == "Bread" and breadCount >= 2 then
						local layers, q = {}, {}
						for _, l in st.board do table.insert(layers, l.kind); table.insert(q, l.q) end
						st.held = { kind = "Toast", layers = layers, q = q }; st.board = {}
						st.orders[1].status = "Ready"
					else
						table.remove(st.board)
					end
				end
			end
			tick(opts.clickTime or 0.6)
		end
		for _ = 1, 400 do
			if st.served then break end
			act(Coach.next(snapshot(), Menu))
		end
		return st, trace
	end

	for _, menuId in { "BasakHamCheese", "BasakEgg", "BasakBacon" } do
		local st, trace = simulate(menuId)
		local served = st.served
		check("coach completes " .. menuId, served ~= nil, table.concat(trace, ","):sub(-400))
		if served then
			check("coach recipe exact " .. menuId, table.concat(served.layers, ",") == table.concat(Menu.Items[menuId].layers, ","), table.concat(served.layers, ","))
			local worst = 1
			for _, q in served.q do worst = math.min(worst, q) end
			check("coach cooked well " .. menuId, worst >= 0.6, table.concat(served.q, ",") .. " / " .. table.concat(trace, ","):sub(1, 900))
			check("coach time " .. menuId, st.t < 120, st.t)
		end
	end
	-- 느린 플레이어(클릭마다 2초)도 타지 않고 끝내는지
	local slow = simulate("BasakHamCheese", { clickTime = 2.0 })
	check("coach slow player completes", slow.served ~= nil)
	local _, fastTrace = simulate("BasakHamCheese")
	local butterCount = 0
	for _, k in fastTrace do if string.find(k, "takeButter", 1, true) then butterCount += 1 end end
	check("coach butters griddle once per toast", butterCount == 1, butterCount)
	if slow.served then
		local worst = 1
		for _, q in slow.served.q do worst = math.min(worst, q) end
		check("coach slow player not burnt", worst > 0, worst)
	end

	-- 상태별 단발 검사
	local base = { inKitchen = true, windowOpen = true, slots = {}, board = {}, orders = {}, customers = {}, molds = 2 }
	for i = 1, 6 do base.slots[i] = { index = i, butter = 0 } end
	check("coach enter first", Coach.next({ inKitchen = false }, Menu).key == "coach.enterTruck")
	check("coach open window", Coach.next({ inKitchen = true, windowOpen = false }, Menu).key == "coach.openWindow")
	check("coach wait customers", Coach.next(base, Menu).key == "coach.waitCustomers")
	local b2 = table.clone(base)
	b2.customers = { { id = 9, state = "Ordering" } }
	local r = Coach.next(b2, Menu)
	check("coach take order targets customer", r.key == "coach.takeOrder" and r.targets[1].id == 9)
	local b3 = table.clone(base)
	b3.orders = { { id = 1, menuId = "BasakEgg", status = "Accepted", customerId = 1 } }
	b3.board = { "Bread", "Egg" }
	check("coach accepts changed layer order", Coach.next(b3, Menu).key == "coach.sauce")
	local b4 = table.clone(base)
	b4.held = { kind = "Bread", fresh = false, burnt = true }
	b4.orders = b3.orders
	check("coach trash burnt", Coach.next(b4, Menu).key == "coach.trash")
	local b5 = table.clone(base)
	b5.orders = b3.orders
	b5.tray = { { index = 1 }, { index = 2 }, { index = 3 } }
	b5.held = { kind = "Egg", fresh = false, burnt = false }
	local park = Coach.next(b5, Menu)
	check("coach parks cooked ingredient off heat", park.key == "coach.parkExtraOnTray" and park.targets[1].index == 1)
	local b6 = table.clone(base)
	b6.orders = b3.orders
	b6.board = { "Bread", "Sauce" }
	b6.tray = { { index = 1, item = { id = 77, kind = "Egg", burnt = false } } }
	local take = Coach.next(b6, Menu)
	check("coach retrieves stored ingredient", take.key == "coach.takeFromTray" and take.targets[1].id == 77)
end

-------------------------------------------------- Fixed shop layout, purchases, and guest service
do
	local Shop = vrequire(shared.Config.Shop)
	local Layout = vrequire(shared.Util.ShopLayout)
	local furniture = {
		{ kind = "Table", x = 2, z = 3, rotation = 0 },
		{ kind = "Chair", x = 2, z = 4, rotation = 0 },
		{ kind = "Chair", x = 1, z = 3, rotation = 3 },
	}
	local plan = Layout.plan(1, furniture)
	check("two correctly facing chairs provide two seats", #plan.seats == 2 and plan.seats[2].tableId == 1)
	local path = Layout.path(plan, 4, 5, 2, 1)
	for _, cell in path do
		check("guest route uses empty cells", not plan.occupied[Layout.key(cell[1], cell[2])])
	end
	check("guest route reaches the service row", path[#path][1] == 2 and path[#path][2] == 1)
	furniture[2].rotation = 2
	check("chairs facing away do not count", #Layout.plan(1, furniture).seats == 1)
	furniture[2].rotation = 0
	furniture[4] = { kind = "Pickup", x = 1, z = 4, rotation = 0 }
	local _, collision = Layout.plan(1, furniture)
	check("counter footprint collides across both squares", collision == "collision")
	furniture[4].rotation, furniture[4].x = 3, 6
	local rotated = Layout.plan(1, furniture)
	check("rotated stand has a different footprint and accessible pickup",
		rotated and rotated.pickup == 4 and rotated.occupied[Layout.key(6, 5)] == 4 and rotated.access[4] ~= nil)
	furniture[4].x, furniture[4].z = 4, 4
	local _, reserved = Layout.plan(1, furniture)
	check("counter cannot block entrance", reserved == "bounds")
	furniture[4] = { kind = "Light", x = 1, z = 7, rotation = 0 }
	local _, outside = Layout.plan(1, furniture)
	check("extension opens new space", outside == "bounds" and Layout.plan(2, furniture) ~= nil)
	local wall = {}
	for x = 1, Shop.Columns do wall[x] = { kind = "Plant", x = x, z = 3, rotation = 0 } end
	local _, blocked = Layout.plan(1, wall)
	check("full wall blocks customer routes", blocked == "route")

	cache[ROOT .. "/src/server/World/ShopBuilder.luau"] = {
		setOwned = function(refs, owned) refs.owned = owned end,
		resize = function(refs, level) refs.renderedLevel = level end,
		renderFurniture = function() end,
	}
	local ShopService = vrequire(serverRoot.Services.ShopService)
	local EquipmentService = vrequire(serverRoot.Services.EquipmentService)
	local PlayerDataService = vrequire(serverRoot.Services.PlayerDataService)
	local saved = { schema = 4, cash = 100000, unlocks = { equipment = { Griddle = true } } }
	local attributes = {}
	local owner = {
		UserId = 88,
		SetAttribute = function(_, k, v) attributes[k] = v end,
		GetAttribute = function(_, k) return attributes[k] end,
	}
	PlayerDataService.store = {
		GetAsync = function() return saved end,
		UpdateAsync = function(_, _, apply) saved = apply() end,
	}
	local profile = PlayerDataService:load(owner)
	local data = profile.data
	local refs = { id = "ParkShop", owner = owner, isShop = true, ownerTag = {}, furnitureModels = {}, furniture = {
		ClearAllChildren = function() end,
	} }
	local active, open = nil, false
	local S = {
		PlayerDataService = PlayerDataService,
		ShopService = ShopService,
		CosmeticService = { apply = function() end, equipped = function() return nil end },
		EconomyService = EconomyService,
		PlotService = {
			trucks = { [refs.id] = refs },
			getTruck = function() return refs end,
			selectVenue = function(_, _, venue)
				if open then return "closeFirst" end
				active = venue
				attributes.VenueType = venue
				EconomyService:selectVenue(owner, venue)
				return "selected"
			end,
		},
		CustomerService = { isOpen = function() return open end },
		CookingService = { isGriddleEmpty = function() return true end, applyEquipment = function() end },
	}
	ShopService:Init(S)
	EquipmentService:Init(S)
	EconomyService:Init(S)
	ShopService:restore(refs, data.shop)
	local function manage(action, id, x, z)
		return ShopService:manage(owner, refs, data.shop, action, id, x, z)
	end
	check("schema 4 keeps truck upgrades and has no shop", data.shop.level == 0 and data.unlocks.equipment.Griddle
		and next(data.shop.equipment) == nil)
	check("can't select unowned shop", manage("select", "Shop") == "notOwned" and not active)
	local beforePurchase = data.cash
	local purchaseResult = manage("purchase")
	local afterPurchase = data.cash
	local duplicateResult = manage("purchase")
	check("shop purchase deducts cost once", purchaseResult == "saved"
		and afterPurchase == beforePurchase - Shop.Price and refs.owned
		and duplicateResult == "owned" and data.cash == afterPurchase)
	check("open venue prevents switching", (function()
		open = true
		local result = manage("select", "Shop")
		open = false
		return result == "closeFirst" and not active
	end)())
	EconomyService:spend(owner, 100, "ingredient")
	check("shop can become active and uses separate equipment",
		manage("select", "Shop") == "selected" and active == "Shop" and not attributes.EquipmentGriddle
		and EquipmentService:buy(owner, "EggMolds") == "purchased" and data.shop.equipment.EggMolds
		and not data.unlocks.equipment.EggMolds)
	EconomyService:spend(owner, 200, "ingredient")
	EconomyService:beginShift(owner)
	check("shop shift keeps only its own prep", EconomyService:closeShift(owner).ingredients == 200)
	manage("select", "Truck")
	EconomyService:beginShift(owner)
	check("truck prep survives switching venues", EconomyService:closeShift(owner).ingredients == 100)
	manage("select", "Shop")

	check("furniture is purchased into storage", manage("buy", "Table") == "saved" and data.shop.furniture[1].x == nil)
	check("placing furniture updates plan", manage("place", 1, 2, 3) == "saved" and refs.plan.occupied[Layout.key(2, 3)] == 1)
	manage("buy", "Chair")
	check("invalid coordinates do not mutate storage", manage("place", 2, 0 / 0, 4) == "bounds" and data.shop.furniture[2].x == nil)
	check("reject overlap without losing prior placement", manage("place", 2, 2, 3) == "collision" and data.shop.furniture[2].x == nil)
	check("chair placement unlocks service", manage("place", 2, 2, 4) == "saved" and #refs.plan.seats == 1)
	check("rotate then restore seat direction", manage("rotate", 2) == "saved" and #refs.plan.seats == 0
		and manage("rotate", 2) == "saved" and manage("rotate", 2) == "saved" and manage("rotate", 2) == "saved"
		and #refs.plan.seats == 1)
	check("recall keeps owned furniture", manage("remove", 2) == "saved" and data.shop.furniture[2].x == nil)
	check("blocked during service", (function()
		open = true
		local result = manage("place", 2, 2, 4)
		open = false
		return result == "closeFirst" and data.shop.furniture[2].x == nil
	end)())
	manage("place", 2, 2, 4)
	local diner = {}
	diner.seat = ShopService:reserve(refs, diner)
	refs.furnitureModels[1] = { prompt = {} }
	check("seat cannot be reserved twice", diner.seat ~= nil and ShopService:reserve(refs, {}) == nil)
	refs.dirty[1] = {}
	ShopService:refreshTable(refs, 1)
	check("occupied table cannot be cleaned", not refs.furnitureModels[1].prompt.Enabled)
	ShopService:releaseSeat(refs, diner)
	check("dirty table blocks reseating after guest leaves", ShopService:reserve(refs, {}) == nil
		and refs.furnitureModels[1].prompt.Enabled and manage("expand") == "cleanFirst")
	local location = setmetatable({ Magnitude = 1 }, { __sub = function(a) return a end })
	owner.Character = { FindFirstChild = function() return { Position = location } end }
	ShopService:clean({ UserId = 12 }, refs, 1, { Position = location })
	check("only the owner can clean", refs.dirty[1] ~= nil)
	ShopService:clean(owner, refs, 1, { Position = location })
	check("clean table can serve another guest", refs.dirty[1] == nil and ShopService:reserve(refs, {}) ~= nil)
	check("expansion keeps existing furniture", manage("expand") == "saved" and refs.renderedLevel == 2 and #refs.plan.seats == 1)
	local net = vrequire(shared.Constants.Net)
	local getRemote = net.get
	net.get = function() return { FireClient = function() end } end
	local beforeDevices = data.cash
	check("order devices are bought in the equipment shop only once",
		EquipmentService:buy(owner, "Kiosk") == "purchased" and EquipmentService:buy(owner, "Kiosk") == "owned"
		and EquipmentService:buy(owner, "DeliveryTablet") == "purchased" and data.cash == beforeDevices - 13000)
	net.get = getRemote
	check("stored kiosk is inactive until placed", not refs.plan.devices.Kiosk)
	check("devices share existing layout and accessibility checks",
		manage("place", 3, 2, 3) == "collision" and manage("place", 3, 1, 3) == "saved"
		and manage("place", 4, 7, 3) == "saved" and refs.plan.devices.Kiosk == 3 and refs.plan.devices.DeliveryTablet == 4)
	open = true
	check("devices cannot be toggled mid-shift", manage("toggleDevice", 3) == "closeFirst")
	open = false
	check("disabled kiosk stays placed but stops taking orders", manage("toggleDevice", 3) == "saved"
		and not refs.plan.devices.Kiosk and refs.plan.occupied[Layout.key(1, 3)] == 3)
	check("shop state saved", PlayerDataService:save(owner))
	PlayerDataService.profiles[owner] = nil
	local restored = PlayerDataService:load(owner).data
	ShopService:restore(refs, restored.shop)
	check("shop ownership, level, equipment and layout restore",
		refs.owned and refs.renderedLevel == 2 and #refs.plan.seats == 1
		and restored.shop.selected == "Shop" and restored.shop.equipment.EggMolds)
	check("purchased devices restore placement and on/off state", restored.shop.furniture[3].active == false
		and restored.shop.furniture[3].x == 1 and not refs.plan.devices.Kiosk and refs.plan.devices.DeliveryTablet == 4)
end

do
	local OrderService = vrequire(serverRoot.Services.OrderService)
	local payout = 0
	OrderService:Init({
		EconomyService = { earnSale = function() payout += 1 end },
		PlayerDataService = { get = function() return nil end },
	})
	local owner = { UserId = 91 }
	local dineIn = OrderService:create(owner.UserId, 1, "BasakEgg", 1100, 100, "DineIn")
	local takeout = OrderService:create(owner.UserId, 2, "BasakEgg", 1100, 100)
	OrderService:accept(dineIn, 1100, 100)
	OrderService:accept(takeout, 1100, 100)
	local wrapped = toast(Menu.Items.BasakEgg.layers, 1)
	local unwrapped = table.clone(wrapped)
	unwrapped.kind = "Toast"
	OrderService:markReady(owner)
	check("wrapping only marks a takeout order ready", takeout.status == "Ready" and dineIn.status == "Accepted")
	check("meal format validation leaves orders open", OrderService:serve(owner, dineIn, wrapped) == nil
		and OrderService:serve(owner, takeout, unwrapped) == nil and payout == 0)
	check("tray meal is served and paid once", OrderService:serve(owner, dineIn, unwrapped).correct
		and OrderService:serve(owner, dineIn, unwrapped) == nil and payout == 1)
	check("legacy truck order stays takeout and settles", takeout.fulfilment == "Takeout"
		and OrderService:serve(owner, takeout, wrapped).correct and payout == 2)
end

do
	local trace = {}
	local function step(name)
		table.insert(trace, name)
		return true
	end
	cache[ROOT .. "/src/server/Services/ShopCustomer.luau"] = {
		sit = function() return step("sit") end,
		move = function() return step("wait") end,
		arrive = function() return step("arrive") end,
		pickup = function() return step("pickup") end,
		carry = function(customer, _, tray)
			if tray then customer.carryTray = { Destroy = function() end } end
			step(tray and "tray" or "bag")
		end,
		eat = function() step("eat") end,
		exit = function() step("exit") end,
	}
	G.task.spawn = function(fn) fn() end
	G.task.wait = function() end
	local Customers = vrequire(serverRoot.Services.CustomerService)
	local Orders = vrequire(serverRoot.Services.OrderService)
	local owner = { UserId = 93, GetAttribute = function(_, key) return key == "TutorialDone" and true or nil end }
	local cf = setmetatable({}, { __mul = function(a) return a end })
	local refs = { id = "Shop", isShop = true, owner = owner, plan = {}, pickup = { CFrame = cf } }
	local store = { open = true, spots = {}, waiting = {} }
	Customers.stores[refs.id] = store
	local held, sales = nil, 0
	local S = {
		PlotService = { trucks = { [refs.id] = refs } },
		OrderService = Orders,
		PlayerDataService = { get = function() return nil end },
		EconomyService = { earnSale = function() sales += 1 end },
		ItemService = {
			getHeld = function() return held end,
			release = function() held = nil end,
			unregister = function() end,
		},
		ShopService = {
			plate = function() step("dirty") return {} end,
			releaseSeat = function(_, _, customer) if customer.seat then step("release") end end,
		},
	}
	Customers:Init(S)
	Orders:Init(S)
	local function serveGuest(id, fulfilment)
		table.clear(trace)
		local model = {
			Parent = true,
			SetAttribute = function() end,
			GetAttribute = function() return id end,
			GetPivot = function() return {} end,
			FindFirstChild = function() end,
			Destroy = function(self) self.Parent = nil end,
		}
		local guest = {
			id = id, owner = owner, truckId = refs.id, model = model, spot = 1, state = "Ordering",
			menuId = "BasakEgg", fulfilment = fulfilment, seat = fulfilment == "DineIn" and {} or nil,
			ticket = Orders:create(owner.UserId, id, "BasakEgg", 1100, 100, fulfilment),
		}
		store.spots[1] = guest
		Customers.byId[id] = guest
		Customers:onInteract(owner, { id = refs.id, refs = refs }, model)
		check(fulfilment .. " order accepted and ordering spot freed", guest.state == "Waiting"
			and guest.ticket.status == "Accepted" and store.spots[1] == nil)
		held = toast(Menu.Items.BasakEgg.layers, 1)
		held.kind = Orders.foodKind(fulfilment)
		held.model = { PivotTo = function() end, SetAttribute = function() end }
		Customers:pickup(owner, refs, guest.ticket.id)
		check(fulfilment .. " completed after pickup", guest.ticket.status == "Served" and not held and not store.pickup
			and not store.waiting[1] and not Customers.byId[id])
		return table.concat(trace, ",")
	end
	check("dine-in sequence seats guest then returns them to eat and leave a dirty table",
		serveGuest(101, "DineIn") == "sit,pickup,tray,sit,dirty,eat,exit,release")
	check("takeout sequence uses waiting area, bag, and exit", serveGuest(102, "Takeout") == "wait,pickup,bag,exit")
	check("guest service pays exactly once per order", sales == 2)

	local function kioskGuest(id, spot)
		return { owner = owner, id = id, truckId = refs.id, spot = spot, state = "KioskQueued", channel = "Kiosk",
			menuId = "BasakEgg", fulfilment = "Takeout", deadline = serverTime + 60,
			model = { Parent = true, SetAttribute = function() end, PivotTo = function() end,
				GetPivot = function() return { Position = { X = 1, Y = 1, Z = 1 } } end, FindFirstChild = function() end } }
	end
	local lookAt = G.CFrame.lookAt
	G.CFrame.lookAt = function() return {} end
	local first, second = kioskGuest(103, 2), kioskGuest(104, 1)
	refs.plan = { devices = { Kiosk = 1 }, access = { { 1, 2 } } }
	refs.furnitureModels = { { model = first.model } }
	store.spots = { second, first }
	store.waiting = { {}, {}, {} }
	Customers:tickKiosk(refs, store)
	check("kiosk holds its line while waiting area is full", first.state == "KioskQueued" and not first.ticket)
	store.waiting[3] = nil
	Customers:tickKiosk(refs, store)
	Customers:tickKiosk(refs, store)
	check("kiosk reserves waiting space for first arrival and creates one prepaid ticket",
		first.state == "Waiting" and first.ticket and first.ticket.prepaid and first.ticket.status == "Accepted"
		and store.waiting[3] == first and store.spots[2] == nil and not second.ticket and not store.kiosk)
	G.CFrame.lookAt = lookAt
end

-------------------------------------------------- Staff hiring, work reservations and shared orders
do
	local Staff = vrequire(shared.Config.Staff)
	local PlayerDataService = vrequire(serverRoot.Services.PlayerDataService)
	local EconomyService = vrequire(serverRoot.Services.EconomyService)
	local CookingService = vrequire(serverRoot.Services.CookingService)
	local Orders = vrequire(serverRoot.Services.OrderService)
	cache[ROOT .. "/src/server/World/StaffVisual.luau"] = {
		build = function()
			return {
				Parent = true,
				FindFirstChild = function() return nil end,
				SetAttribute = function() end,
				Destroy = function(model) model.Parent = nil end,
			}
		end,
	}
	local Service = vrequire(serverRoot.Services.StaffService)
	local Kitchen = vrequire(serverRoot.Services.StaffKitchen)
	local saved = { schema = 5, cash = 30000, shop = { level = 1 }, stats = { served = 7 } }
	local attributes = {}
	local owner = {
		UserId = 180,
		SetAttribute = function(_, k, v) attributes[k] = v end,
		GetAttribute = function(_, k) return attributes[k] end,
	}
	PlayerDataService.store = {
		GetAsync = function() return saved end,
		UpdateAsync = function(_, _, apply) saved = apply() end,
	}
	local data = PlayerDataService:load(owner).data
	local ts = { slots = {}, molds = 2, butter = 0, holdingSlots = {}, refs = { extraBoards = {} } }
	local refs = {
		id = "StaffVenue", owner = owner, staffHandoff = { Label = {} },
		local_ = function() return {} end,
	}
	CookingService.trucks[refs.id] = ts
	local opened, active = false, refs
	local core = {
		PlayerDataService = PlayerDataService,
		PlotService = { getTruck = function() return active end },
		CustomerService = { isOpen = function() return opened end },
		CosmeticService = { equipped = function() return nil end },
		EconomyService = EconomyService,
		CookingService = CookingService,
		OrderService = Orders,
	}
	Service:Init(core)
	Orders:Init(core)
	EconomyService:Init(core)
	check("schema 5 retains venue and stats and adds independent empty staff rosters",
		data.schema == 9 and data.shop.level == 1 and data.stats.served == 7
		and #data.staff.Truck.workers == 0 and #data.staff.Shop.workers == 0)
	check("staff caps depend on shop expansion and support server-side entitlements",
		Staff.capacity(false, 0, 0) == 2 and Staff.capacity(true, 1, 0) == 3
		and Staff.capacity(true, 2, 0) == 4 and Staff.capacity(true, 3, 2) == 8)
	check("cash purchase and truck cap", Service:manage(owner, refs, "hire") == "hired"
		and Service:manage(owner, refs, "hire") == "hired" and Service:manage(owner, refs, "hire") == "limit"
		and data.cash == 30000 - 2 * Staff.HireCost)
	check("cannot hire through another venue", Service:manage(owner, { isShop = true }, "hire") == nil)
	local record = data.staff.Truck.workers[1]
	check("duties can be assigned and removed individually", Service:manage(owner, refs, "role", 1, "Grill", true) == "assigned"
		and Service:manage(owner, refs, "role", 1, "Serve", true) == "assigned"
		and Service:manage(owner, refs, "role", 1, "Serve", false) == "assigned"
		and record.roles.Order and record.roles.Grill and not record.roles.Serve)
	check("reject unknown duty", Service:manage(owner, refs, "role", 1, "Fake", true) == nil)
	data.cash = Staff.ShiftWage
	opened = true
	EconomyService:beginShift(owner)
	Service:open(owner, refs)
	local state = Service.shifts[refs.id]
	check("open pays affordable workers once and leaves others off duty",
		data.cash == 0 and state.workers[1] ~= nil and state.workers[2] == nil and attributes.StaffOnDuty)
	check("partial payment starts a paid period",
		state.paidUntil and state.paidUntil > os.clock() and attributes.StaffPaidUntil == serverTime + Staff.ShiftMinutes * 60)
	local paidUntil = state.paidUntil
	check("no mid-shift dismissal", Service:manage(owner, refs, "fire", 2) == "closeFirst")
	data.cash = Staff.ShiftWage * 2
	check("pay retries unpaid workers only", Service:manage(owner, refs, "pay") == "paid"
		and Service:manage(owner, refs, "pay") == "paid" and data.cash == Staff.ShiftWage)
	check("retrying payment keeps the paid period deadline", state.paidUntil == paidUntil)
	local worker = state.workers[1]
	for _ = 1, 6 do Service:run(state, worker, "Grill", nil, nil, function(valid) return valid() end) end
	Service:run(state, worker, "Grill", nil, nil, function() return false end)
	check("successful duties earn per-duty XP and shorten task time", record.xp.Grill == 6
		and Staff.level(record.xp.Grill) == 2 and Staff.duration(record.xp.Grill) < Staff.duration(record.xp.Order))
	Service:close(refs.id)
	local summary = EconomyService:closeShift(owner)
	check("settlement subtracts wages once and removes shift NPCs", summary.wages == 2 * Staff.ShiftWage
		and summary.net == -summary.wages and data.stats.wages == summary.wages
		and not worker.model.Parent and not attributes.StaffOnDuty)
	opened = false
	check("dismissal frees employee slot", Service:manage(owner, refs, "fire", 2) == "fired"
		and #data.staff.Truck.workers == 1 and #data.staff.Shop.workers == 0)
	check("save staff data", PlayerDataService:save(owner))
	PlayerDataService.profiles[owner] = nil
	local restored = PlayerDataService:load(owner).data.staff.Truck.workers[1]
	check("training and assignments survive reload", restored.xp.Grill == 6 and restored.roles.Grill
		and restored.roles.Order and not restored.roles.Serve)

	local function part(attrs)
		return { CanQuery = true, GetAttribute = function(_, k) return attrs[k] end, SetAttribute = function() end }
	end
	for i = 1, 4 do ts.slots[i] = { enabled = true, part = part({ SlotIndex = i }) } end
	local ticket = Orders:create(owner.UserId, 1, "BasakEgg", 1100, 100, "DineIn")
	local other = Orders:create(owner.UserId, 2, "BasakEgg", 1100, 100, "Takeout")
	Orders:accept(ticket, 1100, 100)
	Orders:accept(other, 1100, 100)
	state = { owner = owner, refs = refs, ts = ts }
	local job = Kitchen.claim(state, ticket)
	local parts = Kitchen.missing(job)
	check("staff recipe derives both bread slices and egg from menu", table.concat(parts, ",") == "Bread,Egg,Bread")
	local slots = CookingService:reserveStaffSlots(ts, job, parts)
	check("reserved slots are exclusive and leave a free manual slot",
		#slots == 3 and CookingService:reserveStaffSlots(ts, {}, { "Bread", "Bread" }) == nil
		and not ts.slots[4].staffJob)
	check("batch pricing shares the ingredient cost and egg equipment availability",
		CookingService:staffBatchCost(ts, parts) == 1050)
	ts.pitcherOut = true
	check("staff cannot use the pitcher while the player holds it", CookingService:staffBatchCost(ts, parts) == nil)
	ts.pitcherOut = false
	local originalUseSlot = CookingService.useSlot
	local manualSlot
	CookingService.useSlot = function(_, _, _, slot) manualSlot = slot end
	CookingService:handle(owner, ts, ts.slots[1].part, "GriddleSlot")
	check("manual input cannot take a staff slot", not manualSlot)
	CookingService:handle(owner, ts, ts.slots[4].part, "GriddleSlot")
	check("manual input can use unreserved slots", manualSlot == ts.slots[4])
	CookingService.useSlot = originalUseSlot
	local board = { layers = {}, part = part({ BoardIndex = 0 }) }
	ts.boards = { [0] = board }
	check("board reservations exclude a second worker", CookingService:reserveStaffBoard(ts, job) == board
		and CookingService:reserveStaffBoard(ts, {}) == nil)
	local originalUseBoard = CookingService.useBoard
	local boardUsed = false
	CookingService.useBoard = function() boardUsed = true end
	CookingService:handle(owner, ts, board.part, "Board")
	check("manual input cannot use reserved assembly board", not boardUsed)
	CookingService:releaseStaffBoard(board)
	CookingService:handle(owner, ts, board.part, "Board")
	check("manual input resumes after the board is released", boardUsed)
	CookingService.useBoard = originalUseBoard
	PlayerDataService:get(owner).unlocks.menus.BasakBacon = true
	local raw = toast(Menu.Items.BasakEgg.layers, 1)
	raw.kind = "Toast"
	Orders:markCooking(owner)
	check("manual cooking marks only the unclaimed ticket", other.status == "Cooking" and ticket.status == "Accepted")
	check("unlinked player toast cannot double-serve the staff ticket", Orders:serve(owner, ticket, raw) == nil)
	raw.staffTicket = ticket.id
	check("a linked dish cannot be redirected to a different live ticket", not Orders:canServe(other, raw))
	check("linked dish settles the staff order exactly once", Orders:serve(owner, ticket, raw).correct
		and Orders:serve(owner, ticket, raw) == nil)
	check("the same served dish cannot be paid against a second order", not Orders:canServe(other, raw))
	local spare = toast(Menu.Items.BasakEgg.layers, 1)
	spare.staffTicket = ticket.id
	check("a completed ticket no longer reserves unserved food", Orders:canServe(other, spare))
end

do
	local Kitchen = vrequire(serverRoot.Services.StaffKitchen)
	local Orders = vrequire(serverRoot.Services.OrderService)
	local owner = { UserId = 182 }
	local function makeItem(kind)
		return { kind = kind, cook = { a = 0, b = 0, down = "a", flips = 0 }, model = {
			IsA = function() return false end, GetDescendants = function() return {} end,
			SetAttribute = function() end, PivotTo = function() end,
		} }
	end
	local slots = { {}, {}, {} }
	local made, totalPaid, wasted = {}, 0, 0
	local held, sold = nil, 0
	local S = {
		OrderService = Orders,
		PlayerDataService = { get = function() end },
		EconomyService = {
			spend = function(_, _, cost) totalPaid += cost return true end,
			recordWaste = function() wasted += 1 end,
			earnSale = function() sold += 1 end,
		},
		ItemService = {
			create = function(_, kind) return makeItem(kind) end,
			getHeld = function() return held end,
			release = function() held = nil end,
			hold = function(_, _, item) held = item end,
			destroy = function(_, item) item.destroyed = true end,
		},
	}
	S.CookingService = {
		startStaffBatch = function(_, _, _, reserved, kinds)
			for index, slot in reserved do slot.item = makeItem(kinds[index]) end
			return true
		end,
		liftStaffEgg = function() end,
		flip = function(_, _, item)
			item.cook.down = "b"
			item.cook.flips = 1
		end,
		releaseStaffSlot = function(_, _, slot, discard)
			local item = slot.item
			slot.item, slot.staffJob = nil, nil
			if discard then item.destroyed = true end
			return item
		end,
		pushLayer = function(_, _, _, ingredient, player)
			assert(player == owner)
			table.insert(made, ingredient.kind)
		end,
		finishToast = function()
			local meal = makeItem("Toast")
			meal.layers = {}
			for _, kind in made do table.insert(meal.layers, { kind = kind, quality = 1 }) end
			return meal
		end,
		beginWrap = function(_, _, _, item) assert(item.kind == "Toast") end,
		finishWrap = function(_, item) item.kind = "WrappedToast" end,
		releaseStaffBoard = function(_, board) board.staffJob = nil end,
	}
	Orders:Init(S)
	local refs = { staffHandoff = { CFrame = G.CFrame.new(0) }, itemsFolder = {} }
	local state = { owner = owner, refs = refs, ts = {} }
	local ticket = Orders:create(owner.UserId, 1, "BasakEgg", 1100, 100, "Takeout")
	Orders:accept(ticket, 1100, 100)
	local job = Kitchen.claim(state, ticket)
	job.slots = slots
	for _, slot in slots do slot.staffJob = job end
	local oldWait = G.task.wait
	G.task.wait = function()
		for _, slot in slots do
			if slot.item then
				local cook = slot.item.cook
				cook[cook.down] += 8
			end
		end
	end
	local valid = function() return true end
	check("staff batch flips and takes food off both cooked sides", Kitchen.grill(S, state, job, Kitchen.missing(job), valid, 0.5)
		and #job.parts == 3 and #Kitchen.missing(job) == 0 and job.parts[1].cook.flips == 1)
	job.board = { layers = {} }
	check("staff assembles the shared recipe", Kitchen.assemble(S, state, job, valid, 1)
		and table.concat(made, ",") == table.concat(Menu.Items.BasakEgg.layers, ",") and totalPaid == 0)
	check("staff pack prepares ticket for takeout", Kitchen.pack(S, state, job, valid, 1)
		and job.meal.kind == "WrappedToast" and ticket.status == "Ready")
	job.busy = "Pack"
	check("handoff blocks a competing transaction while staff is active",
		Kitchen.handoff(S, state, ticket.id) == "stationBusy" and not held)
	job.busy = nil
	check("player can collect the packed meal and free the staff pipeline", Kitchen.handoff(S, state, ticket.id) == "received"
		and held.kind == "WrappedToast" and not state.job and not ticket.staffClaim)
	local other = Orders:create(owner.UserId, 2, "BasakEgg", 1100, 100, "Takeout")
	Orders:accept(other, 1100, 100)
	check("handoff rejects transfers to the wrong order", Kitchen.handoff(S, state, other.id) == "wrongFood")
	check("player can return food for a server", Kitchen.handoff(S, state, ticket.id) == "delivered" and not held
		and state.job.meal.kind == "WrappedToast")
	job = state.job
	check("staff meal reaches existing payout", Orders:serve(owner, ticket, job.meal).correct and sold == 1)
	job.meal = nil
	Kitchen.discard(S, state)
	check("successful service leaves no false waste", wasted == 0 and not state.job and not ticket.staffClaim)
	local pending = Kitchen.claim(state, other)
	local unserved = makeItem("Bread")
	pending.parts[1] = unserved
	Kitchen.discard(S, state)
	check("cancel or close disposes of staged ingredients and releases the order", unserved.destroyed
		and wasted == 1 and not state.job and not other.staffClaim)
	G.task.wait = oldWait
end

-------------------------------------------------- Kiosk and Toast Dash share order IDs, food checks and settlement
do
	local Channels = vrequire(shared.Config.OrderChannels)
	local Delivery = vrequire(serverRoot.Services.DeliveryOrders)
	local Orders = vrequire(serverRoot.Services.OrderService)
	local Economy = vrequire(serverRoot.Services.EconomyService)
	local owner = { UserId = 380 }
	local data = { cash = 0, unlocks = { menus = { BasakEgg = true, BasakHamCheese = true } },
		stats = { served = 0, perfectToasts = 0, revenue = 0 } }
	local store = { open = true }
	local refs = { id = "TownShop", owner = owner, isShop = true, plan = { devices = { DeliveryTablet = 1 } },
		deliveryPickup = { CFrame = G.CFrame.new(0) }, itemsFolder = {} }
	local held, courier, destroyed
	local S = {
		OrderService = Orders,
		EconomyService = Economy,
		PlayerDataService = { get = function() return data end, markDirty = function() end },
		PlotService = { getTruck = function(_, player) return player == owner and refs or nil end },
		CustomerService = { stores = { [refs.id] = store }, buildCourier = function()
			courier = { Destroy = function(self) self.destroyed = true end }
			return courier
		end },
		ItemService = {
			release = function() held = nil end,
			unregister = function() end,
			destroy = function(_, food) destroyed = food end,
		},
	}
	Orders:Init(S)
	Economy:Init(S)
	Economy:beginShift(owner)
	local baseTime = serverTime
	Delivery.open(store, serverTime)
	Delivery.tick(S, refs, store, serverTime)
	check("tablet waits before generating first order", #Orders:list(owner.UserId) == 0)
	serverTime = store.nextDelivery
	Delivery.tick(S, refs, store, serverTime)
	local rejected = Orders:list(owner.UserId)[1]
	Delivery.request(S, { UserId = 381 }, "accept", rejected.id)
	check("another player cannot accept incoming delivery", rejected.status == "Waiting")
	Delivery.request(S, owner, "reject", rejected.id)
	check("decline closes only the pending delivery", rejected.status == "Rejected" and not rejected.prepaid)
	serverTime = store.nextDelivery
	Delivery.tick(S, refs, store, serverTime)
	local ticket = Orders:list(owner.UserId)[2]
	local walkup = Orders:create(owner.UserId, 1, "BasakEgg", nil, nil, "Takeout")
	local kiosk = Orders:create(owner.UserId, 2, "BasakEgg", nil, nil, "Takeout", "Kiosk")
	Orders:accept(walkup, nil, nil)
	check("kiosk prepayment is recorded exactly once beside counter orders", Orders:accept(kiosk, nil, nil)
		and not Orders:accept(kiosk, nil, nil) and kiosk.prepaid == Menu.Items.BasakEgg.price and not walkup.prepaid)
	Delivery.request(S, owner, "accept", ticket.id)
	local deadline = serverTime + Channels.Delivery.FulfilTime
	Delivery.request(S, owner, "accept", ticket.id)
	check("delivery acceptance starts its own deadline without crediting cash",
		ticket.deadline == deadline and ticket.prepaid == Menu.Items[ticket.menuId].price and data.cash == 0)
	local function packed(order)
		local food = toast(Menu.Items[order.menuId].layers, 1)
		food.model = { SetAttribute = function() end, PivotTo = function() end }
		return food
	end
	held = packed(ticket)
	check("delivery cannot be served across the counter before staging", Orders:serve(owner, ticket, held) == nil)
	local pendingPickup
	local spawn = G.task.spawn
	G.task.spawn = function(fn) pendingPickup = fn end
	local wrong = toast({ "Bread", "Bread" }, 1)
	check("delivery rejects incorrect packed meal", not Delivery.stage(S, owner, refs, ticket, wrong, true))
	local staged = held
	check("staging consumes held food once and reserves the courier slot", Delivery.stage(S, owner, refs, ticket, held, true)
		and held == nil and ticket.status == "AwaitingPickup" and store.delivery.food == staged
		and not Delivery.stage(S, owner, refs, ticket, staged, true) and data.cash == 0)
	check("staged delivery cannot be served to a different channel", Orders:serve(owner, kiosk, staged) == nil)
	pendingPickup()
	local fee = math.floor(Menu.Items[ticket.menuId].price * Channels.Delivery.FeeRate + 0.5)
	check("courier pickup credits the sale and charges the delivery fee once", ticket.status == "Served"
		and data.cash == data.stats.revenue - fee and data.stats.served == 1 and not store.delivery and courier.destroyed
		and Orders:serve(owner, ticket, staged) == nil)
	local result = Orders:serve(owner, kiosk, packed(kiosk))
	check("kiosk pickup settles its prepaid ticket without a delivery fee", result and result.fee == 0 and not kiosk.prepaid)
	local late = Orders:create(owner.UserId, nil, "BasakEgg", deadline, 100, "Takeout", "Delivery")
	Orders:accept(late, deadline, 100)
	local staffFood = packed(late)
	staffFood.staffTicket = late.id
	late.staffClaim = true
	Orders:staffStatus(late, "Cooking")
	Orders:staffStatus(late, "Ready")
	check("linked staff meal uses the same courier drop-off", Delivery.stage(S, owner, refs, late, staffFood, false))
	check("staging stops the delivery clock so the courier walk cannot fail the order",
		late.deadline == nil and late.readyAt == serverTime)
	serverTime = deadline + 30
	store.nextDelivery = serverTime + 1
	Delivery.tick(S, refs, store, serverTime)
	check("a staged delivery is not expired while the courier walks", late.status == "AwaitingPickup" and store.delivery ~= nil)
	pendingPickup()
	local lateFee = math.floor(Menu.Items[late.menuId].price * Channels.Delivery.FeeRate + 0.5)
	check("courier completes the staged delivery after the old deadline", late.status == "Served"
		and data.stats.served == 3 and not store.delivery)
	local expiring = Orders:create(owner.UserId, nil, "BasakEgg", serverTime + 10, 10, "Takeout", "Delivery")
	Orders:accept(expiring, serverTime + 10, 10)
	serverTime += 11
	Delivery.tick(S, refs, store, serverTime)
	check("an accepted delivery that was never staged still expires", expiring.status == "Cancelled" and not expiring.prepaid)
	local receipt = Economy:closeShift(owner)
	check("delivery fees reconcile cash, receipt, net profit and saved history",
		receipt.fees == fee + lateFee and receipt.net == data.cash and data.stats.fees == fee + lateFee)
	G.task.spawn = spawn
	serverTime = baseTime
end

-------------------------------------------------- Food truck loan
do
	local Loan = vrequire(shared.Config.Loan)
	local PlayerData = vrequire(serverRoot.Services.PlayerDataService)
	local Economy = vrequire(serverRoot.Services.EconomyService)
	Economy:Init({ PlayerDataService = PlayerData })
	local attributes = {}
	local borrower = {
		UserId = 85,
		SetAttribute = function(_, key, value) attributes[key] = value end,
		GetAttribute = function(_, key) return attributes[key] end,
	}
	local saved
	PlayerData.store = {
		GetAsync = function()
			if not saved then return nil end
			local loaded = table.clone(saved)
			if type(saved.loan) == "table" then loaded.loan = table.clone(saved.loan) end
			return loaded
		end,
		UpdateAsync = function(_, _, apply) saved = apply(saved) or saved end,
	}

	local data = PlayerData:load(borrower).data
	check("new profiles start with configured principal", data.loan.principal == Loan.Principal
		and data.loan.repaid == 0 and attributes.LoanRemaining == Loan.Principal)
	local otherSession = table.clone(borrower)
	PlayerData:load(otherSession)
	local cash = data.cash
	for _, invalid in { "1", 0, -1, 1.5, 0/0, math.huge, Loan.Principal + 1 } do
		check("invalid loan payment amount", Economy:repayLoan(borrower, invalid, 0) == "invalidAmount")
	end
	check("cannot repay beyond cash", Economy:repayLoan(borrower, cash + 1, 0) == "insufficientCash"
		and data.cash == cash and data.loan.repaid == 0)
	check("partial repayment changes cash and debt together", Economy:repayLoan(borrower, 1000, 0) == "repaid"
		and data.cash == cash - 1000 and attributes.LoanRemaining == Loan.Principal - 1000)
	check("duplicate payment is ignored", Economy:repayLoan(borrower, 1000, 0) == "updated" and data.cash == cash - 1000)
	check("repayment does not count as a shift expense", Economy:netProfit(borrower) == 0)
	check("partial loan saves", PlayerData:save(borrower))
	data = PlayerData:load(borrower).data
	check("cash and repayment reload together", data.cash == cash - 1000 and data.loan.repaid == 1000
		and Economy:repayLoan(borrower, 1000, 0) == "updated")
	local Reserve = vrequire(shared.Config.Economy).OperatingReserve
	Economy:earnSale(borrower, Loan.Principal - cash, 0)
	check("repayment cannot spend the operating reserve",
		Economy:repayLoan(borrower, Loan.Principal - 1000, 1000) == "insufficientCash"
		and data.cash == Loan.Principal - 1000 and data.loan.repaid == 1000)
	Economy:earnSale(borrower, Reserve, 0)
	check("payoff unlocks the reward and leaves ingredient money",
		Economy:repayLoan(borrower, Loan.Principal - 1000, 1000) == "paidOff"
		and data.cash == Reserve and attributes.LoanPaidOff and attributes.LoanRemaining == 0)
	check("payoff saves", PlayerData:save(borrower))
	check("an overlapping session cannot overwrite the saved cash or payoff",
		Economy:repayLoan(otherSession, 1000, 0) == "repaid" and not PlayerData:save(otherSession))
	data = PlayerData:load(borrower).data
	check("payoff reward persists and cannot be earned twice", attributes.LoanPaidOff
		and Economy:repayLoan(borrower, 1, data.loan.repaid) == "unavailable" and data.cash == Reserve)

	saved = { schema = 7, cash = 500 }
	check("existing player without loan keeps cash and owes nothing",
		PlayerData:load(borrower).data.loan == false and attributes.Cash == 500
		and attributes.LoanRemaining == 0 and not attributes.LoanPaidOff)
	saved.loan = { principal = 120000, repaid = 0, asset = "UsedSmallTruck" }
	check("legacy unplayed loan placeholder is removed", PlayerData:load(borrower).data.loan == false)
	check("loan exemption persists on reload", PlayerData:save(borrower) and PlayerData:load(borrower).data.loan == false)
	saved = { schema = 7, cash = 500, loan = { principal = 110000, repaid = 100 } }
	check("legacy recorded repayments preserve original terms",
		PlayerData:load(borrower).data.loan.repaid == 100 and attributes.LoanRemaining == 109900)
end

-------------------------------------------------- Cosmetics
do
	local buyer = { UserId = 241, Parent = services.Players, SetAttribute = function() end, GetAttribute = function() end }
	local dataService = vrequire(serverRoot.Services.PlayerDataService)
	local saved = { schema = 7, cash = 6500 } -- 꾸미기 구매 후 최소 영업 자금 1,500원이 남는다
	dataService.store = {
		GetAsync = function() return dataService.copy(saved) end,
		UpdateAsync = function(_, _, transform) saved = transform(dataService.copy(saved)) or saved end,
	}
	local economy = vrequire(serverRoot.Services.EconomyService)
	economy:Init({ PlayerDataService = dataService })
	local ownership, prompts = { Active = true, Owned = false }, 0
	services.MarketplaceService = {
		GetPassOwnershipAsync = function(_, player, pass)
			assert(player == buyer and pass == 2410)
			return ownership
		end,
		PromptGamePassPurchase = function(_, player, pass)
			assert(player == buyer and pass == 2410)
			prompts += 1
		end,
	}
	G.task.defer = function(fn) fn() end
	local cosmetics = setmetatable({ publish = function() end }, { __index = vrequire(serverRoot.Services.CosmeticService) })
	cosmetics:Init({
		PlayerDataService = dataService,
		EconomyService = economy,
		PlotService = { assignments = {}, getShopPlot = function() end, getTruck = function() end },
	})
	local session = {}
	cosmetics.sessions[buyer] = session
	local state = dataService:load(buyer).data
	local stale = table.clone(buyer)
	dataService:load(stale)
	check("legacy profile gets empty cosmetic history", next(state.cosmetics.cash) == nil and next(state.cosmetics.equipped) == nil)
	check("unowned cosmetics cannot be equipped", cosmetics:manage(buyer, session, "equip", "SageTruck") == "unowned")
	check("missing pass ID disables purchase", cosmetics:manage(buyer, session, "buy", "StaffSlot") == "disabled" and prompts == 0)
	check("cash purchase is charged once", cosmetics:manage(buyer, session, "buy", "SageTruck") == "purchased"
		and cosmetics:manage(buyer, session, "buy", "SageTruck") == "owned" and state.cash == 1500)
	check("stale profile cannot overwrite a cash purchase", not dataService:save(stale))
	check("cannot afford furniture theme", cosmetics:manage(buyer, session, "buy", "SageFurniture") == "noCash")
	cosmetics:manage(buyer, session, "equip", "SageTruck")
	state = dataService:load(buyer).data
	check("purchase and equipped skin survive reload", state.cash == 1500 and state.cosmetics.cash.SageTruck.price == 5000
		and state.cosmetics.equipped.Truck == "SageTruck")
	cosmetics:manage(buyer, session, "unequip", "SageTruck")
	check("unequip survives reload", dataService:load(buyer).data.cosmetics.equipped.Truck == nil)

	cosmetics.passIds.StaffSlot = 2410
	cosmetics.sessions[stale] = {}
	dataService.profiles[stale].canSave = false
	check("data outage blocks purchase prompts", cosmetics:manage(stale, cosmetics.sessions[stale], "buy", "StaffSlot") == "offline"
		and prompts == 0)
	check("trial alone cannot grant staff slot", cosmetics:verifyPass(buyer, session, "StaffSlot") == false
		and dataService:get(buyer).cosmetics.passes.StaffSlot == nil)
	cosmetics:manage(buyer, session, "buy", "StaffSlot")
	check("open purchase prompt blocks repeated prompts", cosmetics:manage(buyer, session, "buy", "StaffSlot") == "pending" and prompts == 1)
	ownership = { Owned = true, Active = true }
	check("verified pass grants permanent staff slot", cosmetics:verifyPass(buyer, session, "StaffSlot") == true)
	local grant = dataService:get(buyer).cosmetics.passes.StaffSlot
	check("repeated verification preserves the same grant", cosmetics:verifyPass(buyer, session, "StaffSlot") == true
		and dataService:get(buyer).cosmetics.passes.StaffSlot == grant)
	state = dataService:load(buyer).data
	check("verified pass persists", state.cosmetics.passes.StaffSlot.passId == 2410)
	state.cosmetics.passes.StaffSlot = nil
	dataService:save(buyer)
	state = dataService:load(buyer).data
	check("stale profile save preserves verified pass history", state.cosmetics.passes.StaffSlot.passId == 2410)

	local staff = setmetatable({ S = { PlayerDataService = dataService } }, { __index = vrequire(serverRoot.Services.StaffService) })
	local _, truckCap = staff:roster(buyer, {})
	state.shop.level = 1
	local _, shopCap = staff:roster(buyer, { isShop = true })
	check("staff pass adds exactly one slot per venue", truckCap == 3 and shopCap == 4)
	check("live server rejects the Studio commands", not cosmetics:studioAction(buyer, "unlockCosmetics"))
	services.RunService.IsStudio = function() return true end
	local liveFlag = false
	G.game.GetAttribute = function() return liveFlag end
	local modulePath = ROOT .. "/src/server/Services/PlayerDataService.luau"
	cache[modulePath] = nil
	local studioData, studioSaved
	services.DataStoreService = {
		GetDataStore = function(_, name)
			assert(name == "BasakToast_PlayerData_Studio")
			return {
				GetAsync = function(_, key)
					assert(key == "studio_player_241")
					return studioSaved and studioData.copy(studioSaved)
				end,
				UpdateAsync = function(_, key, apply)
					assert(key == "studio_player_241")
					studioSaved = apply(studioSaved) or studioSaved
				end,
			}
		end,
	}
	studioData = vrequire(serverRoot.Services.PlayerDataService)
	studioData:Init({})
	studioData:load(buyer)
	cosmetics.S.PlayerDataService = studioData
	cosmetics.sessions[buyer] = {}
	session = cosmetics.sessions[buyer]
	liveFlag = true
	check("Studio live-mode flag blocks grants", not cosmetics:studioAction(buyer, "unlockStaffSlot"))
	liveFlag = false
	check("Studio blocks Robux until simulation is enabled",
		cosmetics:manage(buyer, session, "buy", "BerryTruck") == "disabled")
	cosmetics:studioAction(buyer, "mockRobux")
	check("Studio simulates an individual Robux purchase without a prompt or charge",
		cosmetics:manage(buyer, session, "buy", "BerryTruck") == "purchased"
		and studioData:get(buyer).cosmetics.passes.BerryTruck.mock
		and studioData:get(buyer).cash == 30000 and prompts == 1)
	cosmetics:studioAction(buyer, "unlockCosmetics")
	cosmetics:studioAction(buyer, "unlockStaffSlot")
	state = studioData:load(buyer).data
	check("Studio grants persist only in the Studio store",
		state.cosmetics.cash.SageTruck.mock and state.cosmetics.passes.StaffSlot.mock
		and saved.cosmetics.passes.BerryTruck == nil)
	cosmetics:manage(buyer, session, "equip", "SageTruck")
	cosmetics:studioAction(buyer, "resetCosmetics")
	state = studioData:load(buyer).data
	check("Studio reset clears paid and free history and equipped skins after reload",
		not next(state.cosmetics.cash) and not next(state.cosmetics.passes) and not next(state.cosmetics.equipped))
	services.RunService.IsStudio = function() return false end
	cache[modulePath] = dataService

end

-------------------------------------------------- Progression (UX renewal)
do
	local Progression = vrequire(shared.Config.Progression)
	local Settings = vrequire(shared.Config.Settings)
	local Equipment = vrequire(shared.Config.Equipment)
	local Channels = vrequire(shared.Config.OrderChannels)
	check("level 1 starts with zero xp", Progression.levelFromXp(0) == 1)
	local l, rest, nextXp = Progression.levelFromXp(Progression.XpToNext[1] + 5)
	check("first threshold reaches level 2 with remainder", l == 2 and rest == 5 and nextXp == Progression.XpToNext[2])
	local total = 0
	for _, need in Progression.XpToNext do total += need end
	local maxLevel, _, maxNext = Progression.levelFromXp(total + 99999)
	check("level caps at max with no next requirement", maxLevel == Progression.MaxLevel and maxNext == nil)
	local increasing = true
	for i = 2, #Progression.XpToNext do
		if Progression.XpToNext[i] <= Progression.XpToNext[i - 1] then increasing = false end
	end
	check("xp curve gets longer every level", increasing)
	local perfect = Progression.saleXp(1, 1, Menu.Items.BasakHamCheese.layers)
	local sloppy = Progression.saleXp(0.3, 1, Menu.Items.BasakHamCheese.layers)
	local simple = Progression.saleXp(1, 1, Menu.Items.BasakEgg.layers)
	check("better cooking and harder menus give more xp", perfect > sloppy and perfect > simple and sloppy > 0)
	check("wrong order still gives a little xp", Progression.saleXp(1, 0.4, hc) == Progression.Xp.WrongOrder)
	check("quality pay is full price at full quality and never below the minimum",
		Progression.qualityPay(3000, 1) == 3000 and Progression.qualityPay(3000, Progression.QualityPay.Full) == 3000
		and Progression.qualityPay(3000, 0) == math.floor(3000 * Progression.QualityPay.Min / 10 + 0.5) * 10)
	for _, id in Menu.DisplayOrder do
		local item = Menu.Items[id]
		local cost = 0
		for _, kind in item.layers do cost += vrequire(shared.Config.Cooking).IngredientCost[kind] or 0 end
		check("worst quality " .. id .. " still covers ingredient cost", Progression.qualityPay(item.price, 0) > cost)
	end
	check("start reputation gives neutral tips and spawn rate",
		math.abs(Progression.tipMultiplier(nil) - 1) < 1e-6 and math.abs(Progression.spawnMultiplier(nil) - 1) < 1e-6)
	check("high reputation increases tips and visits", Progression.tipMultiplier(5) > 1 and Progression.spawnMultiplier(5) < 1)
	check("reputation moves toward new stars and stays in range",
		Progression.nextReputation(3, 5) > 3 and Progression.nextReputation(1, 1) == 1 and Progression.nextReputation(5, 5) == 5)
	for level, reward in Progression.Rewards do
		if reward.menu then
			check("menu reward " .. reward.menu .. " matches menu unlock level", Menu.Items[reward.menu].unlockLevel == level)
		end
		if reward.feature then
			check("feature reward " .. reward.feature .. " matches feature level", Progression.Features[reward.feature] == level)
		end
	end
	for id in Equipment.Items do check("equipment " .. id .. " has a level gate", Progression.Features[id] ~= nil) end
	for id in Channels.Devices do check("device " .. id .. " has a level gate", Progression.Features[id] ~= nil) end
	check("tutorial uses the simplest menu", #Menu.Items[Progression.TutorialMenu].layers
		<= #Menu.Items.BasakHamCheese.layers and Menu.Items[Progression.TutorialMenu].enabled)
	for _, key in { "Staff", "EggMolds", "Shop", "Assembly", "Kiosk", "Griddle", "DeliveryTablet" } do
		check("feature label " .. key, Strings.ko["feature." .. key] ~= nil)
	end

	local clean = Settings.sanitize({ sensitivity = 1.5, invertX = true, invertY = "yes", zoom = 3, extra = 1 })
	check("settings keep valid values and drop invalid ones", clean.sensitivity == 1.5 and clean.invertX == true
		and clean.invertY == false and clean.zoom == 3 and clean.extra == nil)
	check("settings reject unknown sensitivity and fractional zoom",
		Settings.sanitize({ sensitivity = 7, zoom = 1.5 }).sensitivity == 1 and Settings.sanitize({ zoom = 1.5 }).zoom == 2)
	check("settings reject non tables", Settings.sanitize("x").zoom == 2)

	local ProgressionService = vrequire(serverRoot.Services.ProgressionService)
	local Net = vrequire(shared.Constants.Net)
	local fired = {}
	local realGet = Net.get
	Net.get = function(name) return { FireClient = function(_, _, kind, payload) table.insert(fired, { name, kind, payload }) end } end
	local attrs = {}
	local p = { UserId = 501, SetAttribute = function(_, k, v) attrs[k] = v end, GetAttribute = function(_, k) return attrs[k] end }
	local pdata = { cash = 5000, stats = { served = 0 }, unlocks = { menus = { BasakEgg = true, BasakHamCheese = true } },
		tutorial = { done = true, coachAuto = true } }
	ProgressionService:Init({ PlayerDataService = { get = function() return pdata end, markDirty = function() end } })
	ProgressionService.migrate(pdata)
	check("new progress starts at zero xp", pdata.progress.xp == 0 and pdata.progress.reputation == Progression.Reputation.Start)
	attrs.CoachEnabled = true
	local gained, levels = ProgressionService:award(p, { quality = 1, accuracy = 1, stars = 5 }, "BasakHamCheese")
	check("sale awards xp and publishes level attributes", gained > 0 and attrs.Level == 1 and attrs.LevelXp == gained)
	for _ = 1, 5 do
		gained, levels = ProgressionService:award(p, { quality = 1, accuracy = 1, stars = 5 }, "BasakHamCheese")
		if #levels > 0 then break end
	end
	check("level up pays reward and unlocks the level 2 menu", #levels == 1 and levels[1] == 2
		and pdata.cash == 5000 + Progression.Rewards[2].cash and pdata.unlocks.menus.BasakHamEgg == true)
	check("level up is announced once", #fired == 1 and fired[1][2] == "levelUp" and fired[1][3].level == 2)
	for _ = 1, Progression.CoachPracticeSales do
		ProgressionService:award(p, { quality = 1, accuracy = 1, stars = 5 }, "BasakEgg")
	end
	check("practice coach turns off after configured sales", pdata.tutorial.coachAuto == false and attrs.CoachEnabled == false)
	check("high stars raise reputation", pdata.progress.reputation > Progression.Reputation.Start)
	local veteran = { stats = { served = 40 }, unlocks = { menus = { BasakEgg = true } } }
	ProgressionService.migrate(veteran)
	local vLevel = Progression.levelFromXp(veteran.progress.xp)
	check("legacy players get xp from past sales and matching menu unlocks", vLevel > 3
		and veteran.unlocks.menus.BasakHamEgg == true and (vLevel < 4 or veteran.unlocks.menus.BasakBacon == true))
	check("idle owner detection", (function()
		ProgressionService:touch(p)
		local fresh = not ProgressionService:isIdle(p)
		ProgressionService.lastActive[p] = os.clock() - Progression.Idle.Seconds - 1
		return fresh and ProgressionService:isIdle(p) and attrs.OwnerAway == true
	end)())
	Net.get = realGet
end

print(string.format("logic tests: %d passed, %d failed", passed, failed))
return failed
