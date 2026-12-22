# 私密档案和附件（OpenHarmony API 20）

本目录只有 ArkTS 源码，不代表 HAP 或实机已验证。使用系统 HUKS 保存随机 AES-256 包装密钥；每次保存用新的随机对象密钥及两个独立的 96-bit 随机 nonce。AES-GCM 绑定格式、用途和记录/附件编号，不能把一个记录的密文替换给另一条。选图从系统 PhotoViewPicker 返回的临时只读 URI 读取，不申请相册全量权限，进沙箱前加密。明文不写缓存/文件/日志。已有加密数据的设备密钥丢失时拒绝静默创建替代密钥。

## 如何接入
- App 启动后 `await archiveVault.initialize(context)`，遇错仅显示通用错误，不从明文恢复。UIAbility `onBackground` 执行 `archiveVault.lock()`，页面锁回时清除 PIN 并关闭私密详情，2.0 使用 wrapLocal 加密暂存单份草稿，待存图片另存为沙箱加密附件，重启后已设 PIN 的用户需验证才能继续，保存或主动放弃后清理；在显示期间根据 `isUnlocked()` 检查会话超时。保留旧异步页面引用前请校验仍处于同一条记录和同一会话，防止旧请求回填已锁定界面。
- `configurePin(pin)` 首次设置 6–12 位数字 PIN；`unlock(pin)` 解锁短会话；`lock()` 立即终止。五次检查失败有 60 秒持久冷却。持久化的是经 PBKDF2-HMAC-SHA256 派生、由设备密钥保护的校验信息；不保存可逆 PIN，不把 PIN 当作 AES 密钥。changePin 先验证原 PIN，再替换校验信息，原设备密钥不变。不提供无验证重置。PIN 输入控件使用密码模式，不用真实密码做演示。
- 私密档案请把完整有效载荷序列化（包括标题、日期、正文、标签、收藏及图片 ID），然后 `sealText(entryId, payload)`，在明文主列表只保留不可推导的 entryId、锁定标记和密文。只有解锁后用 `openText(entryId, envelope)`。不能把私密明文提交到普通数据仓库、搜索索引、统计或日志；不将明文放入导航参数或进程恢复状态。
- 启动系统选图可能让应用进入后台并锁定。2.0 先按普通模式加密暂存临时图片，正式提交时按目标模式重新加密。底层接口说明：`pickImage()` 只返回内存字节（取消为 undefined），恢复后私密模式需再解锁，然后用 `storeImage(freshPhotoId, bytes, true)`；公共模式传 false。仅支持 3 MB 内 JPEG/PNG/WebP；列表不得直接显示私密缩略图。读取同样按照片自身的保护模式传参，公共/私密文件名与认证数据隔离。图片 ID 用 1–80 位 ASCII 字母/数字/下划线/连字符，不包含原文件名。选择新图用新 ID，先写加密附件，再提交记录索引，最后删旧附件，提交失败则用对应保护模式清理孤立新附件。待处理字节在成功、取消或放弃时 `fill(0)`。显示前读取图像尺寸并限制解码目标大小，避免压缩量小但像素量过大。不要把解密后图片另存或送到外部解析服务。
- 公共记录和私密记录互相切换时，复制图片应生成新 ID 并重新按目标模式加密；切不可继续引用原公共附件。先保留可恢复的记录索引直到提交成功。历史普通记录的明文备份不能由此模块安全擦除，不承诺数据迁移后“无法恢复”。
- `initialize` 或 HUKS 不可用时，禁止保存/显示私密内容，也不要将附件降级为明文。桌面测试不能替代 OpenHarmony 系统能力检查。

## 边界
PIN 限制正常 App 界面访问，并非系统认证令牌。不承诺可防已控制 App 进程、root/调试环境、OS 截屏和已解锁设备中的恶意操作；不要对外称工具拥有硬件层 PIN。系统密钥保护具体实现依赖设备。真机验收前限制使用虚构演示数据。不提供跨设备备份恢复。

## 验证记录和真机用例
- 使用 OpenHarmony 6.0 Release 官方 API 声明做了 TypeScript 严格类型检查，另仅用 shim 声明 Kit 入口和宿主 Context。`test-vault-host.cjs` 在 Node 中以真实 AES-GCM/PBKDF2 运算替换平台接口，验证篡改/跨记录拒绝、异步期间锁定、PIN 冷却、重启后默认锁定、公开和私密附件隔离、附件删除与密钥丢失拒绝回退。它不验证 ArkTS 编译器限制，也不验证设备 HUKS 返回结构与 Picker 实现。
- 设备按以下顺序验证：创建 PIN → 保存含中文/emoji 和图片的私密记录 → 杀进程重开 → 错 PIN 不显示 → 正 PIN 解锁 → 锁屏/后台不泄露 → 修改密文或交换两条记录的附件不显示 → 删除附件后打不开。确认普通页、搜索、日历、成就、统计和后台截图都不泄露私密数据。还要验证拒绝相册权限、取消选图、3 MB 上限和 API/HUKS 功能缺失时的错误路径。

参考：[HUKS AES/GCM 模式](https://github.com/openharmony/docs/blob/OpenHarmony-6.0-Release/en/application-dev/security/UniversalKeystoreKit/huks-encryption-decryption-arkts.md#aesgcmnopadding)、[Crypto Framework AES-GCM](https://github.com/openharmony/docs/blob/OpenHarmony-6.0-Release/en/application-dev/security/CryptoArchitectureKit/crypto-aes-sym-encrypt-decrypt-gcm.md)、[官方 API 20 源码声明](https://github.com/openharmony/interface_sdk-js/tree/OpenHarmony-6.0-Release/api)。
