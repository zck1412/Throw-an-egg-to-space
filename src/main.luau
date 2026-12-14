-- Zck Hub | Throw An Egg Into Space (PlaceId: 128516664027669)
-- Clean modular automation using ZckHubUI (macOS Translucent Glass)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local VirtualUser = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Act = Remotes:WaitForChild("Act")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local okCfg, Config = pcall(require, Shared:WaitForChild("Config"))
if not okCfg then Config = nil end
local okTrails, TrailsMod = pcall(require, Shared:WaitForChild("Trails"))
if not okTrails then TrailsMod = nil end

local okState, TossState = pcall(function()
	return require(LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("TossClient"):WaitForChild("State"))
end)
if not okState then TossState = nil end

local function fireAct(...)
	pcall(Act.FireServer, Act, ...)
end

local function getRoot()
	local char = LocalPlayer.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function getHumanoid()
	local char = LocalPlayer.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

local state = {
	running = true,

	-- Toss
	autoToss = false,
	tossPower = 1.0,
	useLucky = false,
	tossDelay = 0.8,

	-- Cycle Scheduler (active when BOTH autoToss & autoTrain are ON)
	cycleTossSec = 15,
	cycleTrainSec = 15,
	cyclePauseSec = 3,

	-- Train & Upgrades
	autoTrain = false,
	autoClick2xTrain = true,
	autoUpgradeBench = false,
	autoUpgradePenSlots = false,
	autoBuyNewestTrail = false,

	-- Pets & Rewards
	autoPlaceBestPets = false,
	autoSellWeakPets = false,
	keepTopPets = 8,
	protectMutatedPets = true,
	autoClaimIndex = false,
	autoClaimDailyQuests = false,
	autoPlayGifts = false,
	autoClaimAdvent = false,

	-- System
	antiAfk = true,
	blockPromoPopups = true,
	walkSpeed = 16,
}

-- === CORE HELPERS ===

local function getItemIncome(data, item)
	if type(item) ~= "table" or item.t ~= "pet" then return -1 end
	if Config and type(Config.itemIncome) == "function" then
		local ok, val = pcall(Config.itemIncome, data, item)
		if ok and type(val) == "number" then return val end
	end
	return (tonumber(item.e) or 0) * 1e6 + (tonumber(item.k) or 0) * 1e3 + (tonumber(item.w) or 0)
end

local function placeBestPetsOnce()
	fireAct("equipBest")
	return true
end

local function buyNewestTrailOnce()
	if not (TossState and type(TossState.data) == "table" and TrailsMod and type(TrailsMod.List) == "table") then
		return nil
	end
	local data = TossState.data
	local cash = tonumber(data.Cash) or 0
	local curTrail = tostring(data.Trail or "")
	local owned = type(data.Trails) == "table" and data.Trails or {}

	for i = #TrailsMod.List, 1, -1 do
		local t = TrailsMod.List[i]
		if type(t) == "table" and t.id and type(t.cost) == "number" and t.cost <= cash then
			if curTrail ~= t.id and not owned[t.id] then
				fireAct("trail", { id = t.id })
				return t.id
			end
			return nil
		end
	end
	return nil
end

local function sellWeakPetsOnce()
	if not (TossState and type(TossState.data) == "table") then return 0 end
	local data = TossState.data
	local bag = type(data.Bag) == "table" and data.Bag or {}
	local favs = type(data.Favs) == "table" and data.Favs or {}
	local heldId = LocalPlayer:GetAttribute("Held")

	local pets = {}
	for _, it in ipairs(bag) do
		if type(it) == "table" and it.t == "pet" and it.id ~= nil then
			table.insert(pets, { item = it, income = getItemIncome(data, it) })
		end
	end
	if #pets <= state.keepTopPets then return 0 end
	table.sort(pets, function(a, b) return a.income > b.income end)

	local idsToSell = {}
	for i = state.keepTopPets + 1, #pets do
		local it = pets[i].item
		local isFav = favs[it.id] == true or favs[tostring(it.id)] == true
		local isMut = state.protectMutatedPets and ((tonumber(it.m) or 0) > 0)
		local isHeld = heldId ~= nil and it.id == heldId
		if not isFav and not isMut and not isHeld then
			table.insert(idsToSell, it.id)
		end
	end

	if #idsToSell > 0 then
		fireAct("sellMany", { ids = idsToSell })
	end
	return #idsToSell
end

local function upgradePenSlotsOnce()
	if not (TossState and type(TossState.data) == "table" and Config) then return false end
	local data = TossState.data
	local slots = tonumber(data.Slots) or 0
	local maxCashSlots = tonumber(Config.CASH_SLOTS) or 0
	if maxCashSlots > 0 and slots >= maxCashSlots then return false end
	if type(Config.slotCost) ~= "function" then return false end
	local cost = Config.slotCost(slots + 1)
	if type(cost) == "number" and (tonumber(data.Cash) or 0) >= cost then
		fireAct("unlock")
		return true
	end
	return false
end

local function claimAllIndexOnce()
	if not (TossState and type(TossState.data) == "table" and Config and type(Config.Collections) == "table") then
		return 0
	end
	local data = TossState.data
	local claimed = 0
	for zoneKey, col in pairs(Config.Collections) do
		local hasClaimable = false
		if type(Config.collectionState) == "function" then
			local ok, _, _, _, canClaim = pcall(Config.collectionState, data, zoneKey)
			if ok and canClaim then hasClaimable = true end
		end
		if not hasClaimable and type(col) == "table" and type(col.pets) == "table" and type(Config.indexClaimable) == "function" then
			for _, petKey in ipairs(col.pets) do
				local ok, c = pcall(Config.indexClaimable, data, petKey)
				if ok and c then
					hasClaimable = true
					break
				end
			end
		end
		if hasClaimable then
			fireAct("indexClaim", { zone = zoneKey })
			claimed = claimed + 1
			task.wait(0.08)
		end
	end
	return claimed
end

local function claimDailyQuestsOnce()
	if not (TossState and type(TossState.data) == "table") then return 0 end
	local dq = TossState.data.DailyQuest
	if type(dq) ~= "table" or type(dq.Ids) ~= "table" then return 0 end
	local count = 0
	for i, id in ipairs(dq.Ids) do
		fireAct("dailyQuest", { cmd = "claim", i = i, on = dq.On, id = id })
		count = count + 1
	end
	return count
end

local function doSingleToss()
	local hrp = getRoot()
	if hrp and LocalPlayer:GetAttribute("TossReady") ~= false and LocalPlayer:GetAttribute("Tossing") ~= true then
		fireAct("start", CFrame.lookAt(hrp.Position, hrp.Position + hrp.CFrame.LookVector))
		task.wait(0.12)
		fireAct("throw", { t = state.tossPower, lucky = state.useLucky, frame = 1, oc = false })
		return true
	end
	return false
end

local function waitTossClear(maxWaitSec)
	local deadline = os.clock() + (maxWaitSec or 10)
	if LocalPlayer:GetAttribute("Tossing") == true then
		fireAct("cancel")
	end
	while state.running and LocalPlayer:GetAttribute("Tossing") == true and os.clock() < deadline do
		task.wait(0.25)
	end
	return LocalPlayer:GetAttribute("Tossing") ~= true
end

local function clearRagdoll(hrp, hum)
	if hrp then
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
	end
	if hum then
		hum.PlatformStand = false
		hum.Sit = false
		local st = hum:GetState()
		if st == Enum.HumanoidStateType.Ragdoll or st == Enum.HumanoidStateType.FallingDown or st == Enum.HumanoidStateType.Physics then
			pcall(hum.ChangeState, hum, Enum.HumanoidStateType.GettingUp)
		end
	end
end

local function setBenching(enabled)
	local isBenching = LocalPlayer:GetAttribute("Benching") == true
	if enabled then
		if isBenching then return end
		local plotNum = tostring(LocalPlayer:GetAttribute("Plot") or 1)
		local plots = Workspace:FindFirstChild("Map") and Workspace.Map:FindFirstChild("Plots")
		local myPlot = plots and plots:FindFirstChild("Plot" .. plotNum)
		local curl = myPlot and myPlot:FindFirstChild("Curl")
		local base = curl and curl:FindFirstChild("Base")
		local hrp = getRoot()
		local hum = getHumanoid()
		if hrp and base then
			clearRagdoll(hrp, hum)
			-- Step 1: Move > Curl.OFF (7.5 studs) so TossClient.Curl arms the circle
			hrp.CFrame = base.CFrame + Vector3.new(0, 1.5, 11)
			clearRagdoll(hrp, hum)
			task.wait(0.28)
			-- Step 2: Move inside < Curl.ON (4.3 studs) to trigger Benching naturally
			hrp.CFrame = base.CFrame + Vector3.new(0, 1.2, 0)
			clearRagdoll(hrp, hum)
			task.wait(0.45)
		end
		if LocalPlayer:GetAttribute("Benching") ~= true then
			fireAct("bench", true)
		end
	else
		if isBenching then
			fireAct("bench", false)
		end
	end
end

-- === BUILD UI ===

local win = ZckHubUI.CreateWindow({
	Title = "Zck Hub",
	Subtitle = "Throw An Egg Into Space",
	GuiName = "ZckHubThrowEggSpace",
	Width = 680,
	Height = 435,
})

local env = (getgenv and getgenv()) or _G
local prevShutdown = env.__ZCKHUB_SHUTDOWN
env.__ZCKHUB_SHUTDOWN = function()
	state.running = false
	setBenching(false)
	if type(prevShutdown) == "function" then
		pcall(prevShutdown)
	end
end

win:SetStatus("Ready — Plot " .. tostring(LocalPlayer:GetAttribute("Plot") or "?"), ZckHubUI.Theme.Green)

win:AddSidebarCategory("AUTOMATION")
local tabToss = win:AddTab("Auto Toss", "🥚")
local tabCycle = win:AddTab("Cycle", "⏱️")
local tabTrain = win:AddTab("Train & Upgrades", "💪")
local tabRewards = win:AddTab("Pets & Rewards", "🐾")

win:AddSidebarCategory("UTILITY")
local tabMisc = win:AddTab("Settings", "⚙️")

-- === TAB 1: AUTO TOSS ===
tabToss:AddBanner("Egg Tossing", "Auto start & throw eggs with configurable meter power and interval.", ZckHubUI.Theme.Accent)

local secToss = tabToss:AddSection("Toss Controls")
secToss:AddToggle("Auto Toss Eggs", false, function(v)
	state.autoToss = v
	win:SetStatus(v and (state.autoTrain and "Cycle Mode Active" or "Auto Tossing...") or "Ready", v and ZckHubUI.Theme.Accent or ZckHubUI.Theme.Green)
end, ZckHubUI.Theme.Green)

secToss:AddSlider("Meter Power (t)", 10, 100, 100, "%", function(v)
	state.tossPower = math.clamp(v / 100, 0.1, 1.0)
end)

secToss:AddToggle("Use Lucky Throw (if available)", false, function(v)
	state.useLucky = v
end, ZckHubUI.Theme.Amber)

secToss:AddSlider("Throw Interval", 30, 300, 80, "x0.01s", function(v)
	state.tossDelay = math.max(0.3, v / 100)
end)

local secTossAct = tabToss:AddSection("Quick Actions")
secTossAct:AddButton("Throw Once Now", ZckHubUI.Theme.Accent, function()
	if doSingleToss() then
		win:SetStatus("Threw egg!", ZckHubUI.Theme.Green)
	else
		win:SetStatus("Not ready to toss yet", ZckHubUI.Theme.Amber)
	end
end)

secTossAct:AddButton("Return Home", ZckHubUI.Theme.ControlHoverBg, function()
	fireAct("home")
	win:SetStatus("Returned home", ZckHubUI.Theme.Green)
end)

-- === TAB 2: CYCLE SCHEDULER ===
tabCycle:AddBanner("Toss & Train Cycle", "When BOTH Auto Toss & Auto Train are ON: Toss -> Train -> Pause & run enabled Upgrades -> Repeat.", ZckHubUI.Theme.Accent)

local secCycleTime = tabCycle:AddSection("Phase Durations")
secCycleTime:AddSlider("Toss Duration", 5, 120, 15, "s", function(v)
	state.cycleTossSec = v
end)

secCycleTime:AddSlider("Train Duration", 5, 120, 15, "s", function(v)
	state.cycleTrainSec = v
end)

secCycleTime:AddSlider("Upgrade Pause", 1, 15, 3, "s", function(v)
	state.cyclePauseSec = v
end)

-- === TAB 3: TRAIN & UPGRADES ===
tabTrain:AddBanner("Strength, Bench & Trails", "Automate bench lifting, bench upgrades, and newest trail purchases.", ZckHubUI.Theme.Amber)

local secTrain = tabTrain:AddSection("Automation")
secTrain:AddToggle("Auto Train (Lift + Strength Tier)", false, function(v)
	state.autoTrain = v
	if not v then setBenching(false) end
	win:SetStatus(v and (state.autoToss and "Cycle Mode Active" or "Auto Training...") or "Ready", v and ZckHubUI.Theme.Amber or ZckHubUI.Theme.Green)
end, ZckHubUI.Theme.Amber)

secTrain:AddToggle("Auto Click 2X Bubble (Training)", true, function(v)
	state.autoClick2xTrain = v
end, ZckHubUI.Theme.Green)

secTrain:AddToggle("Auto Upgrade Bench", false, function(v)
	state.autoUpgradeBench = v
end, ZckHubUI.Theme.Green)

secTrain:AddToggle("Auto Upgrade Pen Slots", false, function(v)
	state.autoUpgradePenSlots = v
end, ZckHubUI.Theme.Accent)

secTrain:AddToggle("Auto Buy Newest Trail", false, function(v)
	state.autoBuyNewestTrail = v
end, ZckHubUI.Theme.Purple)

local secTrainBtn = tabTrain:AddSection("Manual Triggers")
secTrainBtn:AddButton("Upgrade Bench Now", ZckHubUI.Theme.Accent, function()
	fireAct("upgrade", "Bench")
	win:SetStatus("Requested Bench upgrade", ZckHubUI.Theme.Green)
end)

secTrainBtn:AddButton("Upgrade Pen Slots Now", ZckHubUI.Theme.Green, function()
	if upgradePenSlotsOnce() then
		win:SetStatus("Upgraded Pen Slots!", ZckHubUI.Theme.Green)
	else
		win:SetStatus("Not enough Cash or at max Cash slots", ZckHubUI.Theme.Amber)
	end
end)

secTrainBtn:AddButton("Buy Newest Affordable Trail", ZckHubUI.Theme.Purple, function()
	local bought = buyNewestTrailOnce()
	win:SetStatus(bought and ("Bought trail: " .. tostring(bought)) or "Already have newest affordable trail", ZckHubUI.Theme.Green)
end)

-- === TAB 4: PETS & REWARDS ===
tabRewards:AddBanner("Pets, Index & Rewards", "Auto place best pets, claim Index bonuses, Daily Quests, Playtime Gifts, and Advent.", ZckHubUI.Theme.Purple)

local secPets = tabRewards:AddSection("Pets & Index")
secPets:AddToggle("Auto Place Best Pets", false, function(v)
	state.autoPlaceBestPets = v
end, ZckHubUI.Theme.Green)

secPets:AddToggle("Auto Sell Weak Pets", false, function(v)
	state.autoSellWeakPets = v
end, ZckHubUI.Theme.Red)

secPets:AddSlider("Keep Top Pets", 1, 30, 8, " pets", function(v)
	state.keepTopPets = v
end)

secPets:AddToggle("Protect Mutated Pets", true, function(v)
	state.protectMutatedPets = v
end, ZckHubUI.Theme.Amber)

secPets:AddToggle("Auto Claim Index", false, function(v)
	state.autoClaimIndex = v
end, ZckHubUI.Theme.Accent)

secPets:AddButton("Place / Equip Best Pets Now", ZckHubUI.Theme.Green, function()
	placeBestPetsOnce()
	win:SetStatus("Equipped best pets on pen!", ZckHubUI.Theme.Green)
end)

secPets:AddButton("Sell Weak Pets Now", ZckHubUI.Theme.Red, function()
	local n = sellWeakPetsOnce()
	win:SetStatus("Sold " .. tostring(n) .. " weak pet(s)", n > 0 and ZckHubUI.Theme.Amber or ZckHubUI.Theme.Green)
end)

secPets:AddButton("Claim All Index Now", ZckHubUI.Theme.Accent, function()
	local n = claimAllIndexOnce()
	win:SetStatus("Claimed " .. tostring(n) .. " index zone(s)", ZckHubUI.Theme.Green)
end)

local secRew = tabRewards:AddSection("Quests & Gifts")
secRew:AddToggle("Auto Claim Daily Quests", false, function(v)
	state.autoClaimDailyQuests = v
end, ZckHubUI.Theme.Green)

secRew:AddToggle("Auto Claim Playtime Gifts", false, function(v)
	state.autoPlayGifts = v
end, ZckHubUI.Theme.Accent)

secRew:AddToggle("Auto Claim Advent", false, function(v)
	state.autoClaimAdvent = v
end, ZckHubUI.Theme.Purple)

-- === TAB 5: SETTINGS ===
tabMisc:AddBanner("Player & Appearance", "Anti-AFK, WalkSpeed, and macOS Glass appearance.", ZckHubUI.Theme.Subtle)

local secSys = tabMisc:AddSection("Settings")
secSys:AddToggle("Anti-AFK (Prevent Idle Kick)", true, function(v)
	state.antiAfk = v
end, ZckHubUI.Theme.Green)

secSys:AddToggle("Block Promo Popups (2x Strength / Offers)", true, function(v)
	state.blockPromoPopups = v
end, ZckHubUI.Theme.Amber)

secSys:AddSlider("WalkSpeed", 16, 120, 16, " ws", function(v)
	state.walkSpeed = v
	local hum = getHumanoid()
	if hum then hum.WalkSpeed = v end
end)

secSys:AddSlider("Glass Transparency", 5, 60, 16, "%", function(v)
	win:SetGlassTransparency(v / 100)
end)

secSys:AddButton("Unload Zck Hub", ZckHubUI.Theme.Red, function()
	state.running = false
	setBenching(false)
	win:Destroy()
end)

-- === BACKGROUND LOOPS ===

LocalPlayer.Idled:Connect(function()
	if state.running and state.antiAfk then
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new(0, 0))
		end)
	end
end)

local function isBoost2xText(str)
	if type(str) ~= "string" or str == "" then return false end
	if str:find("×2") then return true end
	local up = str:upper()
	return up:find("2X") ~= nil or up:find("X2") ~= nil
end

-- Auto Click 2X Bubble in CurlHud while Benching
local last2xClick = {}
task.spawn(function()
	while state.running do
		if state.autoClick2xTrain and LocalPlayer:GetAttribute("Benching") == true and PlayerGui then
			local curlHud = PlayerGui:FindFirstChild("CurlHud")
			if curlHud and curlHud:IsA("ScreenGui") and curlHud.Enabled then
				for _, d in ipairs(curlHud:GetDescendants()) do
					if d:IsA("GuiButton") and d.Visible and d.Active and d.Name ~= "Stop" then
						local is2x = (d:IsA("TextButton") and isBoost2xText(d.Text))
						if not is2x then
							for _, sub in ipairs(d:GetDescendants()) do
								if sub:IsA("TextLabel") and isBoost2xText(sub.Text) then
									is2x = true
									break
								end
							end
						end
						if is2x and (os.clock() - (last2xClick[d] or 0)) >= 0.4 then
							last2xClick[d] = os.clock()
							if type(firesignal) == "function" then
								pcall(firesignal, d.MouseButton1Down)
								pcall(firesignal, d.Activated)
								pcall(firesignal, d.MouseButton1Click)
							end
						end
					end
				end
			end
			task.wait(0.15)
		else
			task.wait(0.35)
		end
	end
end)

-- Block promo popups (2x Strength / Lift Speed / Offers / CashAsk)
local PROMO_GUIS = {
	TossOffers = true,
	TossTripleOffer = true,
	TossAdBoost = true,
	TossCashAsk = true,
	TossBoostRows = true,
	TossPurchase = true,
}

local promoConns = {}
local function suppressPromoGui(g)
	if not (g and g:IsA("ScreenGui") and PROMO_GUIS[g.Name]) then return end
	if state.blockPromoPopups and g.Enabled then
		g.Enabled = false
	end
	if not promoConns[g] then
		promoConns[g] = g:GetPropertyChangedSignal("Enabled"):Connect(function()
			if state.running and state.blockPromoPopups and g.Enabled then
				g.Enabled = false
			end
		end)
	end
end

if PlayerGui then
	for _, g in ipairs(PlayerGui:GetChildren()) do
		suppressPromoGui(g)
	end
	local pgAddedConn = PlayerGui.ChildAdded:Connect(function(g)
		if state.running then suppressPromoGui(g) end
	end)
	local prevShut = env.__ZCKHUB_SHUTDOWN
	env.__ZCKHUB_SHUTDOWN = function()
		if pgAddedConn then pgAddedConn:Disconnect() end
		for _, c in pairs(promoConns) do pcall(function() c:Disconnect() end) end
		if type(prevShut) == "function" then pcall(prevShut) end
	end
end

task.spawn(function()
	while state.running do
		if state.blockPromoPopups and PlayerGui then
			for name in pairs(PROMO_GUIS) do
				local g = PlayerGui:FindFirstChild(name)
				if g and g:IsA("ScreenGui") and g.Enabled then
					g.Enabled = false
				end
			end
		end
		task.wait(0.35)
	end
end)

task.spawn(function()
	while state.running do
		if state.walkSpeed ~= 16 then
			local hum = getHumanoid()
			if hum and hum.WalkSpeed ~= state.walkSpeed then
				hum.WalkSpeed = state.walkSpeed
			end
		end
		task.wait(0.4)
	end
end)

-- Unified Auto Toss + Auto Train + Cycle Scheduler Loop
task.spawn(function()
	while state.running do
		if state.autoToss and state.autoTrain then
			-- 1. Toss phase
			setBenching(false)
			win:SetStatus("Cycle: Tossing (" .. tostring(state.cycleTossSec) .. "s)", ZckHubUI.Theme.Accent)
			local tossEnd = os.clock() + state.cycleTossSec
			while state.running and state.autoToss and state.autoTrain and os.clock() < tossEnd do
				doSingleToss()
				task.wait(state.tossDelay)
			end

			if not (state.running and state.autoToss and state.autoTrain) then
				setBenching(false)
			else
				-- 2. Train phase: wait for any active throw to finish first
				win:SetStatus("Cycle: Waiting Toss finish...", ZckHubUI.Theme.Amber)
				waitTossClear(10)
				win:SetStatus("Cycle: Training (" .. tostring(state.cycleTrainSec) .. "s)", ZckHubUI.Theme.Amber)
				local trainEnd = os.clock() + state.cycleTrainSec
				local lastBenchTry = 0
				while state.running and state.autoToss and state.autoTrain and os.clock() < trainEnd do
					if LocalPlayer:GetAttribute("Benching") ~= true and (os.clock() - lastBenchTry) >= 1.2 then
						lastBenchTry = os.clock()
						setBenching(true)
					end
					task.wait(0.35)
				end
				setBenching(false)

				if state.running and state.autoToss and state.autoTrain then
					-- 3. Pause & Upgrade phase (default 3s)
					win:SetStatus("Cycle: Upgrading (" .. tostring(state.cyclePauseSec) .. "s)", ZckHubUI.Theme.Purple)
					if state.autoUpgradeBench then
						fireAct("upgrade", "Bench")
					end
					if state.autoUpgradePenSlots then
						upgradePenSlotsOnce()
					end
					if state.autoBuyNewestTrail then
						buyNewestTrailOnce()
					end
					local pauseEnd = os.clock() + state.cyclePauseSec
					while state.running and state.autoToss and state.autoTrain and os.clock() < pauseEnd do
						task.wait(0.2)
					end
				end
			end
		elseif state.autoToss then
			setBenching(false)
			doSingleToss()
			task.wait(state.tossDelay)
		elseif state.autoTrain then
			if LocalPlayer:GetAttribute("Tossing") == true then
				waitTossClear(10)
			end
			if LocalPlayer:GetAttribute("Benching") ~= true then
				setBenching(true)
			end
			task.wait(1.0)
		else
			setBenching(false)
			task.wait(0.35)
		end
	end
	setBenching(false)
end)

-- Auto Pets, Index, Trails, Rebirth, Bench & Gifts Loop
task.spawn(function()
	while state.running do
		if state.autoPlaceBestPets then
			placeBestPetsOnce()
		end
		if state.autoSellWeakPets then
			sellWeakPetsOnce()
		end
		if state.autoClaimIndex then
			claimAllIndexOnce()
		end
		if state.autoBuyNewestTrail and not (state.autoToss and state.autoTrain) then
			buyNewestTrailOnce()
		end
		if state.autoUpgradeBench and not (state.autoToss and state.autoTrain) then
			fireAct("upgrade", "Bench")
		end
		if state.autoUpgradePenSlots and not (state.autoToss and state.autoTrain) then
			upgradePenSlotsOnce()
		end
		if state.autoClaimDailyQuests then
			claimDailyQuestsOnce()
		end
		if state.autoPlayGifts then
			for i = 1, 12 do
				if not state.running or not state.autoPlayGifts then break end
				fireAct("playGift", i)
			end
		end
		if state.autoClaimAdvent then
			fireAct("advent")
		end
		task.wait(2.0)
	end
end)
