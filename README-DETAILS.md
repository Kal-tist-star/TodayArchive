# TodayArchive · 详细展示与历史验证

> 本文保留 2026-12-24 首页精简前的完整项目展示、历史原型截图、版本细节与验收记录。当前使用入口及版本状态请先看 [项目首页](README.md)；本文中的旧版截图、测试与包版本均有各自边界。

<div align="center">

<img src="AppScope/resources/base/media/app_icon.png" width="104" alt="今日已存档应用图标">

# 今日已存档 · TodayArchive

**把普通的今天，写成明天值得回看的档案。**

一款水彩手账风格的本地生活记录应用，融合日记、每日任务、成长收藏和星璃 AI 陪伴。

<p><img src="docs/showcase/platform-badges.svg" alt="OpenHarmony API 20、ArkTS / ArkUI、本机优先、可选 AI" width="620"></p>

[3.1 使用说明书](docs/USER-MANUAL-3.1.md) · [下载交互预览](https://raw.githubusercontent.com/Kal-tist-star/TodayArchive/main/docs/showcase/preview-3.1.html) · [功能展示](#功能展示) · [开始使用](#开始使用) · [技术架构](#技术架构) · [验证与进度](#验证与进度)

<img src="entry/src/main/resources/rawfile/archives-noon.webp" alt="午后的时光档案馆：星璃与窗边的小猫" width="720">

<sub>每个普通的今天，都值得被保存。</sub>

</div>

## 项目简介

在时光档案馆里，用户可以记录自己的日常、完成小目标、回看生活轨迹。小屋的光线随四个时段改变，星璃会根据本地状态进行轻量互动。

项目包含两套相互独立的应用：**鸿蒙 OpenHarmony API 20（ArkTS / ArkUI Stage）** 与 **Android 7.0+ 测试版（Java Activity / 本地 WebView）**。两者复用水彩插画，均无需注册账号即可开始记录，AI 为可选能力并默认关闭。

## 选择平台

| 平台 | 当前状态 | 获取方式 |
|:---|:---|:---|
| 鸿蒙（OpenHarmony） | API 20 · **3.1.0 源码候选版**；旧版 HAP 需配置签名 | [HAP 开发包（Releases）](https://github.com/Kal-tist-star/TodayArchive/releases) · [下载完整源码 ZIP](https://github.com/Kal-tist-star/TodayArchive/archive/refs/heads/main.zip) · [构建与签名说明](BUILD-DEV-ECO.md) |
| Android（安卓） | **1.2.0-beta（3.1 体验）**；固定发行签名 APK 已验证 | [下载 Android 1.2.0-beta APK](https://github.com/Kal-tist-star/TodayArchive/releases/download/android-v1.2.0-beta.1/TodayArchive-Android-1.2.0-beta.apk) · [Release](https://github.com/Kal-tist-star/TodayArchive/releases/tag/android-v1.2.0-beta.1) · [Android 源码与构建说明](android/README.md) |

> Android beta 的新增原生功能尚待真机验收。此前 alpha 使用不同测试签名，不能直接覆盖，新版固定发行签名；不要为升级卸载旧版或清除数据。
>
> 鸿蒙版提供源码与未签名 HAP 开发包。未签名 HAP 不能直接安装，正式面向其他设备的分发仍需符合相应签名与设备要求。请勿为了签名不匹配而卸载已有应用或清除数据。

## 3.1 用户体验更新

**把功能收回到记录、回顾和陪伴。**

- 小屋：一句话快速存档、今日小目标、最近公开档案；去掉重复问候，保留原版场景、时节和戳戳表情。
- 档案：保留新版档案首页、日历、搜索、草稿与回收站。编辑器放大正文，标题选填，其他信息可展开；限长字段明确显示字数或格式。
- 星璃：独立导航入口、可选 AI 与记忆簿；支持将用户最近聊天文字在本机整理为可编辑草稿，不额外联网、不自动归档。
- 我的：原成就、衣橱、信箱、周报、专注及设置集中收纳。

[**阅读新版说明书**](docs/USER-MANUAL-3.1.md) · [**下载离线交互预览（HTML）**](https://raw.githubusercontent.com/Kal-tist-star/TodayArchive/main/docs/showcase/preview-3.1.html)（保存为 HTML，双击打开；只使用模拟数据。）

> 3.1 鸿蒙源码候选版已经更新，42 项宿主逻辑与源码检查通过，交互预览逻辑通过。新 ArkUI/HAP 编译、真实设备、真实模型服务未核实；安卓 1.2.0-beta 已通过核心、移动浏览器模拟及原证书签名构建，[测试版 APK 已发布](https://github.com/Kal-tist-star/TodayArchive/releases/tag/android-v1.2.0-beta.1)。鸿蒙 HAP 仍为旧版。预览的界面及部分行为与实际原生候选版有差异，说明书列出验收范围。

## 功能展示

> **档案首页源码改进（2026-12-23）：** 新版增加公开档案/本月存档/重要回忆统计、统一快捷入口、星璃空状态及原草稿续写入口。38 项宿主测试通过；未重新编译 HAP 或进行真机验收，原发布包不含此改动。查看 [新版布局预览与说明](docs/ARCHIVE-HOME.md)。

以下为 **历史版本交互原型实测截图**（不是 3.1 新版），用于说明 UI 和功能设计；演示数据不属于真实用户记录，也不是新原生 HAP 的真机截图。

<div align="center">
<table>
<tr>
<td align="center"><img src="docs/showcase/home.webp" alt="小屋首页：星璃和每日任务" width="225"><br><b>小屋 · 每日任务</b></td>
<td align="center"><img src="docs/showcase/draft.webp" alt="新建档案页面" width="225"><br><b>记录 · 手账编辑</b></td>
<td align="center"><img src="docs/showcase/calendar.webp" alt="存档日历" width="225"><br><b>回顾 · 心情日历</b></td>
</tr>
<tr>
<td align="center"><img src="docs/showcase/chat.webp" alt="星璃 AI 聊天" width="225"><br><b>陪伴 · 星璃聊天</b></td>
<td align="center"><img src="docs/showcase/memory.webp" alt="星璃记忆簿" width="225"><br><b>记忆 · 自主管理</b></td>
<td align="center"><img src="docs/showcase/collection.webp" alt="成就收藏册" width="225"><br><b>成长 · 成就收藏</b></td>
</tr>
</table>
</div>

### 记录、成长与陪伴

| 模块 | 鸿蒙原生功能 |
|:---|:---|
| 📔 时光手账 | 日记新增、编辑、删除、收藏；文字、心情、天气、标签、日期与多图；搜索、日历、往日回忆、Markdown 导出 |
| 🌱 每日成长 | 自建与推荐任务、每日重复、完成与撤销、专注时钟；经验上限和防重复领奖、等级与 8 枚成就 |
| ✨ 星璃陪伴 | 离线分支对话、戳一戳、摸头、送花、好感度、衣橱及小屋收藏；可选自由聊天、记忆簿和日记回信 |
| 🍁 时光小屋 | 清晨、午后、黄昏、夜晚 4 个时段，7 种季节和节庆装饰；支持自动切换和手动预览 |
| ✉️ 生活工具 | 时光信箱、生活周报、草稿箱、30 天回收站、本机备份、阅读偏好、本地提醒、桌面服务卡片 |
| 🔐 私密存档 | 系统密钥保护的加密文本与附件，PIN 访问门槛，后台自动重新锁定；私密记录排除于公开搜索、日历及统计 |

详细能力及使用步骤见 [功能指南](GUIDE.md)。

### 四时段与七时节

<div align="center">
  <table>
  <tr>
  <td align="center"><img src="entry/src/main/resources/rawfile/archives-morning.webp" alt="清晨档案馆" width="320"><br>清晨</td>
  <td align="center"><img src="entry/src/main/resources/rawfile/archives-noon.webp" alt="午后档案馆" width="320"><br>午后</td>
  </tr>
  <tr>
  <td align="center"><img src="entry/src/main/resources/rawfile/archives-dusk.webp" alt="黄昏档案馆" width="320"><br>黄昏</td>
  <td align="center"><img src="entry/src/main/resources/rawfile/archives-night.webp" alt="夜晚档案馆" width="320"><br>夜晚</td>
  </tr>
  </table>
  <img src="docs/showcase/seasons-and-expressions.webp" alt="原型中七种时节的变化和首次、第五次、第十次戳戳表情实测截图" width="690">
</div>

清晨、午后、黄昏、夜晚采用四张原始场景插画。时节则在原画上叠加匹配的色调和装饰，并同步显示于小屋。切换不需要重建页面，原型中已验证滚动位置保持；原生代码保留原始戳戳表情规则，详见 [全页面复刻说明](UI-REPLICA.md)。

### Android 测试版

**1.2.0-beta（3.1 体验同步）**：底部四入口、首页速记、保留戳戳、编辑器实时计数、独立可恢复的聊天整理草稿（仅明确保存才归档，按消息 ID 去重）。保留 Android 1.1.1 的原有连续性、加密备份及固定签名流程。Android 字数上限沿用原生数据格式，详见 [安卓说明](android/README.md)。

<div align="center">
<img src="docs/showcase/android-home.webp" width="260" alt="Android 版本界面在 Chromium 宿主测试中运行，初雪夜晚小屋和戳戳表情"><br>
<sub>Android 版宿主浏览器实测截图，非安卓真机截图。</sub>
</div>

Android 版保留录入日记、任务与 XP、搜索/日历/收藏、时节切换和角色互动，采用独立加密本机状态实现。Android 1.1.0 新增候选记忆与来源、相关召回、成长式人格、模拟心情及可选本地约定提醒；保留草稿恢复、密码加密备份与专注通知。1.1.1 增加动态上下文（最多 24 轮）、旧话题相关召回与本地连续性摘录，保留六轮节省模式。鸿蒙 3.1 保留原有六轮聊天机制，尚未移植星璃 1.1；独立私密 PIN 和系统桌面卡片尚未提供。详情见 [Android 版本说明](android/README.md)。

## 星璃 AI：可选，且由用户控制

- 无需联网即可使用本地记录和离线陪伴功能。
- 用户主动启用 AI 时，填写可信服务的 HTTPS 地址、模型名称和自己的 API Key。
- 自由聊天请求携带角色指令、当前消息及相关确认记忆。鸿蒙最近 6 轮；安卓 1.2.0 继承 1.1.1 连续模式按预算最多 24 轮，并按需召回相关旧聊天摘录。不自动读取日记。
- 公开日记可在发送前预览并单独确认，只发送所选篇目的标题和正文。私密档案不提供 AI 回信入口。
- AI 密钥、聊天及记忆使用本机系统密钥加密保存。关闭 AI 后移除已保存的密钥。

> 第三方模型可能产生费用或保留发送的数据，请在连接真实服务前了解其政策。PIN 是 App 的访问门槛，实际加密由设备密钥保护；卸载或清除数据可能影响可恢复性。

[AI 接入说明](AI-3.0.md) · [私密模块及安全边界](entry/src/main/ets/privacy/README.md)

## 开始使用

### 开发环境

- DevEco Studio
- OpenHarmony SDK **API 20**
- 本机 Java / DevEco 官方构建工具
- Node.js 24 与 Python 3（运行宿主测试）

### 下载并运行鸿蒙版

```bash
git clone https://github.com/Kal-tist-star/TodayArchive.git
cd TodayArchive
```

1. 使用 DevEco Studio 打开工程根目录，配置 API 20 SDK。
2. 同步工程，为测试设备或模拟器配置合适的签名。
3. 选择目标设备后 Run，或在 Build 菜单构建 HAP。
4. 首次打开点击「翻开档案簿」，设置昵称即可开始使用，无需注册账号。

仓库不包含签名私钥、个人数据、API Key 或本机 SDK 路径。更多细节见 [构建与验收说明](BUILD-DEV-ECO.md)。

### Android 测试版构建

在 Linux 或 WSL 配置 JDK 17、Android SDK Platform 35 与 Build Tools 35.0.0，使用 `bash android/build.sh` 构建签名测试 APK。发布页提供 APK 和 SHA-256 校验文件。详见 [Android 构建说明](android/README.md)。

## 技术架构

以下为鸿蒙原生版架构；Android 版使用独立 Java Activity、本地 WebView 与设备加密存储：

```mermaid
flowchart TD
    UI["ArkUI：小屋 / 手账 / 任务 / 成就"] --> N["Notebook：日记与任务领域逻辑"]
    CHAT["Companion：聊天 / 记忆 / 回信"] --> M["Companion Model：请求与回复处理"]
    UI --> STORE["ArchiveStore：本机存储"]
    N --> STORE
    STORE --> VAULT["ArchiveVault：设备密钥 / 加密附件"]
    CHAT --> VAULT
    M --> HTTP["HTTPS · 用户主动启用"]
    UI --> DEVICE["系统能力：提醒 / 导出 / 服务卡片"]
```

```text
TodayArchive/
├─ AppScope/                    # 应用图标与全局配置
├─ entry/src/main/
│  ├─ ets/
│  │  ├─ pages/                 # 小屋、档案、任务与星璃 UI
│  │  ├─ model/                 # 日记、任务、成长、AI 和本机存储
│  │  ├─ privacy/               # 加密档案及附件
│  │  ├─ card/                  # 鸿蒙桌面服务卡片
│  │  └─ entryability/          # 应用入口
│  └─ resources/rawfile/        # 水彩场景、角色、字体和图标
├─ android/                     # Android 测试版源码、构建和宿主测试
├─ .github/workflows/           # Android APK 自动构建与测试发行
├─ tests/                       # 鸿蒙宿主逻辑与源码检查
├─ tools/                       # 静态验证工具
└─ docs/showcase/               # 公开展示用原型截图
```

## 验证与进度

**当前 3.1：鸿蒙 42/42 宿主检查通过；安卓三组核心/DOM 状态测试、移动浏览器 3.1 回归、加密备份宿主验证及 APK 固定发行签名全部通过（[Actions](https://github.com/Kal-tist-star/TodayArchive/actions/runs/51122392112)）；新 HAP 未编译，真机未经核实。**

| 类别 | 2026-12-22 历史版本验证结果 |
|:---|:---|
| HTML 原型 | 37 个页面和交互状态，在 1200 / 390 / 320 px 宽度完成浏览器检查 |
| 原生工程 | OpenHarmony API 20 Hvigor 调试构建成功，生成未签名 HAP |
| 本地回归测试 | **35 / 35 通过**：24 项原有业务测试、6 项 B 版布局或交互逻辑测试、5 项 UI 原生代码检查 |
| 宿主加密测试 | AES-GCM 往返、篡改与跨 ID 拒绝、PIN 冷却、锁回与附件模式检查通过 |
| Android APK | 使用 Android SDK Platform 35 构建，签名、对齐及包结构验收通过；宿主 Chromium 交互回归通过 |
| 新版真机验收 | ⏳ 最新原生 UI 尚未逐页安装与截图比对；生产 AI 服务、真实照片及设备后台场景仍待核对 |

上述是本机与云端测试结果，并非 GitHub CI 状态或真机全部验收结论。

```bash
node --test tests/*.test.cjs
```

宿主加密验证需要可用的 TypeScript 5.8 解析器：

```bash
node entry/src/main/ets/privacy/test-vault-host.cjs
```

旧版静态工具中的“禁止联网”检查需结合 3.0 可选 AI 的网络权限白名单理解，不替代原生编译和设备测试。详见 [UI-REPLICA.md](UI-REPLICA.md)。

## 项目文档

| 文档 | 内容 |
|:---|:---|
| [3.1 使用说明书](docs/USER-MANUAL-3.1.md) | 快速记录、四入口、字数限制、星璃草稿与验收范围 |
| [BUILD-DEV-ECO.md](BUILD-DEV-ECO.md) | SDK 配置、签名、构建、模拟器和设备验收 |
| [档案首页改进](docs/ARCHIVE-HOME.md) | 新版档案首页布局、回归验证与技术栈 |
| [GUIDE.md](GUIDE.md) | 日记、成长、收藏、信箱、专注、回顾和偏好 |
| [AI-3.0.md](AI-3.0.md) | 星璃自由聊天、记忆、回信、发送范围及费用 |
| [UI-REPLICA.md](UI-REPLICA.md) | 全页面复刻、时节、表情以及本次验证记录 |
| [隐私模块说明](entry/src/main/ets/privacy/README.md) | 私密存档、PIN 和设备密钥 |
| [TEST-2.0.md](TEST-2.0.md) | 历史版本测试报告 |
| [android/README.md](android/README.md) | Android 测试版安装、构建、功能差异及验证边界 |

<div align="center">

**今日已存档**<br>
愿你每一次回看，都能找到当时的自己。

</div>
