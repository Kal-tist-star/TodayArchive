## Android 1.0.0-alpha（测试版）

适用于 Android 7.0（API 24）及以上。下载安装本页的 `TodayArchive-Android-1.0.0-alpha-test.apk`（系统可能要求允许来自该来源的应用安装）。使用测试数据体验，尚未在真实手机或模拟器验证安装及原生桥接功能。

- 保留水彩小屋、四时段与时节、戳戳、日记、任务、XP、日历、收藏、成长成就和星璃陪伴。
- Android 使用独立 Java Activity 与本地 WebView，复用原鸿蒙插画，具有本机持久化和 Android Keystore AES-GCM 存储实现。
- AI 默认关闭；接入服务需要主动配置并确认发送。无实际第三方模型测试。
- 已通过 APK 构建、对齐、APK 结构和签名检查，以及宿主浏览器交互测试。
- 仍缺独立私密 PIN、系统定时提醒、桌面服务卡片和跨设备备份，不等同于鸿蒙版完整功能。
- 这是测试签名版，不保证之后的 APK 可直接覆盖升级。不要通过卸载已有版本处理签名冲突，否则可能丢失本机数据。

更多说明：[Android README](https://github.com/Kal-tist-star/TodayArchive/tree/main/android)。

## 鸿蒙开发包（OpenHarmony API 20）
- 本发布包含 **TodayArchive-OpenHarmony-API20-unsigned.hap**，来自已核对的原生 UI 版本 60842c2 的调试构建，生成时未签名。
- **不能直接当作通用可安装包**。需要开发者按目标设备配置适当签名，或使用 DevEco Studio 打开源码重新构建；禁止为了签名冲突随意卸载旧版。
- [获取源码和构建指引](https://github.com/Kal-tist-star/TodayArchive#选择平台)。
- 两个平台互相独立，不共享本机资料或签名。
