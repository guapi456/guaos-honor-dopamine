# 米家 v5.7 与荣耀/GuaOS 功能对照

更新日期：2026-12-07。本文比较官方 Dopamine 源码改造版，不是旧的米家二进制改名包。
米家侧依据为本地样本的静态取证；荣耀侧依据为源码、macOS 回归和构建产物。

## 当前结论

荣耀已取得首次完整源码构建成功，并通过安装归档检查，不再只有源码。
但尚未进行设备安装、实际越狱、具体 App 隐藏或商城安装卸载测试，
因此不能把当前证据描述为“真机功能等价已验证”。

当前 RC3 候选构建：`07473a907eaf3ab23d92364c63919c17751e63bf`，
GitHub Actions `47670919707`，编译、五套原生回归的九次运行、14 项 Python 回归及归档检查通过。
下载后的本地报告与 CI 报告一致。
首轮 `6bf87e4` 包已作废：后续检查发现商城助手仍期望 Sileo 父进程路径。
当前版本保留该身份校验，并将期望路径改为 GuaOS。

## 功能对照

| 项目 | 米家 v5.7 已观察行为 | 荣耀/GuaOS 当前实现 | 验证边界 |
| --- | --- | --- | --- |
| 越狱主体 | Dopamine 3.0.13 衍生；未发现新漏洞链证据 | 基于官方 3.0.13 源码，保留上游利用和设备选择逻辑 | 未扩大支持范围；真机成功率未知 |
| 卡密、设备绑定、续期 | 已接入启动与设置流程 | 不移植，也没有新增此类门禁 | 源码检查 |
| 安装包期限、时间回拨检查 | 有独立版本到期常量和回拨检查 | 不移植 | 源码检查 |
| App 列表 | 名称、图标、Bundle ID | 枚举、名称回退、图标、Bundle ID、排序 | 已编译；设备列表和图标待测 |
| 搜索和开关 | 按 App 搜索、切换规则 | 名称/Bundle ID 搜索和开关 | 已编译；交互待测 |
| 长按模式 | 隐藏环境、完全不注入 | 两种模式和清除入口；两种模式明确区分 | 已编译；设备待测 |
| 独立禁注入编辑器 | 逗号分隔 Bundle ID | 逗号、分号、换行输入，校验、去重、保存错误提示 | 已编译；输入交互待测 |
| 配置持久化 | 两份 Dopamine 命名的偏好文件 | 两份 GuaOS 文件与统一运行配置；按当前根发布；拒绝不可读备份；失败回滚 | 运行读取及生产管理器文件事务已原生回归；UI 和提权仍需真机测 |
| 移除规则 | 独立编辑器处理旧、新名单并集 | 处理旧、新名单，匹配 App 和扩展并终止 | 路径匹配已回归；实际终止待测 |
| 启动链 | 本地静态分析没有闭合选中规则到隐藏/禁注入的完整链路 | 发布配置到 basebin；父进程按路径读 Bundle ID；spawn/exec 决策接入 | 配置刷新与匹配回归通过；实际注入待测 |
| 隐藏环境模式 | 界面意图是隐藏查询结果且不加载插件 | 保留 systemhook 过滤，明确禁止第三方 TweakLoader 加载 | 源码与编译；效果待测 |
| 完全不注入模式 | 界面意图是父进程排除注入 | 父进程决策跳过 systemhook；不把它宣传成同时具备注入式过滤 | 源码与编译；进程镜像待测 |
| 文件查询 | stat/lstat/fstatat/access/faccessat 等 | 对应入口已接入；包含 faccessat 和 dirfd 相对路径处理 | macOS 真实临时文件上的生产包装器回归通过；iOS 拦截待测 |
| 文件打开 | open/openat/fopen | 对应入口；正确读取 O_CREAT 的变参 mode | macOS 生产包装器回归通过；iOS 拦截待测 |
| 路径和目录 | readlink/realpath/readdir | 过滤解析后路径和绝对/相对链接目标，处理截断缓冲区；按完整路径过滤目录项 | macOS 包装器回归通过；不是逐字复制米家全部路径表 |
| Foundation 文件接口 | 已确认安装点未含这些额外接口 | 增加 NSFileManager 存在性、目录读取和文件读取过滤；相对路径按当前目录解析 | macOS 真实 Foundation API 包装器回归通过；iOS 安装点待测 |
| 动态库查询 | dladdr 和镜像名称处理 | 对应查询过滤或名称替换 | 不是完整镜像计数/所有枚举机制隐藏 |
| 环境变量 | getenv 过滤 | getenv 与 NSProcessInfo.environment | 已编译；原始 environ 内存不是承诺覆盖面 |
| 进程查询 | sysctl 相关过滤 | sysctl/sysctlbyname/proc_listpids/proc_pidpath；隐藏 pidpath 时清空缓冲并返回 0 | 受控响应的 macOS 包装器回归通过；系统版本差异待测 |
| 挂载查询 | 对特定 .fakelib 记录改写 | statfs/getfsstat/getmntinfo 过滤；匹配发布的越狱根路径 | 策略不同，不是米家逐字移植 |
| URL Scheme | canOpenURL: | 过滤越狱工具和荣耀/GuaOS scheme | 方法存在时安装；设备待测 |
| 已安装 App 枚举 | allInstalledApplications | 该入口及 enumerateApplicationsOfType:block: | 方法存在时安装；设备待测 |
| 启动诊断 | launchd、jbctl、opainject 日志和有限等待 | jbctl 20 秒、opainject 30 秒、握手 40 秒；回收超时子进程 | 已编译；注入故障路径待测 |
| boomerang 清理 | 增加回连超时 | 销毁接收端并 join 线程，避免超时返回后引用栈内存 | 源码与编译；Mach/XPC 运行期待测 |
| 图标刷新 | TrollStore refresh-all，失败回退 jbctl | 同方向调用和回退，主页有入口及进度状态 | 已编译；设备两条分支待测 |
| 商店本体 | Sileo 改名为 Zhios/小米商城 | 实际目录、可执行文件、Bundle ID、deb ID、显示名、图标和部分内联文字改为 GuaOS/荣耀商城 | 新包元数据、权限、签名与资源封印通过 |
| 商店 ABI | 保留上游 Swift 运行结构 | 保留 Swift 模块名、storyboard、BGTask ID 和 SILEO helper 协议 | 这些不是遗漏的显示品牌 |
| 提权助手 | 样本 setuid 位被移除 | 保留 root 所有者、04755、原权限和父进程身份校验；期望路径改为 GuaOS | 路径契约、权限和签名检查通过；实际提权待测 |
| APT 状态维护 | essential/Depends/Provides 修补、备份、缓存清理 | 有锁、日志保护、安装状态判断、原子替换、备份和缓存清理 | 原生回归通过；真实包数据库待测 |
| 支持包 ID | 有改名适配 | libroot-guaos、libkrw0-guaos、guaos-basebin-link，并提供旧 ID 别名 | 三个 deb 元数据已核验 |
| 品牌与资源 | 米家/zhifukkk、配套服务和图标 | 中文荣耀/荣耀商城、Honor/GuaOS 标识、图标和主页资源 | 包身份已核验；设备渲染待测 |
| 越狱根 | zhifukkk-，兼容部分旧布局 | 新建 guappp-；保留 dopamine- 旧根发现 | 不自动接管已有米家根 |
| 更新提示 | 两个更新可用性方法返回 false | 关闭自动官方应用/环境更新提示，避免上游包覆盖荣耀版 | 源码与编译 |
| 未确认启用的保护代码 | FeaturedFix 和部分防篡改代码缺少外部调用证据 | 不将未确认启用代码列为已复刻功能 | 不宣传这些能力 |

## 配置与标识

| 对象 | 荣耀/GuaOS |
| --- | --- |
| 主 App | `com.guapioss.Honor`，`Honor.app/Honor` |
| 商店 App | `com.guapioss.GuaOSStore`，`GuaOS.app/GuaOS` |
| 商店 deb | `com.guapioss.guaos` |
| 规则文件 | `.GuaOSAppHideRules.plist`、`.GuaOSInjectionRules.plist` |
| 运行配置 | `/var/jb/basebin/config.plist` |
| 配置键 | `AppHideEnvironment`、`AppHideNoInject`、`HiddenPaths` |
| dpkg 备份 | `status.guaos.bak` |
| 启动服务 | `com.guapioss.Honor.startup`、`com.guapioss.Honor.idownloadd` |

旧 Sileo 选择键可以读取迁移，但米家规则文件格式没有自动导入。
修改规则会终止受影响的 App/扩展，不等于自动重新打开 App。

## 自动化证据

1. macOS 原生规则回归：普通 App、父 App/扩展匹配、后续启动刷新、
   损坏配置保留快照、删除配置、并发读取和路径边界。
2. macOS 原生 APT 回归：折行依赖、安装状态、幂等、进程锁竞争、
   待处理 dpkg 日志、备份和状态替换。
3. Python 校验器回归：正常/损坏签名页、特殊槽、通用二进制、非法哈希长度、
   资源篡改、必需/可选资源缺失，以及助手父进程路径契约，共 14 项。
4. TIPA 校验：ZIP 完整性、嵌入源码 SHA、主程序及嵌套和 runtime Mach-O
   页签名、Info.plist/CodeResources、资源哈希、包 ID、图标、权限和 runtime 文件。
5. 新增 C/Objective-C 包装器回归在 `d4e3d51` 的 CI `47665326749` 中通过：
   21 个 C 注册请求、真实临时文件、dirfd/变参打开、链接目标及截断缓冲、
   目录和环境、受控进程/挂载/镜像响应、一个真实方法替换、URL/App 枚举、
   Foundation 相对路径以及自动释放池排空后的过滤集合生命周期。
   两套测试均覆盖关闭模式；C 符号注册被桩替代，不证明 iOS 动态拦截已经成功。
   集合所有权和环境字典返回约定已按 systemhook 的非 ARC 编译方式修复。
6. 后续 `07473a9` 的 CI `47670919707` 中，生产规则管理器原生回归已通过：
   真实临时文件、动态/空根、运行配置保留键、模式/名单修改及受影响 ID。
   权限失败用真实文件权限构造；提权块和进程终止由替身接收，不证明真机提权或终止。
   第二处/最终写入失败、不可读原文件、原文件不存在的回滚和失败后不终止进程请求均实际执行，
   未因 root 身份跳过。完整编译、归档检查与下载后的独立复核均通过。

这些测试不执行 iOS 漏洞利用，不证明银行 App、游戏等具体目标的检测结果。

当前 RC3 `Honor.tipa` 为 54,264,187 字节，SHA-256：
`84ab17deb84042b4d3ebedd24c09f987bd052fbe3960a65647308780444e46fd`。
归档报告覆盖 94 个主包资源、286 个商城资源、14 个嵌套 Mach-O 和 22 个运行时程序。
官方标签的固定提交、135 个漏洞目录条目的内容对照和四个子模块固定值见 `UPSTREAM_PROVENANCE.md`。

## 真机验收清单

| 场景 | 当前结果 |
| --- | --- |
| TrollStore 安装后启动，中文品牌、主页和设置正常 | 未执行 |
| 越狱完成、重启后重新越狱、正常卸载环境 | 未执行 |
| 隐藏环境模式：文件/目录/环境/进程/挂载/URL/App 枚举 | 未执行 |
| 完全不注入模式：检查目标进程不含 systemhook 和第三方插件 | 未执行 |
| 添加、切换、移除规则；父 App 与扩展；重启后保留 | 未执行 |
| 商城首次安装、重装、安装和卸载软件、依赖解析 | 未执行 |
| dpkg 正忙或有日志时跳过修复，空闲时只修复预期字段 | 原生回归通过，真机未执行 |
| TrollStore 刷新成功及失败后的 jbctl 回退 | 未执行 |
| 注入失败/超时日志、线程和端口回收 | 未执行 |

设备为 iPhone8,2 / iOS 15.8.8。较新的枚举中可见 TrollStore，但没有找到荣耀、
米家或配套商城；preboot 目录仍可见旧 `zhifukkk-` 根，不能推断原环境已删除。
DDI 挂载后已验证 TrollStore 启动、截图和辅助功能读取，但未建立可靠的安装控制路径，
也没有安装荣耀或替换现有越狱环境。详见 `DEVICE_VALIDATION.md`。
