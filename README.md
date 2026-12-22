# PassLock 3.0.0

使用 Xcode 打开 [PassLock.xcworkspace](PassLock.xcworkspace/contents.xcworkspacedata)，选择下列共享方案之一。SwiftPM 根据[工作区锁文件](PassLock.xcworkspace/xcshareddata/swiftpm/Package.resolved)解析依赖，无需安装 Pods。当前使用 Xcode 27.3 验证。

| Scheme | 运行目标 | 内容 |
| --- | --- | --- |
| PassLock-iOS | iOS / iPadOS 15 起 | SwiftUI、系统启动背景和凭据扩展 |
| PassLock-macOS | 原生 macOS 12 起 | SwiftUI 分栏工作区和凭据扩展 |

两个应用共用[入口](Apps/Shared/KakaPassLockApp.swift)。iPhone 和 iPad 显示[启动页](Apps/iOS/KakaLaunchView.swift)，Debug 参数 `--preview-launch` 可停在启动页。Mac 直接打开主窗口。完成新手引导后，首次进入工作区必须先命名创建保险库，或打开已有文件。以后 iOS 打开最近使用的库，Mac 展示[欢迎窗口](Design/PassLock-3/Pages/Mac/macWelcome.jpg)。

## 预览界面

[Mac 欢迎窗口与侧栏](Design/PassLock-3/Pages/PassLock-Mac-Welcome-and-Sidebar.png) · [iPhone 数字键盘与验证器](Design/PassLock-3/Pages/PassLock-Keypad-and-Navigation.png) · [年度订阅与终身买断](Design/PassLock-3/Pages/PassLock-Pro-Plans.png)

- **离线看图**　打开[页面图册](Design/PassLock-3/Pages/index.html)或[四屏总览](Design/PassLock-3/Pages/Overview.png)。[iPhone](Design/PassLock-3/Pages/iPhone/vault.jpg)、[iPad](Design/PassLock-3/Pages/iPad/vault.jpg)、[Mac](Design/PassLock-3/Pages/Mac/vault.jpg) 各有 63 个共享页面、买断选中状态和 27 张长图，iPhone 另有菜单展开状态，Mac 另有欢迎窗口。
- **首次使用**　[引导与保险库](Design/PassLock-3/Pages/Navigation.png)从首屏即可左右翻页。四步引导的进度指示器均在主按钮上方，顶部不设返回和跳过按钮。首屏「继续」下方保留旧版隐私政策与服务条款链接。「设置 → 重看新手引导」可重看[四步引导](Design/PassLock-3/Pages/Onboarding.png)。末页可继续免费使用。[新建或改名](Design/PassLock-3/Pages/Membership.png)只需填写名称，右侧固定显示 `.passlock`。
- **专业版**　[引导末页](Design/PassLock-3/Pages/iPhone/introOffer.jpg)与「设置 → 查看专业版」的[独立升级页](Design/PassLock-3/Pages/iPhone/premium.jpg)都只提供年度订阅和[个人终身买断](Design/PassLock-3/Pages/iPhone/premiumLifetime.jpg)。默认选中年度，符合条件可免费试用 3 天，期满按年自动续订，可随时取消。买断只付一次。当前按[建议权益](Docs/PassLock-3.0.0-技术规范.md#权益建议)展示示例价格，未启用额度限制，试用、购买和恢复都只显示提示，无扣费。
- **iPhone 与 iPad**　紧凑布局的四个标签依次为「保险库」「验证器」「透明度」「设置」。宽屏 iPad 在「我的资料」分组中显示身份验证器。两种布局都可在「保险库 → 右上角加号 → 密码生成器」生成密码。
- **身份验证器**　[手机](Design/PassLock-3/Pages/iPhone/authenticator.jpg)与 [Mac](Design/PassLock-3/Pages/Mac/authenticator.jpg) 可查看或隐藏动态示例。每 30 秒更新一次，示例无法登录。当前没有真实账户录入、密钥收集或 TOTP 生成功能。
- **新建与导入**　点顶部库名切换保险库。右上角[加号](Design/PassLock-3/Pages/iPhone/addMenu.png)可以新建登录项、笔记或图片组，也可进入[导入演示](Design/PassLock-3/Pages/iPhone/passwordImport.jpg)。导入演示覆盖 Google、Microsoft Edge、Apple 密码、1Password 和通用 CSV，使用虚构样例，不读取真实文件。
- **透明度**　从第三个标签或 iPad、Mac 的侧栏打开[透明度](Design/PassLock-3/Pages/Transparency.png)。可查看开源计划、隐私说明、加密与密钥、依赖许可。加密演示使用一次性样例，可改动一个字节观察校验结果。
- **运行原型**　进入「设置 → 浏览全部页面」。Debug 下可用 `--page health` 直接打开安全检查，其他页面标识见 [KakaNavigator.swift](Apps/Shared/KakaNavigator.swift)。[工作区](Apps/Shared/KakaWorkspace.swift)采用系统导航，紧凑布局使用标签栏，宽屏 iPad 和 Mac 优先分栏。
- **[Mac 侧栏与专业版预览](Design/PassLock-3/Pages/Pro.png)**　顶部仅展示图标与品牌名称。「工具」包含保险库、身份验证器、密码生成器和透明度。「其他」包含[下载 iOS](https://apps.apple.com/app/id1669178334)和设置。点保险库顶部的库名可新建或打开库、返回欢迎窗口。免费用户可从侧栏底部「升级到高级版」查看方案。商店尚未接入，Debug 下用 `--page vault --preview-pro` 预览隐藏升级入口的状态。
- **试配色**　「设置 → 外观」提供九种颜色，选择保存在本机。[默认主题](Apps/Shared/KakaDesignSystem.swift)为冰川青。可先看[四种主题对照](Design/PassLock-3/Pages/Themes.png)。图标固定为 [03 钛黑金](Design/PassLock-3/PKey/3-Graphite.png)。

### 本地保险库与应用锁

- **iPhone 和 iPad**　新建的 `名称.passlock` 保存在应用的 `Documents` 根目录。可从「文件 → 浏览 → 我的 iPhone 或我的 iPad → 密码卫士」查找。非简体中文系统使用 PassLock。此前 3.0 原型的有效空库会从 `Library/Application Support/Vaults` 迁入，遇到重名时保留两个不同的库。卸载前请将备份另存到应用目录之外。
- **iOS 手动副本**　[点顶部库名 → 将副本存储到“文件”…](Design/PassLock-3/Pages/iPhone/vaultCopy.jpg)，选择应用文件夹外的位置。若保存面板当前显示「密码卫士」，先点左上角返回「我的 iPhone」。副本只包含导出时的数据。iOS 27.3 模拟器中若点进应用文件夹后又回到上一级，可直接搜索库名，或点开另存的副本。
- **Mac**　新建时输入名称，再选取保存位置。可在 Finder 双击打开或从欢迎窗口打开最近使用的原件。应用在沙盒内保存文件的安全作用域书签。断开的外置磁盘需先接回，授权失效时请手动重新打开。旧原型沙盒里的库仍可访问。对[最近使用](Design/PassLock-3/Pages/Mac/macWelcome.jpg)中的库按住 Control 点按或右键点按，即可在访达中显示、从列表移除或确认后移到废纸篓。从列表移除会保留原件，再次打开时恢复记录。
- **设备保护**　建库后可设置[应用锁](Design/PassLock-3/Pages/AppLock.png)或稍后前往[设置 → 安全与隐私](Design/PassLock-3/Pages/iPhone/appLockSettings.jpg)。设置和解锁共用[数字键盘](Apps/Shared/KakaLockScreen.swift)，支持屏幕按键、实体数字键和退格。六位密码在同一设备的各窗口和保险库间通用。默认离开应用 5 分钟后锁定，另可选立即、10 分钟、30 分钟、1 小时或永不。选择「永不」后，冷启动与手动锁定仍需验证。已启用 Face ID 或 Touch ID 后，可在忘记密码时验证并重设。未启用或原生物识别登记已失效时不能用此方式恢复。
- **切换应用**　Mac 窗口失焦后仍可查看内容，达到应用锁时限才要求解锁。需要立即遮挡时可在启用应用锁后按 ⌘L。iPhone 和 iPad 保留多任务切换时的隐私遮罩。
- **原型边界**　Mac 欢迎页的 AES-256 加密与离线保存是正式版的设计目标。[文件层](Packages/PassLockKit/Sources/PassLockKit/KakaVaultStore.swift)目前仅存空库标记和 UUID。应用锁限制本机界面访问，无法保护复制出的文件。未接入真实登录项、图片、UIKit 用户迁移或购买。测试只使用虚构数据。
- **升级注意**　iOS 文件共享会公开整个 Documents。旧版在 App Group 不可用时可能写入过此处。发行前须按[迁移文档](Docs/PassLock-3.0.0-数据迁移.md)验证历史目录，未经授权不移动旧资料。

调试参数 `--page` 和「浏览全部页面」使用独立的虚构库。可用 `--page createVault` 查看命名表单、`--page premium --lifetime` 预选终身买断、`--page vault --preview-vault-welcome` 查看 Mac 最近列表。自动填充流程仅在主应用预览，系统扩展暂时结束请求。四步引导、保险库命名、应用锁、身份验证器、Mac 欢迎页说明与侧栏、专业版方案文案已覆盖工程内 55 种语言和地区版本。其他界面仍以简体中文与英语为主。

## 工程配置

[品牌与联系方式](Apps/Shared/KakaBrand.swift)使用客服邮箱 support@kakainc.com。Mac 帮助菜单可打开邮件客户端。[应用名称](Apps/Shared/InfoPlist.xcstrings)在两端主应用和自动填充扩展保持一致，简体中文为「密码卫士」，其余语言为 PassLock。工程包含 50 项商店语言或地区版本和 5 项旧版或源语言变体。商店元数据另外维护。

自有 Swift 类型与源文件统一使用 `Kaka` 前缀，保留 SwiftPM 要求的 `Package.swift` 文件名。两端主应用链接 RevenueCat 5.91.0、Kingfisher 8.17.1 和 SwiftCSV 0.10.0。共享包使用 SmartCodable 7.0.1。扩展不链接这些库。启动时不初始化购买服务、不下载图片、不导入 CSV。

启动检查新版应用锁的设备钥匙串记录，并恢复本机空库目录和最近使用记录。未读取 UIKit 的锁、凭据或 iCloud。Debug 和 Release 共用 `com.SecretVault.www`，自动填充扩展追加 `.PasswordAutoFillExtension`。向已有旧版的设备安装调试包可能替换原应用。隔离界面测试可在构建时临时覆盖 `PRODUCT_BASE_IDENTIFIER`。此前 `.development` 的测试数据仍在原沙盒中。正式签名、容器访问和真实账号升级测试仍待完成。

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
