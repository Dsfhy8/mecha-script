# 机械脚本 · THE HUNT

Roblox《THE HUNT》(PlaceId `86232713776168`) 客户端辅助脚本。纯本地绘制，不发网络请求。

## 文档

| 文件 | 内容 |
|---|---|
| [`docs/使用教程.txt`](docs/使用教程.txt) | 按键、面板、常见问题、手机端 |
| [`docs/handover.md`](docs/handover.md) | **完整技术交接**：架构、游戏数据、侦察结果、避坑清单、待办 |

## 快速开始（手机）

```lua
loadstring(game:HttpGet("https://gh-proxy.com/https://raw.githubusercontent.com/Dsfhy8/mecha-script/main/m.lua"))()
```

## 快速开始（电脑）

双击 `C:\Tools\Solara\启动Solara_抗卡死.bat`，进游戏后脚本自动加载。

## 热键

```
F1 透视   F2 自瞄   F3 只看重要   F4 人机   F5 雷达
F6 面板显隐   F7 隐身   F8 急停自瞄   G 释放鼠标   RightShift 面板
```

第一人称锁鼠标时，以上功能键全部可用，不依赖鼠标。

## 功能

- 透视：方框/名字/距离/血条/手持武器/连线/墙体检测
- 身份：杀手(红)/警长(金)/警察(蓝)/医疗(青)/平民(白)/人机(暗棕)
- 自瞄：电脑走鼠标移动，手机走相机旋转
- 掉落枪标记 + 捡枪提醒（金色大横幅 + 目标高亮）
- 雷达、危险泛红、彩虹连线
- 反录屏 F7

## 免责

仅供单机/私人服研究 Roblox 客户端结构与 Luau 编程。