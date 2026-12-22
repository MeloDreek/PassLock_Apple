# PassLock 3.0.0

使用 Xcode 打开 [PassLock.xcworkspace](PassLock.xcworkspace/contents.xcworkspacedata)，选择下列共享方案之一。SwiftPM 根据[工作区锁文件](PassLock.xcworkspace/xcshareddata/swiftpm/Package.resolved)解析依赖，无需安装 Pods。当前使用 Xcode 27.3 验证。

| Scheme | 运行目标 | 内容 |
| --- | --- | --- |
| PassLock-iOS | iOS / iPadOS 15 起 | SwiftUI、系统启动背景和凭据扩展 |
| PassLock-macOS | 原生 macOS 12 起 | SwiftUI 分栏工作区和凭据扩展 |

两个应用共用[入口](Apps/Shared/KakaPassLockApp.swift)。iPhone 和 iPad 显示[启动页](Apps/iOS/KakaLaunchView.swift)，Debug 参数 `--preview-launch` 可停在启动页。Mac 直接打开主窗口。完成或跳过新手引导后，首次进入工作区必须先命名创建保险库，或打开已有文件。以后 iOS 打开最近使用的库，Mac 展示[欢迎窗口](Design/PassLock-3/Pages/Mac/macWelcome.jpg)。

## 预览界面

- **离线看图**　打开[页面图册](Design/PassLock-3/Pages/index.html)或[四屏总览](Design/PassLock-3/Pages/Overview.png)。[iPhone](Design/PassLock-3/Pages/iPhone/vault.jpg)、[iPad](Design/PassLock-3/Pages/iPad/vault.jpg)、[Mac](Design/PassLock-3/Pages/Mac/vault.jpg) 各有 62 个共享页面、家庭版切换状态和 27 张长图，iPhone 另有菜单展开状态，Mac 另有欢迎窗口。
- **首次使用**　[引导与保险库](Design/PassLock-3/Pages/Navigation.png)支持从首屏直接左右翻页，首屏「继续」下方保留旧版隐私政策与服务条款链接。「设置 → 重看新手引导」可重看[四步引导](Design/PassLock-3/Pages/Onboarding.png)。末页默认选中[年度订阅](Design/PassLock-3/Pages/iPhone/introOffer.jpg)，提供 3 天免费试用，也可切换为[一次买断](Design/PassLock-3/Pages/iPhone/introOfferLifetime.jpg)或继续免费使用。「设置 → 查看专业版」可打开[独立付费墙](Design/PassLock-3/Pages/iPhone/premium.jpg)。[会员与建库对照](Design/PassLock-3/Pages/Membership.png)展示两种引导方案和建库时的名称预览。设置中另保留月度订阅及家人共享选项。价格与权益仅作排版示例，购买和恢复都只显示提示。
- **新建与导入**　点顶部库名切换保险库。右上角[加号](Design/PassLock-3/Pages/iPhone/addMenu.png)可以新建登录项、笔记或图片组，也可进入[导入演示](Design/PassLock-3/Pages/iPhone/passwordImport.jpg)。导入演示覆盖 Google、Microsoft Edge、Apple 密码、1Password 和通用 CSV，使用虚构样例，不读取真实文件。
- **透明度**　从第三个标签或侧栏打开[透明度](Design/PassLock-3/Pages/Transparency.png)，查看开源计划、隐私说明、加密与密钥、依赖许可。加密演示使用一次性样例，可改动一个字节观察校验结果。
- **运行原型**　进入「设置 → 浏览全部页面」。Debug 下可用 `--page health` 直接打开安全检查，其他页面标识见 [KakaNavigator.swift](Apps/Shared/KakaNavigator.swift)。[工作区](Apps/Shared/KakaWorkspace.swift)采用系统导航，紧凑布局使用标签栏，宽屏 iPad 和 Mac 优先分栏。
- **试配色**　「设置 → 外观」提供九种颜色，选择保存在本机。[默认主题](Apps/Shared/KakaDesignSystem.swift)为冰川青。可先看[四种主题对照](Design/PassLock-3/Pages/Themes.png)。图标固定为 [03 钛黑金](Design/PassLock-3/PKey/3-Graphite.png)。

从库名菜单切换、新建或打开保险库。「设置 → 管理保险库」可以新建、改名或置顶。用户自定义的 `名称.passlock` 存在应用沙盒 `Library/Application Support/Vaults/` 中。库名也是可见的文件名。当前[文件层](Packages/PassLockKit/Sources/PassLockKit/KakaVaultStore.swift)只写入空库标记和唯一编号，可打开本版创建的空库。未接入真实密码、图片、迁移、认证或购买，请勿输入真实凭据。

调试参数 `--page` 和「浏览全部页面」使用独立的虚构库。可用 `--page createVault` 查看命名表单、`--page premium --family-offer` 查看家庭方案、`--page vault --preview-vault-welcome` 查看 Mac 最近列表。自动填充流程仅在主应用预览，系统扩展暂时结束请求。四步引导及保险库命名流程已覆盖工程内 55 种语言和地区版本。其他界面仍以简体中文与英语为主。

## 工程配置

[品牌与联系方式](Apps/Shared/KakaBrand.swift)使用客服邮箱 support@kakainc.com。Mac 帮助菜单可打开邮件客户端。[应用名称](Apps/Shared/InfoPlist.xcstrings)在两端主应用和自动填充扩展保持一致，简体中文为「密码卫士」，其余语言为 PassLock。工程包含 50 项商店语言或地区版本和 5 项旧版或源语言变体。商店元数据另外维护。

自有 Swift 类型与源文件统一使用 `Kaka` 前缀，保留 SwiftPM 要求的 `Package.swift` 文件名。两端主应用链接 RevenueCat 5.91.0、Kingfisher 8.17.1 和 SwiftCSV 0.10.0。共享包使用 SmartCodable 7.0.1。扩展不链接这些库。启动时不初始化购买服务、不下载图片、不导入 CSV。

启动时只读取新版保险库目录与本机偏好，不探测旧库、钥匙串或 iCloud。Debug 和 Release 共用 `com.SecretVault.www`，自动填充扩展追加 `.PasswordAutoFillExtension`。向已有旧版的设备安装调试包可能替换原应用。隔离界面测试可在构建时临时覆盖 `PRODUCT_BASE_IDENTIFIER`。此前 `.development` 的测试数据仍在原沙盒中。正式签名、容器访问和真实账号升级测试仍待完成。

## 本机旧数据兼容

[PassLockKit](Packages/PassLockKit/Package.swift) 使用 CryptoKit 打开旧版 AES-256-GCM 密文。SmartCodable 只解析旧记录的标识，原文另行保留。两个扩展均不链接兼容包。

默认构建无需旧密钥。此工作区用 Git 忽略的 `LocalOnly/Legacy.xcconfig` 在 Debug 主应用中包含本机兼容密钥，入口为 `KakaLegacyReader.localReader()`。**请勿分发带密钥的调试包**，资源可以从包中取出。拷贝或发布时排除整个 `LocalOnly/` 目录及构建缓存。Release 和扩展不含本地密钥，尚未实现发行版旧库导入。缺钥时抛出错误，不生成替代密钥。

公开样本使用临时测试密钥。以下命令从工作区根目录运行。

```sh
swift test --package-path Packages/PassLockKit
```

具备私有合成数据时再执行这一条，缺少环境变量时相应的测试自动跳过。

```sh
PASSLOCK_FIXTURES="$PWD/LocalOnly/Legacy-2.7.0" swift test --package-path Packages/PassLockKit
```

[开发顺序与验收](Docs/PassLock-3.0.0-最终重构计划.md) · [旧数据映射](Docs/PassLock-3.0.0-数据迁移.md) · [技术规范](Docs/PassLock-3.0.0-技术规范.md)
