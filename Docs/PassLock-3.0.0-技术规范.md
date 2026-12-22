# PassLock 3.0.0 技术规范

本文件记录已确认的产品与技术约束，开发次序和完成条件见[最终重构计划](PassLock-3.0.0-最终重构计划.md)。适用于两个主应用、两个密码自动填充扩展、共享包和发布流程。下面标为“建议”的实现细节可在原型验证后调整。

## 产品与维护目标

3.0.0 继续做密码管理器，突出本地离线、开源、账号可附多张图片、自动填充和多语言体验。首版不扩展到证件管理、OCR、合同提醒或家庭档案。优先保障旧用户升级、日常填写和卸载后恢复。稳定后按每年 1–2 次常规更新规划，严重数据与安全问题及时处理。优先评估收费，以年收入约 3,000 元人民币为观察目标。实际结果以商店报表为准。

## 视觉与交互基线 · 3.0.0

**图标已定稿。** 双端使用 [03 钛黑金 P 形钥匙](../Design/PassLock-3/PKey/3-Graphite.png)。视觉参考 SpeedRace 和两张参考图，延续暗色渐变、顶部柔光、浅色文字、半透明分组、连续圆角、细描边和胶囊主按钮。分组边距约 16–20 pt，圆角约 22 pt。蓝、薄荷绿、橙和红分别辅助区分信息、完成、关注和危险，同时配文字或图标。

- **全局主题。** [KakaTheme.defaultTheme](../Apps/Shared/KakaDesignSystem.swift) 默认冰川青 `.aurora`，主色 `#66E5DF`，主按钮渐变 `#46CFDC` → `#8BE8C3`。主操作、选中态、刻度和光晕从主题取色。「设置 → 外观」保留黑莓紫、酒红、钛黑金、松石绿和琥珀橙，新增深海蓝、青柠绿、月光银，共九色。选择在本机保存，各窗口即时更新，图标固定。
- **系统导航优先。** [KakaWorkspace](../Apps/Shared/KakaWorkspace.swift) 使用系统导航栏、返回按钮和工具栏，页面路径由 [KakaNavigator](../Apps/Shared/KakaNavigator.swift) 管理。紧凑宽度用原生 `TabView` 依次展示保险库、验证器、透明度、设置，安全检查由保险库进入。下一级通过 `NavigationStack` 原生推入，保留系统返回手势。
- **宽屏与兼容。** 宽屏 iPad 和 macOS 优先用系统 `NavigationSplitView` 组织侧栏、列表与详情，随窗口宽度折叠，详情中的下一级优先在当前栏推入。iOS/iPadOS 15 和 macOS 12 通过系统兼容导航保留同等路径。仅 iOS/iPadOS 显示启动页。
- **保险库导航。** iPhone 和 iPad 在系统导航栏左侧展示 Logo，中间显示当前库名与切换箭头，右侧加号打开[系统菜单](../Apps/Shared/KakaVaultActions.swift)。新建分组直接进入登录项、笔记、图片组。密码生成器在同一菜单中单列，宽屏 iPad 也走这条路径。导入分组列出 Google 密码管理工具、Microsoft Edge、Apple 密码、1Password 和其他 CSV。来源页提供导出指引、目标库、文件风险提示和模拟字段核对。当前不读取个人文件或写入条目。
- **iPad 侧栏。** 宽屏「我的资料」依次展示保险库、身份验证器、搜索和管理保险库。「工具」提供安全检查、密码自动填充和备份，「其他」提供透明度、设置和页面预览。
- **Mac 侧栏。** 顶部静态展示图标和品牌名称，无点击行为。原生 `List(selection:)` 分为两组，「工具」依次为保险库、身份验证器、密码生成器、透明度，「其他」为下载 iOS、设置。「下载 iOS」沿用[旧版商店链接](https://apps.apple.com/app/id1669178334)。从保险库进入搜索和安全检查。保留 ⌘F 搜索、⌘O 打开、⌘L 锁定及 ⌘, 设置。仅免费用户在列表下方看到「升级到高级版」。Debug 下可用 `--page vault --preview-pro` 预览已有权益的布局，此参数不改变商店权益。
- **身份验证器。** [KakaAuthenticator](../Apps/Shared/KakaAuthenticator.swift) 默认显示空状态，点「查看示例」后展示虚构账户、六位示例数字和 30 秒倒计时，可随时隐藏。图册和 `--page authenticator` 默认显示示例。当前不录入账户、不收集密钥、不生成真实 TOTP，示例不可用于登录。
- **动效。** [新手引导分页](../Apps/Shared/KakaIntroductionPager.swift)使用 iOS 横向分页 TabView 和 macOS NSPageController，进度点放在「继续」或付费墙主按钮正上方，随翻页更新。Mac 支持点击进度点和方向键切换，旁白支持调节进度。开启说明和条款在当前页上方推入，返回时保留原页。切换引导、建库和主页时用短距离位移与淡入淡出。按钮按压、推荐名称、插图、自动填充示例、套餐选择和提示有短反馈。尊重「减弱动态效果」，避免为整个导航栈添加隐式动画。
- **Apple 规范。** 遵循 [HIG 标签栏](https://developer.apple.com/design/human-interface-guidelines/tab-bars)与[侧栏](https://developer.apple.com/design/human-interface-guidelines/sidebars)的平台习惯。使用系统字体与 SF Symbols，留出安全区和滚动余量。参照[辅助功能](https://developer.apple.com/design/human-interface-guidelines/accessibility)和[排版](https://developer.apple.com/design/human-interface-guidelines/typography)，触控目标优先达到 44 × 44 pt，适配动态字体、VoiceOver、减少动态效果和降低透明度。敏感值默认遮挡。
- **本轮范围。** [离线图册](../Design/PassLock-3/Pages/index.html)展示 iPhone、iPad 和 Mac 的原生页面。已接入空库文件、引导完成标记、偏好、最近使用列表和本机应用锁。登录项与附件、第三方密码导入、UIKit 迁移、自动填充和交易仍是演示。调试预览和页面图册使用独立样例。四步引导、保险库命名、应用锁、身份验证器、Mac 欢迎页说明与侧栏和专业版方案文案已覆盖工程内 55 种语言和地区版本。其他界面仍以简体中文与英语为主。

### 新手引导、专业版与透明度

- [新手引导](../Apps/Shared/KakaIntroduction.swift)依次展示本地保存与图片、试填示例登录项、手动备份与换机、专业版方案。首屏直接左右分页，移除品牌行和旧资料导入入口。「继续」下方的隐私政策、服务条款暂时沿用 UIKit 版简中、繁中及其他语言对应的[原地址](../Apps/Shared/KakaBrand.swift)。点链接后才由系统打开网页。第二页突出 App 与网站的密码自动填充，保留试填和开启指引。引导顶部不显示返回或跳过按钮。末页保留关闭和继续免费使用，两者均不绕过建库。已有库的用户从设置重看引导，退出时回到原页面。后续旧版识别优先于新用户引导。参考 [Apple 新手引导指南](https://developer.apple.com/design/human-interface-guidelines/onboarding)。
- [独立付费墙](../Apps/Shared/KakaPaywall.swift)可从「设置 → 查看专业版」进入，Mac 免费用户也可从侧栏底部进入。双端引导末页与独立页只展示年度订阅和个人终身买断，默认选中年度。选中买断时同步更新价格、按钮与说明，标明一次付费，无需续费，隐藏试用提示。两处均保留恢复购买、关闭、条款及隐私说明。参考 [Apple 应用内购买指南](https://developer.apple.com/design/human-interface-guidelines/apple-in-app-purchase)。
- [透明度](../Apps/Shared/KakaTransparencyPages.swift)使用原生 SwiftUI 展示开源进度、本地存储和备份边界、加密与密钥、第三方组件及帮助。无博客、远程文章和网页依赖。公开代码与许可证就绪后再添加对应仓库地址。依赖升级时同步核对版本、用途、版权和许可原文。
- **加密演示。** 在内存中用临时密钥和固定样例演示 [CryptoKit AES.GCM](https://developer.apple.com/documentation/cryptokit/aes/gcm) 的认证加密，篡改一个密文字节后校验失败。演示不读取旧密钥和真实资料。按 [NIST SP 800-38D](https://csrc.nist.gov/pubs/sp/800/38/d/final) 区分保密性、完整性和密钥管理，明确说明持有文件及有效密钥的人可以解密。演示结果不代表正式文件保护已完成。

## 1. 本地文件与离线访问

- 3.0.0 起所有新增、编辑、删除、设置与附件均在本机处理。应用不主动将新数据写入 CloudKit、iCloud Drive、iCloud KVS 或同步钥匙串，不创建线上账户，不后台上传。iOS 将应用创建和导入的库逐文件设置为完全文件保护且排除系统备份。Mac 由用户选址，目标文件夹可能启用系统云同步或备份。对应用私有索引和暂存目录设置并复核系统备份排除属性，说明设备备份与用户手动导出的边界。参考 [Apple 的备份排除说明](https://developer.apple.com/documentation/foundation/urlresourcevalues/isexcludedfrombackup)。
- 参考 ScreenshotStudio 的文档工作方式，以自定义 **.passlock** 文件作为可移植的持久化单元。一份密码对象可以包含多张图片。支持 iPhone、iPad 和 Mac 之间手动导入、导出、打开和分享加密文件，离线可完整使用。导出目的地由用户选择。用户将文件放入云盘属于明确的文件操作。
- 本机 Screenshot Studio 1.38.0 的 `Info.plist` 将其文档声明为 `public.data` 和 `com.apple.package`，支持原地编辑。PassLock 沿用系统文件交互习惯。考虑到部分网盘会把文档包拆为目录，优先验证可作为单一字节流传递的容器，验收时要确认离开 Finder 后图片仍随主记录完整传输。
- **一库一文件。** 每个保险库对应独立的 `<名称>.passlock` 原件。文件名在系统中可见，避免在库名里填写密码或账号。正式库需容纳条目、图片、备注、收藏与历史，库身份与可修改的名称分离。单项分享和多库归档另行定义。iOS 和 Mac 共用文件类型 `com.kakainc.passlock.vault`，由系统文件选择器读取用户指定的文件。
- **命名。** 新装不预建四个库。没有现成文件时，必须先输入名称并创建首库，或打开已有库。新建、追加和改名共用[命名表单](../Apps/Shared/KakaVaultNameForm.swift)，推荐个人、家庭、工作、旅行、学习和财务，点击建议可填入名称，仍可自由编辑。输入框右侧固定显示不可编辑的 `.passlock`，粘贴有效完整文件名后只保留可编辑的名称，不重复添加扩展名。无效或重名时原位提示，停用提交按钮。[金属保险柜](../Apps/Shared/Assets.xcassets/SteelVault.imageset/SteelVault.png)采用立体钢门、机械锁轮和冷色反光，名称有效时增强主题色光晕，尊重系统的减弱动态效果设置。对名称做 NFC 规范化，去除首尾空白和一个可选扩展名。拒绝空名、隐藏名、路径字符、控制字符和超长文件名。同名比较忽略大小写。文件层再次检查并拒绝覆盖。重名保留输入和原件。
- **平台入口。** iPhone 和 iPad 再次启动打开最近的有效库。在库名菜单中切换、管理、新建或打开文件。Mac 首次引导结束后显示[欢迎窗口](../Apps/Shared/KakaMacWelcome.swift)，无库时弹出命名表单。以后启动先显示新建、打开与最近使用。选中后进入系统分栏。点保险库顶部的库名可新建、管理、打开已有库或返回欢迎窗口。最近使用按打开顺序排列，改名同步更新置顶、当前选择和其他窗口。
- **iOS 文件访问。** 以应用 `Documents` 为主目录。开启 [UIFileSharingEnabled](https://developer.apple.com/documentation/bundleresources/information-property-list/uifilesharingenabled) 与 [LSSupportsOpeningDocumentsInPlace](https://developer.apple.com/documentation/bundleresources/information-property-list/lssupportsopeningdocumentsinplace)，在「文件」中提供访问。返回前台刷新目录。仅对旧 3.0 原型的合法空库执行[迁移](../Packages/PassLockKit/Sources/PassLockKit/KakaVaultMigration.swift)，保留重名原件并更新最近使用和置顶映射。
- **iOS 另存副本。** 通过[切换保险库](../Design/PassLock-3/Pages/iPhone/vaultCopy.jpg)导出当前库的只读快照。用户自行选择存放位置，副本不会自动同步。快照来自已经验证的普通文件。打开同名且内容完全一致的副本时复用本机库，内容有差异时拒绝覆盖。系统传入的 URL 等窗口处于前台且应用已解锁后再处理。
- **macOS 文件访问。** 使用 NSSavePanel 和用户选定文件读写权限。取消应保留输入，禁止未授权的默认写入或替换。按[Apple 沙盒文件访问说明](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox)保存[安全作用域书签](../Packages/PassLockKit/Sources/PassLockKit/KakaMacVaultFiles.swift)，恢复时检查有效性、更新陈旧书签并在访问后释放。显示实际路径，单个文件离线不阻塞其他库。保留旧沙盒库兼容路径。
- **访达与最近使用。** 用 [UTTypeIcons](https://developer.apple.com/documentation/bundleresources/information-property-list/utexportedtypedeclarations/uttypeicons) 指定品牌徽标及文件类型文字，访达与列表共用[系统文档图标](../Design/PassLock-3/Pages/Mac/vaultDocument.png)。按住 Control 点按或右键点按时，菜单作用于指针所在行。「从最近使用中移除」保留原件，重新打开后恢复显示。「移到废纸篓」先确认名称和完整路径，再校验书签、文件标识与库 UUID。操作失败时保留文件及书签，不尝试永久删除。
- **空库阶段。** [KakaVaultStore](../Packages/PassLockKit/Sources/PassLockKit/KakaVaultStore.swift) 仅识别 `PassLock.Empty/1` 及 UUID。iOS 打开本机文件原件，外部文件经授权和验证后复制到本机。Mac 原地打开，两个平台都不覆盖同名原件。空库不写入凭据、图片、密钥或示例内容。Mac 欢迎窗口中的 AES-256 加密与离线保存文案描述正式版目标。正式加密格式需另设版本与兼容读写，保留已有库标识。
- **密钥方向待定。** 沿用 AES-256-GCM，每次加密使用新的 nonce，正文与图片都加密。无需跨设备同步密钥，不依赖原机钥匙串，不要求另存随机恢复码。用户倾向复用旧固定密钥。该方案下取得文件和通用密钥即可绕过应用锁读取任何用户的备份，与公开构建保密要求存在冲突。备选方案为用用户设置的一条主密码和文件内随机盐派生密钥，本机可用系统认证快速解锁，换机仅需文件和主密码。忘记主密码且无可解锁设备时无法恢复。实现前确定取舍，先做干净设备恢复验证。
- **手动备份。** 显示最近成功导出的时间与后续变更，提供可关闭的定期提醒。一键导出含图片和历史的完整 .passlock 归档，用户可在系统文件选择器中选 iCloud Drive 或其他位置。提示卸载可能清空本机资料，备份只包含导出时的数据。取消或失败不更新成功时间，导出成功不代表云端上传完成。
- 导入必须校验文件头、版本、大小、条目及附件数量、认证标签和引用，先预览再提交。相同版本去重，同 ID 内容不同可保留双方。保存采用暂存、回读校验与原子替换。损坏文件不能覆盖可用文件。对未来私人网盘和 NAS 预留按文件传输的接口、稳定 ID、修订和冲突处理，3.0.0 不启用自动同步。

### 设备级应用锁

[锁定会话](../Apps/Shared/KakaLockSession.swift)由全部窗口共享。新建或首次导入保险库时，尚未设锁的用户可输入六位数字并二次确认，也可稍后设置。重开已登记的库不会重复提示。启用后冷启动、手动锁定和退到后台超时均需认证。离开应用后默认 5 分钟锁定，可选立即、5 分钟、10 分钟、30 分钟、1 小时或永不。「永不」仅停用后台计时。旧原型的 1 分钟或 15 分钟设置保留至用户重新选择。iOS 和 iPadOS 在启用隐私遮罩或应用锁时遮挡多任务预览。Mac 失焦时不显示品牌遮罩，继续按设定时限计时，到期后锁住所有窗口。通过 Finder 或「文件」传入的 URL 在验证成功后才交给文档处理代码。设置中更改密码、关闭保护、修改超时和切换生物识别时均须验证。

[数字键盘](../Apps/Shared/KakaLockScreen.swift)用于设置、确认、解锁和重设应用密码。参照 UIKit 版保留 0–9 十个数字键、退格和密码圆点。支持鼠标、触控、实体数字键与退格，输满位数后自动进入确认或验证。可用时保留生物识别解锁与忘记密码入口。图册仅演示按键，不改动应用锁。

[锁凭据](../Packages/PassLockKit/Sources/PassLockKit/KakaAppLock.swift)使用独立随机盐、PBKDF2-HMAC-SHA256 与本机钥匙串校验，不把密码或校验值写入文档。错误五次后等待 30 秒，后续失败逐次翻倍，最长 15 分钟。读取错误或保护标记异常进入重试页面。Mac 临时签名 Debug 使用登录钥匙串，正式构建使用数据保护钥匙串，调试数据不作为正式签名升级的依据。

支持的设备可选 Face ID 或 Touch ID。仅在用户成功绑定后提供快速解锁及「忘记密码」入口。使用[仅生物识别的系统策略](https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthenticationwithbiometrics)，校验原登记状态，禁止设备密码替代。变更登记后需原应用密码重新设置。忘记且没有可用生物识别时没有免验证重置通道。应用锁不参与文档加密，旧版屏幕密码与新锁独立。

## 2. 旧版升级与 iCloud 只读迁移

1. 启动先区分已迁移、原机升级、全新安装和身份待确认。检查旧容器、偏好、屏幕锁等本机证据。尊重旧锁和用户归属，独立恢复未上传的本地项目。不能因无网、未登录 iCloud 或拒绝云端导入而阻断本地使用。
2. 识别老用户后自动显示迁移引导，说明数据来源、保留范围及所需空间。用户明确确认后才读取旧 iCloud 私有库、附件与必要的旧 KVS 配置。新设备没有本机痕迹时提供“从旧版 iCloud 导入”入口。允许跳过、稍后重试和手动重新检查。
3. 旧数据只读采集、解密、去重和冲突核对。按选定的加密方案将结果写入本地 `.passlock`，逐条回读，核对历史、附件和数量，报告成功与待处理项，支持中断续传。已成功导入的对象不能重复创建。保留原件，不写回、清空或改动旧云数据。
4. 迁移权限仅供主应用兼容模块使用。迁移后停止自动云端任务，扩展不访问 iCloud。完整检查表见[数据迁移与验收](PassLock-3.0.0-数据迁移.md)。

## 3. 收费方向、旧权益与开源

### 权益建议

两种付费方式享有相同的专业版功能。当前仅预览界面，未启用额度限制、交易或扣费。

| 版本 | 功能 |
| --- | --- |
| 免费版 | 1 个保险库，密码数量不限，每条记录可附 1 张图。包含密码生成器、应用锁、自动填充、基础安全检查、迁移、备份、恢复和导出 |
| 专业版 | 可新建多个保险库，单条记录可附多张图片，自动记录密码修改历史 |

**保留已有资料**　旧版迁入或订阅到期后，即使超出免费额度，已有库和条目仍可读写、改密、备份和导出。保留全部附件，已记录的密码历史仍可查看。仅在新增保险库、追加超额图片或记录新的密码历史时判断权益。

**示例价格**　简体中文界面显示 ¥48/年、¥88 买断，其他地区按当地格式显示 US$6.99/年、US$12.99 买断。正式价格、额度和商品标识待确认。

正式接入时从商店加载本地化价格。按[Apple 首期优惠说明](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-introductory-offers-for-auto-renewable-subscriptions/)核实订阅组资格。符合条件的年度订阅可免费试用 3 天，期满按年自动续订，可随时取消。明确展示续订价格、周期和取消方式，资格不足或未知时不承诺试用。

旧终身购买、在续及历史订阅、特殊授予权益和旧云同步承诺分别核对。首选验证原生 StoreKit 2 能否承接，核对差异后决定兼容方式。购买及恢复购买由主应用处理，交易状态不得触发删云、锁库或数据降级。迁移、读取、复制、备份与恢复不受付费额度限制。应用无需业务账号，日常本机功能不依赖在线验单。商店购买、恢复购买和用户确认的旧云导入可以联网。

### 开源范围

计划在 GitHub 开源，授权范围、商标与商店分发说明在发布前确定。当前不发布仓库。

公开前检查源码、历史、资源、构建日志、测试与发布包。严禁提交旧固定密钥、签名材料、真实用户文件或可解开旧数据的样本组合。私有兼容材料保存在本机 `LocalOnly/`。仅本地 Debug 主应用显式启用旧密钥资源，调试包不可分发。扩展、Release、公开检出与 CI 均排除密钥，样本不打包。公共测试用单独生成的测试密钥。公开构建如何取得旧版兼容能力须在发布前验证，不能把内置密钥混淆当成保密。

## 4. 工程与平台

保留 `PassLock.xcworkspace`，两个独立 xcodeproj，统一版本 3.0.0。iOS/iPadOS 15.0 起使用 SwiftUI，原生 macOS 12.0 起使用 SwiftUI，必要时桥接 AppKit 的窗口、菜单、文件、拖放及系统扩展。共享包通过 SwiftPM 锁定 [SmartCodable 7.0.1](https://github.com/iAmMccc/SmartCodable/releases/tag/7.0.1)，旧记录预检采用 SmartDecodable。使用本地 Swift Package 共用模型、文件格式、加密、迁移和访问策略。最低系统有完整实现，较新 API 按可用性增强。

自有类型及 Swift 源文件均使用 `Kaka` 前缀。SwiftPM 的 `Package.swift` 和外部依赖沿用原名。仅 iOS/iPadOS 展示启动页，原生 macOS 直接进入主窗口。

两端主应用通过 SwiftPM 链接 RevenueCat、Kingfisher 和 SwiftCSV。自动填充扩展不引入这些库。购买、图片和 CSV 业务按后续功能阶段接入，避免在启动时发起无关网络请求。不得向第三方发送密码、网站清单或附件，私有图片不能落入明文磁盘缓存。

## 5. 全量本地化

简体中文（`zh-Hans`）品牌名为「密码卫士」。其他语言和地区包括繁体、香港变体均为 PassLock。主应用与扩展共用 `InfoPlist.xcstrings`，启动页也读取同一显示名。客服邮箱统一为 support@kakainc.com。

以 [App Store Connect 官方支持列表](https://developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations/) 为准，当前共 50 个语言或地区版本，新增时跟进。建工程时两个主应用及扩展全量启用，商店元数据单独维护。保留旧版额外的地区变体。项目语言代码与 ASC 元数据代码允许显式映射。

工程本地化验收清单如下，采用 BCP 47 语言与地区标记。英语源语言可映射到美式英语，其他地区有独立翻译要求时显式区分。提交时按 ASC 实际接受的代码映射。

```text
ar     bn     ca     zh-Hans  zh-Hant  hr     cs     da     nl     en-AU
en-CA  en-GB  en-US  fi       fr       fr-CA  de     el     gu     he
hi     hu     id     it       ja       kn     ko     ms     ml     mr
nb     or     pl     pt-BR    pt-PT    pa     ro     ru     sk     sl
es-MX  es-ES  sv     ta       te       th     tr     uk     ur     vi
```

每项功能在开发时同步完成 String Catalog、InfoPlist 文案、文件打开与迁移错误、权限说明、辅助功能、自动填充和菜单本地化。给翻译标注界面、按钮动作、变量含义和安全后果。区别屏幕密码、登录密码、恢复凭证与保险库，避免逐词翻译。验收覆盖占位符、复数、日期数字、长文本、阿拉伯语等从右到左布局、VoiceOver 和缺译检查。密码和用户内容不得翻译或格式化。

## 6. 密码自动填充

两个工程各含一个 AuthenticationServices Credential Provider 扩展。支持启用指引、服务匹配、系统建议、手动搜索、身份验证、选择与取消。主应用在本机发布最小加密凭据快照并维护系统身份索引。扩展只读，不拥有全库根密钥。仅在授权后交付当前密码，不提供历史、图片或笔记。主程序和扩展统一锁定策略，无法无交互验证时要求交互。

新增、改密、删除、导入、切换空间和锁定都要验证失效机制。离线、主应用被关闭、首次启动尚未迁移、相似域名、多库同站点及两端最低系统必须实测。出现陈旧索引时拒绝交付失效凭据。

## 7. 发布验收底线

覆盖安装不丢旧数据，拒绝导入时无旧云读取，确认后仅执行只读迁移，迁移结束无自动 iCloud 写入。iPhone 导出的带图文件能在干净 Mac 恢复，反向也成立。离线可用已授权的本机功能，购买状态未知也可取回全部数据，双端验证旧权益与恢复购买，自动填充不能越过锁，所有语言随功能交付，公开仓库及发布包通过敏感材料检查。
