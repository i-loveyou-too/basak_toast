--!nonstrict
local Shop = require(script.Parent.Parent.Config.Shop)
local Channels = require(script.Parent.Parent.Config.OrderChannels)
local Layout = {}

-- 회전 0은 -Z를 바라본다.
local directions = { { 0, -1 }, { -1, 0 }, { 0, 1 }, { 1, 0 } }
local function integer(n, min, max)
	return type(n) == "number" and n >= min and n <= max and n % 1 == 0
end

function Layout.cells(item)
	local cells = { { item.x, item.z } }
	if Shop.Items[item.kind].long then
		local right = directions[(item.rotation + 3) % 4 + 1]
		table.insert(cells, { item.x + right[1], item.z + right[2] })
	end
	return cells
end

function Layout.key(x, z)
	return x + (z - 1) * Shop.Columns
end

local function inside(x, z, rows)
	return x >= 1 and x <= Shop.Columns and z >= 1 and z <= rows
end

local function search(plan, x, z, targetX, targetZ)
	local queue = { { x, z } }
	local origin = Layout.key(x, z)
	local previous = { [origin] = origin }
	local index = 1
	while queue[index] do
		local cell = queue[index]
		index += 1
		if cell[1] == targetX and cell[2] == targetZ then break end
		for _, d in directions do
			local nx, nz = cell[1] + d[1], cell[2] + d[2]
			if inside(nx, nz, plan.rows) then
				local key = Layout.key(nx, nz)
				if not previous[key] and not plan.occupied[key] then
					previous[key] = Layout.key(cell[1], cell[2])
					table.insert(queue, { nx, nz })
				end
			end
		end
	end
	return previous
end

function Layout.path(plan, x, z, targetX, targetZ)
	local previous = search(plan, x, z, targetX, targetZ)
	local key = Layout.key(targetX, targetZ)
	if not previous[key] then return nil end
	local path = {}
	while previous[key] ~= key do
		table.insert(path, 1, { (key - 1) % Shop.Columns + 1, math.floor((key - 1) / Shop.Columns) + 1 })
		key = previous[key]
	end
	return path
end

function Layout.plan(level, furniture)
	local rows = Shop.Levels[level].rows
	local plan = { rows = rows, occupied = {}, seats = {}, access = {}, devices = {} }
	for id, item in furniture do
		if item.x == nil then continue end
		if not integer(item.x, 1, Shop.Columns) or not integer(item.z, 1, rows)
			or not integer(item.rotation, 0, 3) then return nil, "bounds" end
		for _, cell in Layout.cells(item) do
			local x, z = cell[1], cell[2]
			if not inside(x, z, rows) or Shop.reserved(level, x, z) then return nil, "bounds" end
			local key = Layout.key(x, z)
			if plan.occupied[key] then return nil, "collision" end
			plan.occupied[key] = id
		end
	end
	local entryX, entryZ = Shop.entry(level)
	local reachable = search(plan, entryX, entryZ)
	for key = 1, rows * Shop.Columns do
		if not plan.occupied[key] and not reachable[key] then return nil, "route" end
	end
	for id, item in furniture do
		if item.x == nil then continue end
		if item.kind == "Table" then
			for dx = -1, 1 do
				for dz = -1, 1 do
					local x, z = item.x + dx, item.z + dz
					if inside(x, z, rows) and reachable[Layout.key(x, z)] then
						plan.access[id] = { x, z }
						break
					end
				end
				if plan.access[id] then break end
			end
			if not plan.access[id] then return nil, "route" end
			continue
		end
		local device = Channels.Devices[item.kind]
		if not device and item.kind ~= "Chair" and item.kind ~= "Pickup" and item.kind ~= "Return" then continue end
		for i = 0, 3 do
			local d = directions[((device and item.rotation or 0) + i) % 4 + 1]
			local x, z = item.x + d[1], item.z + d[2]
			if inside(x, z, rows) and reachable[Layout.key(x, z)] then
				plan.access[id] = { x, z }
				break
			end
		end
		if not plan.access[id] then return nil, "route" end
		if device and item.active ~= false then plan.devices[item.kind] = id end
		if item.kind == "Pickup" and (not plan.pickup or id < plan.pickup) then plan.pickup = id end
		if item.kind == "Return" and (not plan.returnStand or id < plan.returnStand) then plan.returnStand = id end
		if item.kind == "Chair" then
			local front = directions[item.rotation + 1]
			local x, z = item.x + front[1], item.z + front[2]
			local tableId = inside(x, z, rows) and plan.occupied[Layout.key(x, z)]
			if tableId and furniture[tableId].kind == "Table" then
				table.insert(plan.seats, { chair = id, tableId = tableId, x = item.x, z = item.z, rotation = item.rotation })
			end
		end
	end
	table.sort(plan.seats, function(a, b) return a.chair < b.chair end)
	return plan
end

return Layout
