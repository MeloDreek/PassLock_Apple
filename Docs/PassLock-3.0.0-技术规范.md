# PassLock 3.0.0 技术规范

本文件记录已确认的产品与技术约束，开发次序和完成条件见[最终重构计划](PassLock-3.0.0-最终重构计划.md)。适用于两个主应用、两个密码自动填充扩展、共享包和发布流程。下面标为“建议”的实现细节可在原型验证后调整。

## 产品与维护目标

3.0.0 继续做密码管理器，突出本地离线、开源、账号可附多张图片、自动填充和多语言体验。身份证件和护照作为保险库中的结构化条目保存，首版不提供 OCR、合同提醒或家庭档案。优先保障旧用户升级、日常填写和卸载后恢复。稳定后按每年 1–2 次常规更新规划，严重数据与安全问题及时处理。优先评估收费，以年收入约 3,000 元人民币为观察目标。实际结果以商店报表为准。

## 视觉与交互基线 · 3.0.0

双端保留原钛黑金 P 形钥匙 Logo。应用图标、启动页和界面内的品牌标识均保留原色，不随明暗模式变化。界面以黑白灰为主，通过字重、间距、分组底色与细分隔线区分信息层级。主按钮保留黑白反色，侧栏图标用少量颜色区分功能。Mac 欢迎页固定使用石墨深色背景、青绿色光晕和渐隐网格，最近使用列表在窗口失焦时也要能读清文件名、路径和选中状态。新建、改名和切换页使用原版[金属保险库插画](../Apps/Shared/Assets.xcassets/SteelVault.imageset/SteelVault.png)。保留错误与危险操作的警示色，并配合文字或图标说明。附件缩略图和预览保留照片原色。

- **外观偏好。** 「设置 → 外观」仅提供跟随系统、浅色模式和深色模式。默认跟随系统，系统切换时即时响应。手动选择的模式保持到用户再次更改。[KakaAppearance](../Apps/Shared/KakaDesignSystem.swift) 通过 `@AppStorage` 在本机保存 `PassLock.v3.appearance`，对应值为 `system`、`light` 和 `dark`。该偏好由各窗口共享，不写入保险库。忽略旧配色偏好，未设置或值无效时回到跟随系统。
- **黑白强调色。** 由当前明暗模式决定强调色，取消单独选色。浅色模式下 [AccentColor](../Apps/Shared/Assets.xcassets/AccentColor.colorset/Contents.json) 为黑色，深色模式下为白色。主按钮和实心选中区域的文字、图标采用反向的 [OnAccent](../Apps/Shared/Assets.xcassets/OnAccent.colorset/Contents.json)。引导前三页、工作区内容和新建保险库表单遵循所选偏好。检查[明暗对照](../Design/PassLock-3/Pages/Appearance.png)时也要核对禁用、选中、错误和键盘焦点状态。
- **固定深色页面。** [应用锁](../Apps/Shared/KakaLockScreen.swift)的设置、确认、解锁、重设、生物识别引导和迁移提示，[Mac 欢迎页](../Apps/Shared/KakaMacWelcome.swift)、引导末页与独立付费墙始终使用深色外观，包含系统状态栏或窗口标题栏。应用锁使用深青黑渐变，以 Logo 为中心绘制保险箱刻度。圆点、锁标和生物识别入口沿用冰川青。固定外观仅作用于当前窗口，离开页面后恢复用户所选模式，不修改本机偏好。
- **系统导航优先。** [KakaWorkspace](../Apps/Shared/KakaWorkspace.swift) 使用系统导航栏、返回按钮和工具栏，页面路径由 [KakaNavigator](../Apps/Shared/KakaNavigator.swift) 管理。紧凑宽度用原生 `TabView` 依次展示保险库、验证器、透明度、设置，安全检查由保险库进入。iOS 16 及以上通过 `NavigationStack` 原生推入，保留系统返回手势。
- **宽屏与兼容。** 宽屏 iPad 和 macOS 优先用系统 `NavigationSplitView` 组织侧栏、列表与详情，随窗口宽度折叠，详情中的下一级优先在当前栏推入。iOS/iPadOS 15 和 macOS 12 通过系统兼容导航保留同等路径。Mac 各分区的右侧子页面共用 [AppKit 详情导航](../Apps/Shared/KakaLegacyNavigation.swift)。向前推入和返回使用系统方向动画，侧栏与中间列表保持原位。系统工具栏统一显示当前标题与返回按钮，支持 ⌘[ 返回。开启「减少动态效果」后关闭滑动。仅 iOS/iPadOS 显示启动页。
- **保险库导航。** 双端工具栏中间显示含 `.passlock` 后缀的文件名，长名称从中间截断。点文件名推入[切换保险库](../Design/PassLock-3/Pages/iPhone/vaults.jpg)，顶部居中展示保险库插画，文件列表区分当前库和置顶库。新建与打开并列，管理入口在列表标题行。iPhone 和 iPad 导航栏左侧展示 Logo，右侧加号打开[系统菜单](../Apps/Shared/KakaVaultActions.swift)。新建分组提供登录项、独立密码、银行卡和私密笔记的快捷入口，点「所有类型…」展开完整分类。密码生成器在同一菜单中单列，宽屏 iPad 也走这条路径。导入分组列出 Google 密码管理工具、Microsoft Edge、Apple 密码、1Password 和其他 CSV。来源页提供导出指引、目标库、文件风险提示和手动录入入口，尚未接入 CSV 批量读取。
- **iPad 侧栏。** 宽屏「我的资料」依次展示保险库、身份验证器、搜索和管理保险库。「工具」提供安全检查、密码自动填充和备份，「其他」提供透明度和设置。
- **Mac 侧栏。** 侧栏固定使用深色。选中行用深青色背景和白字，窗口获得键盘焦点或失焦时都要清晰可读。保留列表原生键盘导航和旁白选中状态。中间列表、右侧详情和对应的工具栏遵循外观偏好。从欢迎页首次打开、返回再打开及关闭付费墙时，右侧应保持一致。顶部静态展示图标和品牌名称，无点击行为。原生 `List(selection:)` 分为两组，「工具」依次为保险库、身份验证器、密码生成器、透明度，「其他」为下载 iOS、设置。「下载 iOS」沿用[旧版商店链接](https://apps.apple.com/app/id1669178334)。从保险库进入搜索和安全检查。保留 ⌘F 搜索、⌘O 打开、⌘L 锁定及 ⌘, 设置。仅免费用户在列表下方看到「升级到高级版」。
- **身份验证器。** [KakaAuthenticator](../Apps/Shared/KakaAuthenticator.swift)显示暂未开放的说明，不接收账户密钥，不生成 TOTP。
- **动效。** [新手引导分页](../Apps/Shared/KakaIntroductionPager.swift)使用 iOS 横向分页 TabView 和 macOS NSPageController，进度点放在「继续」或付费墙主按钮正上方，随翻页更新。Mac 支持点击进度点和方向键切换，旁白支持调节进度。开启说明和条款在当前页上方推入，返回时保留原页。切换引导、建库和主页时用短距离位移与淡入淡出。按钮按压、推荐名称、插图、自动填充示例、套餐选择和提示有短反馈。尊重「减弱动态效果」，避免为整个导航栈添加隐式动画。
- **Apple 规范。** 遵循 [HIG 标签栏](https://developer.apple.com/design/human-interface-guidelines/tab-bars)与[侧栏](https://developer.apple.com/design/human-interface-guidelines/sidebars)的平台习惯。使用系统字体与 SF Symbols，留出安全区和滚动余量。参照[辅助功能](https://developer.apple.com/design/human-interface-guidelines/accessibility)和[排版](https://developer.apple.com/design/human-interface-guidelines/typography)，触控目标优先达到 44 × 44 pt，适配动态字体、VoiceOver、减少动态效果和降低透明度。敏感值默认遮挡。
- **当前范围。** [离线图册](../Design/PassLock-3/Pages/index.html)保留早期原型，作为历史设计存档。应用已移除页面浏览器及其演示库，正常入口直接读写用户选择的文件。第三方密码导入、UIKit 迁移、系统自动填充和真实交易仍待接入。工程配置 55 种语言和地区版本，新增条目页、错误与辅助功能仍需逐项核对。

### 新手引导、专业版与透明度

- [新手引导](../Apps/Shared/KakaIntroduction.swift)依次展示本地保存与图片、试填示例登录项、手动备份与换机、专业版方案。首屏直接左右分页，移除品牌行和旧资料导入入口。「继续」下方的隐私政策、服务条款暂时沿用 UIKit 版简中、繁中及其他语言对应的[原地址](../Apps/Shared/KakaBrand.swift)。点链接后才由系统打开网页。第二页突出 App 与网站的密码自动填充，保留试填和开启指引。引导顶部不显示返回或跳过按钮。末页保留关闭和继续免费使用，两者均不绕过建库。已有库的用户从设置重看引导，退出时回到原页面。后续旧版识别优先于新用户引导。参考 [Apple 新手引导指南](https://developer.apple.com/design/human-interface-guidelines/onboarding)。
- [独立付费墙](../Apps/Shared/KakaPaywall.swift)可从「设置 → 查看专业版」进入，Mac 免费用户也可从侧栏底部进入。双端引导末页与独立页共用石墨深色背景和原版 Logo，金色用于权益图标、已选方案和购买按钮。每项权益对应 SwiftUI 原生 `List` 的一行，新增权益时在 `KakaProBenefit.items` 中配置固定标识、图标和本地化文案。长文案可换行，放大字体后方案改为上下排列。只展示年度订阅和个人终身买断，默认选中年度。选中买断时同步更新价格、按钮与说明，标明一次付费，无需续费，隐藏试用提示。两处均保留恢复购买、关闭、条款及隐私说明。参考 [Apple 应用内购买指南](https://developer.apple.com/design/human-interface-guidelines/apple-in-app-purchase)。
- [透明度](../Apps/Shared/KakaTransparencyPages.swift)使用原生 SwiftUI 展示开源进度、本地存储和备份边界、加密与密钥、第三方组件及帮助。无博客、远程文章和网页依赖。公开代码与许可证就绪后再添加对应仓库地址。依赖升级时同步核对版本、用途、版权和许可原文。
- **保护范围。** 透明度页应说明 [CryptoKit AES.GCM](https://developer.apple.com/documentation/cryptokit/aes/gcm) 保护的内容、公开文件头、通用密钥随主应用分发的风险，以及应用锁只限制本机界面访问的边界。

## 1. 本地文件与离线访问

- 3.0.0 起所有新增、编辑、删除、设置与附件均在本机处理。应用不主动将新数据写入 CloudKit、iCloud Drive、iCloud KVS 或同步钥匙串，不创建线上账户，不后台上传。iOS 将应用创建和导入的库逐文件设置为完全文件保护且排除系统备份。Mac 由用户选址，目标文件夹可能启用系统云同步或备份。对应用私有索引和暂存目录设置并复核系统备份排除属性，说明设备备份与用户手动导出的边界。参考 [Apple 的备份排除说明](https://developer.apple.com/documentation/foundation/urlresourcevalues/isexcludedfrombackup)。
- 文件可通过「文件」或 Finder 在 iPhone、iPad 和 Mac 间手动传递。用户选择云盘作为文件位置时，由对应的文件服务决定是否上传。
- **一库一文件。** 每个保险库对应独立的 `<名称>.passlock` 原件。文件名在系统中可见，避免在库名里填写密码或账号。单文件包含条目、图片、备注、收藏与历史，库身份与可修改的名称分离。单项分享和多库归档另行定义。iOS 和 Mac 共用文件类型 `com.kakainc.passlock.vault`，由系统文件选择器读取用户指定的文件。
- **命名。** 新装不预建四个库。没有现成文件时，必须先输入名称并创建首库，或打开已有库。新建、追加和改名共用[命名表单](../Apps/Shared/KakaVaultNameForm.swift)，推荐个人、家庭、工作、旅行、学习和财务，点击建议可填入名称，仍可自由编辑。输入框右侧固定显示不可编辑的 `.passlock`，粘贴有效完整文件名后只保留可编辑的名称，不重复添加扩展名。无效或重名时原位提示，停用提交按钮。保险柜插画用门框、铰链和锁轮刻度表现机械结构，随外观调整明暗。推荐名称用勾选标识选中状态，动效遵循系统设置。对名称做 NFC 规范化，去除首尾空白和一个可选扩展名。拒绝空名、隐藏名、路径字符、控制字符和超长文件名。同名比较忽略大小写。文件层再次检查并拒绝覆盖。重名保留输入和原件。
- **平台入口。** iPhone 和 iPad 再次启动打开最近的有效库。在库名菜单中切换、管理、新建或打开文件。Mac 首次引导结束后显示[欢迎窗口](../Apps/Shared/KakaMacWelcome.swift)，无库时弹出命名表单。以后启动先显示新建、打开与最近使用。选中后进入系统分栏。点工具栏的文件名进入保险库列表，可新建、管理、打开已有库或返回欢迎窗口。单独的 `plus` 图标提供新建项目和导入入口。最近使用按打开顺序排列，改名同步更新置顶、当前选择和其他窗口。
- **iOS 文件访问。** 以应用 `Documents` 为主目录。开启 [UIFileSharingEnabled](https://developer.apple.com/documentation/bundleresources/information-property-list/uifilesharingenabled) 与 [LSSupportsOpeningDocumentsInPlace](https://developer.apple.com/documentation/bundleresources/information-property-list/lssupportsopeningdocumentsinplace)，在「文件」中提供访问。返回前台刷新目录。仅对旧 3.0 原型的合法空库执行[迁移](../Packages/PassLockKit/Sources/PassLockKit/KakaVaultMigration.swift)，保留重名原件并更新最近使用和置顶映射。
- **iOS 另存副本。** 通过[切换保险库](../Apps/Shared/KakaVaultPages.swift)或「设置 → 备份与恢复」导出当前库的一份独立副本。用户自行选择存放位置，副本不会自动同步。快照来自已通过文件结构检查的普通文件。打开同名且内容完全一致的副本时复用本机库，内容有差异时拒绝覆盖。系统传入的 URL 等窗口处于前台且应用已解锁后再处理。
- **macOS 文件访问。** 使用 NSSavePanel 和用户选定文件读写权限。取消应保留输入，禁止未授权的默认写入或替换。按[Apple 沙盒文件访问说明](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox)保存[安全作用域书签](../Packages/PassLockKit/Sources/PassLockKit/KakaMacVaultFiles.swift)，恢复时检查有效性、更新陈旧书签并在访问后释放。显示实际路径，单个文件离线不阻塞其他库。保留旧沙盒库兼容路径。
- **访达与最近使用。** 用 [UTTypeIcons](https://developer.apple.com/documentation/bundleresources/information-property-list/utexportedtypedeclarations/uttypeicons) 指定品牌徽标及文件类型文字，访达与列表共用[系统文档图标](../Design/PassLock-3/Pages/Mac/vaultDocument.png)。按住 Control 点按或右键点按时，菜单作用于指针所在行。「从最近使用中移除」保留原件，重新打开后恢复显示。「移到废纸篓」先确认名称和完整路径，再校验书签、文件标识与文件内容摘要。操作失败时保留文件及书签，不尝试永久删除。

### 条目模型与界面

参考 [1Password 的条目分类](https://support.1password.com/item-categories/)和[历史记录](https://support.1password.com/item-history/)，结合本机多图附件保留图片组。[KakaVaultDocument](../Packages/PassLockKit/Sources/PassLockKit/KakaVaultDocument.swift)定义数据结构，[KakaItemPresentation](../Apps/Shared/KakaItemPresentation.swift)负责本地化标签、图标和列表摘要。库、条目、附件和密码历史各自使用 UUID。类型和字段按稳定的英文标识保存，更换系统语言不改变用户数据。

| 类型 | 特有字段 | 密码历史 |
| --- | --- | --- |
| 登录项 | 用户名、密码、网址 | 支持 |
| 独立密码 | 密码、网址 | 支持 |
| 私密笔记 | 正文 | — |
| 银行卡 | 持卡人、卡号、有效期、安全码、银行名称 | — |
| Wi-Fi | 网络名称、密码、安全模式 | 支持 |
| 图片组 | 按顺序保存的图片 | — |
| 身份证件 | 姓名、证件号码、出生日期、有效期、电话、邮箱和地址 | — |
| 护照 | 姓名、护照号码、签发国家或地区、出生日期、有效期 | — |
| 银行账户 | 银行名称、户名、账号、开户行、网址 | — |
| 会员卡 | 机构、持有人、会员编号、有效期、网址 | — |
| 邮箱账号 | 邮箱地址、密码、网址、主机地址、端口 | 支持 |
| 软件许可 | 产品名称、激活码、注册邮箱、网址 | — |
| 服务器 | 主机地址、端口、用户名、密码 | 支持 |
| API 凭据 | 机构、主机地址、用户名、访问令牌、有效期 | — |

- **录入与附件。** [编辑器](../Apps/Shared/KakaDetailPages.swift)根据类型生成字段。所有条目共用标题、备注或正文、收藏状态、图片、创建与修改时间。标题必填，独立密码要求密码非空，图片组至少一张图。iOS 支持照片和文件选择器，Mac 使用文件选择器。支持多选、查看、调整顺序与移除。每项最多 12 张，每张最多 8 MiB。整库含序列化和加密开销最多 64 MiB。
- **历史密码。** 比较保存前后密码的 UTF-8 字节。原值非空且发生变更时，将原值、独立标识和替换时间插入历史首位。首次录入、重复保存相同密码、仅修改收藏或附件均不产生历史。字段允许清空时也保留原密码。确认恢复仅更新本机记录，当前不同的非空密码也进入历史。删除条目会连同该条目的历史和图片一起移除，已有备份保持原状。
- **列表与搜索。** [保险库](../Apps/Shared/KakaVaultPages.swift)按类型与收藏筛选，按修改时间、创建时间或名称排序。在当前库搜索标题、类型、列表摘要或网站域名。摘要仅按类型读取用户名、邮箱、银行名称、网络名称、机构或产品名称。密码、历史、备注、号码、令牌、附件及网址参数均不参与搜索。登录图标由本地标题生成，不向外部图标服务发送域名。
- **安全工具。** [生成器与检查](../Apps/Shared/KakaSecurityPages.swift)提供随机、易记和数字 PIN 三种模式。仅检查当前库的非空现用密码，弱密码和复用密码按项目去重计数。剪贴板清理默认 30 秒，也可选 1 分钟、5 分钟或永不。iOS 请求仅本机复制并设置过期时间，Mac 在应用运行期间定时检查剪贴板版本，以免误清后来复制的内容。

### 文件结构与保存

[KakaVaultArchive](../Packages/PassLockKit/Sources/PassLockKit/KakaVaultArchive.swift)定义当前单文件格式。文件名和文件头在系统中可见，库名不应用于保存秘密。

| 顺序 | 内容 | 规则 |
| --- | --- | --- |
| 1 | 格式标记 | `PassLock.Vault/1\n`，以一个换行字节结尾 |
| 2 | 库 UUID | 固定 16 字节，改名后不变 |
| 3 | 剩余长度 | 4 字节无符号大端整数，含 nonce、密文和认证标签 |
| 4 | AES-256-GCM 数据 | 每次封装由 CryptoKit 生成新的 12 字节 nonce，随后为密文和 16 字节认证标签 |

前三项共同作为 GCM 的附加认证数据。正文采用二进制属性列表，包含内部版本、库 UUID、完整条目、历史和附件字节。读取时先检查大小、标记与长度，通过认证后解码，再核对库 UUID、内部版本、条目和附件约束。旧原型的 `PassLock.Empty/1` 空库仅在打开时转换为内存中的空文档，保留原 UUID，首次成功保存条目时才升级文件。UIKit 旧数据另走迁移流程。

**密钥与安全边界。** iOS 与 macOS 的 Debug、Release 主应用都从[本机密钥资源](../Apps/Shared/KakaVaultKey.swift)读取原 2.7.0 项目的同一份 32 字节 AES 密钥。无额外主密码，不从应用锁派生，不在设备间同步或临时补造密钥。资源缺失或长度不符时拒绝创建或打开。密钥不写入文档或偏好，也不加入自动填充扩展。

**同时取得文件和主应用中通用密钥的人可以解密全部内容，包括历史密码和图片。** 应用锁不能保护被复制到其他设备的备份。GCM 可帮助发现损坏和未经授权的改动，但持有相同密钥的人也可重新生成有效文件。密钥从 Git 排除并不能消除随应用分发的风险。发布前需单独复核这一限制，参见 [MITRE CWE-321](https://cwe.mitre.org/data/definitions/321.html)。

[KakaVaultStore](../Packages/PassLockKit/Sources/PassLockKit/KakaVaultStore.swift)仅接受符合大小限制的普通文件。新建时禁止覆盖同名文件。修改时先生成新的加密快照，通过系统文件协调器核对库标识和磁盘字节是否仍与打开时一致，再原子替换。每次保存条目都会更新条目修订标识，避免相同时刻的旧草稿覆盖新值。发现其他窗口或外部工具已修改则报冲突，需重新打开核对。另存副本前也核对磁盘内容，避免导出被换成同名的其他库。Mac 替换成功后更新书签。

**备份与后续工作。** iOS 可另存整库，Mac 可从「备份与恢复」定位 Finder 原件并复制。备份只含保存当时的数据，卸载或换机前须将每份文件保存在应用目录之外并确认可打开。最近备份时间、变更提醒、逐项导入预览、冲突合并和单项导出尚未实现。未来私人网盘和 NAS 同步需另行设计版本与冲突处理。

### 设备级应用锁

[锁定会话](../Apps/Shared/KakaLockSession.swift)由全部窗口共享。新建或首次导入保险库时，尚未设锁的用户可输入六位数字并二次确认，也可稍后设置。重开已登记的库不会重复提示。启用后冷启动、手动锁定和退到后台超时均需认证。离开应用后默认 5 分钟锁定，可选立即、5 分钟、10 分钟、30 分钟、1 小时或永不。「永不」仅停用后台计时。旧原型的 1 分钟或 15 分钟设置保留至用户重新选择。iOS 和 iPadOS 在启用隐私遮罩或应用锁时遮挡多任务预览。Mac 失焦时不显示品牌遮罩，继续按设定时限计时，到期后锁住所有窗口。通过 Finder 或「文件」传入的 URL 在验证成功后才交给文档处理代码。设置中更改密码、关闭保护、修改超时和切换生物识别时均须验证。

[数字键盘](../Apps/Shared/KakaLockScreen.swift)用于设置、确认、解锁和重设应用密码。参照 UIKit 版保留 0–9 十个数字键、退格和密码圆点。支持鼠标、触控、实体数字键与退格，输满位数后自动进入确认或验证。可用时保留生物识别解锁与忘记密码入口。

[应用锁](../Packages/PassLockKit/Sources/PassLockKit/KakaAppLock.swift)使用独立随机盐和 PBKDF2-HMAC-SHA256 派生校验密钥。iOS 与 macOS 的 Debug 和 Release 均通过[本机存储](../Packages/PassLockKit/Sources/PassLockKit/KakaAppLockDefaults.swift)将盐、校验值、密码位数、可选的生物识别登记状态和错误计数等写入 `UserDefaults.standard` 的 `PassLock.v3.appLock.record`。不保存明文密码，不主动跨设备同步，也不写入 `.passlock`。错误五次后等待 30 秒，后续失败逐次翻倍，最长 15 分钟。

启动、验证和更改设置均不查询钥匙串。Application Support 下的 `PassLock.AppLock.Enabled` 仅作启用标记。遇到上一版 V3 留下的空标记且本机偏好尚无记录时，保持锁定。用户点「继续」后才读取当前构建原先使用的钥匙串条目，系统可能要求授权。迁移成功后保留原条目并要求正常解锁。拒绝授权、记录损坏或新版标记仍在但记录缺失时，保留锁定并允许重试。

[UserDefaults](https://developer.apple.com/documentation/foundation/userdefaults) 的偏好文件未加密，可能随系统备份恢复。取得偏好文件的人可离线尝试短密码，应用内的等待时间无法限制这种尝试。应用锁只限制界面访问，保险库密钥、登录项和附件不得写入偏好。

支持的设备可选 Face ID 或 Touch ID。仅在用户成功绑定后提供快速解锁及「忘记密码」入口。使用[仅生物识别的系统策略](https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthenticationwithbiometrics)，校验原登记状态，禁止设备密码替代。变更登记后需原应用密码重新设置。忘记且没有可用生物识别时没有免验证重置通道。应用锁不参与文档加密，旧版屏幕密码与新锁独立。

## 2. 旧版升级与 iCloud 只读迁移

旧版读取器已可用于兼容测试。以下为待接入流程，当前主应用不会自动采集 UIKit 或 iCloud 数据。

1. 启动先区分已迁移、原机升级、全新安装和身份待确认。检查旧容器、偏好、屏幕锁等本机证据。尊重旧锁和用户归属，独立恢复未上传的本地项目。不能因无网、未登录 iCloud 或拒绝云端导入而阻断本地使用。
2. 识别老用户后自动显示迁移引导，说明数据来源、保留范围及所需空间。用户明确确认后才读取旧 iCloud 私有库、附件与必要的旧 KVS 配置。新设备没有本机痕迹时提供“从旧版 iCloud 导入”入口。允许跳过、稍后重试和手动重新检查。
3. 旧数据只读采集、解密、去重和冲突核对。按选定的加密方案将结果写入本地 `.passlock`，逐条回读，核对历史、附件和数量，报告成功与待处理项，支持中断续传。已成功导入的对象不能重复创建。保留原件，不写回、清空或改动旧云数据。
4. 迁移权限仅供主应用兼容模块使用。迁移后停止自动云端任务，扩展不访问 iCloud。完整检查表见[数据迁移与验收](PassLock-3.0.0-数据迁移.md)。

## 3. 收费方向、旧权益与开源

### 权益建议

两种付费方式享有相同的专业版功能。当前仅预览界面，未启用额度限制、交易或扣费。当前所有类型均可添加多张图片，五种带密码字段的条目均会记录历史，仍受文档容量限制。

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

公开前检查源码、提交历史、资源、构建日志和归档。严禁把真实密钥、私有样本、签名材料和用户文件提交到 Git。两个主应用的构建输入为本机 `LocalOnly/Legacy-2.7.0/Key/legacy-aes256.key`，Debug 与 Release 均会打包该资源。扩展不打包此资源。公共测试使用独立测试密钥。公开仓库不包含原密钥，无法单独重建与原库互通的应用。不得将含通用密钥的构建缓存或应用包作为普通测试附件公开。

## 4. 工程与平台

保留 `PassLock.xcworkspace`，两个独立 xcodeproj，统一版本 3.0.0。iOS/iPadOS 15.0 起使用 SwiftUI，原生 macOS 12.0 起使用 SwiftUI，必要时桥接 AppKit 的窗口、菜单、文件、拖放及系统扩展。共享包通过 SwiftPM 锁定 [SmartCodable 7.0.1](https://github.com/iAmMccc/SmartCodable/releases/tag/7.0.1)，旧记录预检采用 SmartDecodable。使用本地 Swift Package 共用模型、文件格式、加密、迁移和访问策略。最低系统有完整实现，较新 API 按可用性增强。

自有类型及 Swift 源文件均使用 `Kaka` 前缀。SwiftPM 的 `Package.swift` 和外部依赖沿用原名。仅 iOS/iPadOS 展示启动页，原生 macOS 直接进入主窗口。

两端主应用通过 SwiftPM 链接 RevenueCat、Kingfisher 和 SwiftCSV。自动填充扩展不引入这些库。图片通过原生选择器与 ImageIO 处理。购买与 CSV 批量导入后续接入，避免在启动时发起无关网络请求。不得向第三方发送密码、网站清单或附件，私有图片不能落入明文磁盘缓存。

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

两个工程各含一个 AuthenticationServices Credential Provider 扩展。当前扩展尚未交付凭据。后续需支持启用指引、服务匹配、系统建议、手动搜索、身份验证、选择与取消。主应用在本机发布最小加密凭据快照并维护系统身份索引。扩展只读，不拥有全库根密钥。仅在授权后交付当前密码，不提供历史、图片或笔记。主程序和扩展统一锁定策略，无法无交互验证时要求交互。

新增、改密、删除、导入、切换空间和锁定都要验证失效机制。离线、主应用被关闭、首次启动尚未迁移、相似域名、多库同站点及两端最低系统必须实测。出现陈旧索引时拒绝交付失效凭据。

## 7. 发布验收底线

覆盖安装不丢旧数据，拒绝导入时无旧云读取，确认后仅执行只读迁移，迁移结束无自动 iCloud 写入。iPhone 导出的带图文件能在干净 Mac 恢复，反向也成立。离线可用已授权的本机功能，购买状态未知也可取回全部数据，双端验证旧权益与恢复购买，自动填充不能越过锁，所有语言随功能交付，公开仓库及发布包通过敏感材料检查。
