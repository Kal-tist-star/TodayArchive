# 今日已存档 · Android 测试版

与根目录原 OpenHarmony 原生工程并存。Android 版本采用 Java 原生 Activity + 本地 WebView，复用鸿蒙工程的水彩插画与图标；不是把 HAP 转换成 APK。Android 7.0（API 24）及以上，目标 API 34。

## 从源码构建 APK

在 Linux 或 WSL 环境中安装 JDK、Android SDK（Platform 35、Build Tools 35.0.0）以及 `zip`、`sha256sum`。建议使用 JDK 17。

```bash
sdkmanager "platforms;android-35" "build-tools;35.0.0"
export ANDROID_SDK_ROOT=/path/to/android-sdk
bash android/build.sh
```

默认直接读取仓库的 `entry/src/main/resources/rawfile/` 和 `AppScope/resources/base/media/app_icon.png`。可通过 `TODAYARCHIVE_ASSET_ROOT`、`TODAYARCHIVE_APP_ICON` 指向其他位置。无需 Gradle 或外部 Java 库。

生成文件：
- `android/build/TodayArchive-Android-1.1.1-beta-test.apk`
- 同名 `.sha256` 校验文件

本机构建默认生成并复用本地测试签名；指定稳定发行密钥后输出 TodayArchive-Android-1.1.1-beta.apk。公开发行已配置固定签名与证书校验；详见 [签名说明](SIGNING.md)。脚本支持 `ARCHIVE_SIGNING_KEYSTORE`、`ARCHIVE_SIGNING_ALIAS`、`ARCHIVE_SIGNING_PASSWORD`、`ARCHIVE_SIGNING_KEY_PASSWORD`。旧 alpha 测试版与固定签名 beta 无法原地覆盖安装；不要随意卸载已有版本，否则可能丢失本地档案。签名密钥和构建输出不可提交到 Git。

### Windows 原生构建

安装 Python 3、JDK 17 和 Android SDK Platform 35 / Build Tools 35.0.0。配置 `JAVA_HOME` 与 `ANDROID_SDK_ROOT`，运行：

```powershell
python android/build-windows.py
```

签名参数、输出文件名称与 Linux 脚本一致。不将密钥库或密码放进源码。

## 功能与数据说明

- 离线打开档案簿、设置昵称、小屋、每日任务与 XP、档案新增/编辑/搜索/日历/收藏、回收站、时节/衣橱与戳戳表情、成就、星璃本机预设陪伴和用户确认的记忆。
- Android 原生支持 Android Keystore + AES-GCM 加密本地状态、图片选择、Markdown 导出及设备内加密快照恢复；新增加密便携备份，用户设置密码并选择文件位置，导入会覆盖现有档案且不携带 API 密钥。独立 PIN 二次锁、自动锁定仍未提供；不能当作鸿蒙私密档案的等价实现。
- AI 默认关闭，不配置 API 就只使用明确标记的离线预设回复。启用时需自己设置 HTTPS 地址、模型、密钥，在应用内一次确认普通聊天发送范围（包含所选模式的近期对话、当前设备时间、昵称和确认记忆；连续模式另有相关旧聊天摘录）；随后不重复弹窗，旧版配置需要重新确认一次。主动发送日记仍有独立确认。支持兼容 SSE 流式返回、取消及手动重试；不自动重发可能收费的请求。密钥保存在设备加密存储。请勿发送不希望第三方服务处理的私人内容。
- 新增速记、草稿恢复、旧日回忆、主动时间问候和可选的专注结束通知（需系统通知权限，后台通知受 Android 省电策略限制）。此版本不依赖自建后台服务器，也没有真实账号、统计跟踪或云同步。

## 验证

APK 已完成构建，签名验证、zipalign 对齐和 APK 文件结构检查成功。网页交互通过 Chromium 宿主回归测试；还未在真机或 Android 模拟器验证安装、原生图片入口、Keystore、系统文件导出、AI 网络接口或 Android WebView 行为。不能视为正式发行版。

可从仓库根目录准备宿主测试：

```bash
cd android
mkdir -p build/web-test
cp -a app/src/main/assets/. build/web-test/
cp -a ../entry/src/main/resources/rawfile build/web-test/assets
cp ../AppScope/resources/base/media/app_icon.png build/web-test/assets/app_icon.png
npm install --no-save playwright
CHROMIUM_PATH=/usr/bin/chromium node tests/ui-test.cjs
```

测试覆盖首次引导、任务 XP 防重复、日记新增/编辑/搜索/日历/收藏、季节/时段、戳戳反馈、离线陪伴与记忆、刷新持久化、主要页面切换。宿主浏览器使用 localStorage 测试替代层，而非原生存储桥；因此该结果不能代替真机验证。截图生成在 `build/android-host-home.png`。

## 星璃 1.1.0
- 自动整理使用本地规则提取明确候选，用户审核；相关召回限制内容，不额外调用付费模型。保留最多 80 条确认记忆与最多 60 条候选，以及来源/日期、纠错与删除记录。
- 可选本地约定提醒默认关闭；确认新约定后次日 10 点提醒一次，后台不联网。
- 运行 node android/tests/xingli-core-test.cjs，并在准备包含原版资源的 web-test 目录后运行 python android/tests/xingli-ui-test.py。

## 1.1.1 连续性
连续模式最多 24 轮对话并检索较早相关聊天，本机原文摘录最多 120 条；节省模式最多 6 轮。不用额外模型调用。新增测试 continuity-core-test.cjs 和 continuity-ui-test.py。
