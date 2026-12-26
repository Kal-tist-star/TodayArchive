<div align="center">

<img src="AppScope/resources/base/media/app_icon.png" width="88" alt="今日已存档应用图标">

# 今日已存档 · TodayArchive

**把普通的今天，写成明天值得回看的档案。**

本机优先的水彩手账与 AI 陪伴课程项目 · 无须注册 · AI 默认关闭

`ArkTS / ArkUI` · `OpenHarmony API 20` · `Android Java / WebView`

[**3.1 交互预览（HTML）**](https://raw.githubusercontent.com/Kal-tist-star/TodayArchive/main/docs/showcase/preview-3.1.html) · [**Android APK 下载**](https://github.com/Kal-tist-star/TodayArchive/releases/download/android-v1.2.0-beta.1/TodayArchive-Android-1.2.0-beta.apk) · [使用说明](docs/USER-MANUAL-3.1.md) · [完整项目介绍](README-DETAILS.md)

</div>

> **3.2 商业化候选分支（仅源码）**：改善本机数据持久化、首次使用、公开文字导出和聊天草稿重复提醒；58 项宿主检查通过。2026-12-25 已在 Windows / DevEco Studio 环境完成 OpenHarmony API 20 原生编译并生成未签名 HAP（7,974,094 字节）；尚未完成设备验收、正式签名或应用市场审核，不是可商用发布包。详见[产品与交付验收清单](docs/COMMERCIAL-READINESS.md)。

## 30 秒了解项目

为希望轻松记录生活、回顾过去又不必每天打卡的用户，设计「记录 → 回顾 → 陪伴」的生活记录流程。以水彩档案馆和角色星璃提供轻量互动，而不让 AI 成为完成记录的必需条件。

- **小屋速记：** 一句话就能开始；完整编辑时正文优先、标题选填，降低填写摩擦。
- **档案回顾：** 日历、搜索、重要回忆与公开档案统计集中；保留草稿和回收站。
- **星璃陪伴：** 用户主动开启 AI，确认记忆；最近聊天可整理为可编辑草稿，用户确认后才保存。
- **本机优先：** 日记、任务、成长收藏和离线互动不依赖服务端。私密记录与公开列表分隔。

## 版本与体验入口

| 平台 | 真实交付状态 | 入口 |
|:---|:---|:---|
| OpenHarmony | **3.2.0 商业化候选源码（本分支）**；本地原生编译成功，生成未签名 HAP；公开发布的 HAP 仍是旧版 | [下载源码 ZIP](https://github.com/Kal-tist-star/TodayArchive/archive/refs/heads/release-readiness/3.2.zip) · [DevEco 构建与签名](BUILD-DEV-ECO.md) |
| Android 7.0+ | **1.2.0-beta 测试版**；固定发行签名 APK 已构建并发布，真机新增特性仍待验收 | [APK 下载](https://github.com/Kal-tist-star/TodayArchive/releases/download/android-v1.2.0-beta.1/TodayArchive-Android-1.2.0-beta.apk) · [Release 和校验文件](https://github.com/Kal-tist-star/TodayArchive/releases/tag/android-v1.2.0-beta.1) · [Android 说明](android/README.md) |
| 浏览器 | **3.1 离线交互预览**，用于体验信息架构，不等于原生 App | [下载 HTML](https://raw.githubusercontent.com/Kal-tist-star/TodayArchive/main/docs/showcase/preview-3.1.html) · 保存为 .html 后双击打开，无须 API Key |

> **先备份再升级。** 早期 Android alpha 使用临时测试签名，不能直接覆盖升级；鸿蒙旧 HAP 未签名，不能直接安装。不要因签名差异卸载旧版或清除应用数据。两套原生应用的安装包及数据格式各自独立。浏览器预览只使用虚构数据、模拟解锁与规则回复；刷新会重置，勿输入真实敏感信息。

## 界面风格与已有原型

<div align="center">
<table>
<tr>
<td align="center"><img src="docs/showcase/android-home.webp" width="210" alt="Android 历史宿主浏览器实测小屋"><br><b>小屋 · 记录与轻互动</b><br><sub>历史 Android 宿主浏览器截图</sub></td>
<td align="center"><img src="docs/showcase/draft.webp" width="210" alt="历史原型的日记编辑"><br><b>记录 · 手账编辑</b><br><sub>历史交互原型截图</sub></td>
<td align="center"><img src="docs/showcase/chat.webp" width="210" alt="历史原型的星璃陪伴演示对话"><br><b>陪伴 · 星璃聊天</b><br><sub>历史交互原型截图</sub></td>
</tr>
</table>
</div>

以上均为已有演示素材（虚构内容），不是 3.1 新版原生真机截图。3.1 的四入口布局与速记请以 [离线交互预览](https://raw.githubusercontent.com/Kal-tist-star/TodayArchive/main/docs/showcase/preview-3.1.html) 和 [3.1 说明书](docs/USER-MANUAL-3.1.md) 为准。

## 3.1：从产品问题到设计与验证

| 体验问题 | 方案与验收重点 |
|:---|:---|
| 记下一句话也要进完整表单 | 首页速记；正文优先、标题选填；实时字数限制；保留已有草稿，不让速记覆盖它 |
| 回看入口分散、首次使用空白 | 「我的回忆」公开统计、统一新建入口、日历 / 筛选 / 重要回忆、空状态引导 |
| 聊天里有想保存的片段，但不该自动写日记 | 「整理这段话」只取本机适用的用户原文；先编辑后手动保存，不额外调用模型 |
| 私密回忆不能混进公开列表 | 私密记录不进入公开搜索、日历与统计；日记回信需单篇预览及确认，私密记录无 AI 回信入口 |

[档案首页改版：空白 / 已有记录静态布局示意](docs/showcase/archive-home-concept.png) · [档案首页变更与验收](docs/ARCHIVE-HOME.md)

**推荐演示路径：** 在 HTML 预览写一句虚构文字 → 打开档案回看 → 在星璃聊天输入一段虚构文字 → 手动整理成草稿 → 检查并保存，确认聊天仍独立存在。

> 去重与数据边界：Android 与 HTML 预览可按消息 ID 避免重复归档；鸿蒙 3.1 候选版目前不自动识别先前整理过的同一段，需用户核对。高级功能（衣橱、成就、时光信箱、生活周报、专注、本机提醒）仍可在「我的」等次级入口使用。

## 工程架构

```mermaid
flowchart LR
    A["ArkUI：记录 / 回顾 / 陪伴"] --> B["领域逻辑：日记 / 任务 / 成长"]
    B --> C["ArchiveStore · Preferences"]
    C --> D["ArchiveVault · HUKS / AES-GCM"]
    A --> E["Companion：聊天 / 用户确认记忆"]
    E --> D
    E -. "用户主动启用并发送" .-> F["HTTPS OpenAI 兼容 API"]
    A --> G["系统提醒 / PhotoViewPicker / 服务卡片"]
```

| 平台 | 主要技术 |
|:---|:---|
| 鸿蒙 | ArkTS、ArkUI Stage、Preferences、HUKS + AES-GCM、PhotoViewPicker、ImageKit、本地提醒与服务卡片 |
| Android | Java Activity、本地 WebView、Android Keystore + AES-GCM；独立数据格式、固定签名测试发行、便携加密备份 |
| AI | HTTPS 兼容接口，可选；鸿蒙最近 6 轮 + 用户确认记忆，Android 连续模式最多 24 轮及按需旧摘录，均非自动读取日记 |

[AI 发送范围与隐私边界](AI-3.0.md) · [鸿蒙隐私模块](entry/src/main/ets/privacy/README.md) · [Android 功能差异与备份](android/README.md)

PIN 是鸿蒙 App 访问门槛，不是加密密钥；Android 尚未提供等价的独立私密 PIN 或鸿蒙服务卡片。第三方模型可能收费或保留发送的数据。AI 默认关闭，用户自行配置 API Key；真实密钥不要提交仓库。

## 验证与复现

| 已验证 | 尚未验证 |
|:---|:---|
| 鸿蒙 3.2 候选：**58/58 宿主逻辑 / 源码检查**通过（含 16 项新增）；Windows API 20 ArkTS/HAP 构建成功（未签名，仍有编译警告）；3.1 HTML 为历史预览 | 3.2 签名及安装升级、模拟器与真实设备布局、真实模型接入 |
| Android 1.2.0-beta：[公开 CI 构建与发布](https://github.com/Kal-tist-star/TodayArchive/actions/runs/51122392112)成功，移动浏览器模拟原生桥、密码保护便携备份、固定发行签名检查通过 | Android 真机新增特性、系统相册/通知、真实模型与加密数据迁移 |
| 历史 API 20 版本：已有未签名 HAP 和 35/35 宿主测试记录 | 旧包不包含 3.1 新源码改动 |

鸿蒙宿主检查（仓库根目录）：

```bash
node --test tests/*.test.cjs
```

加密宿主检查需要 TypeScript 5.8 解析器：

```bash
node entry/src/main/ets/privacy/test-vault-host.cjs
```

**运行原生项目：** 鸿蒙使用 DevEco Studio + OpenHarmony SDK API 20，配置测试设备签名后构建 entry；Android 使用 JDK 17、Android SDK Platform 35 / Build Tools 35.0.0，并运行 `bash android/build.sh`（[也支持 Windows 构建](android/README.md)）。

## 进一步了解

- [3.1 用户使用说明](docs/USER-MANUAL-3.1.md) · [档案首页改版](docs/ARCHIVE-HOME.md)
- [完整项目展示、架构路径与历史截图](README-DETAILS.md) · [原版功能指南](GUIDE.md)
- [全页面复刻与历史宿主验证](UI-REPLICA.md) · [历史测试报告](TEST-2.0.md)
- [构建和签名说明](BUILD-DEV-ECO.md) · [Android 测试版](android/README.md)

这是 AI 辅助实现、迭代和验证的课程项目展示，不是已经大规模上线的商业产品，也不表示已通过全部真机验收。所展示内容为虚构演示；请勿提交实际用户档案、真实 API Key 或签名私钥。

<div align="center"><sub>愿你每一次回看，都能找到当时的自己。</sub></div>
