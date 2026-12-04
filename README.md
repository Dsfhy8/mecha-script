# 机械脚本 · THE HUNT

Roblox《THE HUNT》(PlaceId `86232713776168`) 客户端辅助脚本。
纯客户端绘制，不发任何网络请求。

## 功能

### 透视（ESP）
- 方框 / 名字 / 距离 / 血条 / 手持武器 / 连线
- **身份识别**：读 `Player:GetAttribute("Role")`，值域为 `Survivor` / `Hunter` / `Sheriff` / `Medic`
  - 杀手＝红、警长＝蓝、医疗＝青、平民＝白、人机＝黄
- **人机识别**：`Workspace.RoundBots` 下的模型，读 `Team` 属性 + `Bot=true`
- **墙体检测**：相机→目标头射线，被挡则压暗到 42% 并标注「墙后」
- 死亡过滤：`DyingStart + DyingDur` 与 `Health<=0` 双重判定

### 自瞄
- 目标优先级：Hunter > Sheriff > Medic > Survivor > Bot，同级取离准星最近
- 平滑度可调（帧率归一化，30/144fps 手感一致）
- 可锁头 / 锁身体，可只锁杀手
- 默认不吸墙后目标（防止朝墙里转）
- **安全限幅**：每帧 ≤12px，死区 2.5px，过冲检测，连续 30s 自动断开
- `F8` 紧急刹车

### UI
- 灵动岛：收起为 208×48 圆角胶囊，展开 352×566
- 四组折叠分栏：透视 / 警长 / 杀手 / 显示
- 氛围灯：三层光晕随状态变色（蓝＝待机，青＝展开，红＝自瞄生效）
- 杀手栏：实时列出场上 Hunter 的名字/距离/血量（纯展示）

### 反录屏
- `F7` 一键隐身（透视、瞄准圈、面板全灭）
- 监听 `CaptureService.UserCaptureSaved`，Roblox 内建截图/录制触发时自动隐身 2.5s

## 热键

| 键 | 功能 |
|---|---|
| `RightShift` | 开关面板 |
| `F6` | 面板显隐 |
| `F7` | 一键隐身 |
| `F8` | 紧急停止自瞄 |
| `M` | 游戏内释放鼠标（拖动面板前按） |

## 安装

脚本放进注入器的 `autoexec` 目录即可，注入器挂载客户端时会自动执行。

```
<Solara>\autoexec\机械脚本.lua
```

## 踩过的坑（重要）

### 1. Lua 表键不能用中文

```lua
-- 错误：整个文件编译失败，一行都不执行
local T = { 透视 = 1 }

-- 正确
local T = { ["透视"] = 1 }
```

Luau 标识符只允许 ASCII。中文只能出现在字符串里。

### 2. 武器的正确取法

`Player:GetAttribute("Primary")` 是**装备库配置**，不是手里拿的东西。
平民配置里也有 `M4A4`，会误显示。正确做法：

```lua
for _, d in ipairs(character:GetChildren()) do
    if d:IsA("Tool") then return d.Name end
end
```

并且要排除 `Phone`（手机不是枪）。

### 3. 职业值域里没有 Police

实测是 `Survivor / Hunter / Sheriff / Medic`。
写 `Police` 会让警长和医疗兵一起掉进兜底逻辑，看起来像「一局两个警长」。

### 4. 自瞄不能用上一帧缓存坐标

相机一转目标屏幕位置立刻变，用旧坐标会过冲发散，表现为「鼠标朝一个方向狂转」。
必须每帧 `Camera:WorldToViewportPoint()` 实时投影，并做限幅 + 过冲检测。

### 5. 多个脚本实例会互相打架

每次注入都新起一套 `RenderStepped`，旧的不停。
用代际号让旧实例自杀：

```lua
local MYGEN = (_G.MechaGen or 0) + 1
_G.MechaGen = MYGEN
local function alive() return _G.MechaGen == MYGEN end
```

注意 `getgenv()` 在执行器里不跨脚本共享，`_G` 才是共享的。

## 免责

仅供单机/私人服学习 Roblox 客户端结构与 Luau 编程使用。
请勿在公开服务器使用。
