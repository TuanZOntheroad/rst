local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local baseGroup = workspace:WaitForChild("BaseGroup")
local TierAttributes = require(game:GetService("ServerScriptService"):WaitForChild("TierAttributes"))
local assignBaseEvent = ReplicatedStorage:WaitForChild("AssignBase")
local alertEvent = ReplicatedStorage:WaitForChild("BaseAlertEvent")

local ownership = require(game.ServerScriptService:WaitForChild("BaseOwnership"))
local baseOwnership = ownership.baseToPlayer
local playerOwnership = ownership.playerToBase

local buildableModels = ReplicatedStorage:WaitForChild("BuildableModels")
local workerTemplate = ReplicatedStorage:FindFirstChild("Worker")
local boxTemplate = ReplicatedStorage:FindFirstChild("Box")
local boxTemplate2 = ReplicatedStorage:FindFirstChild("Box2")
local CollectionService = game:GetService("CollectionService")

local function makeUnpushable(model)
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CustomPhysicalProperties = PhysicalProperties.new(999, 0, 0)
			part.Massless = false
			part.Anchored = false
			part.CanCollide = true
		end
	end
end

local function moveNPC(npc, targetPosition)
	if not npc.PrimaryPart then
		warn("Worker has no PrimaryPart set")
		return
	end
	npc.Humanoid:MoveTo(targetPosition)
	npc.Humanoid.MoveToFinished:Wait()
end


local function spawnBox1Only(base, tierClone)
	local box1Enabled = tierClone:GetAttribute("Box1Enabled")
	if not box1Enabled then
		warn("Box1 spawning disabled for " .. tierClone.Name)
		return
	end

	local boxSpawn = tierClone:FindFirstChild("BoxSpawnPoint")
	local boxEnd = tierClone:FindFirstChild("BoxEndPoint")
	if not (boxSpawn and boxEnd) then
		warn(tierClone.Name .. " missing Box1 spawn points")
		return
	end

	local box1Tag = "Box1_" .. base.Name
	local boxClone = boxTemplate:Clone()
	boxClone.Name = "Box"
	boxClone:SetPrimaryPartCFrame(CFrame.new(boxSpawn.Position + Vector3.new(0, 3, 0)))
	boxClone.PrimaryPart.Anchored = false
	boxClone.Parent = workspace
	CollectionService:AddTag(boxClone, "MovingBox")
	CollectionService:AddTag(boxClone, box1Tag)
	makeUnpushable(boxClone)

	local goal = { CFrame = boxEnd.CFrame + Vector3.new(0, 3, 0) }
	local tweenInfo = TweenInfo.new(5.5, Enum.EasingStyle.Linear)
	local tween = TweenService:Create(boxClone.PrimaryPart, tweenInfo, goal)
	tween:Play()
	tween.Completed:Connect(function()
		if boxClone:IsDescendantOf(workspace) then
			CollectionService:RemoveTag(boxClone, "MovingBox")
			CollectionService:RemoveTag(boxClone, box1Tag)
		end
	end)
end
local function spawnWorkerOnly(base, tierClone)
	local workerEnabled = tierClone:GetAttribute("WorkerEnabled")
	local pickupDistance = tierClone:GetAttribute("PickupDistance") or 15
	if not workerEnabled then
		warn("Worker spawning disabled for " .. tierClone.Name)
		return
	end

	local boxClone = nil
	for _, obj in ipairs(workspace:GetChildren()) do
		if obj:IsA("Model") and obj.Name == "Box" and CollectionService:HasTag(obj, "MovingBox") then
			boxClone = obj
			break
		end
	end
	if not boxClone then
		warn("No Box1 found for worker to interact with")
		return
	end

	local npcSpawn = tierClone:FindFirstChild("NPCSpawnPoint")
	local npcEnd = tierClone:FindFirstChild("NPCEndPoint")
	if not (npcSpawn and npcEnd) then
		warn(tierClone.Name .. " missing NPC spawn points")
		return
	end

	local workerTag = "Worker_" .. base.Name
	local npc = workerTemplate:Clone()
	npc:SetPrimaryPartCFrame(npcSpawn.CFrame + Vector3.new(0, 3, 0))
	npc.Parent = workspace

	local humanoid = npc:WaitForChild("Humanoid")
	local rootPart = npc:WaitForChild("HumanoidRootPart")
	npc.PrimaryPart = rootPart
	makeUnpushable(npc)
	CollectionService:AddTag(npc, workerTag)

	local walkAnim = Instance.new("Animation")
	walkAnim.AnimationId = "rbxassetid://2510202577"
	local walkTrack = humanoid:LoadAnimation(walkAnim)
	walkTrack:Play()

	humanoid.WalkSpeed = 16
	moveNPC(npc, npcEnd.Position)

	local boxDirection = (boxClone.PrimaryPart.Position - npc.PrimaryPart.Position).Unit
	npc:SetPrimaryPartCFrame(CFrame.new(npc.PrimaryPart.Position, npc.PrimaryPart.Position + boxDirection))

	local distance = (npc.PrimaryPart.Position - boxClone.PrimaryPart.Position).Magnitude
	if distance <= pickupDistance then
		print("Worker close enough to pick up box")

		boxClone:Destroy()
		local heldBox = boxTemplate:Clone()
		heldBox.Name = "HeldBox"
		heldBox:SetPrimaryPartCFrame(npc.PrimaryPart.CFrame * CFrame.new(0, 2, 0))
		heldBox.PrimaryPart.Anchored = false
		heldBox.Parent = npc
		makeUnpushable(heldBox)

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = npc.PrimaryPart
		weld.Part1 = heldBox.PrimaryPart
		weld.Parent = npc.PrimaryPart

		local spawnDirection = (npcSpawn.Position - npc.PrimaryPart.Position).Unit
		npc:SetPrimaryPartCFrame(CFrame.new(npc.PrimaryPart.Position, npc.PrimaryPart.Position + spawnDirection))

		humanoid.WalkSpeed = 16
		moveNPC(npc, npcSpawn.Position)

		heldBox.Parent = workspace
		heldBox:SetPrimaryPartCFrame(npcSpawn.CFrame + Vector3.new(0, 2, 0))
		heldBox:Destroy()

		local owner = baseOwnership[base]
		if owner then
			_G.GivePlayerMoney(owner, 10)
		end

		npc:Destroy()
	else
		print("Worker too far from box — returning to spawn")

		local returnDirection = (npcSpawn.Position - npc.PrimaryPart.Position).Unit
		npc:SetPrimaryPartCFrame(CFrame.new(npc.PrimaryPart.Position, npc.PrimaryPart.Position + returnDirection))

		humanoid.WalkSpeed = 16
		moveNPC(npc, npcSpawn.Position)

		local connection
		connection = npc.PrimaryPart:GetPropertyChangedSignal("Position"):Connect(function()
			local distanceToSpawn = (npc.PrimaryPart.Position - npcSpawn.Position).Magnitude
			if distanceToSpawn <= 2 then
				connection:Disconnect()

				local owner = baseOwnership[base]
				if owner then
					_G.GivePlayerMoney(owner, 10)
				end

				npc:Destroy()
			end
		end)
	end
end

local function spawnBoxOnly(base, tierClone)
	if not tierClone:GetAttribute("Box2Enabled") then
		warn("Box2 spawning disabled for " .. tierClone.Name)
		return
	end

	local box2Tag = "Box2_" .. base.Name

	local boxSpawn = tierClone:FindFirstChild("Box2SpawnPoint")
	local boxEnd = tierClone:FindFirstChild("Box2EndPoint")

	if not (boxSpawn and boxEnd) then
		warn(tierClone.Name .. " model missing Box2SpawnPoint or Box2EndPoint")
		return
	end

	local maxBox2 = tierClone:GetAttribute("Box2SpawnLimit") or 15
	tierClone:SetAttribute("Box2Spawned", (tierClone:GetAttribute("Box2Spawned") or 0) + 1)

	local currentCount = tierClone:GetAttribute("Box2Spawned")
	if currentCount > maxBox2 then
		print("Box2 spawn limit reached for base:", base.Name)
		return
	end

	print("Spawning Box2 #" .. currentCount .. " for base:", base.Name)

	local boxClone = boxTemplate2:Clone()
	boxClone.Name = "Box2"

	if not boxClone.PrimaryPart then
		local defaultPart = boxClone:FindFirstChildWhichIsA("BasePart")
		if defaultPart then
			boxClone.PrimaryPart = defaultPart
		else
			warn("Box2 clone has no valid PrimaryPart")
			return
		end
	end

	boxClone:SetPrimaryPartCFrame(CFrame.new(boxSpawn.Position + Vector3.new(0, 2, 0)))
	boxClone.PrimaryPart.Anchored = false
	boxClone.Parent = workspace
	CollectionService:AddTag(boxClone, "MovingBox")
	CollectionService:AddTag(boxClone, box2Tag)
	makeUnpushable(boxClone)

	local goal = { CFrame = boxEnd.CFrame + Vector3.new(0, 2, 0) }
	local tweenInfo = TweenInfo.new(10.5, Enum.EasingStyle.Linear)
	local tween = TweenService:Create(boxClone.PrimaryPart, tweenInfo, goal)
	tween:Play()
	tween.Completed:Connect(function()
		if boxClone:IsDescendantOf(workspace) then
			CollectionService:RemoveTag(boxClone, "MovingBox")
			CollectionService:RemoveTag(boxClone, box2Tag)
		end
	end)
end

local function setupBaseTriggers()
	for _, base in ipairs(baseGroup:GetChildren()) do
		local trigger = base:FindFirstChild("ClaimTrigger", true)
		if trigger and trigger:IsA("BasePart") then
			trigger:SetAttribute("Claimed", false)
			trigger.CanTouch = false

			task.delay(3, function()
				trigger.CanTouch = true
			end)

			trigger.Touched:Connect(function(hit)
				if trigger:GetAttribute("Claimed") then return end

				local character = hit:FindFirstAncestorOfClass("Model")
				local player = Players:GetPlayerFromCharacter(character)
				if not player then return end

				local thisBase = trigger:FindFirstAncestorOfClass("Model") or base
				if not thisBase then return end

				if baseOwnership[thisBase] == player then return end
				if playerOwnership[player] and playerOwnership[player] ~= thisBase then
					alertEvent:FireClient(player, "You already own a base!")
					return
				end
				if baseOwnership[thisBase] and baseOwnership[thisBase] ~= player then
					alertEvent:FireClient(player, "This base is already claimed!")
					return
				end

				trigger:SetAttribute("Claimed", true)
				trigger.CanTouch = false
				baseOwnership[thisBase] = player
				playerOwnership[player] = thisBase
				assignBaseEvent:FireClient(player, thisBase)

				local nameFolder = thisBase:FindFirstChild("Name")
				local nameText = nameFolder and nameFolder:FindFirstChild("NameText")
				local surfaceGui = nameText and nameText:FindFirstChildOfClass("SurfaceGui")
				local textLabel = surfaceGui and surfaceGui:FindFirstChildOfClass("TextLabel")
				if textLabel then
					textLabel.Text = player.Name .. "'s Factory"
				end

				alertEvent:FireClient(player, "Base claimed successfully!")

				if not thisBase:GetAttribute("TierName") then
					thisBase:SetAttribute("TierName", "Tier1")
				end

				local tierName = thisBase:GetAttribute("TierName")
				local tierModel = buildableModels:FindFirstChild(tierName)
				if not tierModel then
					warn(tierName .. " model not found in BuildableModels")
					return
				end

				for _, child in ipairs(thisBase:GetChildren()) do
					if child:IsA("Model") and buildableModels:FindFirstChild(child.Name) then
						child:Destroy()
					end
				end

				local tierClone = tierModel:Clone()
				tierClone.Name = tierName
				tierClone.Parent = thisBase
				TierAttributes.ApplyToModel(tierName, tierClone)
				local spawnPoint = thisBase:FindFirstChild("SpawnPoint")
				if spawnPoint then
					if not tierClone.PrimaryPart then
						local defaultPart = tierClone:FindFirstChildWhichIsA("BasePart")
						if defaultPart then
							tierClone.PrimaryPart = defaultPart
						end
					end
					if tierClone.PrimaryPart then
						tierClone:SetPrimaryPartCFrame(spawnPoint.CFrame)
					end
				end
				task.spawn(function()
					repeat task.wait() until
					tierClone:IsDescendantOf(workspace)
						and tierClone:FindFirstChild("BoxSpawnPoint")
						and tierClone:FindFirstChild("NPCSpawnPoint")

					-- Box2 loop
					task.spawn(function()
						while baseOwnership[thisBase] == player do
							local currentTierName = thisBase:GetAttribute("TierName")
							local currentTierModel = thisBase:FindFirstChild(currentTierName)
							if currentTierModel then
								spawnBoxOnly(thisBase, currentTierModel)
							end
							task.wait(3)
						end
					end)

					-- Box1 loop
					task.spawn(function()
						while baseOwnership[thisBase] == player do
							local currentTierName = thisBase:GetAttribute("TierName")
							local currentTierModel = thisBase:FindFirstChild(currentTierName)
							if currentTierModel then
								spawnBox1Only(thisBase, currentTierModel)
								local box1Interval = currentTierModel:GetAttribute("Box1SpawnInterval") or 3
								task.wait(box1Interval)
							else
								task.wait(1)
							end
						end
					end)

					-- Worker loop
					task.spawn(function()
						while baseOwnership[thisBase] == player do
							local currentTierName = thisBase:GetAttribute("TierName")
							local currentTierModel = thisBase:FindFirstChild(currentTierName)
							if currentTierModel then
								spawnWorkerOnly(thisBase, currentTierModel)
								local workerInterval = currentTierModel:GetAttribute("WorkerSpawnInterval") or 3
								task.wait(workerInterval)
							else
								task.wait(1)
							end
						end
					end)
				end)

				if _G.UpgradePlayerTier then
					_G.UpgradePlayerTier(player, tierName)
				end
			end)
		end
	end
end

setupBaseTriggers()
