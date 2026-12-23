# PassLock 3.0.0 旧数据迁移与验收

以[技术规范](PassLock-3.0.0-技术规范.md)为准，另见[重构与功能方案](PassLock-3.0.0-重构方案.md)。

**迁移只写本机。** 自动识别本机升级并展示引导。用户可独立导入本机数据，明确确认后才读取旧 iCloud。结果写入加密的 `.passlock`，保留所有旧原件。3.0.0 不自动同步。迁移不要求付费或商店登录，旧云导入需要对应 iCloud 账号。开发次序见[最终重构计划](PassLock-3.0.0-最终重构计划.md)。

本报告针对旧仓 `9bd46e1`，工程标记 2.7.0（24）。旧版已修复包引用与 Xcode 27 的目标版本设置。源码位置以原快照为准。**已验证的是当前源码中的加密格式、模拟器启动和合成数据。实际发行包、用户设备与生产 CloudKit 均未验证。** 本轮没有读取用户密码库或执行真实迁移。

## 1. 已验证的加密路径

主应用、扩展和共享库里，找到的实际路径为 `UserInfoManager.init` → `StringEncoder.aesKey()` → Base64 解码 → `SymmetricKey` → `CryptoHelper`。该值由包内固定材料还原，当前源码没有按用户或保险库区分。取得同版本内置材料和旧密文的人可能读出内容。升级可以改善后续存储，无法撤回已经复制出去的旧数据。

| 数据 | 旧版写入 | 兼容读取 |
|---|---|---|
| 条目、用户缓存、锁设置、库配置、网站、复制记录等字符串 | JSON → UTF-8 → AES-256-GCM → `combined` → Base64 字符串 | 严格解 Base64，用 `AES.GCM.SealedBox(combined:)` 和 `AES.GCM.open` 验证，再验证 UTF-8、JSON 原始字段和结构 |
| 账号附件、私密图片 | 原文件字节 → AES-256-GCM → 原始 `combined` 字节 | 直接按二进制解封。无需 Base64，不先解图或重编码 |
| 标准偏好、头像、部分 CloudKit 字段 | 部分为普通 JSON、JPEG 或结构化字段 | 逐来源按已知格式读，禁止把整套旧目录都视为密文 |

旧版没有传入附加认证数据。实测 `combined` 比明文多 28 字节，顺序为 12 字节 nonce、密文、16 字节认证标签。每次加密结果可能不同，不能用密文是否相同判断两份业务内容是否相同。参见 [Apple 对 combined 的定义](https://developer.apple.com/documentation/cryptokit/aes/gcm/sealedbox/combined)。

**三条容易误判的分支**

1. `AES256Manager.readSymmetricKey` 实现了另一条路径，按用户访问同步 Keychain 和 iCloud KVS，尝试 RSA 解封，缺失时会创建和写回密钥。当前业务链未找到调用该读取方法，找到的是注销时的删除调用。独立的 Objective-C `KakaAESUtils` 也未找到主数据的调用依据。不能根据类名选择旧算法。若历史包和样本证实用过其他方案，另建只读解码器，缺钥直接报告，禁止调用读取时会生成新钥匙的方法。
2. 屏幕 PIN 存在加密锁设置中。当前设置和验证流程以 4 位为主，模型还声明了 6 位和其他可选字段。Face ID、Touch ID 是本机验证入口。**PIN 不参与旧 AES 密钥派生。** 升级仍需先通过原有访问控制，不能因程序可解密就放行。旧锁记录存在但损坏时保持锁定，进入恢复，不能退回默认未启用。
3. 旧 `CryptoHelper` 的密钥参数为空时原样透传，有密钥但认证失败时返回 nil。未证实真实用户存在明文密码库。对已知明文来源独立解析，对疑似未加密条目隔离，需历史证据、完整结构与归属核验才能恢复。认证失败不能自动尝试把同一输入当明文，不能用空模型覆盖原件。

### 第一轮验证 · 独立编译旧加密源码与模型字段

在临时目录编译旧 `StringEncoder.m`、`RandomNumberKey.m`、`CryptoHelper.swift` 及仓内 SmartCodable 4.1.10。抽取旧模型的持久化字段，省略 UIKit 展示、忽略字段与 CloudKit 方法，用合成内容做了以下检查。未输出密钥或用户内容。

| 检查 | 结果 | 对实现的约束 |
|---|---|---|
| 旧工具生成文本和二进制密文，用 CryptoKit 直接解封及旧工具回读 | 密钥 256 位，两种路径均一致 | 可用原生 CryptoKit 实现兼容解码 |
| 错误密钥、修改认证标签、截断密文 | 三种均被拒绝 | 报告不可解密，保留原件，不计为成功或空库 |
| 空密钥写入 | 文本和二进制均原样返回 | 新格式写入必须要求有效密钥，失败不落盘 |
| 四个库 × 登录、笔记、图片三类模型 | 12/12 通过选定字段检查，覆盖记录标识、原始枚举、备注、附件引用顺序，登录样本另含两代密码、设备及 Unicode 字节检查 | 存储和显示分离，密码不裁剪、不重排、不做 Unicode 归一化 |
| 四个默认库序列化 | 4 个 `recordId` 均为空 | 用归属空间和 `recordType` 映射旧库，避免四库合成一库 |
| 屏幕锁结构与未知枚举 | 锁开关和合成 PIN 可回读。旧库把未知库及条目类型解成 `recordType_password` 和 `password` | 在容错解码前检查原始枚举。未知数据单独保留 |

这些检查没有覆盖签名沙盒、磁盘历史样本、CKAsset 真机下载、全量迁移或扩展调用。上线前仍需用每个实际发行格式生成可复现的虚构账号样本，保留来源版本、期望字段与附件校验结果。测试仓不放真实用户库、解密密钥和签名私钥。

### 第二轮验证 · 使用修复后的 UIKit 工程产物

在 Xcode 27.3 中编译 2.7.0（24）及其自动填充扩展，使用独立的 iPhone 17 模拟器运行到中文欢迎页。通过模拟器测试程序链接该次构建的 AppGroupKit、SmartCodable 及其依赖，使用旧模型与旧加密方法生成样本。条目与图片按旧磁盘布局写入专用测试目录，旧读取器回读成功。未调用会写入云端或重设旧库的业务入口。

旧版须打开 `PassLock - UIKit/PassLock.xcworkspace`，选择 `PassLock` scheme。保留仓内 LocalSDK 和 Pods，外部 Swift 包的来源和版本由工作区 `Package.resolved` 锁定。27 系列 SDK 使用 iOS 15 目标以满足编译要求。Mac Catalyst 已完成 Debug 构建，未启动或访问本机旧用户库。自动填充已验证编译和嵌入，尚未完成系统填充测试。

保存在本机 `LocalOnly/Legacy-2.7.0/` 的样本覆盖四库三类共 12 条、12 份图片、6 条模拟云记录、7 份配置与扩展缓存、1 条网址和 1 条生成器复制记录。云端样本模拟字段和附件引用，不是线上 CloudKit 导出。独立的 `KakaVerify.swift` 只依赖系统框架，已验证原始字节、历史顺序、图片解码、元数据关联，以及错钥、篡改和截断的拒绝路径。该目录不进入开源仓库。两个主应用的 Debug 与 Release 仅打包其中的 `Key/legacy-aes256.key`，不打包样本。自动填充扩展不含该密钥。

## 2. 保持升级身份

已用 [Apple 公开记录](https://itunes.apple.com/lookup?id=1669178334&country=us)核对 iOS 主应用，用 UIKit 工程和旧扩展构建产物核对扩展。两端的 Debug、Release 均从 `Config/Shared.xcconfig` 继承同一个基础标识。构建核对涵盖 iOS 模拟器和原生 macOS，未验证旧版 Mac Catalyst 的签名升级路径。下列共享容器和访问组来自旧版，仍需在新版配置和签名验证。仅凭 Bundle ID 一致无法确认[钥匙串访问组](https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps)权限。

| 标识 | 旧版标识或行为 | 预检要求 |
|---|---|---|
| 主应用 | `com.SecretVault.www`，旧版支持 iPhone、iPad、Mac Catalyst | 对照商店记录和历史签名包的实际 application identifier，特别核对旧 Mac 是否使用派生 ID |
| 扩展 | `com.SecretVault.www.PasswordAutoFillExtension` | 分平台核实扩展标识、嵌入方式、AutoFill 权限及系统启用状态 |
| App Group | `group.sharepassword.PassLock` | 两个主应用与各自扩展验证实际读写同组。通过系统 API 获取 URL，禁止硬编码沙盒路径 |
| Keychain | `$(TeamIdentifierPrefix)group.sharepassword.PassLock` | 以签名展开值为准，核对旧读法传入的组名及新设备组权限。Mac 需验证数据保护钥匙串 |
| CloudKit | `iCloud.com.SecretVault.www` | 仅主应用保留旧容器关联，用于经确认的只读导入。区分开发和生产，核实私有库、默认区、索引、记录字段与角色权限 |
| iCloud KVS | `$(TeamIdentifierPrefix)com.SecretVault.www` | 仅主应用兼容模块按需读取。核对签名展开值、旧数据延迟及多设备值不一致 |

两个工程可以共用发行身份规划。是否能在原渠道覆盖旧 App，取决于现有商店记录与签名。参见 [App Store Connect 平台关系](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-platforms/)、[App Groups](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups)、[macOS 钥匙串查询](https://developer.apple.com/documentation/security/ksecusedataprotectionkeychain)。

**原生 Mac 单独设发布门槛。** 用实际旧 Catalyst 构建创建仅本机条目、非个人库图片、锁配置和扩展凭据，直接覆盖安装原生 Mac 版本，验证主容器、组容器、偏好和扩展。旧工程 Mac 目标设置为 13.0，新的 12.0 另测全新安装、离线文件恢复和可选旧云导入。若无法读取历史容器，先在仍有原权限的旧版提供加密导出或写入双方可读的迁移包，并验证新端导入。不得建议先卸载，也不能把 iCloud 当成仅本机数据的兜底。

## 3. 全部数据来源与字段映射

### 本机文件和云端记录

**开启 iOS 文件共享前的升级检查。** 系统对整个 Documents 目录开放访问，不能按后缀过滤。UIKit 的 App Group 不可用时，四个 `recordType_*` 目录、`password_file`、`website`、`CopiedPasswords` 和用户目录内的 `UserConfig` 头像可能位于此处。必须在隔离的覆盖安装样本上验证文件可见范围，包含安装后首次启动之前。若存在旧私有内容，需要先安排私有迁移或调整发布方案。当前仅自动迁移新工程早期版本创建的空库，未搬动 UIKit 文件。

旧目录名 `CoreData` 中主要是 Swift 模型。实际条目由文件与 CloudKit 记录承载。文件根目录优先 App Group，失败回退应用 Documents。两者都要独立扫描和记录错误。旧代码在 iOS 16 前后获取路径及追加斜杠的方式不同，按历史实现验证实际落点，只检查应用有权访问的目录。

| 来源 | 本地相对路径或偏好键 | 旧 CloudKit 私有库 | 保留内容 |
|---|---|---|---|
| 四库中的条目 | `<recordType>/<recordId>.json`，内容通常是 Base64 文本 | 记录类型同库名，`jsonDataKey` 存密文，外层另有 `storageType`、`userID` 等字段 | 原始 ID、类型、归属、收藏、标题、备注、颜色、时间、账号和附件关系。旧同步状态仅作来源信息 |
| 图片与附件 | `<recordType>/password_file/<文件ID>`，无扩展名 | `password_file` 的 **`jsonData`** 是元数据密文，**`assetModel`** 是 CKAsset | 父项 `assetIdArray` 的顺序、二进制内容、文件名、类型和排序元数据 |
| 网站收藏与搜索信息 | `website/<recordWebId>` | `website.jsonDataKey` | 独立收藏、原 URL、站点名、host、scheme、搜索引擎、图标描述、修改时间。与登录项内嵌网站分别保留 |
| 生成器复制历史 | `CopiedPasswords/<passwordID>.json` | `CopiedPasswords.jsonDataKey` | 复制内容、ID、设备、时间，与登录项自身的密码版本分开。旧会员可能只有云端数据 |
| 用户资料和头像 | 加密用户缓存，另有 `<userID>/UserConfig/<头像ID>.jpg` | `All_User`、`remote_avatar` | 仅保留核对归属所需的本机信息。跳过旧会员与头像服务，禁止读取旧公共用户表作解密或授权依据 |

四个旧 `recordType` 为 `recordType_password`（个人）、`recordType_family`（家庭）、`recordType_company`（公司）、`recordType_other`（其他）。条目 `storageType` 分别为 `password`、`photoVault` 和 `secretNotes`。`allItem` 仅用于筛选。个人库同样可以有图片与笔记。

- **密码版本。** `passwordModel.accountName`、`websiteModel` 和 `passwords[]` 共同构成登录项。`passwords[0]` 是当前密码，其余保持原顺序，保留每项 `passwordID`、`password`、`createTime`、`deviceType`。设备原值有 `iPhone`、`iPad`、`Mac`。不要按本机时钟重排或把未填日期改成迁移时间。
- **生成器的空格。** 旧 `GeneratePassTableCell+Create.swift:35–46,116–127` 生成数字 PIN 时加显示空格，写剪贴板时移除空格，回调却可能保留格式化文本。迁移原样保存，不能对所有密码批量去空格。新生成器把真实值与显示格式分开，复制、保存、历史和填充共用同一真实值。
- **附件错位。** 从本地文件重建附件对象时旧代码可能只设置 ID 和 CKAsset，模型默认归个人库。非个人库有缺图时，先在同一已确认归属的本机四库按文件 ID 查候选。用户确认旧云导入后可从旧云补查，核对父项引用、元数据和解密后内容。多个不同候选、孤立文件和未知类型保留待核对，不能按大小相近去重。
- **旧值差异。** 条目自定义相等判断没有覆盖收藏等全部字段，网址保存时也可能另生云记录 ID。不能照搬旧 `==`、仅按日期或仅按网站去重。文件名、JSON 标识和云 recordName 分别记录，缺失时仅采用可验证的映射，冲突留痕。

### 偏好和派生缓存

| 来源 | 名称 | 处理 |
|---|---|---|
| iCloud KVS 和 App Group Defaults | `kICloud_PassBooksKey` | 先读本机，用户确认后再读旧 KVS 加密数组，保存库名、描述、排列、选中状态。值未到达、冲突、解密失败时禁止写入默认值 |
| App Group Defaults | `PassLockUserInfo_Key` | 加密的用户快照。登录路径取 CloudKit 用户记录名 UTF-8 的 SHA-256 小写十六进制，仅在旧云导入时核对当前容器身份 |
| App Group Defaults | `PassLock_Screen_LockKey`、`PassLock_Screen_EnterBackKey` | 前者加密，后者为时间。迁移期间严格锁定。保留超时和遮罩偏好，重新设定本机认证，不复制可逆 PIN |
| App Group Defaults | `PassLock_Sync_Config` | 加密。忽略同步开关，不执行压缩或删除原件 |
| App Group Defaults | `SHA256(recordType + "_" + (userID 或空串))` | 加密的 AutoFill 登录项数组。可能过期或不完整，只用于找回候选，核实后重建。不可自行复活已删除项 |
| 标准 Defaults | `Passbook_local_default_key`、`kaka_DiscountIAPkey` | 前者为普通 JSON，包括主题、引导等。后者是旧加密促销信息，跳过 |

旧共享偏好构造还有标准 Defaults 回退。需检测回退副本，并记录其来源。旧 `getPassbooks()` 遇到缺失或解码失败会写回默认四库，`queryPrivateItemList` 可能清空系统身份、更新本地文件、按会员状态和时间跳过网络。**迁移器应直接只读采集原始数据，避免调用上述业务方法。**

## 4. 迁移流程

本机迁移和旧云导入分别记录进度。**用户尚未选择云端导入时，不探测 iCloud 账号、CloudKit、旧 KVS 或同步钥匙串。** 无网、拒绝或稍后再试均不影响本机使用。未能读取旧数据时显示待处理项目，不能宣称是空库。

| 阶段 | 动作 | 失败或取消 |
|---|---|---|
| ① 发现 | 主应用检查已提交版本、未完成任务及本机旧目录、偏好和锁。识别旧用户后自动展示来源、保留范围及空间要求 | 区分无权限、设备锁定和确实不存在。允许跳过或稍后重试，不覆盖原库 |
| ② 验证 | 按旧锁要求验证本人。无旧锁时确认设备访问身份，设置新保护。按本机快照及条目核对归属 | 归属不明先隔离。扩展不得接触未验证数据 |
| ③ 选择来源 | 用户可确认仅导入本机，或另选“从旧版 iCloud 导入”。新设备也提供此入口。后者确认后核对当前账号，只读分页获取旧私有库、附件及必要 KVS | 账号切换、断网或取消时停止旧云读取。保留本机进度，重新确认后续传。未读完所有分页不能判定为空 |
| ④ 清点与预览 | 加密清单记录来源、归属、旧库、ID、指纹、云记录版本、目标 ID 和重试状态。核验各项及附件，展示数量、重复和冲突 | 空间不足暂停。缺附件保留引用，无法解析的原件单独列出 |
| ⑤ 写入与回读 | 用户确认预览后，按新版加密方案在本机暂存区写入 `.passlock`。逐项回读字段、历史顺序和附件字节，核对数量，跨启动验证密钥 | 隔离失败项，允许其余已核验项目单独提交。不得标记全量成功 |
| ⑥ 提交与报告 | 原子发布本机版本并记录迁移结果，重建已验证登录项的最小加密快照和系统索引。结束所有旧云任务 | 强退后以最后一次提交为准。索引失败单独重建，禁用过期凭据，不重复导入 |

**归属核验。** 旧目录按库名组织，用户可离线创建，`userID` 可空，切换 iCloud 后原文件可能仍在。解密成功不能证明归属。多账号不混合，空 ID 保留在已验证设备的独立本机空间。归属不明仅显示待确认数量，核实后再认领。

**重复运行和回退。** 按“归属空间、旧库、对象种类、旧标识”稳定映射本机对象，来源和版本另记。重试只补未完成项。切换前可放弃暂存区。切换后保护新编辑、日志和密钥，禁止用旧快照覆盖新编辑。

| 情况 | 处理 |
|---|---|
| 本机有，旧云端没有 | 保留本机。可能是主动移除云副本、关闭同步或上传未完成 |
| 旧云端有，本机没有 | 确认来源、核对账号后读取，检查本机删除记录和已导入版本 |
| 同 ID、同内容 | 核对收藏、历史和附件后一并去重，保留两份来源 |
| 同 ID、内容不同 | 保留双方及各自历史，提示比较版本。当前密码不明确时暂停该项自动填充 |
| 账号和网站相同，ID 不同 | 保留两项，仅提示可能重复 |
| 只有扩展缓存、孤立附件或未知结构 | 列为待核对候选，仅在验证后由用户恢复 |
| 旧设备继续写入或本机已删 | 由用户手动重新检查旧版变更。禁止自动复活已删除项 |

## 5. 本地文件与跨设备恢复

- **文件格式。** 每个保险库独立保存为 `<名称>.passlock`，库内条目、图片、备注及历史随文件保存。旧版四库只作为迁移来源，新装不自动创建。旧库名重复或无法用作文件名时让用户修改，确认前不覆盖任何现有库。批量归档保留四库层级、收藏、网站及复制记录。文件名不含账号或站点，文件头只保留格式、版本和解封所需的信息。按版本、库、对象、用途及附件顺序绑定认证数据，重写时使用新 nonce。参见 [Apple 的附加认证接口](https://developer.apple.com/documentation/cryptokit/aes/gcm/seal%28_%3Ausing%3Anonce%3Aauthenticating%3A%29)。
- **密钥与本机保护。** 新文件使用 AES-256-GCM，沿用 2.7.0 固定密钥，应用锁的加盐校验值保存在本机 `UserDefaults`，详见[设备级应用锁](PassLock-3.0.0-技术规范.md#设备级应用锁)。短 PIN 不参与数据密钥保护。锁定和切换空间后清理会话及明文缓存。主库、索引及暂存区排除系统备份，不写云盘。扩展仅访问本机最小加密凭据快照。
- **手动导出和恢复。** 支持定期提醒并手动备份到 iCloud Drive，文件可由用户选择位置、打开和分享。导入端无需源机或联网。先校验版本、大小、数量、认证标签与引用，预览、确认、回读后原子提交。卸载前检查外部备份是否完整，验证重装后能恢复图片、密码与历史。
- **旧版共存。** CKAsset 及时复制到受保护暂存区并校验。只读旧云，无新增区域、回写、删除、订阅或后台轮询。旧格式的固定密钥风险仍存在，明确告知原件保留。旧版继续编辑的内容须重新确认导入。3.0.0 设备之间通过手动交换文件传递变更。

## 6. 发布验收

**对账原则。** 每个来源按库和对象类型分别统计。已发现的原始对象数应等于已导入数、确认重复数、待核对数和失败数之和，每个来源对象只进一个状态。缺失的附件引用、未完成的云分页和不可访问的来源单独计数。全部成功要求无无法解释的差异。日志只显示计数和错误类别，详细对应关系保存在加密账本中。

| 必测场景 | 放行条件 |
|---|---|
| iPhone、iPad 原机覆盖，Catalyst 到原生 Mac 覆盖，最低系统新装 | 验证实际签名、组容器和 Documents，不卸载旧版。主应用和扩展看到同一已发布版本 |
| 四库三类、改名与置顶、重复站点、收藏、两代以上密码、附图、笔记、复制历史、网站 | 全字段和顺序回读一致。测试前后空格、换行、组合字符、阿拉伯语、空可选值和同秒改密 |
| 锁开启、旧锁缺失或损坏、验证取消、生物识别变化、设备重启 | 不降低原保护，锁定期间主界面、其他窗口和无界面自动填充均不泄露 |
| 空账号、混合账号、iCloud 不可用或切换、只有云记录、只有本机条目 | 不串库。离线可完整使用本机数据，旧云异常可独立重试 |
| 文本截断、错误密钥、未知枚举、旧版明文候选、重复 ID、附件缺失或错库 | 不降级成空记录。问题定位到项，已验证部分可取回，未验证部分可重试 |
| 空间不足、强退、断网、重复升级、分页中断、附件部分成功 | 在每个阶段中断再启动，零丢失、零额外副本、游标不越过失败记录，旧文件未被改写 |
| 跳过或拒绝旧云导入、确认、撤销、完成后重启 | 确认前无云读取，确认后仅主应用只读旧云。取消或完成后停止，任何阶段无云写入 |
| 改密后 QuickType、跨库同网站、相似域名、扩展先于主程序启动、升级时调用、切换空间 | 当前密码与目标网站匹配，未授权、历史、删除和失效凭据均不返回 |
| 原付费、免费、过期、退款和交易状态未知用户 | 迁移、读取、复制、完整备份和恢复均不依赖购买状态，无迁移条数限制，无删云操作 |
| 带多张图片的单条文件、批量归档、凭证错误、篡改、重复导入、两端改密 | iPhone、iPad 和干净 Mac 双向离线恢复，错误不破坏已有库，冲突可保留双方 |

**旧版退款逻辑。** 找到的旧处理代码含删云操作，发送通知处已注释，不能据此判断线上必然执行。3.0.0 禁止复用旧退款删云流程。另行核对旧终身购买、有效订阅和 RevenueCat 特殊权益，购买结果只更新授权状态。

**发布前仍需验证**历史发行版签名与合成样本、真实覆盖升级、旧 CloudKit 生产结构与权限。主应用内置同一份旧密钥，任何持有文件的人都能用同版应用读取它。应用锁不保护离开本机的副本。不要把密钥、签名资料或真实数据放入公开源码和测试附件。使用隔离账号和独立测试密钥演练，检查所有语言的引导、错误和恢复提示。任何未解释的缺项、身份越权或不可恢复的密钥覆盖都应暂停发布。

## 7. 代码核对索引

旧仓根目录的 `PassLock.xcodeproj/project.pbxproj:1888–2052`、`PassLock/FirstApp/PassLock.entitlements`、`PasswordAutoFillExtension/System/PasswordAutoFillExtension.entitlements` 是身份配置依据。下表前六行以旧仓 `LocalSDK/AppGroupKit/Classes/` 为根。

| 核对项 | 相对位置 |
|---|---|
| 活跃密钥和另一套实现 | `CoreManager/Manager/UserInfoManager.swift:20–33,42–89`，同目录 `CryptoHelper.swift:16–91`、`AES256Manager.swift:18–72`、`RSAKeyManager.swift:15–58` |
| 锁与配置 | `CoreManager/Manager/ScreenLockManager.swift:24–154`、`CloudSyncManager.swift:36–50`、`AppLocalManager.swift:99–118`，`CoreManager/CloudKit/AppICloudManager+Books.swift:17–68` |
| 本机数据 | `CoreManager/Sandbox/SandboxFileManager.swift:26–45` 及 `+Items.swift:16–103`、`+Scan.swift:21–57`、`+Files.swift:56–124`、`+Website.swift:27–46`、`+Copied.swift:57–83`、`+Avatar.swift:14–52` |
| 类型与字段 | `CoreData/AppRecordType.swift:14–58`、`AppRecordTypeModel.swift:13–83`、`PrivateBaseItemModel.swift:19–102,196–217`、`PrivateAccountModel.swift:19–85`、`PrivateBaseModel+Password.swift:42–117`、`SingleFileModel.swift:36–59,104–112` |
| 同步、副作用与缓存 | `CoreManager/CloudKit/AppICloudManager+ItemQuery.swift:19–118` 及 `+ItemSave.swift:24–99`、`+ItemUpdate.swift:17–73`、`+ItemDelete.swift:20–68`、`+Autofill.swift:13–85`、`+User.swift:15–53`、`+FeedBack.swift:19–37` |
| 记录名与会员 | `Const/AppGroupConstKey.swift`、`Const/CloudRecordTypes.swift`、`Model/WebsiteInfoModel.swift:88–102`、`Model/UserInfoModel.swift:102–122`、`Model/PurchargeID.swift:13–27` |
| 旧仓根目录下的密钥和账号转换 | `LocalSDK/KakaObjcKit/Classes/UtilTools/StringEncoderTool/StringEncoder.m:25–27`，`LocalSDK/KakaFoundation/Classes/Extentions/String+Kaka.swift:277–287` |
| 旧仓根目录下的扩展与云操作 | `PasswordAutoFillExtension/Main/CredentialProviderViewController.swift:45–90`、同目录 `+Search.swift:13–31` 与 `AllPasswordListController.swift:56–78`，`PassLock/Business/PasswordModule/Cloud/SelectItemsViewController.swift:169–227`，`PassLock/Base/Tabbar/iOS/HomeTabbarViewController+Noti.swift:53–77,229–288` |
