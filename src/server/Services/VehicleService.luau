--!nonstrict
-- The server owns seats, vehicle transforms and parking reservations.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared.Config.World)
local Driving = require(Shared.Util.Driving)
local Net = require(Shared.Constants.Net)
local Feedback = require(script.Parent.Parent.Util.Feedback)
local TruckBuilder = require(script.Parent.Parent.World.TruckBuilder)
local CamperBuilder = require(script.Parent.Parent.World.CamperBuilder)
local WorldPrompt = require(script.Parent.Parent.World.WorldPrompt)

local VehicleService = {}
local STEP = 1 / 20
local INPUT_TIMEOUT = 0.35

local function rider(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root then
		return humanoid, root
	end
	return nil, nil
end

function VehicleService:assignBay(vehicle, bay)
	if vehicle.bay then
		self.occupied[vehicle.bay.id] = nil
	end
	vehicle.bay = bay
	if bay then
		self.occupied[bay.id] = vehicle
	end
	vehicle.model:SetAttribute("ParkingBayId", if bay then bay.id else "")
	vehicle.model:SetAttribute("ServiceZoneId", if bay then bay.zone or "" else "")
end

function VehicleService:move(vehicle, cf)
	if vehicle.refs then
		TruckBuilder.move(vehicle.refs, cf)
	else
		vehicle.model:PivotTo(cf)
	end
end

function VehicleService:register(model, bay, refs)
	local vehicle = {
		model = model, refs = refs, kind = bay.kind,
		speed = 0, throttle = 0, steer = 0, updated = -math.huge, lastAction = -math.huge,
		body = if refs then Vector3.new(25, 10, 14) else Vector3.new(20, 8, 9),
		center = if refs then CFrame.new(1.5, 5.25, 1.6) else CFrame.new(0, 4.25, 0),
	}
	local seat = Instance.new("Seat")
	seat.Name = "DriverSeat"
	seat.Size = Vector3.new(1.8, 0.55, 1.8)
	seat.CFrame = model:GetPivot() * CFrame.new(if refs then 10.8 else 6.2, 2.4, -1.4) * CFrame.Angles(0, -math.pi / 2, 0)
	seat.Anchored = true
	seat.CanCollide = false
	seat.CanQuery = false
	seat.CanTouch = false
	seat.Transparency = 1
	seat.Parent = model
	vehicle.seat = seat
	table.insert(self.vehicles, vehicle)
	self:assignBay(vehicle, bay)

	local prompt = WorldPrompt.add(seat, "world.drive", if refs then "world.foodTruck" else "world.camper", Enum.KeyCode.F)
	prompt.Triggered:Connect(function(player)
		local humanoid, root = rider(player)
		if not humanoid or not WorldPrompt.near(root, seat) or humanoid.SeatPart or vehicle.driver or seat.Occupant
			or player:GetAttribute("InKitchen") or self.byDriver[player] then
			return
		end
		if refs and refs.owner ~= player then
			return Feedback.notify(player, "notify.notYourTruck", nil, "bad")
		end
		if refs and (self.S.CustomerService:isOpen(refs.id) or self.S.CustomerService:hasCustomers(refs.id)) then
			return Feedback.notify(player, "world.closeFirst", nil, "info")
		end
		if refs and self.S.ItemService:isBusy(player) then
			return
		end
		vehicle.driver, self.byDriver[player] = player, vehicle
		vehicle.updated, vehicle.lastAction = -math.huge, -math.huge
		prompt.Enabled = false
		seat:Sit(humanoid)
		player:SetAttribute("Driving", true)
		task.delay(0.35, function()
			if vehicle.driver == player and seat.Occupant ~= humanoid then
				self:stop(vehicle)
			end
		end)
	end)
	vehicle.prompt = prompt
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		if vehicle.driver and not seat.Occupant then
			self:stop(vehicle)
		end
	end)
	return vehicle
end

function VehicleService:Init(services)
	self.S = services
	self.vehicles, self.occupied, self.byDriver, self.food = {}, {}, {}, {}
	for _, refs in services.PlotService.trucks do
		local bay = assert(World.BayById[refs.id], "Missing starting bay for " .. refs.id)
		self.food[refs.id] = self:register(refs.model, bay, refs)
	end
	local camperBay = assert(World.BayById[World.CamperHomeBayId], "Missing camper starting bay")
	local camper = CamperBuilder.build(camperBay.cf, workspace:WaitForChild("BasakWorld"))
	self.camper = self:register(camper, camperBay, nil)
end

function VehicleService:stop(vehicle)
	local player = vehicle.driver
	if not player then
		return
	end
	local humanoid, root = rider(player)
	self.byDriver[player], vehicle.driver = nil, nil
	vehicle.speed, vehicle.throttle, vehicle.steer = 0, 0, 0
	vehicle.prompt.Enabled = true
	player:SetAttribute("Driving", false)
	if humanoid and humanoid.SeatPart == vehicle.seat then
		humanoid.Sit = false
		local weld = vehicle.seat:FindFirstChild("SeatWeld")
		if weld then weld:Destroy() end
	end
	if root and (root.Position - vehicle.seat.Position).Magnitude < 8 then
		local origin = vehicle.model:GetPivot()
		for _, side in { -1, 1 } do
			local destination = origin * CFrame.new(if vehicle.refs then 8 else 5, 3.4, side * 9)
			local check = RaycastParams.new()
			check.FilterType = Enum.RaycastFilterType.Exclude
			check.FilterDescendantsInstances = { vehicle.model, player.Character }
			check.RespectCanCollide = true
			if not workspace:Raycast(root.Position, destination.Position - root.Position, check) then
				player.Character:PivotTo(destination)
				root.AssemblyLinearVelocity = Vector3.zero
				break
			end
		end
	end
end

function VehicleService:isServiceParked(truckId)
	local vehicle = self.food[truckId]
	return vehicle ~= nil and vehicle.bay ~= nil and vehicle.driver == nil
end

function VehicleService:returnTruck(truckId)
	local vehicle = self.food[truckId]
	if not vehicle then return end
	self:stop(vehicle)
	if vehicle.bay then return end
	for _, bay in World.Bays do
		if bay.kind == vehicle.kind and not self.occupied[bay.id] and self:isClear(vehicle, bay.cf) then
			self:move(vehicle, bay.cf)
			self:assignBay(vehicle, bay)
			return
		end
	end
end

function VehicleService:isClear(vehicle, cf, previous)
	if not World.regionAt(cf.Position) then
		return false
	end
	local excluded = { vehicle.model }
	if vehicle.driver and vehicle.driver.Character then
		table.insert(excluded, vehicle.driver.Character)
	end
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = excluded
	overlap.RespectCanCollide = true
	overlap.MaxParts = 1
	local center = cf * vehicle.center
	if #workspace:GetPartBoundsInBox(center, vehicle.body, overlap) > 0 then
		return false
	end
	if previous then
		local from = previous * vehicle.center
		local delta = center.Position - from.Position
		if delta.Magnitude > 0.001 then
			local check = RaycastParams.new()
			check.FilterType = Enum.RaycastFilterType.Exclude
			check.FilterDescendantsInstances = excluded
			check.RespectCanCollide = true
			if workspace:Blockcast(from, vehicle.body, delta, check) then return false end
		end
	end
	return true
end

function VehicleService:park(vehicle, player)
	local cf = vehicle.model:GetPivot()
	for _, bay in World.Bays do
		local offset = bay.cf:PointToObjectSpace(cf.Position)
		if bay.kind == vehicle.kind and Driving.canPark(vehicle.speed, offset.X, offset.Z, bay.cf.RightVector:Dot(cf.RightVector)) then
			if (self.occupied[bay.id] and self.occupied[bay.id] ~= vehicle) or not self:isClear(vehicle, bay.cf, cf) then
				return Feedback.notify(player, "world.bayBlocked", nil, "info")
			end
			self:move(vehicle, bay.cf)
			self:assignBay(vehicle, bay)
			self:stop(vehicle)
			return Feedback.notify(player, "world.parked", nil, "good")
		end
	end
	Feedback.notify(player, "world.align", nil, "info")
end

function VehicleService:step(dt, now)
	for player, vehicle in self.byDriver do
		local humanoid = rider(player)
		if not humanoid or vehicle.seat.Occupant ~= humanoid then continue end
		local fresh = now - vehicle.updated <= INPUT_TIMEOUT
		local throttle = if fresh then vehicle.throttle else 0
		local steer = if fresh then vehicle.steer else 0
		vehicle.speed = Driving.speed(vehicle.speed, throttle, dt)
		if math.abs(vehicle.speed) < 0.01 then continue end
		local current = vehicle.model:GetPivot()
		local turn = -steer * math.sign(vehicle.speed) * math.min(math.abs(vehicle.speed) / 8, 1) * dt * 1.45
		local target = current * CFrame.Angles(0, turn, 0) * CFrame.new(vehicle.speed * dt, 0, 0)
		if self:isClear(vehicle, target, current) then
			if vehicle.bay then self:assignBay(vehicle, nil) end
			self:move(vehicle, target)
		else
			vehicle.speed = 0
		end
	end
end

function VehicleService:Start()
	Net.get("Drive").OnServerEvent:Connect(function(player, action, throttle, steer)
		local vehicle = self.byDriver[player]
		local humanoid = rider(player)
		if not vehicle or not humanoid or vehicle.seat.Occupant ~= humanoid then return end
		local now = os.clock()
		if action == "move" and now - vehicle.updated >= 0.045 and Driving.validAxis(throttle) and Driving.validAxis(steer) then
			vehicle.throttle, vehicle.steer, vehicle.updated = throttle, steer, now
		elseif (action == "park" or action == "exit") and now - vehicle.lastAction >= 0.35 then
			vehicle.lastAction = now
			if action == "park" then
				self:park(vehicle, player)
			elseif math.abs(vehicle.speed) <= Driving.ParkSpeed then
				self:stop(vehicle)
			else
				Feedback.notify(player, "world.stopFirst", nil, "info")
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local vehicle = self.byDriver[player]
		if vehicle then self:stop(vehicle) end
	end)
	local elapsed = 0
	local regionElapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		regionElapsed += dt
		if elapsed >= STEP then
			self:step(math.min(elapsed, STEP * 2), os.clock())
			elapsed = 0
		end
		if regionElapsed >= 0.4 then
			regionElapsed = 0
			for _, player in Players:GetPlayers() do
				local _, root = rider(player)
				local region = if root then World.regionAt(root.Position) or "" else ""
				if player:GetAttribute("WorldRegionId") ~= region then
					player:SetAttribute("WorldRegionId", region)
				end
			end
		end
	end)
end

return VehicleService
