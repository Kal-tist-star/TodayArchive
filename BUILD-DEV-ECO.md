# 《今日已存档》：OpenHarmony API 20 打包与验收

本工程是 ArkTS + ArkUI Stage 模型启动工程，目标 **OpenHarmony 6.0 / API 20**，包名 `com.example.todayarchive`，模块 `entry`，入口 `EntryAbility`。没有依赖第三方 OHPM 包，提交包不含账号或签名私钥。3.0 声明网络权限，AI 默认关闭。网页仿真不是原生构建产物。

2.0 增加桌面卡片和系统代理提醒。请在支持服务卡片的桌面测试，通知权限只在开启提醒时申请。使用独立测试安装核对恢复，切勿拿个人档案试覆盖。验收结果见 [测试报告](TEST-2.0.md)。

## 第一步：打开和编译

1. 在有 **OpenHarmony API 20** SDK 的 Windows 电脑上启动支持它的 DevEco Studio。若已有能正常构建的 API 20 课程工程，可先用它确认 SDK、签名和设备连接无误，但不要覆盖原课程工程。
2. 将本项目解压到一个新目录，然后从 DevEco Studio 的 **File → Open** 选择含 `build-profile.json5` 和 `entry` 的工程根目录。按提示完成工程同步。
3. 在 **Project Structure** 确认 Product 是 `default`、Runtime OS 是 `OpenHarmony`、compile/compatible SDK 均为 20。如果报找不到 SDK，先定位或安装 OpenHarmony 6.0 的 SDK，不要把工程悄悄改为 HarmonyOS，也不要把 `compatibleSdkVersion` 改成目标机不支持的更高版本。
4. 对准备用于课堂的真机或模拟器按其签名要求配置 **Project Structure → Signing Configs**，让 `default` 产品使用本机签名配置。这份源码未附任何签名材料。如果自动签名对这台设备不可用，使用课程提供的 OpenHarmony 调试签名或官方手动签名流程，不要把私钥发到聊天里。
5. 选择 **Build → Build Hap(s)/APP(s) → Build Hap(s)**（也可直接选设备后 Run）。构建通过后到 `entry/build/default/outputs/default/` 查看产物，以构建日志给出的实际路径和签名状态为准。未签名的产物不能当作可安装交付。

若课程工具提供可运行的 `hvigorw`，在工程根目录也可执行：

```powershell
hvigorw --mode module -p product=default -p module=entry@default assembleHap --no-daemon
```

如果已在匹配的 OpenHarmony 环境创建 Empty Ability 工程、但当前压缩包不能直接同步，也可以把本项目的 `entry/src/main/ets`、`resources`、模块资源声明迁移至**新建的**课程模板，保留模板初始生成的构建脚本、SDK 配置和本机签名。迁移后仍须重新构建和验收。

## 第二步：安装及验证

选用目标环境中明确支持 OpenHarmony API 20 的设备或模拟器；DevEco 的 UI Preview 只用于看布局，不能代替设备安装和数据验证。如果使用 hdc，在设备已连接且可调试时执行：

```powershell
hdc list targets
hdc install "entry/build/default/outputs/default/entry-default-signed.hap"
hdc shell aa start -a EntryAbility -b com.example.todayarchive -m entry
```

将文件名换成实际签名 HAP，只有看到安装成功、桌面图标及应用启动，才算这一项通过。

### 课堂演示前检查

- [ ] 工程同步完成，记录 DevEco/Hvigor/SDK 版本和输出路径。
- [ ] 真机或模拟器成功安装并冷启动；图标和首页插画正常，无白屏。
- [ ] 空白不能保存；写一篇虚构记录，退出并重启仍能读取。
- [ ] 编辑、收藏、搜索、删除后的列表状态正确。
- [ ] 按当版功能核对四时段、图片及私密档案流程；未配置/未通过的能力明确标记。只用虚构记录、演示图片与虚构口令。
- [ ] 若验收要求私密数据落盘加密，必须另外对加锁记录与图片做设备上的锁定、错误口令、解锁和重启验证；仅在画面上遮挡不算加密通过。

## 验证边界

`python tools/verify_project.py` 保留 2.0 的禁止联网检查，在 3.0 预计 9/10，权限清单另见 tests/companion.test.cjs，不替代 ArkTS 编译、签名及设备测试。本机调试构建已通过。独立测试包的模拟器结果与正式包的设备安装验收分开记录。提交版需配置自己的 SDK 和签名。

官方参考：[OpenHarmony 6.0 发布](https://github.com/openharmony/docs/blob/OpenHarmony-6.0-Release/en/release-notes/OpenHarmony-v6.0-release.md) · [HAP 说明与安装](https://github.com/openharmony/docs/blob/OpenHarmony-6.0-Release/en/application-dev/quick-start/hap-package.md) · [DevEco 构建任务](https://developer.huawei.com/consumer/en/doc/doccenter-deveco-studio/ide-customized-multi-targets-and-products-guides/)
