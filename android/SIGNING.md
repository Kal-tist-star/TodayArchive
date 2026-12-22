# Android 发布签名

从 **1.0.1-beta** 起，公开发布的 APK 必须使用维护者管理的稳定签名，不再使用 GitHub runner 临时测试密钥。固定发行证书 SHA-256：

`d0563a3fd81b23d18ca8e906a7a7dccc82b0600640d60f8df9aed0a601319eb5`

- GitHub Actions 只在 android-v* 发布标签上读取 `TODAYARCHIVE_SIGNING_KEYSTORE_B64` 和 `TODAYARCHIVE_SIGNING_PASSWORD` 两个仓库加密 secrets，构建后核对证书指纹；缺少密钥或证书不一致时失败，不允许自动改用测试密钥。
- 工作流手动运行时，非发布标签使用本地测试密钥，生成带 `-test` 字样的 APK，不发布到 Releases。
- 本地开发使用 `android/build.sh`。如需发行签名，在私有环境配置 `ARCHIVE_SIGNING_KEYSTORE`、`ARCHIVE_SIGNING_ALIAS=todayarchive-release`、`ARCHIVE_SIGNING_PASSWORD`，并指定 `ARCHIVE_REQUIRE_RELEASE_SIGNING=1` 和上述证书指纹到 `ARCHIVE_EXPECTED_CERT_SHA256`。不要把签名密钥或密码写入源码、聊天、截图或公开日志。
- 维护者应把密钥库和恢复密码分别安全备份。Windows DPAPI 保护的密码不能直接在另一台电脑恢复，跨设备恢复需要安全保存原始密码。证书/指纹可公开，私钥不可公开。若密钥丢失不得随意换签名。
- 之前 1.0.0-alpha 发布采用临时测试密钥，不能无损原地覆盖。如果有旧版真实档案，请先保留旧应用，并按旧版本支持的导出方式备份。不要为了处理安装冲突卸载旧版或清除旧版数据。新版本的可迁移备份用于此版本及后续版本，不会自动读取旧应用的数据。

参考：[Android 应用签名](https://developer.android.com/studio/publish/app-signing)、[GitHub 加密 Secrets](https://docs.github.com/en/actions/security-for-github-actions/security-guides/using-secrets-in-github-actions)。
