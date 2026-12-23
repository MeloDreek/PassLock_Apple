# PassLock 3.0.0

使用 Xcode 打开 [PassLock.xcworkspace](PassLock.xcworkspace/contents.xcworkspacedata)，选择下列共享方案之一。SwiftPM 根据[工作区锁文件](PassLock.xcworkspace/xcshareddata/swiftpm/Package.resolved)解析依赖，无需安装 Pods。当前使用 Xcode 27.3 验证。

| Scheme | 运行目标 | 内容 |
| --- | --- | --- |
| PassLock-iOS | iOS / iPadOS 15 起 | SwiftUI、系统启动背景和凭据扩展 |
| PassLock-macOS | 原生 macOS 12 起 | SwiftUI 分栏工作区和凭据扩展 |

**构建所需密钥**　两个主应用的 Debug 和 Release 都需要本机 `LocalOnly/Legacy-2.7.0/Key/legacy-aes256.key` 的 32 字节二进制文件。Git 忽略该目录，自动填充扩展不打包此资源。仅运行 Swift 包的公共测试无需这份私有文件。

**备份风险**　所有保险库沿用同一份旧版密钥，无需额外的主密码。密钥随主应用分发，同时拿到文件和该密钥的人可以解密内容，包括历史密码及图片。应用锁只限制本机界面访问，无法阻止他人离线读取被盗的备份。请把副本保存在受控位置。开发阶段请使用测试资料，尚未完成发布安全验收。

两个应用共用[入口](Apps/Shared/KakaPassLockApp.swift)。iPhone 和 iPad 显示[启动页](Apps/iOS/KakaLaunchView.swift)，Mac 直接打开主窗口。完成新手引导后，首次进入工作区必须先创建保险库或打开已有文件。以后 iOS 打开最近使用的库，Mac 展示[欢迎窗口](Apps/Shared/KakaMacWelcome.swift)。

## 本机条目与历史密码

1. 从保险库右上角的加号快速新建登录项、独立密码、银行卡或私密笔记。点「所有类型…」还可添加 Wi-Fi、图片组、身份证件、护照、银行账户、会员卡、邮箱账号、软件许可、服务器和 API 凭据。共 [14 种类型](Apps/Shared/KakaItemPresentation.swift)，字段按类型显示。
2. 输入标题并保存。独立密码必须填写密码，图片组至少包含一张图。所有类型均可添加备注和图片。每项最多 12 张，每张最多 8 MiB，整份文件含格式开销最多 64 MiB。
3. 在当前库中搜索标题、类型、列表副标题或网站域名，按类型和收藏筛选，按最近修改、最近添加或名称排序。可复制当前密码，或从[安全检查](Apps/Shared/KakaSecurityPages.swift)查看弱密码和重复使用的密码。
4. 登录项、独立密码、Wi-Fi、邮箱账号和服务器支持[历史密码](Apps/Shared/KakaDetailPages.swift)。保存新密码或清空原密码时，已有的非空密码连同替换时间写入历史。仅改标题、备注、图片或收藏不会增加历史。确认恢复旧密码会将当前非空且不同的密码存入历史。恢复只改动本机文件，网站或 App 的登录密码保持不变。
5. 保存后重新打开同一个 `.passlock` 文件，可核对条目、历史和附件。删除条目会一起删除它在当前文件中的历史和附件，旧备份仍保留当时的内容。

## 界面与入口

- **历史设计存档**　[页面图册](Design/PassLock-3/Pages/index.html)、[设计总览](Design/PassLock-3/index.html)、[Mac 导航录屏](Design/PassLock-3/Pages/Mac-Push.mp4)保留早期界面和虚构资料，仅供设计参考。应用中已移除页面浏览器及其测试数据，实际操作请从正常启动进入。
- **首次使用**　[引导与保险库](Design/PassLock-3/Pages/Navigation.png)从首屏即可左右翻页。四步引导的进度指示器均在主按钮上方，顶部不设返回和跳过按钮。首屏「继续」下方保留旧版隐私政策与服务条款链接。「设置 → 重看新手引导」可重看[四步引导](Design/PassLock-3/Pages/Onboarding.png)。末页可继续免费使用。[新建或改名](Design/PassLock-3/Pages/Membership.png)只需填写名称，右侧固定显示 `.passlock`。
- **专业版**　[引导末页](Design/PassLock-3/Pages/iPhone/introOffer.jpg)与「设置 → 查看专业版」的[独立升级页](Design/PassLock-3/Pages/iPhone/premium.jpg)共用深色界面，每项权益在原生列表中单独显示。方案只提供年度订阅和[个人终身买断](Design/PassLock-3/Pages/iPhone/premiumLifetime.jpg)。默认选中年度，符合条件可免费试用 3 天，期满按年自动续订，可随时取消。买断只付一次。当前按[建议权益](Docs/PassLock-3.0.0-技术规范.md#权益建议)展示示例价格，未启用额度限制，试用、购买和恢复都只显示提示，无扣费。
- **iPhone 与 iPad**　紧凑布局的四个标签依次为「保险库」「验证器」「透明度」「设置」。宽屏 iPad 在「我的资料」分组中显示身份验证器。两种布局都可在「保险库 → 右上角加号 → 密码生成器」生成密码。
- **身份验证器与自动填充**　身份验证器目前只显示功能说明，尚未接入真实 TOTP。引导中的试填仅说明操作方式，系统扩展暂不返回凭据。
- **第三方导入**　Google、Microsoft Edge、Apple 密码、1Password 和通用 CSV 入口提供导出说明与手动录入。当前没有批量导入功能。
- **透明度**　从第三个标签或 iPad、Mac 的侧栏打开[透明度](Apps/Shared/KakaTransparencyPages.swift)，查看开源计划、存储和备份边界、加密与密钥、依赖许可。
- **[Mac 侧栏与专业版预览](Design/PassLock-3/Pages/Pro.png)**　侧栏固定为深色，选中行用深青底和白字标识。顶部仅展示图标与品牌名称。「工具」包含保险库、身份验证器、密码生成器和透明度。「其他」包含[下载 iOS](https://apps.apple.com/app/id1669178334)和设置。点工具栏中间的 `.passlock` 文件名进入保险库列表，可新建、管理、打开已有库或返回欢迎窗口。各分区的下级页面在右侧推入，点返回或按 ⌘[ 回到上一级。免费用户可从侧栏底部「升级到高级版」查看方案。
- **[外观对照](Design/PassLock-3/Pages/Appearance.png)**　双端保留原钛黑金 P 形钥匙 Logo。首次使用默认跟随系统。进入「设置 → 外观」可固定为浅色模式或深色模式，也可随时恢复跟随系统。浅色模式下主按钮为黑底白字，深色模式下为白底黑字。选择在本机保存，同一应用的各窗口同步更新。应用锁、付费墙和 Mac 欢迎窗口固定使用深色。Mac 工作区的资料列表、详情与右侧工具栏遵循所选模式。

## 本地保险库与应用锁

- **iPhone 和 iPad**　新建的 `名称.passlock` 保存在应用的 `Documents` 根目录。可从「文件 → 浏览 → 我的 iPhone 或我的 iPad → 密码卫士」查找。非简体中文系统使用 PassLock。此前 3.0 原型的有效空库会从 `Library/Application Support/Vaults` 迁入，遇到重名时保留两个不同的库。卸载前请将备份另存到应用目录之外。
- **iOS 手动副本**　点顶部库名或进入「设置 → 备份与恢复」，选择「将副本存储到“文件”…」，在应用文件夹外保存。副本包含导出时的整库内容，后续修改需要重新备份。外部文件复制到本机，同名且字节完全相同的副本会复用，其他同名文件不会被覆盖。
- **Mac**　新建时输入名称，再选取保存位置。可在 Finder 双击打开或从欢迎窗口打开最近使用的原件。应用在沙盒内保存文件的安全作用域书签。断开的外置磁盘需先接回，授权失效时请手动重新打开。旧原型沙盒里的库仍可访问。对[最近使用](Design/PassLock-3/Pages/Mac/macWelcome.jpg)中的库按住 Control 点按或右键点按，即可在访达中显示、从列表移除或确认后移到废纸篓。从列表移除会保留原件，再次打开时恢复记录。可从「设置 → 备份与恢复 → 在访达中显示」定位原件，自行复制到备份位置。
- **设备保护**　建库后可设置[应用锁](Design/PassLock-3/Pages/AppLock.png)或稍后前往[设置 → 安全与隐私](Design/PassLock-3/Pages/iPhone/appLockSettings.jpg)。设置和解锁共用[数字键盘](Apps/Shared/KakaLockScreen.swift)，支持屏幕按键、实体数字键和退格。六位密码在同一设备的各窗口和保险库间通用。默认离开应用 5 分钟后锁定，另可选立即、10 分钟、30 分钟、1 小时或永不。选择「永不」后，冷启动与手动锁定仍需验证。已启用 Face ID 或 Touch ID 后，可在忘记密码时验证并重设。未启用或原生物识别登记已失效时不能用此方式恢复。
- **切换应用**　Mac 窗口失焦后仍可查看内容，达到应用锁时限才要求解锁。需要立即遮挡时可在启用应用锁后按 ⌘L。iPhone 和 iPad 保留多任务切换时的隐私遮罩。
- **文件保护**　[文件层](Packages/PassLockKit/Sources/PassLockKit/KakaVaultStore.swift)保存单个 [AES-256-GCM 加密文档](Packages/PassLockKit/Sources/PassLockKit/KakaVaultArchive.swift)。文件名、格式版本、库标识和长度可见。打开旧 3.0 空库保留原 UUID，首次保存条目时升级格式。另一个窗口或工具改动原件后，保存会提示冲突。请重新打开核对，当前不自动合并两个版本。
- **升级注意**　iOS 文件共享会公开整个 Documents。旧版在 App Group 不可用时可能写入过此处。发行前须按[迁移文档](Docs/PassLock-3.0.0-数据迁移.md)验证历史目录，未经授权不移动旧资料。

四步引导、保险库命名、应用锁、外观设置、Mac 欢迎页说明与侧栏、专业版方案文案已覆盖工程内 55 种语言和地区版本。条目类型和说明、分组、主要字段、历史密码操作和备份风险提示已覆盖这 55 个版本。部分次要操作与错误提示只提供简体中文和英文，其他语言和翻译质量仍待核对。

## 工程配置

[品牌与联系方式](Apps/Shared/KakaBrand.swift)使用客服邮箱 support@kakainc.com。Mac 帮助菜单可打开邮件客户端。[应用名称](Apps/Shared/InfoPlist.xcstrings)在两端主应用和自动填充扩展保持一致，简体中文为「密码卫士」，其余语言为 PassLock。工程包含 50 项商店语言或地区版本和 5 项旧版或源语言变体。商店元数据另外维护。

自有 Swift 类型与源文件统一使用 `Kaka` 前缀，保留 SwiftPM 要求的 `Package.swift` 文件名。两端主应用链接 RevenueCat 5.91.0、Kingfisher 8.17.1 和 SwiftCSV 0.10.0。共享包使用 SmartCodable 7.0.1。扩展不链接这些库。启动时不初始化购买服务、不下载图片、不导入 CSV。

iOS 与 macOS 的 Debug、Release 均在各自的 [UserDefaults](Packages/PassLockKit/Sources/PassLockKit/KakaAppLockDefaults.swift) 中保存应用锁的加盐校验值。启动时读取本机偏好，恢复保险库目录和最近使用记录。已设置过 V3 钥匙串应用锁的用户需点「继续」迁移一次，可能出现系统授权提示。迁移后仍需验证身份。未读取 UIKit 的锁、凭据或 iCloud。Debug 和 Release 共用 `com.SecretVault.www`，自动填充扩展追加 `.PasswordAutoFillExtension`。向已有旧版的设备安装调试包可能替换原应用。隔离界面测试可在构建时临时覆盖 `PRODUCT_BASE_IDENTIFIER`。此前 `.development` 的测试数据仍在原沙盒中。正式签名、容器访问和真实账号升级测试仍待完成。

## 文件密钥与旧版兼容

[KakaVaultKey](Apps/Shared/KakaVaultKey.swift) 从主应用资源读取旧版密钥，缺失或长度不正确时拒绝使用，无后备密钥。[PassLockKit](Packages/PassLockKit/Package.swift) 使用 CryptoKit 处理新版文档及旧版密文。旧版读取入口为 `KakaLegacyReader.localReader()`。SmartCodable 仅解析旧记录的标识，原文另行保留。UIKit 数据迁移和旧 iCloud 导入尚未接入。两个扩展均不链接兼容包。

请勿将 `LocalOnly/`、构建产物、签名材料或真实资料提交到仓库。公开源码不含原密钥。使用不同密钥构建的应用不能读取原密钥创建的文档。具体格式、兼容范围和密钥风险见[本地文件规范](Docs/PassLock-3.0.0-技术规范.md#1-本地文件与离线访问)。

公开样本使用临时测试密钥。以下命令从工作区根目录运行。

```sh
swift test --package-path Packages/PassLockKit
```

具备私有合成数据时再执行这一条，缺少环境变量时相应的测试自动跳过。

```sh
PASSLOCK_FIXTURES="$PWD/LocalOnly/Legacy-2.7.0" swift test --package-path Packages/PassLockKit
```

[开发顺序与验收](Docs/PassLock-3.0.0-最终重构计划.md) · [旧数据映射](Docs/PassLock-3.0.0-数据迁移.md) · [技术规范](Docs/PassLock-3.0.0-技术规范.md)
