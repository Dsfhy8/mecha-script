--==================================================================
--  机械脚本  v7  ·  THE HUNT
--  PlaceId 86232713776168
--
--  v7 变更:
--    [修] 拖拽重写：只有标题条是热区，点击=开合，拖动=移动，不再粘鼠标
--    [新] 分组折叠：透视 / 警长 / 杀手 / 显示
--    [新] 杀手栏：实时列出 Hunter 名字/距离/血量（纯展示，无任何操作项）
--    [美] 视觉重做：分组卡片 + 左侧色条 + 渐变高光 + 箭头旋转
--  热键: RightShift 面板  F6 全隐
--==================================================================
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Tween = game:GetService("TweenService")
local LP = Players.LocalPlayer
local CAM = workspace.CurrentCamera

--==================== 单例：让上一次注入的循环自杀 ====================
-- 注意：getgenv() 在 Solara 里不跨脚本共享，_G 才是共享的
local MYGEN = (_G.MechaGen or 0) + 1
_G.MechaGen = MYGEN
local function alive() return _G.MechaGen == MYGEN end

-- 自瞄总闸放在共享表里，且每次注入强制归零：
-- 否则旧实例的 CFG.aim 还停在 true，会出现「关了还锁人」
_G.MechaAim = false

local uiHidden = false   -- 反录屏：true 时隐藏全部 UI（透视/圈/面板）

local uiOpened = false   -- 面板是否展开（展开时禁止自瞄，避免抢鼠标）
local isForcedUnlock = false  -- 手动强制放鼠标（G 键）

--==================== 设备检测 ====================
local IS_MOBILE = (UIS.TouchEnabled and not UIS.KeyboardEnabled) or false
local HAS_MOUSE = (type(mousemoverel) == "function")   -- 手机执行器通常没有
local UI_SCALE_DEFAULT = IS_MOBILE and 0.55 or 1.00

--==================== 配置 ====================
local CFG = {
	enabled = true,
	box = true, name = true, health = true, weapon = true, line = true,
	onlyImportant = false, showBots = false, fovDist = 800,
	wallCheck = true, hideOccluded = false, nameSize = IS_MOBILE and 9 or 13,
	aimWall = false,
	aimMobileCam = true,   -- 没有鼠标时改用旋转相机（手机走这条）
	autoUnlockOnOpen = true,  -- 打开面板时自动释放鼠标（关上就只靠 G 键）
	-- 自瞄：默认「按住右键」，绝不常开，防误触
	aim = false, aimAlways = true, aimOnlyHunter = false, aimHead = true,
	smooth = 45, aimFov = 320, showFovRing = true, autoFire = false,
	uiScale = UI_SCALE_DEFAULT,
	-- 掉落枪 / 捡枪提醒
	showGuns = true,          -- 在地上标出掉落枪
	gunAlert = true,          -- 有人捡枪时提醒 + 标记
	gunAlertMode = "important", -- important=只报平民捡走警长/警察的枪；all=报所有捡枪
	gunMarkSec = 30,          -- 标记持续秒数
	-- 趣味
	rainbowLine = false,
	radar = true,             -- 右下角小雷达
	dangerWarn = true,        -- 杀手靠近时屏幕泛红
	dangerDist = 30,          -- 危险判定距离(米)
}

-- 真实值域：Survivor / Hunter / Sheriff / Medic / Police
-- Police（警察）在猎杀时间结束后出现，负责杀杀手、延长局时
local STYLE = {
	Hunter   = { cn = "杀手", col = Color3.fromRGB(255, 62, 62) },
	Sheriff  = { cn = "警长", col = Color3.fromRGB(255, 215, 0) },
	Police   = { cn = "警察", col = Color3.fromRGB(72, 158, 255) },
	Medic    = { cn = "医疗", col = Color3.fromRGB(58, 220, 178) },
	Survivor = { cn = "平民", col = Color3.fromRGB(226, 228, 234) },
	Bot      = { cn = "人机", col = Color3.fromRGB(190, 140, 60) },
	Unknown  = { cn = "未知", col = Color3.fromRGB(146, 150, 160) },
}
local IMPORTANT = { Hunter = true, Sheriff = true, Police = true, Medic = true }
local NOT_WEAPON = {
	Phone = true, ["Cell Phone"] = true, Radio = true, WalkieTalkie = true,
	Flashlight = true, Key = true, Keycard = true, Bag = true,
}

local UI_BG      = Color3.fromRGB(12, 14, 22)
local CARD_BG    = Color3.fromRGB(20, 23, 34)
local ROW_BG     = Color3.fromRGB(28, 32, 46)
local ACCENT     = Color3.fromRGB(140, 185, 255)
local TXT        = Color3.fromRGB(237, 240, 248)
local TXT_DIM    = Color3.fromRGB(122, 132, 156)
local GROUP_COL  = {
	["透视"] = Color3.fromRGB(120, 165, 255),
	["自瞄"] = Color3.fromRGB(255, 128, 96),
	["警长"] = Color3.fromRGB(255, 215, 0),
	["杀手"] = Color3.fromRGB(255, 78, 78),
	["趣味"] = Color3.fromRGB(190, 130, 255),
}

local function styleOf(r) return STYLE[r] or STYLE.Unknown end
local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in next, props or {} do o[k] = v end
	if parent then o.Parent = parent end
	return o
end
local function corner(o, r) new("UICorner", { CornerRadius = UDim.new(0, r or 8) }, o) return o end
local function stroke(o, col, th, tr)
	return new("UIStroke", {
		Color = col or Color3.fromRGB(58, 64, 80), Thickness = th or 1, Transparency = tr or 0.25,
	}, o)
end
local function uiParent()
	local ok, h = pcall(function() return gethui and gethui() end)
	if ok and h then return h end
	local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
	if ok2 and cg then return cg end
	return LP:WaitForChild("PlayerGui")
end

--==================== 清理旧实例 ====================
local PARENT = uiParent()
-- v21 修：旧版只清了 4 个固定名字，MechaHud / MechaGun / MechaToast 从来没被清过。
-- 上一份注入留下的 MechaHud 里那个准星圈会冻在屏幕上（旧脚本代际号失效后不再刷新，
-- 但 Frame.Visible 保持最后状态），于是新开自瞄 = 两个圈。改成按名字前缀全清。
local function killOld(parent)
	if not parent then return end
	local ok, kids = pcall(function() return parent:GetChildren() end)
	if not ok or not kids then return end
	for _, c in ipairs(kids) do
		local nm = c.Name
		if nm:sub(1, 5) == "Mecha" or nm:sub(1, 6) == "Hyouka" then
			pcall(function() c:Destroy() end)
		end
	end
end
killOld(PARENT)
pcall(function() killOld(LP:FindFirstChild("PlayerGui")) end)
-- Drawing 对象不属于任何 Gui，只能靠登记表回收。
-- getgenv() 在 Solara 里每次 execute_script 都隔离，老代码用 getgenv 存表等于永远拿不回来，
-- 必须放在共享的 _G 里。
pcall(function()
	if _G.MechaDrawing then
		for _, d in pairs(_G.MechaDrawing) do pcall(function() d:Remove() end) end
		_G.MechaDrawing = nil
	end
end)

--==================== 身份 ====================
local function roleOfPlayer(plr)
	local r = plr:GetAttribute("Role")
	if type(r) == "string" and r ~= "" then return r end
	if plr.Team then
		local t = plr.Team.Name:lower()
		if t:find("hunt") or t:find("kill") then return "Hunter" end
		if t:find("sheriff") then return "Sheriff" end
		if t:find("polic") or t:find("cop") then return "Police" end
		if t:find("medic") then return "Medic" end
		if t:find("surv") or t:find("innoc") then return "Survivor" end
	end
	return "Unknown"
end

local function roleOfModel(m)
	local team = m:GetAttribute("Team")
	if type(team) == "string" and team ~= "" then
		local t = team:lower()
		if t:find("hunt") or t:find("kill") or t:find("murder") then return "Hunter" end
		if t:find("sheriff") then return "Sheriff" end
		if t:find("polic") or t:find("cop") then return "Police" end
		if t:find("medic") then return "Medic" end
	end
	local r = m:GetAttribute("Role")
	if type(r) == "string" and r ~= "" then return r end
	return "Bot"
end

local function heldWeapon(ch)
	if not ch then return nil end
	for _, d in ipairs(ch:GetChildren()) do
		if d:IsA("Tool") and not NOT_WEAPON[d.Name] then return d.Name end
	end
	return nil
end

local function isDead(inst, hum)
	if hum and hum.Health <= 0 then return true end
	local ds, dd = inst:GetAttribute("DyingStart"), inst:GetAttribute("DyingDur")
	if type(ds) == "number" and type(dd) == "number" then
		if (os.time() - ds) > (dd + 0.2) then return true end
	end
	return false
end

--==================== 墙体遮挡检测 ====================
-- 从相机向目标头部投射线；排除自己与目标本身。0.12s 缓存一次，避免每帧全场射线。
local visCache = {}
local function isVisible(inst, toPos)
	local now = os.clock()
	local c = visCache[inst]
	if c and (now - c.t) < 0.12 then return c.v end

	local v = true
	local ok = pcall(function()
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local ex = {}
		if LP.Character then ex[#ex + 1] = LP.Character end
		if inst then ex[#ex + 1] = inst end
		params.FilterDescendantsInstances = ex
		params.IgnoreWater = true
		local from = CAM.CFrame.Position
		local hit = workspace:Raycast(from, toPos - from, params)
		v = (hit == nil)
	end)
	if not ok then v = true end
	visCache[inst] = { t = now, v = v }
	return v
end

--==================== 掉落枪 / 捡枪提醒 ====================
-- 杀手视角看不到文字提示，所以把"谁捡了枪"这件事直接画出来并标记
local gunGui = new("ScreenGui", {
	Name = "MechaGun", ResetOnSpawn = false, IgnoreGuiInset = true,
	DisplayOrder = 999, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, PARENT)

local gunPool = {}          -- [inst] = { tag = TextLabel }
local toasts = {}           -- 顶部滚动提示

local function gunTag(inst)
	local t = gunPool[inst]
	if not t then
		local lbl = new("TextLabel", {
			BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 12,
			TextColor3 = Color3.fromRGB(255, 235, 120),
			TextStrokeTransparency = 0.35, Visible = false,
			TextXAlignment = Enum.TextXAlignment.Center,
		}, gunGui)
		t = { tag = lbl }
		gunPool[inst] = t
	end
	return t
end

-- 顶部滚动提示
local toastGui = new("ScreenGui", {
	Name = "MechaToast", ResetOnSpawn = false, IgnoreGuiInset = true,
	DisplayOrder = 1030, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, PARENT)
local toastFrame = new("Frame", {
	Size = UDim2.fromOffset(360, 30), Position = UDim2.new(0.5, -180, 0, 62),
	BackgroundColor3 = Color3.fromRGB(255, 205, 0), BackgroundTransparency = 0.08,
	BorderSizePixel = 0, Visible = false, ZIndex = 10,
}, toastGui)
corner(toastFrame, 15)
local toastStroke = stroke(toastFrame, Color3.fromRGB(120, 80, 0), 2, 0)
local toastLabel = new("TextLabel", {
	Text = "", Font = Enum.Font.GothamBold, TextSize = 12.5,
	TextColor3 = Color3.fromRGB(25, 18, 0), BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1), ZIndex = 11,
}, toastFrame)

--==================== 顶部提示（单行覆盖，不排队）====================
-- 旧版 pushToast 里 task.wait 串行闪 3.4 秒，几条同时来就抢同一个 Label，
-- 还在屏幕中间糊一大片。现在：最新一条直接覆盖上一条，1.6 秒淡出，
-- 位置固定在顶部偏右一点，不挡视野，也不阻塞任何逻辑。
local toastToken = 0
local function pushToast(text, important)
	toastToken = toastToken + 1
	local my = toastToken
	toastLabel.Text = text
	if important then
		toastLabel.TextColor3 = Color3.fromRGB(30, 22, 0)
		toastFrame.BackgroundColor3 = Color3.fromRGB(255, 198, 46)
	else
		toastLabel.TextColor3 = Color3.fromRGB(226, 231, 243)
		toastFrame.BackgroundColor3 = Color3.fromRGB(26, 29, 38)
	end
	toastFrame.BackgroundTransparency = 0.08
	toastFrame.Visible = true
	task.delay(1.6, function()
		if my ~= toastToken then return end
		Tween:Create(toastFrame, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
		task.delay(0.32, function()
			if my == toastToken then toastFrame.Visible = false end
		end)
	end)
end

--==================== 捡枪提醒（只认「从地上捡走」，不认切枪）====================
-- 旧版监听「角色里多了一把没见过的 Tool」。问题是：别人的背包不复制给本地客户端，
-- 所以别人一切枪，角色里就换成一把「没见过的名字」→ 每人切一次枪喊一次；
-- 时间结束警察进场那波更是刷满屏，把人全挡住了。
-- 现在改成盯 Workspace.DroppedGuns：
--   地上的枪实例消失 + 有人身上多了同名的枪 = 真捡。切枪不经过掉落容器，彻底不会误报。
-- 按你的要求默认只喊关键的那种：平民捡走了警长/警察的枪（那等于告诉你警长没了）。
local pickupMark = {}          -- [playerName] = { gun, t }  ESP 用它给这个人加高亮
local droppedReg = {}          -- [Tool实例] = { name, t }
local pickCd = {}              -- [player|gun] = 上次提示时间，防同一件事连喊
local pickGlobalT = 0
local priorityGun = {}         -- [枪名] = "警长" / "警察"：这两个职业身上出现过的枪

local function heldGunName(ch)
	if not ch then return nil end
	for _, d in ipairs(ch:GetChildren()) do
		if d:IsA("Tool") and not NOT_WEAPON[d.Name] then return d.Name end
	end
	return nil
end

local function refreshPriorityGuns()
	for _, p in ipairs(Players:GetPlayers()) do
		local role = roleOfPlayer(p)
		if role == "Sheriff" or role == "Police" then
			local w = heldGunName(p.Character)
			if w then priorityGun[w] = (role == "Sheriff") and "警长" or "警察" end
		end
	end
end

local function findHolder(gname)
	for _, p in ipairs(Players:GetPlayers()) do
		local ch = p.Character
		if ch then
			for _, c in ipairs(ch:GetChildren()) do
				if c:IsA("Tool") and c.Name == gname then return p end
			end
		end
	end
	return nil
end

local function onGunPicked(gname)
	local holder = findHolder(gname)
	if not holder or holder == LP then return end
	local now = os.clock()
	local role = roleOfPlayer(holder)
	local ownerCn = priorityGun[gname]
	local important = (role == "Survivor") and ownerCn ~= nil
	-- 默认只报关键；切成「全部」才报所有捡枪
	if CFG.gunAlertMode ~= "all" and not important then return end
	local key = holder.Name .. "|" .. gname
	if pickCd[key] and now - pickCd[key] < 8 then return end
	if now - pickGlobalT < 1.0 then return end
	pickCd[key] = now
	pickGlobalT = now
	pickupMark[holder.Name] = { gun = gname, t = now, important = important }
	if CFG.gunAlert then
		if important then
			pushToast(string.format("%s 捡走了%s的枪 · %s", holder.Name, ownerCn, gname), true)
		else
			pushToast(string.format("%s 捡了 %s", holder.Name, gname), false)
		end
	end
end

local function scanDropped()
	local box = workspace:FindFirstChild("DroppedGuns")
	if not box then return end
	for _, g in ipairs(box:GetChildren()) do
		if g:IsA("Tool") and not droppedReg[g] then
			droppedReg[g] = { name = g.Name, t = os.clock() }
		end
	end
	local now = os.clock()
	for g, info in pairs(droppedReg) do
		if g.Parent ~= box then
			droppedReg[g] = nil
			-- 0.35 秒内来了又走，当流式复制抖动，不算捡
			if now - info.t > 0.35 then onGunPicked(info.name) end
		end
	end
end

task.spawn(function()
	while alive() do
		pcall(refreshPriorityGuns)
		pcall(scanDropped)
		task.wait(0.15)
	end
end)
--==================== ESP ====================
local espGui = new("ScreenGui", {
	Name = "MechaESP", ResetOnSpawn = false, IgnoreGuiInset = true,
	DisplayOrder = 998, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, PARENT)

local pool = {}
local function buildEsp(inst)
	local box = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false }, espGui)
	stroke(box, Color3.new(1, 1, 1), 1.3, 0.1)
	local nm = new("TextLabel", {
		BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.4,
		TextXAlignment = Enum.TextXAlignment.Center, Visible = false,
	}, espGui)
	local hpbg = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(18, 18, 22), BackgroundTransparency = 0.3,
		BorderSizePixel = 0, Visible = false,
	}, espGui)
	corner(hpbg, 2)
	local hpfill = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(90, 220, 120), BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, 0),
	}, hpbg)
	corner(hpfill, 2)
	local line = new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.6,
		BorderSizePixel = 0, Visible = false,
	}, espGui)
	pool[inst] = { box = box, name = nm, hpbg = hpbg, hpfill = hpfill, line = line }
	return pool[inst]
end
local function freeEsp(inst)
	local p = pool[inst]
	if p then
		for _, o in pairs(p) do pcall(function() o:Destroy() end) end
		pool[inst] = nil
	end
end

local function collect()
	local out = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LP then
			local ch = plr.Character
			local head = ch and ch:FindFirstChild("Head")
			local root = ch and ch:FindFirstChild("HumanoidRootPart")
			if head and root then
				local hum = ch:FindFirstChildOfClass("Humanoid")
				if not isDead(ch, hum) then
					out[#out + 1] = { inst = ch, head = head, root = root, hum = hum, plr = plr,
						role = roleOfPlayer(plr), label = plr.DisplayName or plr.Name }
				end
			end
		end
	end
	if CFG.showBots then
		local rb = workspace:FindFirstChild("RoundBots")
		if rb then
			for _, m in ipairs(rb:GetChildren()) do
				local hum = m:FindFirstChildOfClass("Humanoid")
				local head = m:FindFirstChild("Head")
				local root = m:FindFirstChild("HumanoidRootPart")
				if hum and head and root and not isDead(m, hum) then
					out[#out + 1] = { inst = m, head = head, root = root, hum = hum,
						role = roleOfModel(m), label = m.Name, isBot = true }
				end
			end
		end
	end
	return out
end

local VIEW = Vector2.new(CAM.ViewportSize.X, CAM.ViewportSize.Y)
local lastTargets = {}
local hunterList = {}
local sheriffList = {}

local function renderEsp()
	if not CFG.enabled then
		for inst in pairs(pool) do freeEsp(inst) end
		lastTargets = {}
		hunterList = {}
		return
	end
	VIEW = Vector2.new(CAM.ViewportSize.X, CAM.ViewportSize.Y)
	local me = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	local alive, targets, hunters = {}, {}, {}
	sheriffList = {}

	for _, t in ipairs(collect()) do
		local dist = me and (t.root.Position - me.Position).Magnitude or 0
		local skip = false
		if dist > CFG.fovDist then skip = true end
		if CFG.onlyImportant and not IMPORTANT[t.role] then skip = true end

		-- 墙体遮挡
		local vis = true
		if CFG.wallCheck or CFG.hideOccluded then
			vis = isVisible(t.inst, t.head.Position)
		end
		if CFG.hideOccluded and not vis then skip = true end

		local headPos = t.head.Position + Vector3.new(0, 0.55, 0)
		local feetPos = t.root.Position - Vector3.new(0, 3.1, 0)
		local h2, on1 = CAM:WorldToViewportPoint(headPos)
		local f2, on2 = CAM:WorldToViewportPoint(feetPos)

		if t.role == "Sheriff" or t.role == "Police" then
			local hp2 = t.hum and t.hum.Health or 100
			sheriffList[#sheriffList + 1] = { name = t.label, role = t.role, dist = dist, hp = hp2,
				onScreen = (on1 and h2.Z > 0) or false }
		end

		if t.role == "Hunter" then
			local hp = t.hum and t.hum.Health or 100
			hunters[#hunters + 1] = { name = t.label, dist = dist, hp = hp,
				onScreen = (on1 and h2.Z > 0) or false }
		end

		if not skip and on1 and on2 and h2.Z > 0 then
			local st = styleOf(t.role)
			local ht = math.abs(f2.Y - h2.Y)
			local wd = ht * 0.48
			local x = (h2.X + f2.X) / 2 - wd / 2
			local y = h2.Y
			local e = pool[t.inst] or buildEsp(t.inst)
			alive[t.inst] = true
			local col = st.col
			if not vis then
				col = Color3.new(col.R * 0.42, col.G * 0.42, col.B * 0.42)
			end

			-- 捡枪标记：整条金色高亮，方框加粗加亮
			local pname = t.plr and t.plr.Name
			local mk = pname and pickupMark[pname]
			local marked = mk and (os.clock() - mk.t) < CFG.gunMarkSec
			if marked then
				col = Color3.fromRGB(255, 215, 0)
			end

			e.box.Visible = CFG.box
			e.box.Position = UDim2.fromOffset(x, y)
			e.box.Size = UDim2.fromOffset(wd, ht)
			for _, s in ipairs(e.box:GetChildren()) do
				if s:IsA("UIStroke") then
					s.Color = col
					s.Thickness = marked and 4 or 1.3
					s.Transparency = marked and 0 or 0.1
				end
			end

			if CFG.health then
				local hum = t.hum or t.inst:FindFirstChildOfClass("Humanoid")
				local frac = 1
				if hum and hum.MaxHealth > 0 then frac = math.clamp(hum.Health / hum.MaxHealth, 0, 1) end
				e.hpbg.Visible = true
				e.hpbg.Position = UDim2.fromOffset(x - 6, y)
				e.hpbg.Size = UDim2.fromOffset(3, ht)
				e.hpfill.Size = UDim2.new(1, 0, frac, 0)
				e.hpfill.Position = UDim2.new(0, 0, 1 - frac, 0)
				e.hpfill.BackgroundColor3 = Color3.fromRGB(
					math.floor(255 * (1 - frac)), math.floor(220 * frac), 90)
			else
				e.hpbg.Visible = false
			end

			if CFG.name then
				local txt = string.format("%s  %s  %dm", st.cn, t.label, math.floor(dist))
				if CFG.weapon then
					local w = heldWeapon(t.inst)
					if w then txt = txt .. "  " .. w end
				end
				if not vis then txt = txt .. "  墙后" end
				if marked then
					txt = "★ " .. txt .. "  (" .. mk.gun .. ")"
				end
				-- 字号自适应：标签高度跟着字号走，手机小字号时紧贴方框顶部
				local ns = CFG.nameSize
				local lblH = math.floor(ns * 1.45) + 2
				e.name.Visible = true
				e.name.Position = UDim2.fromOffset(x + wd / 2 - 150, y - lblH)
				e.name.TextSize = ns
				e.name.Size = UDim2.fromOffset(300, lblH)
				if marked then
					e.name.TextColor3 = Color3.fromRGB(20, 18, 0)
					e.name.BackgroundColor3 = Color3.fromRGB(255, 215, 0)
					e.name.BackgroundTransparency = 0.05
					e.name.TextStrokeTransparency = 1
					e.name.Size = UDim2.fromOffset(340, lblH + 4)
					e.name.Position = UDim2.fromOffset(x + wd / 2 - 170, y - lblH - 2)
				else
					e.name.TextColor3 = col
					e.name.BackgroundTransparency = 1
					e.name.TextStrokeTransparency = 0.4
				end
				e.name.Text = txt
			else
				e.name.Visible = false
			end

			if CFG.line then
				e.line.Visible = true
				local fromX, fromY = VIEW.X / 2, VIEW.Y
				local dx, dy = (x + wd / 2) - fromX, (y + ht) - fromY
				local len = math.sqrt(dx * dx + dy * dy)
				e.line.Position = UDim2.fromOffset(fromX, fromY)
				e.line.Size = UDim2.fromOffset(marked and 3 or 1, len)
				e.line.Rotation = math.deg(math.atan2(dy, dx)) + 90
				if marked then
					e.line.BackgroundColor3 = Color3.fromRGB(255, 215, 0)
					e.line.BackgroundTransparency = 0
				elseif CFG.rainbowLine then
					e.line.BackgroundColor3 = Color3.fromHSV((os.clock() * 0.22 + dist / 260) % 1, 0.85, 1)
				else
					e.line.BackgroundColor3 = col
				end
			else
				e.line.Visible = false
			end

			targets[#targets + 1] = { t = t, dist = dist, role = t.role,
				sx = h2.X, sy = h2.Y + ht * 0.35, head = t.head, root = t.root, vis = vis }
		end
	end

	for inst in pairs(pool) do
		if not alive[inst] then freeEsp(inst) end
	end
	lastTargets = targets
	--==================== 地上掉落的枪 ====================
	local gunAlive = {}
	if CFG.showGuns then
		local dg = workspace:FindFirstChild("DroppedGuns")
		if dg then
			-- v22：只标最近的 6 把、60 米内。原来全图每把都出字，一屏全是「▣ xxx 37m」
			local cand = {}
			for _, g in ipairs(dg:GetChildren()) do
				local bp = g:IsA("BasePart") and g or g:FindFirstChildWhichIsA("BasePart")
				if bp and me then
					local dd = (bp.Position - me.Position).Magnitude
					if dd <= 60 then cand[#cand + 1] = { g = g, part = bp, d = dd } end
				end
			end
			table.sort(cand, function(a, b) return a.d < b.d end)
			for i = 1, math.min(#cand, 6) do
				local g, part, dd = cand[i].g, cand[i].part, cand[i].d
				local wp, on = CAM:WorldToViewportPoint(part.Position)
				if on and wp.Z > 0 then
					local e = gunTag(g)
					gunAlive[g] = true
					e.tag.Visible = true
					e.tag.Position = UDim2.fromOffset(wp.X - 90, wp.Y - 20)
					e.tag.Size = UDim2.fromOffset(180, 16)
					e.tag.Text = "▣ " .. tostring(g.Name) .. "  " .. math.floor(dd) .. "m"
				end
			end
		end
	end
	for inst, e in pairs(gunPool) do
		if not gunAlive[inst] then e.tag.Visible = false end
	end

	table.sort(hunters, function(a, b) return a.dist < b.dist end)
	table.sort(sheriffList, function(a, b) return a.dist < b.dist end)
	hunterList = hunters
end

--==================== 准星圈 / 雷达（纯 UI，不依赖 Drawing）====================
-- 很多手机执行器不支持 Drawing，所以这两个都用 GuiObject 画，任何平台都能显示
local hudGui = new("ScreenGui", {
	Name = "MechaHud", ResetOnSpawn = false, IgnoreGuiInset = true,
	DisplayOrder = 997, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, PARENT)

-- 准星吸附圈
local aimRing = new("Frame", {
	BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false,
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(100, 100),
}, hudGui)
corner(aimRing, 9999)
local aimRingStroke = new("UIStroke", { Thickness = 1.6, Color = ACCENT, Transparency = 0.35 }, aimRing)

-- 雷达
local RADAR_RANGE = 85
local radarBg = new("Frame", {
	BackgroundColor3 = Color3.fromRGB(10, 12, 18), BackgroundTransparency = 0.72,
	BorderSizePixel = 0, Visible = false, Size = UDim2.fromOffset(170, 170),
}, hudGui)
corner(radarBg, 9999)
stroke(radarBg, Color3.fromRGB(90, 110, 150), 1, 0.45)
local radarCenter = new("Frame", {
	Size = UDim2.fromOffset(5, 5), BackgroundColor3 = Color3.fromRGB(130, 200, 255),
	BackgroundTransparency = 0.15, BorderSizePixel = 0,
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
}, radarBg)
corner(radarCenter, 3)
local radarDotsUi = {}
for i = 1, 14 do
	local d = new("Frame", {
		Size = UDim2.fromOffset(6, 6), BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0, Visible = false, AnchorPoint = Vector2.new(0.5, 0.5),
	}, radarBg)
	corner(d, 3)
	radarDotsUi[i] = d
end

local function updateRadar()
	local show = CFG.radar and CFG.enabled and not uiHidden
	radarBg.Visible = show
	if not show then
		for _, d in ipairs(radarDotsUi) do d.Visible = false end
		return
	end
	local sc = CFG.uiScale or 1
	local R = 82 * sc
	radarBg.Size = UDim2.fromOffset(R * 2, R * 2)
	radarBg.Position = UDim2.new(1, -R * 2 - 24 * sc, 1, -R * 2 - 24 * sc)

	local me = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	if not me then
		for _, d in ipairs(radarDotsUi) do d.Visible = false end
		return
	end
	local cf = CAM.CFrame
	local fwd = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	local rgt = Vector3.new(cf.RightVector.X, 0, cf.RightVector.Z)
	if fwd.Magnitude < 0.01 then fwd = Vector3.new(0, 0, -1) end
	fwd = fwd.Unit
	if rgt.Magnitude < 0.01 then rgt = Vector3.new(1, 0, 0) end
	rgt = rgt.Unit

	local i = 0
	for _, tg in ipairs(lastTargets) do
		if i < #radarDotsUi then
			local rel = tg.t.root.Position - me.Position
			local f = rel:Dot(fwd)
			local s = rel:Dot(rgt)
			local dist = math.sqrt(f * f + s * s)
			if dist <= RADAR_RANGE then
				i = i + 1
				local dot = radarDotsUi[i]
				dot.Position = UDim2.fromScale(0.5 + (s / RADAR_RANGE) * 0.5, 0.5 - (f / RADAR_RANGE) * 0.5)
				dot.BackgroundColor3 = styleOf(tg.role).col
				dot.Visible = true
			end
		end
	end
	for j = i + 1, #radarDotsUi do radarDotsUi[j].Visible = false end
end

--==================== 自瞄 ====================
local aimHeld = false
UIS.InputBegan:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton2 then aimHeld = true end
end)
UIS.InputEnded:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton2 then aimHeld = false end
end)

local ROLE_PRI = { Hunter = 0, Sheriff = 1, Police = 1, Medic = 2, Survivor = 3, Unknown = 4, Bot = 5 }

-- 选目标：每帧实时投影。用上一帧缓存坐标会过冲，这是"鼠标被转飞"的根源之一。
local function pickTarget()
	local best, bestKey, bestWP = nil, math.huge, nil
	local cx, cy = VIEW.X / 2, VIEW.Y / 2
	local head = CFG.aimHead
	for _, tg in ipairs(lastTargets) do
		if not (CFG.aimOnlyHunter and tg.role ~= "Hunter") then
			if tg.vis == false and not CFG.aimWall then
				-- 墙后目标不吸，否则会一直朝墙里转
			else
				local part = head and tg.head or tg.root
				local wp, on = CAM:WorldToViewportPoint(part.Position)
				if on then
					local dx, dy = wp.X - cx, wp.Y - cy
					local sd = math.sqrt(dx * dx + dy * dy)
					if sd <= CFG.aimFov then
						local key = (ROLE_PRI[tg.role] or 3) * 1e6 + sd
						if key < bestKey then
							bestKey, best, bestWP = key, tg, wp
						end
					end
				end
			end
		end
	end
	return best, bestWP
end

local lastAimT = os.clock()
local lockInst, lockTs = nil, 0
local aimOnSince = 0
local aimStallT = nil
local smX, smY = nil, nil        -- 目标屏幕坐标的轻低通：只压投影噪声，不承担减速

-- 抖动的根因（v20 之前一直没解决这个）：
--   步长 = 误差 × 增益，再被 AIM_MAX_STEP 硬截断。误差一过线就被截成常量，
--   下一帧误差变小又掉回下面，步长在「上限 / 小值」之间来回跳 → 看着就是抖。
-- v22 改成「角速度限幅 + 亚像素残差缓冲」：速度连续、不硬截断，
-- mousemoverel 只吃整像素，所以把零头攒到下一帧一起走，慢速时也不会一格一格地顿。
local AIM_PX_PER_SEC_MAX = 780     -- 电脑端吸附的最高角速度（像素/秒）
local AIM_DEADZONE_PX = 3
local AIM_RESIDUAL_MAX = 3
local resX, resY = 0, 0

local CAM_DEG_PER_SEC_MAX = 190    -- 手机端相机最高转速（度/秒）
local CAM_DEADZONE_DEG = 0.7
local camAimPos = nil              -- 目标世界坐标的低通，抵消对面跑动导致的跳变

local function aimStep()
	if aimRing then
		local show = _G.MechaAim and CFG.showFovRing and CFG.enabled and not uiHidden
		aimRing.Visible = show
		if show then
			local r = CFG.aimFov
			aimRing.Size = UDim2.fromOffset(r * 2, r * 2)
		end
	end

	-- Solara 把 UIS.WindowFocused 劫持成了 Signal 对象，不是 boolean。
	-- 只有真正拿到 boolean 时才用它判断，否则当作已聚焦（不阻塞自瞄）。
	local wf = UIS.WindowFocused
	local focused = true
	if type(wf) == "boolean" then
		focused = wf
	else
		local ok, v = pcall(function() return UIS:GetFocusedTextBox() end)
		if ok and v ~= nil then focused = true end
	end

	local active = CFG.enabled and _G.MechaAim and not uiOpened and focused
		and (CFG.aimAlways or aimHeld)

	-- 桌面执行器没有 mousemoverel 才禁用；手机改走相机吸附
	if not HAS_MOUSE and not IS_MOBILE and not CFG.aimMobileCam then active = false end

	-- 调试表：外部可读，用来判断"为什么没吸"
	if _G.MechaDbg then
		_G.MechaDbg.aim = _G.MechaAim
		_G.MechaDbg.enabled = CFG.enabled
		_G.MechaDbg.uiOpened = uiOpened
		_G.MechaDbg.focus = focused
		_G.MechaDbg.aimAlways = CFG.aimAlways
		_G.MechaDbg.held = aimHeld
		_G.MechaDbg.active = active
		_G.MechaDbg.targets = #lastTargets
		_G.MechaDbg.moved = 0
		_G.MechaDbg.list = {}
		for i, x in ipairs(lastTargets) do
			local part0 = CFG.aimHead and x.head or x.root
			local wp0, on0 = CAM:WorldToViewportPoint(part0.Position)
			local sd = -1
			if on0 then
				sd = math.sqrt((wp0.X - VIEW.X / 2) ^ 2 + (wp0.Y - VIEW.Y / 2) ^ 2)
			end
			_G.MechaDbg.list[i] = string.format("%s %dm vis=%s on=%s sd=%.0f",
				tostring(x.role), math.floor(x.dist), tostring(x.vis), tostring(on0), sd)
		end
		_G.MechaDbg.fov = CFG.aimFov
	end

	if not active then
		lockInst = nil
		aimOnSince = 0
		smX, smY = nil, nil
		camAimPos = nil
		resX, resY = 0, 0
		return
	end

	local nowT = os.clock()
	local dt = math.clamp(nowT - lastAimT, 0.001, 0.05)
	lastAimT = nowT

	-- 防失控保险：10 分钟硬上限（正常一局都到不了）
	if aimOnSince == 0 then aimOnSince = nowT; aimStallT = nil end
	if (nowT - aimOnSince) > 600 then
		_G.MechaAim = false
		aimOnSince = 0
		return
	end
	if aimStallT and (nowT - aimStallT) > 5 then
		aimOnSince = 0
		aimStallT = nil
	end

	-- 目标粘滞 0.5s：两个目标之间来回拉也是抖动来源
	local tg, wp
	if lockInst and (nowT - lockTs) < 0.5 then
		for _, x in ipairs(lastTargets) do
			if x.t.inst == lockInst then
				local part0 = CFG.aimHead and x.head or x.root
				local w, on = CAM:WorldToViewportPoint(part0.Position)
				if on then tg, wp = x, w end
				break
			end
		end
	end
	if not tg then
		tg, wp = pickTarget()
		if tg then lockInst, lockTs = tg.t.inst, nowT end
	end
	if not tg or not wp then
		return
	end

	-- 吸附速度滑杆：1 = 最快，100 = 最慢。gain 是「每秒能吃掉的比例」
	local sp = math.clamp(CFG.smooth or 45, 1, 100)
	local gain = 0.30 + (1 - (sp - 1) / 99) * 0.90

	local part = CFG.aimHead and tg.head or tg.root
	local useCam = (not HAS_MOUSE) or CFG.aimMobileCam

	if useCam then
		-- 相机路径：目标世界坐标先低通，再按「度/秒」限速插值
		-- → 匀速转过去，靠近时自然减速收口，不会每帧 10 度地一跳一跳
		if camAimPos then
			camAimPos = camAimPos:Lerp(part.Position, math.clamp(dt * 16, 0, 1))
		else
			camAimPos = part.Position
		end
		local camPos = CAM.CFrame.Position
		local want = camAimPos - camPos
		if want.Magnitude > 0.6 then
			local cur = CAM.CFrame.LookVector
			local ang = math.deg(math.acos(math.clamp(cur:Dot(want.Unit), -1, 1)))
			if ang > CAM_DEADZONE_DEG then
				local maxDeg = CAM_DEG_PER_SEC_MAX * gain * dt
				local frac = math.clamp(maxDeg / math.max(ang, 1e-3), 0, 1)
				local goal = CFrame.lookAt(camPos, camAimPos, Vector3.new(0, 1, 0))
				CAM.CFrame = CAM.CFrame:Lerp(goal, frac)
			end
		end
		if _G.MechaDbg then _G.MechaDbg.mode = "camera" end
	else
		if smX then
			local a = math.clamp(dt * 26, 0, 1)
			smX = smX + (wp.X - smX) * a
			smY = smY + (wp.Y - smY) * a
		else
			smX, smY = wp.X, wp.Y
		end
		local cx, cy = VIEW.X / 2, VIEW.Y / 2
		local dx, dy = smX - cx, smY - cy
		local d = math.sqrt(dx * dx + dy * dy)

		if d > AIM_DEADZONE_PX then
			-- 本帧允许走的像素：受最高速度限制，也永远不超过剩余误差
			local px = math.min(AIM_PX_PER_SEC_MAX * gain * dt, d - AIM_DEADZONE_PX)
			if px > 0 then
				local ux, uy = dx / d, dy / d
				resX = math.clamp(resX + ux * px, -AIM_RESIDUAL_MAX, AIM_RESIDUAL_MAX)
				resY = math.clamp(resY + uy * px, -AIM_RESIDUAL_MAX, AIM_RESIDUAL_MAX)
				local ix = math.floor(resX + 0.5)
				local iy = math.floor(resY + 0.5)
				if ix ~= 0 or iy ~= 0 then
					resX = resX - ix
					resY = resY - iy
					pcall(function() mousemoverel(ix, iy) end)
				end
				if _G.MechaDbg then
					_G.MechaDbg.tg = true
					_G.MechaDbg.d = d
					_G.MechaDbg.moved = px
					_G.MechaDbg.dx = dx
					_G.MechaDbg.dy = dy
				end
			end
		end

		if _G.MechaDbg then _G.MechaDbg.mode = "mouse" end
		if CFG.autoFire and d < math.max(CFG.aimFov * 0.22, 14) then
			pcall(function() mouse1click() end)
		end
	end
end
-- 相机优先级 +10：确保在游戏相机脚本之后执行，不然刚放开就被锁回去
pcall(function()
	RunService:BindToRenderStep("MechaMouseRelease", Enum.RenderPriority.Camera.Value + 10, function()
		if not alive() then return end
		if isForcedUnlock or (uiOpened and CFG.autoUnlockOnOpen) then
			pcall(function()
				UIS.MouseBehavior = Enum.MouseBehavior.Default
				UIS.MouseIconEnabled = true
			end)
		elseif not isForcedUnlock then
			pcall(function()
				if UIS.MouseBehavior == Enum.MouseBehavior.Default then
					UIS.MouseBehavior = Enum.MouseBehavior.LockCenter
				end
			end)
		end
	end)
end)

RunService.RenderStepped:Connect(function()
	if not alive() then return end
	pcall(renderEsp)
	pcall(updateRadar)
	-- 只在按了 G 的时候才释放鼠标。
	-- 第一人称下放开鼠标就没法转视角，所以绝不能自动放。
	if isForcedUnlock or (uiOpened and CFG.autoUnlockOnOpen) then
		pcall(function()
			if UIS.MouseBehavior ~= Enum.MouseBehavior.Default then
				UIS.MouseBehavior = Enum.MouseBehavior.Default
			end
			if not UIS.MouseIconEnabled then UIS.MouseIconEnabled = true end
		end)
	end
	pcall(aimStep)
end)

--==================== 灵动岛 v22b：右侧抽屉（用户选的 B 形态）====================
-- 形态：默认只有屏幕右侧一个 28px 圆点（三条细线随状态变色/跳动），点一下从右侧滑出
--       整块面板，面板贴在圆点左边，圆点自己就是把手；再点一次滑回去。
--       圆点可以拖，但只改偏移量，面板永远跟着它。
-- 视觉：纯深色 + 1px 细线 + 极细控件，没有发光层 / 渐变带 / 呼吸光晕（那是上一版"难看"的来源）。
local DOT = 28
local PAN_W_MAX, PAN_H_MAX = 322, 520
local HEAD_H = 36

local function rotPanelSize()
	local vh = (VIEW and VIEW.Y) or 1080
	local vw = (VIEW and VIEW.X) or 1920
	local w = math.clamp(vw * 0.78, 230, PAN_W_MAX)
	local h = math.clamp(vh - 140, 240, PAN_H_MAX)
	return math.floor(w), math.floor(h)
end

local uiGui = new("ScreenGui", {
	Name = "MechaUI", ResetOnSpawn = false, IgnoreGuiInset = true,
	DisplayOrder = 1024, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, PARENT)

-- 手机屏幕小，整套 UI 按比例缩小（电脑 100%，手机 55%）
local uiScaleObj = new("UIScale", { Scale = CFG.uiScale }, uiGui)

--==================== 抽屉面板（默认藏在屏幕右侧之外）====================
local panel = new("Frame", {
	Name = "MechaDrawer", Size = UDim2.fromOffset(PAN_W_MAX, PAN_H_MAX),
	AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, PAN_W_MAX + 80, 0.5, 0),
	BackgroundColor3 = Color3.fromRGB(13, 14, 19), BackgroundTransparency = 0.05,
	BorderSizePixel = 0, ClipsDescendants = true, Visible = false, ZIndex = 4,
}, uiGui)
local panCorner = corner(panel, 14)
local panStroke = stroke(panel, Color3.fromRGB(118, 126, 148), 1, 0.5)

-- 面板头部：标题 + 目标数 + 一条 1px 分割线
local headTitle = new("TextLabel", {
	Text = "机械脚本", Font = Enum.Font.GothamBold, TextSize = 11.5,
	TextColor3 = Color3.fromRGB(206, 212, 228), BackgroundTransparency = 1,
	Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -110, 0, HEAD_H - 6),
	TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 6,
}, panel)
local statTxt = new("TextLabel", {
	Text = "", Font = Enum.Font.GothamMedium, TextSize = 10,
	TextColor3 = TXT_DIM, BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 0),
	Size = UDim2.fromOffset(96, HEAD_H - 6), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 6,
}, panel)
local headLine = new("Frame", {
	Size = UDim2.new(1, -28, 0, 1), Position = UDim2.fromOffset(14, HEAD_H - 6),
	BackgroundColor3 = Color3.fromRGB(118, 126, 148), BackgroundTransparency = 0.8,
	BorderSizePixel = 0, ZIndex = 6,
}, panel)

--==================== 默认态：右侧 28px 圆点（把手）====================
local island = new("Frame", {
	Name = "IslandDot", Size = UDim2.fromOffset(DOT, DOT),
	AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0),
	BackgroundColor3 = Color3.fromRGB(13, 14, 19), BackgroundTransparency = 0.12,
	BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 8,
}, uiGui)
local islCorner = corner(island, DOT / 2)
local islStroke = stroke(island, Color3.fromRGB(118, 126, 148), 1, 0.55)

-- 三条细线 = 状态（自瞄中就跳，展开是青色，待机是冷蓝）
local indWrap = new("Frame", {
	Size = UDim2.fromOffset(14, 12), Position = UDim2.fromOffset(7, 8),
	BackgroundTransparency = 1, ZIndex = 9,
}, island)
local indBars = {}
for i = 1, 3 do
	indBars[i] = new("Frame", {
		Size = UDim2.fromOffset(2, 4), Position = UDim2.fromOffset((i - 1) * 4.5, 8),
		BackgroundColor3 = ACCENT, BorderSizePixel = 0,
	}, indWrap)
	corner(indBars[i], 1)
end

local indPhase = 0
RunService.RenderStepped:Connect(function()
	if not alive() then return end
	indPhase = indPhase + 0.13
	local aiming = _G.MechaAim and CFG.enabled and not uiOpened
	local opening = uiOpened
	for i, b in ipairs(indBars) do
		local hh = 4
		if aiming then
			hh = 4 + (math.sin(indPhase + i * 0.9) * 0.5 + 0.5) * 7
		elseif opening then
			hh = 3 + i
		end
		b.Size = UDim2.fromOffset(2, hh)
		b.Position = UDim2.fromOffset((i - 1) * 4.5, 12 - hh)
		if aiming then
			b.BackgroundColor3 = Color3.fromRGB(255, 92, 92)
		elseif opening then
			b.BackgroundColor3 = Color3.fromRGB(84, 214, 190)
		else
			b.BackgroundColor3 = ACCENT
		end
	end
end)

-- 面板位置永远由圆点算出来：右边缘贴住圆点左边 6px；关的时候整块推到屏幕右侧之外
local function drawerPos(open)
	local ip = island.Position
	local w = panel.Size.X.Offset
	if open then
		return UDim2.new(ip.X.Scale, ip.X.Offset - DOT - 6, ip.Y.Scale, ip.Y.Offset)
	end
	return UDim2.new(ip.X.Scale, ip.X.Offset + w + 60, ip.Y.Scale, ip.Y.Offset)
end

--==================== 拖拽 + 点击（圆点既是把手也是按钮）====================
local dragZone = new("TextButton", {
	Text = "", BackgroundTransparency = 1, AutoButtonColor = false,
	Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(0, 0), ZIndex = 10,
}, island)

local drag = false
local startMouse, startPos
local movedThisPress = 0

local function clampDot(xOff, yOff)
	local vp = CAM.ViewportSize
	local vw, vh = vp.X, vp.Y
	-- 圆心 AnchorPoint(1,0.5)：X 偏移范围 [-（vw-DOT）, -2]；Y 以 0.5 为基准
	xOff = math.clamp(xOff, -(vw - DOT - 4), -4)
	yOff = math.clamp(yOff, -(vh / 2 - DOT), (vh / 2 - DOT))
	return xOff, yOff
end

dragZone.InputBegan:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
		-- 游戏内鼠标被锁定（LockCenter）时 InputChanged 会给异常位移，锁定时只允许点击
		local free = true
		pcall(function() free = (UIS.MouseBehavior == Enum.MouseBehavior.Default) end)
		if not free then return end
		drag = true
		startMouse = i.Position
		startPos = island.Position
		movedThisPress = 0
	end
end)

UIS.InputChanged:Connect(function(i)
	if not drag then return end
	if i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch then
		local d = i.Position - startMouse
		movedThisPress = math.max(movedThisPress, math.abs(d.X) + math.abs(d.Y))
		if movedThisPress > 4 then
			local xo, yo = clampDot(startPos.X.Offset + d.X, startPos.Y.Offset + d.Y)
			island.Position = UDim2.new(startPos.X.Scale, xo, startPos.Y.Scale, yo)
			if uiOpened then panel.Position = drawerPos(true) end
		end
	end
end)

UIS.InputEnded:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
		drag = false
	end
end)
dragZone.InputEnded:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
		drag = false
	end
end)

dragZone.MouseButton1Click:Connect(function()
	if movedThisPress <= 4 then
		setOpened(not uiOpened)
	end
	movedThisPress = 0
end)

-- 根治"粘鼠标"：每 50ms 检查左键是否还按着，松开立即复位
task.spawn(function()
	while island.Parent and alive() do
		if drag then
			local held = true
			pcall(function()
				held = UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
			end)
			if not held then drag = false end
		end
		task.wait(0.05)
	end
end)

--==================== 危险警告（杀手靠近）====================
local dangerFrame = new("Frame", {
	Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
	BorderSizePixel = 0, Visible = false, ZIndex = 1,
}, uiGui)
local dangerStroke = new("UIStroke", {
	Thickness = 6, Color = Color3.fromRGB(255, 40, 40), Transparency = 1,
}, dangerFrame)

local dangerPhase = 0
local function updateDanger()
	local near = nil
	for _, h in ipairs(hunterList) do
		if not near or h.dist < near then near = h.dist end
	end
	local on = CFG.dangerWarn and CFG.enabled and not uiHidden and near ~= nil and near < CFG.dangerDist
	dangerFrame.Visible = on
	if not on then
		dangerStroke.Transparency = 1
		return
	end
	dangerPhase = dangerPhase + 0.16
	local closeness = 1 - (near / CFG.dangerDist)          -- 0(远) ~ 1(贴脸)
	local pulse = (math.sin(dangerPhase) * 0.5 + 0.5)       -- 0~1 呼吸
	local alpha = math.clamp(0.18 + closeness * 0.5 + pulse * 0.16, 0, 1)
	dangerStroke.Transparency = 1 - alpha
	dangerStroke.Thickness = 4 + closeness * 8
end

RunService.RenderStepped:Connect(function()
	if not alive() then return end
	pcall(updateDanger)
end)

--==================== 内容区 ====================
local body = new("ScrollingFrame", {
	Position = UDim2.fromOffset(0, HEAD_H + 2), Size = UDim2.new(1, 0, 1, -HEAD_H - 8),
	BackgroundTransparency = 1, BorderSizePixel = 0,
	ScrollBarThickness = 2, ScrollBarImageColor3 = Color3.fromRGB(110, 118, 138),
	ScrollBarImageTransparency = 0.5,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y,
	Visible = false, ZIndex = 2,
}, panel)
new("UIPadding", {
	PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12),
	PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 12),
}, body)
new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, body)

local order = 0

--==================== 折叠组（线条风：标题 + 一条 1px 线，没有卡片底）====================
local function makeGroup(title)
	order = order + 1
	local accent = GROUP_COL[title] or ACCENT
	local g = new("Frame", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, LayoutOrder = order,
	}, body)
	new("UIListLayout", { Padding = UDim.new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder }, g)

	local hdr = new("TextButton", {
		Text = "", BackgroundTransparency = 1, AutoButtonColor = false,
		Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 1,
	}, g)
	new("Frame", {
		Size = UDim2.fromOffset(2, 11), Position = UDim2.fromOffset(0, 8),
		BackgroundColor3 = accent, BorderSizePixel = 0,
	}, hdr)
	new("TextLabel", {
		Text = title, Font = Enum.Font.GothamBold, TextSize = 10.5,
		TextColor3 = Color3.fromRGB(150, 158, 176), BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -40, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
	}, hdr)
	local sign = new("TextLabel", {
		Text = "+", Font = Enum.Font.GothamBold, TextSize = 14,
		TextColor3 = Color3.fromRGB(120, 128, 148), BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -2, 0, 0),
		Size = UDim2.fromOffset(16, 26), TextXAlignment = Enum.TextXAlignment.Right,
	}, hdr)
	new("Frame", {
		Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = Color3.fromRGB(118, 126, 148),
		BackgroundTransparency = 0.86, BorderSizePixel = 0, LayoutOrder = 2,
	}, g)

	local inner = new("Frame", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, LayoutOrder = 3, Visible = false,
	}, g)
	new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, inner)
	new("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 9) }, inner)

	local expanded = false
	local function setExpanded(v)
		expanded = v
		inner.Visible = v
		sign.Text = v and "−" or "+"
		sign.TextColor3 = v and accent or Color3.fromRGB(120, 128, 148)
	end
	hdr.MouseButton1Click:Connect(function() setExpanded(not expanded) end)

	return {
		inner = inner,
		expand = function() setExpanded(true) end,
		collapse = function() setExpanded(false) end,
	}
end

--==================== 控件（极细）====================
local function makeToggle(parent, text, default, cb)
	local row = new("Frame", {
		Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1,
	}, parent)
	local lab = new("TextLabel", {
		Text = text, Font = Enum.Font.Gotham, TextSize = 11.5,
		TextColor3 = Color3.fromRGB(212, 218, 230), BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, -42, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)
	local trk = new("TextButton", {
		Text = "", AutoButtonColor = false, BorderSizePixel = 0,
		BackgroundColor3 = Color3.fromRGB(46, 50, 62),
		Size = UDim2.fromOffset(30, 14), AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
	}, row)
	corner(trk, 7)
	local knob = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(148, 156, 174), BorderSizePixel = 0,
		Size = UDim2.fromOffset(10, 10), Position = UDim2.fromOffset(2, 2),
	}, trk)
	corner(knob, 5)

	local state = default and true or false
	local function render(anim)
		local info = TweenInfo.new(anim and 0.14 or 0)
		Tween:Create(trk, info, {
			BackgroundColor3 = state and ACCENT or Color3.fromRGB(46, 50, 62),
		}):Play()
		Tween:Create(knob, info, {
			Position = state and UDim2.fromOffset(18, 2) or UDim2.fromOffset(2, 2),
			BackgroundColor3 = state and Color3.fromRGB(16, 18, 26) or Color3.fromRGB(148, 156, 174),
		}):Play()
		lab.TextColor3 = state and Color3.fromRGB(232, 236, 245) or Color3.fromRGB(146, 153, 170)
	end
	render(false)
	trk.MouseButton1Click:Connect(function()
		state = not state
		render(true)
		if cb then cb(state) end
	end)
	return { set = function(v) state = v; render(true) end }
end

local function makeSlider(parent, text, min, max, default, unit, cb)
	local row = new("Frame", {
		Size = UDim2.new(1, 0, 0, 36), BackgroundTransparency = 1,
	}, parent)
	new("TextLabel", {
		Text = text, Font = Enum.Font.Gotham, TextSize = 11,
		TextColor3 = Color3.fromRGB(190, 197, 212), BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, -80, 0, 14),
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)
	local val = new("TextLabel", {
		Text = "", Font = Enum.Font.GothamMedium, TextSize = 10.5,
		TextColor3 = ACCENT, BackgroundTransparency = 1,
		Position = UDim2.new(1, 0, 0, 6), Size = UDim2.new(0, 76, 0, 14),
		TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0),
	}, row)
	local bar = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(48, 52, 64), BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 2), Position = UDim2.new(0, 0, 1, -10),
	}, row)
	corner(bar, 1)
	local fill = new("Frame", {
		BackgroundColor3 = ACCENT, BorderSizePixel = 0, Size = UDim2.new(0, 0, 1, 0),
	}, bar)
	corner(fill, 1)
	local knob = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(238, 242, 250), BorderSizePixel = 0,
		Size = UDim2.fromOffset(8, 8), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
	}, bar)
	corner(knob, 4)

	local v = default
	local function render()
		local a = (v - min) / math.max(max - min, 1e-6)
		fill.Size = UDim2.new(a, 0, 1, 0)
		knob.Position = UDim2.new(a, 0, 0.5, 0)
		val.Text = tostring(v) .. (unit or "")
	end
	local dragging = false
	local function fromX(x)
		local a = (x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1)
		v = math.clamp(math.floor(min + (max - min) * a + 0.5), min, max)
		render()
		if cb then cb(v) end
	end
	-- 关键：ScrollingFrame 会抢走拖动（它以为你在滚列表），
	-- 所以按下滑块时临时关掉滚动，松手再恢复。这才是"拖不动"的真原因。
	local function beginDrag(x)
		dragging = true
		pcall(function() body.ScrollingEnabled = false end)
		-- 兜底：1 秒后无条件恢复，否则松手事件一丢整个列表就再也滑不动
		task.delay(1, function()
			if dragging then dragging = false end
			pcall(function() body.ScrollingEnabled = true end)
		end)
		fromX(x)
	end
	local function endDrag()
		dragging = false
		pcall(function() body.ScrollingEnabled = true end)
	end

	bar.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			beginDrag(i.Position.X)
		end
	end)
	-- 加大判定区：点在滑块条上下 12px 也能开始拖
	row.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			if i.Position.Y >= (bar.AbsolutePosition.Y - 12) then
				beginDrag(i.Position.X)
			end
		end
	end)
	UIS.InputChanged:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			fromX(i.Position.X)
		end
	end)
	UIS.InputEnded:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			endDrag()
		end
	end)
	render()
	return { set = function(x) v = x; render() end }
end

--==================== 名单行（杀手 / 警长）====================
local function makeRoster(parent)
	local box = new("Frame", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, parent)
	new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, box)
	return { box = box, rows = {} }
end

local function fillRoster(r, list, emptyText)
	for i = 1, math.max(#list, 1) do
		local row = r.rows[i]
		if not row then
			row = new("Frame", {
				Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, LayoutOrder = i,
			}, r.box)
			new("Frame", {
				Name = "bar", Size = UDim2.fromOffset(2, 10), Position = UDim2.fromOffset(0, 6),
				BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
			}, row)
			new("TextLabel", {
				Name = "nm", Text = "", Font = Enum.Font.Gotham, TextSize = 11,
				TextColor3 = Color3.fromRGB(226, 231, 242), BackgroundTransparency = 1,
				Position = UDim2.fromOffset(9, 0), Size = UDim2.new(1, -96, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
			}, row)
			new("TextLabel", {
				Name = "dd", Text = "", Font = Enum.Font.GothamMedium, TextSize = 10.5,
				TextColor3 = Color3.fromRGB(176, 183, 200), BackgroundTransparency = 1,
				Position = UDim2.new(1, 0, 0, 0), Size = UDim2.new(0, 84, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0),
			}, row)
			r.rows[i] = row
		end
		if i <= #list then
			local h = list[i]
			row.Visible = true
			row.nm.Text = h.name .. (h.onScreen and "" or "  ◦")
			row.nm.TextColor3 = styleOf(h.role).col
			row.dd.Text = string.format("%dm  %d", math.floor(h.dist), math.floor(h.hp))
			row.bar.BackgroundColor3 = styleOf(h.role).col
		else
			row.Visible = (i == 1)
			row.nm.Text = emptyText
			row.nm.TextColor3 = Color3.fromRGB(140, 146, 160)
			row.dd.Text = "—"
			row.bar.BackgroundColor3 = Color3.fromRGB(90, 96, 110)
		end
	end
end

--==================== 组装各组 ====================
local gEsp = makeGroup("透视")
makeToggle(gEsp.inner, "透视总开关", true, function(v) CFG.enabled = v end)
makeToggle(gEsp.inner, "方框", true, function(v) CFG.box = v end)
makeToggle(gEsp.inner, "名字 + 距离", true, function(v) CFG.name = v end)
makeToggle(gEsp.inner, "血条", true, function(v) CFG.health = v end)
makeToggle(gEsp.inner, "手持武器", true, function(v) CFG.weapon = v end)
makeToggle(gEsp.inner, "连线", true, function(v) CFG.line = v end)
makeToggle(gEsp.inner, "墙体检测（墙后变暗+标注）", true, function(v) CFG.wallCheck = v end)
makeToggle(gEsp.inner, "只显示可见（墙后隐藏）", false, function(v) CFG.hideOccluded = v end)
makeToggle(gEsp.inner, "只看杀手/警长/医疗", false, function(v) CFG.onlyImportant = v end)
makeToggle(gEsp.inner, "显示人机", false, function(v) CFG.showBots = v end)
makeSlider(gEsp.inner, "最大显示距离", 50, 2000, 800, "m", function(v) CFG.fovDist = v end)
makeSlider(gEsp.inner, "名字字号", 6, 18, CFG.nameSize, "", function(v) CFG.nameSize = v end)
makeSlider(gEsp.inner, "界面大小 %", 40, 140, math.floor(UI_SCALE_DEFAULT * 100), "%", function(v)
	CFG.uiScale = v / 100
	pcall(function() uiScaleObj.Scale = CFG.uiScale end)
end)

local gCop = makeGroup("自瞄")
local aimStatusBar = new("Frame", {
	Size = UDim2.new(1, 0, 0, 24), BackgroundColor3 = Color3.fromRGB(22, 25, 34),
	BackgroundTransparency = 0.35, BorderSizePixel = 0,
}, gCop.inner)
corner(aimStatusBar, 6)
local aimStatusText = new("TextLabel", {
	Text = "…", Font = Enum.Font.Gotham, TextSize = 10.5,
	TextColor3 = Color3.fromRGB(150, 190, 255), BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
}, aimStatusBar)

local function refreshAimStatus()
	local camMode = (not HAS_MOUSE) or CFG.aimMobileCam
	local modeCn = camMode and "相机吸附" or "鼠标吸附"
	local on = _G.MechaAim and CFG.enabled and not uiOpened
	local near = nil
	for _, x in ipairs(lastTargets) do
		if not near or x.dist < near then near = x.dist end
	end
	aimStatusText.Text = string.format("%s · %s · 目标 %d%s",
		modeCn, on and "运行中" or "已关闭", #lastTargets,
		near and string.format(" · 最近 %dm", math.floor(near)) or "")
	aimStatusText.TextColor3 = on and Color3.fromRGB(120, 235, 170) or Color3.fromRGB(150, 160, 180)
end

local tglAim = makeToggle(gCop.inner, "自瞄总开关", false, function(v)
	_G.MechaAim = v
	if not v then aimHeld = false end
end)
makeToggle(gCop.inner, "免按键（不用按住也吸）", false, function(v) CFG.aimAlways = v end)
makeToggle(gCop.inner, "只锁杀手", false, function(v) CFG.aimOnlyHunter = v end)
makeToggle(gCop.inner, "锁头（关=锁身体）", true, function(v) CFG.aimHead = v end)
makeToggle(gCop.inner, "自动开火（风险高，别开）", false, function(v) CFG.autoFire = v end)
makeToggle(gCop.inner, "显示吸附范围圈", true, function(v) CFG.showFovRing = v end)
makeToggle(gCop.inner, "相机吸附（手机用这个）", IS_MOBILE or not HAS_MOUSE, function(v) CFG.aimMobileCam = v end)
makeToggle(gCop.inner, "隔墙也吸（不建议）", false, function(v) CFG.aimWall = v end)
makeSlider(gCop.inner, "吸附速度（越大越慢）", 1, 100, 45, "", function(v) CFG.smooth = v end)
makeSlider(gCop.inner, "吸附范围", 20, 600, 320, "px", function(v) CFG.aimFov = v end)

local gSheriff = makeGroup("警长")
local sheriffRoster = makeRoster(gSheriff.inner)

local gKill = makeGroup("杀手")
local hunterRoster = makeRoster(gKill.inner)

local function refreshHunters()
	pcall(fillRoster, hunterRoster, hunterList, "场上暂无杀手")
	pcall(fillRoster, sheriffRoster, sheriffList, "场上暂无警长/警察")
end

local gGun = makeGroup("掉枪")
makeToggle(gGun.inner, "标记地上的掉落枪", true, function(v) CFG.showGuns = v end)
makeToggle(gGun.inner, "捡枪提醒", true, function(v) CFG.gunAlert = v end)
-- 默认只报「平民捡走警长/警察的枪」；关掉这个开关才报所有捡枪
makeToggle(gGun.inner, "只看关键（平民捡警长枪）", true, function(v)
	CFG.gunAlertMode = v and "important" or "all"
end)
makeSlider(gGun.inner, "捡枪标记持续", 5, 90, 30, "s", function(v) CFG.gunMarkSec = v end)

local gFun = makeGroup("趣味")
makeToggle(gFun.inner, "开面板自动放鼠标", true, function(v) CFG.autoUnlockOnOpen = v end)
local tglMouse = makeToggle(gFun.inner, "释放鼠标（也可按 G）", false, function(v)
	isForcedUnlock = v
	pcall(function()
		UIS.MouseBehavior = v and Enum.MouseBehavior.Default or Enum.MouseBehavior.LockCenter
		UIS.MouseIconEnabled = v
	end)
	pushToast(v and "鼠标已释放，可以点面板了" or "鼠标已锁回准星")
end)
makeToggle(gFun.inner, "右下角雷达", true, function(v) CFG.radar = v end)
makeToggle(gFun.inner, "杀手靠近屏幕泛红", true, function(v) CFG.dangerWarn = v end)
makeSlider(gFun.inner, "危险判定距离", 10, 80, 30, "m", function(v) CFG.dangerDist = v end)
makeToggle(gFun.inner, "彩虹连线", false, function(v) CFG.rainbowLine = v end)

order = order + 1
new("TextLabel", {
	Text = "拖动：先按 G 放鼠标再拖标题栏。游戏中鼠标锁定，点一下=开合。F8 急停。",
	Font = Enum.Font.Gotham, TextSize = 9.5,
	TextColor3 = Color3.fromRGB(96, 103, 120), BackgroundTransparency = 1,
	Size = UDim2.new(1, 0, 0, 26), TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
	LayoutOrder = order,
}, body)

--==================== 展开 / 收起（从右侧滑出）====================
function setOpened(open)
	if uiOpened == open then return end
	uiOpened = open
	if open then
		local pw, ph = rotPanelSize()
		panel.Size = UDim2.fromOffset(pw, ph)
		panel.Position = drawerPos(false)
		panel.Visible = true
		panel.BackgroundTransparency = 0.05
		body.Visible = true
		Tween:Create(panel, TweenInfo.new(0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			Position = drawerPos(true),
		}):Play()
		Tween:Create(panStroke, TweenInfo.new(0.24), { Transparency = 0.25 }):Play()
	else
		Tween:Create(panel, TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
			Position = drawerPos(false),
		}):Play()
		Tween:Create(panStroke, TweenInfo.new(0.2), { Transparency = 0.5 }):Play()
		task.delay(0.22, function()
			if not uiOpened then
				panel.Visible = false
				body.Visible = false
			end
		end)
	end
end

-- 面板里的字刷新：目标数 + 杀手榜 / 警长榜 + 自瞄状态
task.spawn(function()
	while alive() do
		pcall(function() statTxt.Text = string.format("目标 %d", #lastTargets) end)
		pcall(refreshHunters)
		pcall(refreshAimStatus)
		task.wait(0.35)
	end
end)
--==================== 反录屏 ====================
local function setHidden(v)
	uiHidden = v
	pcall(function() uiGui.Enabled = not v end)
	pcall(function() espGui.Enabled = not v end)
	pcall(function()
		if v and aimRing then aimRing.Visible = false end
	end)
end

-- Roblox 内建截图/录制保存事件：一有动静立刻隐身 2.5 秒
pcall(function()
	local CS = game:GetService("CaptureService")
	CS.UserCaptureSaved:Connect(function()
		local wasHidden = uiHidden
		setHidden(true)
		task.delay(2.5, function()
			if not wasHidden then setHidden(false) end
		end)
	end)
end)

--==================== 热键 =====================
-- 第一人称下鼠标被锁死，点不到面板，所以所有功能都必须能用键盘开
UIS.InputBegan:Connect(function(input, gp)
	if not alive() then return end
	local k = input.KeyCode

	-- G：强制放出/收回鼠标（面板点不到时按这个）
	if k == Enum.KeyCode.G then
		isForcedUnlock = not isForcedUnlock
		pcall(function()
			UIS.MouseBehavior = isForcedUnlock and Enum.MouseBehavior.Default or Enum.MouseBehavior.LockCenter
			UIS.MouseIconEnabled = isForcedUnlock
		end)
		pcall(function() tglMouse.set(isForcedUnlock) end)
		pushToast(isForcedUnlock and "鼠标已释放（G 锁回去）" or "鼠标已锁回准星")
		return
	end

	-- 功能直通键，不依赖鼠标
	if k == Enum.KeyCode.F1 then
		CFG.enabled = not CFG.enabled
		pushToast(CFG.enabled and "透视：开" or "透视：关")
		return
	elseif k == Enum.KeyCode.F2 then
		_G.MechaAim = not _G.MechaAim
		if not _G.MechaAim then aimHeld = false end
		pcall(function() tglAim.set(_G.MechaAim) end)
		pushToast(_G.MechaAim and "自瞄：开" or "自瞄：关")
		return
	elseif k == Enum.KeyCode.F3 then
		CFG.onlyImportant = not CFG.onlyImportant
		pushToast(CFG.onlyImportant and "只看杀手/警长：开" or "只看杀手/警长：关")
		return
	elseif k == Enum.KeyCode.F4 then
		CFG.showBots = not CFG.showBots
		pushToast(CFG.showBots and "显示人机：开" or "显示人机：关")
		return
	elseif k == Enum.KeyCode.F5 then
		CFG.radar = not CFG.radar
		pushToast(CFG.radar and "雷达：开" or "雷达：关")
		return
	end

	if gp then return end
	if input.KeyCode == Enum.KeyCode.RightShift then
		setOpened(not uiOpened)
	elseif input.KeyCode == Enum.KeyCode.F6 then
		uiGui.Enabled = not uiGui.Enabled
		espGui.Enabled = not espGui.Enabled
	elseif input.KeyCode == Enum.KeyCode.F7 then
		setHidden(not uiHidden)
	elseif input.KeyCode == Enum.KeyCode.F8 then
		-- 紧急刹车：鼠标被拽住时按这个，立刻松手
		_G.MechaAim = false
		aimHeld = false
		pcall(function() if tglAim then tglAim.set(false) end end)
	end
end)

print("[机械脚本] v22 已加载 | RightShift 面板 | F6 显隐 | F7 隐身 | F8 急停")
