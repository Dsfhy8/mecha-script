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
for _, nm in ipairs({ "HyoukaESP", "HyoukaUI", "MechaESP", "MechaUI" }) do
	pcall(function()
		local old = PARENT:FindFirstChild(nm)
		if old then old:Destroy() end
	end)
end
pcall(function()
	local g = getgenv and getgenv()
	if g and g.MechaDrawing then
		for _, d in pairs(g.MechaDrawing) do pcall(function() d:Remove() end) end
		g.MechaDrawing = nil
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
local pickupMark = {}       -- [playerName] = { gun = "x", t = clock }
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
	Size = UDim2.fromOffset(440, 46), Position = UDim2.new(0.5, -220, 0, 70),
	BackgroundColor3 = Color3.fromRGB(255, 205, 0), BackgroundTransparency = 0.08,
	BorderSizePixel = 0, Visible = false, ZIndex = 10,
}, toastGui)
corner(toastFrame, 12)
local toastStroke = stroke(toastFrame, Color3.fromRGB(120, 80, 0), 2, 0)
local toastLabel = new("TextLabel", {
	Text = "", Font = Enum.Font.GothamBlack, TextSize = 17,
	TextColor3 = Color3.fromRGB(25, 18, 0), BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1), ZIndex = 11,
}, toastFrame)

local function pushToast(text)
	toastLabel.Text = text
	toastFrame.Visible = true
	toastFrame.BackgroundTransparency = 0.05
	-- 闪两下抓住注意力
	for i = 1, 2 do
		Tween:Create(toastFrame, TweenInfo.new(0.18), { BackgroundTransparency = 0.55 }):Play()
		task.wait(0.22)
		Tween:Create(toastFrame, TweenInfo.new(0.18), { BackgroundTransparency = 0.05 }):Play()
		task.wait(0.22)
	end
	task.wait(2.4)
	Tween:Create(toastFrame, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
	task.wait(0.5)
	if toastLabel.Text == text then toastFrame.Visible = false end
end

local function markPickup(who, gunName)
	pickupMark[who] = { gun = gunName, t = os.clock() }
	if CFG.gunAlert then
		pushToast("⚑ " .. who .. " 捡了 " .. gunName)
	end
end

-- 判断"新拿到一把枪"：记录每个人已拥有的工具名，只有出现没见过的名字才算捡枪。
-- 这样切枪（Tool 在 Backpack 和 Character 之间来回搬）不会误报。
local knownTools = {}

local function snapshotTools(plr)
	local set = {}
	if plr.Character then
		for _, c in ipairs(plr.Character:GetChildren()) do
			if c:IsA("Tool") then set[c.Name] = true end
		end
	end
	local bp = plr:FindFirstChild("Backpack")
	if bp then
		for _, c in ipairs(bp:GetChildren()) do
			if c:IsA("Tool") then set[c.Name] = true end
		end
	end
	knownTools[plr.Name] = set
	return set
end

local function watchPlayerGuns(plr)
	plr.CharacterAdded:Connect(function()
		task.wait(1.0)
		snapshotTools(plr)
	end)
	if plr.Character then snapshotTools(plr) end

	-- 角色里新增工具
	local function bindChar(ch)
		ch.ChildAdded:Connect(function(o)
			if not o:IsA("Tool") then return end
			local set = knownTools[plr.Name] or snapshotTools(plr)
			if set[o.Name] then return end          -- 见过的，切枪而已
			set[o.Name] = true
			if not NOT_WEAPON[o.Name] then
				markPickup(plr.Name, o.Name)
			end
		end)
	end
	plr.CharacterAdded:Connect(bindChar)
	if plr.Character then bindChar(plr.Character) end

	-- 背包里新增工具（先捡到包里也算）
	local function bindPacks()
		local bp = plr:FindFirstChild("Backpack")
		if not bp then return end
		bp.ChildAdded:Connect(function(o)
			if not o:IsA("Tool") then return end
			local set = knownTools[plr.Name] or snapshotTools(plr)
			if set[o.Name] then return end
			set[o.Name] = true
			if not NOT_WEAPON[o.Name] then
				markPickup(plr.Name, o.Name)
			end
		end)
	end
	plr.ChildAdded:Connect(function(o)
		if o.Name == "Backpack" then
			snapshotTools(plr)
			bindPacks()
		end
	end)
	bindPacks()
end

for _, p in ipairs(Players:GetPlayers()) do
	if p ~= LP then watchPlayerGuns(p) end
end
Players.PlayerAdded:Connect(function(p)
	if p ~= LP then watchPlayerGuns(p) end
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
					txt = "捡枪了！  " .. txt .. "  (" .. mk.gun .. ")"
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
			for _, g in ipairs(dg:GetChildren()) do
				local part = g:IsA("BasePart") and g or g:FindFirstChildWhichIsA("BasePart")
				if part then
					local wp, on = CAM:WorldToViewportPoint(part.Position)
					if on and wp.Z > 0 then
						local e = gunTag(g)
						gunAlive[g] = true
						e.tag.Visible = true
						e.tag.Position = UDim2.fromOffset(wp.X - 90, wp.Y - 20)
						e.tag.Size = UDim2.fromOffset(180, 16)
						local d = me and (part.Position - me.Position).Magnitude or 0
						e.tag.Text = "▣ " .. tostring(g.Name) .. "  " .. math.floor(d) .. "m"
					end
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
local lastAimDist = nil      -- 过冲检测
local lockInst, lockTs = nil, 0
local aimOnSince = 0
local aimStallT = nil
local aimSmoothX, aimSmoothY = nil, nil  -- 目标屏幕坐标低通

local AIM_MAX_STEP = 8      -- 每帧最多 8px（12 会抖）
local AIM_DEADZONE = 5      -- 死区加大，压掉整数像素抖动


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
			local part = CFG.aimHead and x.head or x.root
			local wp, on = CAM:WorldToViewportPoint(part.Position)
			local sd = -1
			if on then
				sd = math.sqrt((wp.X - VIEW.X / 2) ^ 2 + (wp.Y - VIEW.Y / 2) ^ 2)
			end
			_G.MechaDbg.list[i] = string.format("%s %dm vis=%s on=%s sd=%.0f",
				tostring(x.role), math.floor(x.dist), tostring(x.vis), tostring(on), sd)
		end
		_G.MechaDbg.fov = CFG.aimFov
	end

	if not active then
		lastAimDist = nil
		lockInst = nil
		aimOnSince = 0
		aimSmoothX, aimSmoothY = nil, nil
		return
	end

	local nowT = os.clock()

	-- 防失控保险：只在「连续吸附却一直没靠近」时断开，正常跟随不受影响
	if aimOnSince == 0 then aimOnSince = nowT; aimStallT = nil end
	if (nowT - aimOnSince) > 600 then
		-- 10 分钟硬上限（正常一局都到不了）
		_G.MechaAim = false
		aimOnSince = 0
		lastAimDist = nil
		return
	end
	-- 卡死检测：距离 5 秒内完全不缩小，才认为失效
	if aimStallT and (nowT - aimStallT) > 5 then
		aimOnSince = 0
		aimStallT = nil
	end

	-- 目标粘滞 0.5s：两个目标之间来回拉也是抖动来源
	local tg, wp
	if lockInst and (nowT - lockTs) < 0.5 then
		for _, x in ipairs(lastTargets) do
			if x.t.inst == lockInst then
				local part = CFG.aimHead and x.head or x.root
				local w, on = CAM:WorldToViewportPoint(part.Position)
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
		lastAimDist = nil
		return
	end

	local cx, cy = VIEW.X / 2, VIEW.Y / 2
	-- 目标屏幕坐标做一阶低通：mousemoverel 只吃整数像素，
	-- 直接用原始坐标会被反复量化成抖动，所以先平滑再取位移
	if aimSmoothX then
		aimSmoothX = aimSmoothX + (wp.X - aimSmoothX) * 0.35
		aimSmoothY = aimSmoothY + (wp.Y - aimSmoothY) * 0.35
	else
		aimSmoothX, aimSmoothY = wp.X, wp.Y
	end
	local dx, dy = aimSmoothX - cx, aimSmoothY - cy
	local d = math.sqrt(dx * dx + dy * dy)

	if d < AIM_DEADZONE then
		lastAimDist = d
		return
	end

	-- 过冲保护：距离没缩小反而变大，说明在发散，本帧停手
	if lastAimDist and d > lastAimDist + 0.5 then
		lastAimDist = d
		return
	end
	lastAimDist = d

	-- 帧率归一化 + 增益上限 0.34（原来 0.55 太高，必然过冲）
	local dt = math.clamp(nowT - lastAimT, 0.005, 0.06)
	lastAimT = nowT
	local base = 0.38 - (CFG.smooth - 1) / 99 * 0.34
	local alpha = 1 - (1 - base) ^ (dt * 60)

	local mx, my = dx * alpha, dy * alpha
	local m = math.sqrt(mx * mx + my * my)
	if m > AIM_MAX_STEP then
		local k = AIM_MAX_STEP / m
		mx, my = mx * k, my * k
	end

	if _G.MechaDbg then
		_G.MechaDbg.tg = true
		_G.MechaDbg.d = d
		_G.MechaDbg.moved = m
		_G.MechaDbg.dx = dx
		_G.MechaDbg.dy = dy
	end

	local part = CFG.aimHead and tg.head or tg.root
	local useCam = (not HAS_MOUSE) or CFG.aimMobileCam

	if useCam then
		-- 手机：没有鼠标，只能转相机。游戏把相机遇成 Scriptable，
		-- 我们每帧覆盖一次形成吸附；每帧最多转 10 度，避免甩飞。
		local camPos = CAM.CFrame.Position
		local want = part.Position - camPos
		if want.Magnitude > 0.5 then
			local cur = CAM.CFrame.LookVector
			local dot = math.clamp(cur:Dot(want.Unit), -1, 1)
			local ang = math.deg(math.acos(dot))
			if ang > 0.8 then
				local step = math.min(1, math.min(10 / math.max(ang, 0.01), alpha * 1.8))
				local goal = CFrame.lookAt(camPos, part.Position)
				CAM.CFrame = CAM.CFrame:Lerp(goal, step)
			end
		end
		if _G.MechaDbg then _G.MechaDbg.mode = "camera" end
	else
		pcall(function() mousemoverel(mx, my) end)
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

--==================== 灵动岛 ====================
local ISL_W, ISL_H = 200, 44
local PAN_W, PAN_H = 360, 596

-- 手机视口小，面板高度不能写死，否则超出屏幕底部就够不到
local function panelSize()
	local vh = (VIEW and VIEW.Y) or 1080
	local vw = (VIEW and VIEW.X) or 1920
	local h = math.clamp(vh - 110, 280, PAN_H)
	local w = math.clamp(vw - 40, 260, PAN_W)
	return w, h
end
local R_COLLAPSE, R_OPEN = 22, 18

local uiGui = new("ScreenGui", {
	Name = "MechaUI", ResetOnSpawn = false, IgnoreGuiInset = true,
	DisplayOrder = 1024, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, PARENT)

-- 手机屏幕小，整套 UI 按比例缩小（电脑 100%，手机 55%）
local uiScaleObj = new("UIScale", { Scale = CFG.uiScale }, uiGui)

local island = new("Frame", {
	Name = "Island", Size = UDim2.fromOffset(ISL_W, ISL_H),
	Position = UDim2.fromOffset(56, 108),
	BackgroundColor3 = UI_BG, BackgroundTransparency = 0.08,
	BorderSizePixel = 0, ClipsDescendants = true,
}, uiGui)
local islCorner = corner(island, R_COLLAPSE)
local islStroke = stroke(island, Color3.fromRGB(64, 72, 92), 1, 0.15)

--==================== 氛围灯：island 外三层光晕 ====================
local glows = {}
for i = 1, 3 do
	local g = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(110, 150, 255),
		BackgroundTransparency = 0.92 + i * 0.018,
		BorderSizePixel = 0, ZIndex = 0,
	}, uiGui)
	corner(g, 26 + i * 7)
	glows[i] = g
end

local GLOW_COL = {
	Color3.fromRGB(255, 86, 86),    -- 自瞄中
	Color3.fromRGB(78, 216, 200),   -- 面板展开
	Color3.fromRGB(110, 150, 255),  -- 待机
}
local glowPhase = 0

RunService.RenderStepped:Connect(function()
	if not alive() then return end
	local mode
	if uiHidden then
		mode = nil
	elseif _G.MechaAim then
		mode = 1
	elseif uiOpened then
		mode = 2
	else
		mode = 3
	end
	glowPhase = glowPhase + 0.012
	local breathe = (math.sin(glowPhase) * 0.5 + 0.5) * 0.05
	for i, g in ipairs(glows) do
		if not mode then
			g.Visible = false
		else
			g.Visible = true
			local pad = i * 7
			g.Position = UDim2.new(
				island.Position.X.Scale, island.Position.X.Offset - pad,
				island.Position.Y.Scale, island.Position.Y.Offset - pad)
			g.Size = UDim2.new(
				island.Size.X.Scale, island.Size.X.Offset + pad * 2,
				island.Size.Y.Scale, island.Size.Y.Offset + pad * 2)
			g.BackgroundColor3 = GLOW_COL[mode]
			g.BackgroundTransparency = 0.90 + i * 0.02 - breathe
		end
	end
end)

-- 顶部辉光：一道冷色渐隐带，像玻璃反光
local glowBand = new("Frame", {
	Size = UDim2.new(1, 0, 0, 52), BackgroundColor3 = Color3.fromRGB(96, 140, 235),
	BackgroundTransparency = 0.93, BorderSizePixel = 0, ZIndex = 0,
}, island)
local glowGrad = new("UIGradient", {
	Rotation = 90,
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	}),
}, glowBand)

-- 顶部渐变高光（三层递减）
for i = 1, 3 do
	new("Frame", {
		Size = UDim2.new(1, 0, 0, 1), Position = UDim2.fromOffset(0, i - 1),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0.80 + i * 0.05, BorderSizePixel = 0,
	}, island)
end
-- 底部暗边
new("Frame", {
	Size = UDim2.new(1, 0, 0, 1), Position = UDim2.new(0, 0, 1, -1),
	BackgroundColor3 = Color3.fromRGB(0, 0, 0), BackgroundTransparency = 0.6, BorderSizePixel = 0,
}, island)

-- 状态点
local dotWrap = new("Frame", {
	Size = UDim2.fromOffset(24, 24), Position = UDim2.fromOffset(13, 12), BackgroundTransparency = 1,
}, island)
local dotGlow = new("Frame", {
	Size = UDim2.fromOffset(24, 24), BackgroundColor3 = Color3.fromRGB(64, 226, 138),
	BackgroundTransparency = 0.84, BorderSizePixel = 0,
}, dotWrap)
corner(dotGlow, 12)
local dot = new("Frame", {
	Size = UDim2.fromOffset(9, 9), Position = UDim2.fromOffset(7.5, 7.5),
	BackgroundColor3 = Color3.fromRGB(64, 226, 138), BorderSizePixel = 0,
}, dotWrap)
corner(dot, 4)

local ttl = new("TextLabel", {
	Text = "机械脚本", Font = Enum.Font.GothamBlack, TextSize = 16,
	TextColor3 = TXT, BackgroundTransparency = 1,
	Position = UDim2.fromOffset(46, 0), Size = UDim2.new(1, -108, 0, ISL_H),
	TextXAlignment = Enum.TextXAlignment.Left,
}, island)
new("UIStroke", { Color = Color3.fromRGB(0, 0, 0), Thickness = 0, Transparency = 1 }, ttl)

-- 右下角细节：三杠
local chev = new("Frame", {
	Size = UDim2.fromOffset(15, 12), Position = UDim2.new(1, -30, 0.5, -6), BackgroundTransparency = 1,
}, island)
for i = 1, 3 do
	new("Frame", {
		Size = UDim2.new(1, 0, 0, 1.5), Position = UDim2.fromOffset(0, (i - 1) * 4.6),
		BackgroundColor3 = Color3.fromRGB(140, 148, 168), BackgroundTransparency = 0.2, BorderSizePixel = 0,
	}, chev)
end

-- 小号状态文字（展开后显示目标数）
local statTxt = new("TextLabel", {
	Text = "", Font = Enum.Font.GothamMedium, TextSize = 11,
	TextColor3 = TXT_DIM, BackgroundTransparency = 1,
	Position = UDim2.new(1, -86, 0, 0), Size = UDim2.new(0, 52, 0, ISL_H),
	TextXAlignment = Enum.TextXAlignment.Right, Visible = false,
}, island)

--==================== 拖拽热区（只此一条）====================
-- 覆盖整条标题；点击=开合，拖动=移动。其余区域完全不响应拖拽。
local dragZone = new("TextButton", {
	Text = "", BackgroundTransparency = 1, AutoButtonColor = false,
	Size = UDim2.new(1, 0, 0, ISL_H), Position = UDim2.fromOffset(0, 0), ZIndex = 5,
}, island)

local drag = false
local startMouse, startPos
local movedThisPress = 0

dragZone.InputBegan:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
		-- 游戏内鼠标被锁定（LockCenter）时，InputChanged 会持续给出异常位移，
		-- 导致"点一下就跟着鼠标跑"。锁定时直接不允许拖动，只允许点击开合。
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
			island.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + d.X,
				startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end
end)

-- 双保险：UIS 层复位，避免 InputEnded 丢失导致"粘鼠标"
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

-- 根治"粘鼠标"：每 50ms 检查左键是否还按着，松开立即复位。
-- 这样即使 InputEnded 被 GUI/锁定态吞掉，也不可能一直跟着鼠标。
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
	Thickness = 8, Color = Color3.fromRGB(255, 40, 40), Transparency = 1,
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
	local alpha = math.clamp(0.25 + closeness * 0.55 + pulse * 0.2, 0, 1)
	dangerStroke.Transparency = 1 - alpha
	dangerStroke.Thickness = 6 + closeness * 8
end

RunService.RenderStepped:Connect(function()
	if not alive() then return end
	pcall(updateDanger)
end)

--==================== 内容区 ====================
local body = new("ScrollingFrame", {
	Position = UDim2.fromOffset(0, ISL_H), Size = UDim2.new(1, 0, 1, -ISL_H - 8),
	BackgroundTransparency = 1, BorderSizePixel = 0,
	ScrollBarThickness = 3, ScrollBarImageColor3 = Color3.fromRGB(96, 106, 132),
	ScrollBarImageTransparency = 0.4,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	Visible = false, ZIndex = 2,
}, island)
new("UIPadding", {
	PaddingLeft = UDim.new(0, 11), PaddingRight = UDim.new(0, 11),
	PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 14),
}, body)
new("UIListLayout", { Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder }, body)

local order = 0

--==================== 折叠组 ====================
local function makeGroup(title)
	order = order + 1
	local accent = GROUP_COL[title] or ACCENT
	local g = new("Frame", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = CARD_BG, BackgroundTransparency = 0.12,
		BorderSizePixel = 0, LayoutOrder = order,
	}, body)
	corner(g, 16)
	stroke(g, Color3.fromRGB(56, 64, 84), 1, 0.62)
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, g)
	new("UIPadding", {
		PaddingTop = UDim.new(0, 7), PaddingBottom = UDim.new(0, 7),
		PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9),
	}, g)

	local hdr = new("TextButton", {
		Text = "", BackgroundTransparency = 1, AutoButtonColor = false,
		Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 1,
	}, g)
	-- 左侧色条
	new("Frame", {
		Size = UDim2.fromOffset(3, 13), Position = UDim2.fromOffset(0, 6),
		BackgroundColor3 = accent, BorderSizePixel = 0,
	}, hdr)
	corner(hdr:FindFirstChildOfClass("Frame"), 2)
	local lab = new("TextLabel", {
		Text = title, Font = Enum.Font.GothamBold, TextSize = 12,
		TextColor3 = Color3.fromRGB(196, 204, 220), BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -50, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
	}, hdr)
	local arrow = new("TextLabel", {
		Text = "▾", Font = Enum.Font.GothamBold, TextSize = 12,
		TextColor3 = TXT_DIM, BackgroundTransparency = 1,
		Position = UDim2.new(1, -18, 0, 0), Size = UDim2.fromOffset(18, 24),
		Rotation = -90,
	}, hdr)

	local inner = new("Frame", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1, LayoutOrder = 2, Visible = false,
	}, g)
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, inner)

	local expanded = false
	local function setExpanded(v)
		expanded = v
		inner.Visible = v
		Tween:Create(arrow, TweenInfo.new(0.22, Enum.EasingStyle.Quad), {
			Rotation = v and 0 or -90,
		}):Play()
	end
	hdr.MouseButton1Click:Connect(function() setExpanded(not expanded) end)

	return {
		inner = inner,
		expand = function() setExpanded(true) end,
		collapse = function() setExpanded(false) end,
	}
end

--==================== 控件 ====================
local function makeToggle(parent, text, default, cb)
	local row = new("Frame", {
		Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = ROW_BG,
		BackgroundTransparency = 0.35, BorderSizePixel = 0,
	}, parent)
	corner(row, 8)
	new("TextLabel", {
		Text = text, Font = Enum.Font.GothamMedium, TextSize = 12,
		TextColor3 = TXT, BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -58, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)
	local trk = new("TextButton", {
		Text = "", BackgroundColor3 = Color3.fromRGB(46, 51, 66), AutoButtonColor = false,
		BorderSizePixel = 0, Size = UDim2.fromOffset(38, 20),
		Position = UDim2.new(1, -46, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5),
	}, row)
	corner(trk, 10)
	local knob = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(245, 247, 252), BorderSizePixel = 0,
		Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(2, 2),
	}, trk)
	corner(knob, 8)

	local state = default and true or false
	local function render(anim)
		local info = TweenInfo.new(anim and 0.16 or 0)
		Tween:Create(trk, info, {
			BackgroundColor3 = state and ACCENT or Color3.fromRGB(46, 51, 66),
		}):Play()
		Tween:Create(knob, info, {
			Position = state and UDim2.fromOffset(20, 2) or UDim2.fromOffset(2, 2),
		}):Play()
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
		Size = UDim2.new(1, 0, 0, 42), BackgroundColor3 = ROW_BG,
		BackgroundTransparency = 0.35, BorderSizePixel = 0,
	}, parent)
	corner(row, 8)
	new("TextLabel", {
		Text = text, Font = Enum.Font.GothamMedium, TextSize = 12,
		TextColor3 = TXT, BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -96, 0, 14),
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)
	local val = new("TextLabel", {
		Text = "", Font = Enum.Font.GothamBold, TextSize = 12,
		TextColor3 = ACCENT, BackgroundTransparency = 1,
		Position = UDim2.new(1, -10, 0, 4), Size = UDim2.new(0, 78, 0, 14),
		TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0),
	}, row)
	local bar = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(46, 51, 66), BorderSizePixel = 0,
		Size = UDim2.new(1, -22, 0, 4), Position = UDim2.new(0, 11, 1, -13),
	}, row)
	corner(bar, 2)
	local fill = new("Frame", {
		BackgroundColor3 = ACCENT, BorderSizePixel = 0, Size = UDim2.new(0, 0, 1, 0),
	}, bar)
	corner(fill, 2)
	local knob = new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
		Size = UDim2.fromOffset(9, 9), AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
	}, bar)
	corner(knob, 5)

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
		-- 兜底：1 秒后无条件恢复滚动。否则松手事件一丢，整个列表就再也滑不动了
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
	-- 加大判定区：点在滑块条上下几像素也能开始拖
	row.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			if i.Position.Y >= (bar.AbsolutePosition.Y - 10) then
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

--==================== 组装各组 ====================
-- 通用信息栏：给定一个列表，渲染成"名字  距离  血量"的行
local function makeRoster(parent)
	local box = new("Frame", {
		Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, parent)
	new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, box)
	return { box = box, rows = {} }
end

local function fillRoster(r, list, emptyText)
	for i = 1, math.max(#list, 1) do
		local row = r.rows[i]
		if not row then
			row = new("Frame", {
				Size = UDim2.new(1, 0, 0, 24), BackgroundColor3 = Color3.fromRGB(34, 36, 46),
				BackgroundTransparency = 0.35, BorderSizePixel = 0, LayoutOrder = i,
			}, r.box)
			corner(row, 7)
			local bar = new("Frame", {
				Size = UDim2.fromOffset(2, 12), Position = UDim2.fromOffset(0, 6),
				BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
			}, row)
			corner(bar, 2)
			new("TextLabel", {
				Name = "nm", Text = "", Font = Enum.Font.GothamMedium, TextSize = 12,
				TextColor3 = Color3.fromRGB(232, 235, 242), BackgroundTransparency = 1,
				Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -110, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
			}, row)
			new("TextLabel", {
				Name = "dd", Text = "", Font = Enum.Font.GothamBold, TextSize = 11,
				TextColor3 = Color3.fromRGB(200, 205, 218), BackgroundTransparency = 1,
				Position = UDim2.new(1, -96, 0, 0), Size = UDim2.new(0, 88, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Right,
			}, row)
			r.rows[i] = row
		end
		if i <= #list then
			local h = list[i]
			row.Visible = true
			row.nm.Text = h.name .. (h.onScreen and "" or "  ◦")
			row.nm.TextColor3 = styleOf(h.role).col
			row.dd.Text = string.format("%dm  %d", math.floor(h.dist), math.floor(h.hp))
			local bar = row:FindFirstChildOfClass("Frame")
			if bar then bar.BackgroundColor3 = styleOf(h.role).col end
		else
			row.Visible = (i == 1)
			row.nm.Text = emptyText
			row.nm.TextColor3 = Color3.fromRGB(150, 155, 168)
			row.dd.Text = "—"
		end
	end
end

local gEsp   = makeGroup("透视")
makeToggle(gEsp.inner, "透视总开关", true, function(v) CFG.enabled = v end)
makeToggle(gEsp.inner, "方框", true, function(v) CFG.box = v end)
makeToggle(gEsp.inner, "名字 + 距离", true, function(v) CFG.name = v end)
makeToggle(gEsp.inner, "血条", true, function(v) CFG.health = v end)
makeToggle(gEsp.inner, "手持武器", true, function(v) CFG.weapon = v end)
makeToggle(gEsp.inner, "连线", true, function(v) CFG.line = v end)
makeToggle(gEsp.inner, "墙体检测（墙后变暗+标注）", true, function(v) CFG.wallCheck = v end)
makeToggle(gEsp.inner, "只显示可见（墙后隐藏）", false, function(v) CFG.hideOccluded = v end)
makeSlider(gEsp.inner, "最大显示距离", 50, 2000, 800, "m", function(v) CFG.fovDist = v end)

local gCop = makeGroup("自瞄")
-- 状态条：直接告诉你自瞄现在是什么模式、有没有目标
local aimStatusBar = new("Frame", {
	Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = Color3.fromRGB(20, 24, 34),
	BackgroundTransparency = 0.2, BorderSizePixel = 0,
}, gCop.inner)
corner(aimStatusBar, 9)
stroke(aimStatusBar, Color3.fromRGB(60, 80, 120), 1, 0.5)
local aimStatusText = new("TextLabel", {
	Text = "…", Font = Enum.Font.GothamMedium, TextSize = 11.5,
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
makeSlider(gCop.inner, "吸附范围", 20, 600, 180, "px", function(v) CFG.aimFov = v end)

--==================== 警长栏（独立）====================
local gSheriff = makeGroup("警长")
local sheriffRoster = makeRoster(gSheriff.inner)

--==================== 杀手栏 ====================
local gKill = makeGroup("杀手")
local hunterRoster = makeRoster(gKill.inner)

local function refreshHunters()
	pcall(fillRoster, hunterRoster, hunterList, "场上暂无杀手")
	pcall(fillRoster, sheriffRoster, sheriffList, "场上暂无警长/警察")
end

local gView = gEsp
-- 「显示」组已并回「透视」，下面这些项直接挂在透视里
makeToggle(gEsp.inner, "只看杀手/警长/医疗", false, function(v) CFG.onlyImportant = v end)
makeToggle(gEsp.inner, "显示人机", false, function(v) CFG.showBots = v end)
makeToggle(gEsp.inner, "标记地上的掉落枪", true, function(v) CFG.showGuns = v end)
makeToggle(gEsp.inner, "捡枪提醒（谁捡了枪）", true, function(v) CFG.gunAlert = v end)
makeSlider(gEsp.inner, "捡枪标记持续", 5, 90, 30, "s", function(v) CFG.gunMarkSec = v end)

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
makeSlider(gEsp.inner, "名字字号", 6, 18, CFG.nameSize, "", function(v) CFG.nameSize = v end)
makeSlider(gEsp.inner, "界面大小 %", 40, 140, math.floor(UI_SCALE_DEFAULT * 100), "%", function(v)
	CFG.uiScale = v / 100
	pcall(function() uiScaleObj.Scale = CFG.uiScale end)
end)

-- 底部提示
order = order + 1
new("TextLabel", {
	Text = "拖动：先按 M 释放鼠标，再拖标题栏。游戏中鼠标锁定，点一下=开合。",
	Font = Enum.Font.GothamMedium, TextSize = 10,
	TextColor3 = Color3.fromRGB(92, 100, 118), BackgroundTransparency = 1,
	Size = UDim2.new(1, -4, 0, 28), TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
	LayoutOrder = order,
}, body)

-- 默认全部折叠：点一下展开一堆，再点收回


--==================== 展开 / 收起 =====================
function setOpened(open)
	if uiOpened == open then return end
	uiOpened = open
	statTxt.Visible = open
	if open then
		body.Visible = true
		local pw, ph = panelSize()
		Tween:Create(island, TweenInfo.new(0.44, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(pw, ph),
		}):Play()
		Tween:Create(islCorner, TweenInfo.new(0.44, Enum.EasingStyle.Quint), {
			CornerRadius = UDim.new(0, R_OPEN),
		}):Play()
		Tween:Create(islStroke, TweenInfo.new(0.3), { Transparency = 0.05 }):Play()
	else
		statTxt.Visible = false
		Tween:Create(island, TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
			Size = UDim2.fromOffset(ISL_W, ISL_H),
		}):Play()
		Tween:Create(islCorner, TweenInfo.new(0.3, Enum.EasingStyle.Quint), {
			CornerRadius = UDim.new(0, R_COLLAPSE),
		}):Play()
		Tween:Create(islStroke, TweenInfo.new(0.3), { Transparency = 0.15 }):Play()
		task.delay(0.26, function()
			if not uiOpened then body.Visible = false end
		end)
	end
end

-- 状态点脉动
task.spawn(function()
	while island.Parent and alive() do
		pcall(function()
			Tween:Create(dotGlow, TweenInfo.new(1.15, Enum.EasingStyle.Sine), {
				BackgroundTransparency = 0.6,
			}):Play()
		end)
		task.wait(1.15)
		pcall(function()
			Tween:Create(dotGlow, TweenInfo.new(1.15, Enum.EasingStyle.Sine), {
				BackgroundTransparency = 0.9,
			}):Play()
		end)
		task.wait(1.15)
	end
end)

-- 杀手栏刷新 + 顶部状态
task.spawn(function()
	while island.Parent and alive() do
		pcall(function()
			statTxt.Text = string.format("目标 %d", #lastTargets)
		end)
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

print("[机械脚本] v16 已加载 | RightShift 面板 | F6 显隐 | F7 隐身 | F8 急停")
