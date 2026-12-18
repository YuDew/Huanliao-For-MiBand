# 环聊手环11（q66 / 4.100.211）ABI 重定位报告

日期：2026-12-19（Asia/Shanghai）
性质：**只读静态逆向**。未出包、未刷机/安装/发布、未推送 GitHub、未改 beta.27 代码与连接路径。
静态/模拟结论 ≠ 真机证明；下表地址全部未经真机验证，禁止直接拿去在手环11上执行原生代码。

## 0. 输入与方法（可复核）

- Mi11/Mi11Nfc 固件：`~/workspace/user/files/69F7AA0C-C7B1-4274-84F2-421498363B02-vela_ap_Mi11.bin`
  （两文件逐字节相同；Band 11 q66，4.100.211，12,386,940 字节，
  SHA-256 `88b17bc5b6f7942985b59421ff0521ca37d14d51b388f0d8ad1ec2932e61126b`，
  代码 base `0x0c0c0000`，屏幕 212×520。背景见 `PORT-MULTI-FW.md`。）
- 对照：Band 10 3.1.33 `~/workspace/MiBandBLE/firmware/vela_ap.bin`（base `0x0c0a0000`），
  已知函数来自 `dist-3.1.33/release-27/build/native-src/abi.h` 与 `bridge.c`。
- 方法：以既有锚点（write_request 偏移 `0x3ab9b4`、notify `0x3abd2c`、
  server_short `0x3b68f4`）为起点做调用图扩散；逐函数对照
  push 帧、IPC 立即数、memcpy 尺寸、被调用者集合、调用者个数、
  常量与字符串引用；辅以归一化指令序列相似度（Capstone 反汇编，
  字面量池以 skipdata 跳过）。每个地址给出偏移、推定 Thumb 地址
  （`0x0c0c0000 + 偏移 | 1`）、置信度与证据；低置信明确标注不可用，不硬凑。
- 重要：Mi11 字符串引用走 rodata 视图基址 `0x2c0c0000`
  （例：`quickapp_register_app` 字符串文件偏移 `0x99e904`，代码中引用为
  `0x2ca5e904`），代码 base 仍是 `0x0c0c0000`。做字符串 xref 时勿找 `0x0cxxxxxx`。

## 1. 总体结论

1. **BLE 簇整体搬移但结构延续**：dispatch、client、server、advertising、
   GATT 分发、send_response 均已定位，函数顺序与 IPC 顺序与 3.1.33 对应。
2. **IPC 号分块重排**：client/server 块整体 **+7**；advertising 块（67/68/69）不变；
   GATT 事件号与第二层 dispatch（IPC 262–365）是另一套编号。**不可假设统一偏移。**
3. **结构体普遍变大/字段移位**（见 §4）：只换函数地址不够，
   bridge 里所有写死的结构偏移、RAM 全局、错误码都必须重新推导。
4. **luapp 一线框架已变**：`luapp`、`com.xiaomi.miwear.lua`、`app.lua` 字符串在 Mi11 中
   均为 0 处；`miwear_lua_run` 字符串仍在（文件偏移 `0x9c402a`），
   但运行入口疑似内联进更大的 create 函数，无独立等价函数被确认。
5. **仍缺 q66 表盘模板容器**（见 §6），这是出包的硬阻塞，与地址是否齐全无关。

## 2. IPC 重排表（client/server 块，+7）

| 功能 | Band10 IPC | Mi11 IPC |
|---|---|---|
| client_create | 109 | 116 |
| client_delete | 110 | 117 |
| client_connect | 111 | 118 |
| client_disconnect | 112 | 119 |
| discover | 113 | 120 |
| get_attribute | 114 | 121 |
| read_request（公开） | 116 | 123 |
| read 内层 | 117 | 124 |
| write 内层 | 118 | 125 |
| subscribe | 119 | 126 |
| 其后顺序包装 | 120–125 | 127–132 |
| server reg | 128 | 135 |
| server unreg | 129 | 136 |
| （顺序包装） | 131 | 138 |
| server start | 132 | 139 |
| （顺序包装） | 136 | 143 |
| notify 内层 | 137 | 144 |
| （顺序包装） | 139/140 | 146/147 |
| advertising start/stop/69 | 67/68/69 | **67/68/69（不变）** |

证据：每个包装函数在调 dispatch 前装入的 `r2` 立即数；顺序与 Band10 簇逐一对应。

## 3. 地址表

### 3.1 dispatch + client（优先级 1）

| 函数 | Mi11 偏移 | 推定地址 | 置信 | 证据 |
|---|---|---|---|---|
| dispatch | `0x3aabd8` | `0x0c46abd9` | 高 | write 内层（IPC125）与 notify 内层（IPC144）共同 BL 至此；全固件 111 个 BL 调用者；与 Band10 dispatch 的调用簇形态一致 |
| client_create | `0x3ab580` | `0x0c46b581` | 高 | IPC116；顺序/push 帧与 Band10 `0x4274d0` 对应 |
| client_delete | `0x3ab624` | `0x0c46b625` | 高 | IPC117；紧随 create |
| client_connect | `0x3ab688` | `0x0c46b689` | 高（签名变） | IPC118；拷贝 6 字节地址、校验与错误返回同构。**签名变化**：Mi11 把入参 `r2` 作为字节存入消息 `r7+0x4e`，Band10 写死 `0xff`；bridge 现只传 `(client, addr)`，`r2` 将是垃圾值——疑似新增地址类型参数，语义未证 |
| client_disconnect | `0x3ab6c8` | `0x0c46b6c9` | 高 | IPC119；顺序对应 |
| discover | `0x3ab6f8` | `0x0c46b6f9` | 高 | IPC120；其后 helper 拷贝 `0x14` 字节，与 Band10 discover 后 helper 一致 |
| get_attribute | `0x3ab73c` | `0x0c46b73d` | 高（结构变） | IPC121；输出拷贝尺寸 Band10 `0x20` → Mi11 `0x1c`，属性结构体布局疑似变化，须复核 |
| read_request（公开） | `0x3ab77e` | `0x0c46b77f` | 高 | IPC123 |
| subscribe | `0x3ab7b2` | `0x0c46b7b3` | 高 | IPC126 |
| 顺序包装 ×6 | `0x3ab7ea/0x3ab81e/0x3ab850/0x3ab898/0x3ab8c8/0x3ab900` | `0x0c46b7eb` 起 | 中 | IPC127–132，与 Band10 IPC120–125 顺序对应，未逐个命名 |
| read 内层 | `0x3ab930` | `0x0c46b931` | 高 | IPC124 |
| write 内层 | `0x3ab972` | `0x0c46b973` | 高 | IPC125，BL dispatch |
| write_request（公开） | `0x3ab9b4` | `0x0c46b9b5` | 高（原中，升级） | 校验非空且长度 `<=0x202`，BL 内层；非法返回 7（Band10 为 5） |
| instance_create | `0x3ad654` | `0x0c46d655` | 高 | 两版均恰 4 个 BL 调用者；结构同构但尺寸变大（见 §4） |
| GATT dispatcher A | `0x3a71f0` | `0x0c4671f1` | 高 | 事件 `[msg]` 减 `0x106`、范围 `<=0xe`、`tbh` 跳表；链表遍历与回调调用与 Band10 dispatcher（`0x428db4`，事件减 `0xee`）同构；事件号 262–276 |
| GATT dispatcher B | `0x3a776c` | `0x0c46776d` | 高 | 同形态第二分发器，事件 341–346（减 `0x155`、范围 `<=5`）。Band10 单分发器在 Mi11 疑似拆成两个 |
| scan_start / scan_stop | — | — | **未定位** | 无 IPC220（213+7）；`lescan` 字符串 Mi11 中 0 处；IPC216–219 经 stock 调用者核查不是 scan（216/217 为字符串/属性类，218/219 为 `<=4` 字节值循环的模式设置类）；`movs r0,#8`+zalloc 特征无命中。疑似 scan API 已重构或移到第二层 dispatch 之后，**不可猜** |
| 第二层 dispatch | `0x3ac2d4` | `0x0c46c2d5` | 中（身份未定） | 55 个 BL 调用者，`r2` 值多在 262–365；疑似新版公开 BLE API 层，scan 等缺失功能可能在此，但逐函数身份未建立，不按 IPC 顺序命名 |

### 3.2 server + advertising（优先级 2）

| 函数 | Mi11 偏移 | 推定地址 | 置信 | 证据 |
|---|---|---|---|---|
| reg_worker | `0x3ab9cc` | `0x0c46b9cd` | 高 | IPC135；instance 客户端链表字段 `+0xac`→`+0xcc`；被调用者确认分配器/链表映射 |
| unreg_worker | `0x3aba80` | `0x0c46ba81` | 高 | IPC136 |
| 顺序包装 | `0x3abae4` | `0x0c46bae5` | 中 | IPC138，对应 Band10 IPC131 |
| start_worker | `0x3abb20` | `0x0c46bb21` | 高 | IPC139；大帧 push（含 fp）与 Band10 一致 |
| 顺序包装 | `0x3abbde/0x3abc1a/0x3abc62`（+包装 `0x3abcb6`） | `0x0c46bbdf` 起 | 中 | IPC146/147/143，对应 Band10 139/140/136；`0x3abcb6` BL `0x3abc62` 与 Band10 对应关系一致 |
| notify 内层 | `0x3abcd6` | `0x0c46bcd7` | 高 | IPC144，BL dispatch |
| notify_ipc137（公开） | `0x3abd2c` | `0x0c46bd2d` | 高（原中，升级） | 长度 `<=0x202` 校验，BL 内层，非法返回 7 |
| advertising start (IPC67) | `0x3abf60` | `0x0c46bf61` | 高 | IPC 不变；参数拷贝 `0x1c` 仍可见 |
| advertising stop (IPC68) | `0x3ac004` | `0x0c46c005` | 高 | IPC 不变；顺序对应 |
| adv stop 包装 | `0x3ac024` | `0x0c46c025` | 高 | 双参非空校验后 BL `0x3ac004`，与 Band10 `0x427e40` 对应 |
| IPC69 包装 | `0x3ac032` | `0x0c46c033` | 高 | 存字节参数，IPC 不变 |
| server_enable | `0x3b4de8` | `0x0c474de9` | 高 | 已启用时回调 `(10,1)`（`movs r1,#1; movs r0,#0xa; blx`）——该字节模式两版各仅一对 enable/disable + 一处无关命中；建两条链表（list_create `0x0c465f52`），memcpy `0x28` 回调表；链表字段 `+0x1c/+0x20`→`+0x20/+0x24` |
| server_disable | `0x3b4ee4` | `0x0c474ee5` | 高 | 同 `(10,1)` 模式；销毁链表、清启用字节 |
| server_builder | `0x3b515c` | `0x0c47515d` | 中高 | 大帧 push（含 fp）；查全局启用字节，空参返回 7；沿全局 `+0x20` 链表遍历；按 `count*0x34+8` 分配（元素步长 `0x34` 与 Band10 一致）；后段处理 CCCD 类 UUID `0x2902`。但函数体明显重写（归一化相似度仅约 0.23），**元素输入布局/字段偏移必须重新推导** |
| server_notify（两份） | `0x3b5420` 与 `0x3b54cc` | `0x0c475421` / `0x0c4754cd` | 高（哪份是 notify 未定） | 两函数归一化后完全相同：查启用字节与空参、沿 `+0x20` 链表、handle=`[server+4]+offset` 取 `uxth`、调 SAL 类函数后发数据；返回 7/2/1/0 模式与 Band10 对应（非法 5→7）；两版均 0 个直接 BL 调用者。疑似 notify/indicate 双份或重复编译单元，静态不可区分，**不可任选其一宣称** |
| server_short | `0x3b68f4` | `0x0c4768f5` | 高（确认） | 归一化相似度 0.878 居首 |

### 3.3 send_response（优先级 3，beta.26 邮箱轮询依赖）

| 函数 | Mi11 偏移 | 推定地址 | 置信 | 证据 |
|---|---|---|---|---|
| send_response | `0x3b26ec` | `0x0c4726ed` | 高 | 相似度 0.806 居首；同 push 帧；两次分配 `len+8`（mm_malloc）；`[buf]` 存 key、`+4` 存 0、`+6` 存 u16 len、`+8` 拷数据；调对应 SAL 函数（Band10 `0x0c3a211c/0x0c3a21e0` → Mi11 `0x0c882a10/0x0c882ad0`，后者 `r0=1`）；release 释放首缓冲；空参返回 7、分配失败返回 3；两版均恰 3 个 BL 调用者（Mi11：`0x3b27d4/0x3b4bb6/0x3b4bfe`）。地址层已满足邮箱轮询依赖，但邮箱事件/结构布局仍须核对后才能用 |

### 3.4 quickapp / luapp / register_widgets（优先级 4）

| 函数 | Mi11 偏移 | 推定地址 | 置信 | 证据 |
|---|---|---|---|---|
| quickapp_register_app | `0x4cd530` | `0x0c58d531` | 高 | 同大帧 push；两版均恰 4 个 BL 调用者（Mi11：`0x4cdac2/0x4cdb50/0x4cdc76/0x73904e`）；日志级别 6 带包名字符串；已存在路径刷新图标返回 0；新 app 分配 context `0xa0`（Mi11 中 `movs r0,#0xa0`+zalloc 唯一命中）；描述符栈 memset `0x40`→`0x50`，page 分配 `0x74`→`0x78`，eventbus 消息 ID `0x22`→`0x25`，末尾 u16 ID 计数器自增。**appinfo/描述符/page 字段布局已变，bridge 旧构造不可直接复用** |
| 框架表全局（候选） | RAM `0x20084ec4` | — | 中高 | 字面量池偏移 `0x4cd7d8`，`0x4cd562` 装入后用 `[r6+0x1c]` 再经 vtable `+4` 查已有 page；Band10 为 `0x20081738` 且 vtable 偏移不同。池对齐/vtable 语义待完全核实 |
| app ID 计数器 | RAM `0x2008a0ac` | — | 高 | 池偏移 `0x4cda34`；`ldrh`/加 1/`strh`；Band10 为 `0x20087174` |
| register_widgets | `0x5ee1a8` | `0x0c6ae1a9` | 高 | 相似度 0.908；与 Band10（文件 `0x3d1e2c`）逐段对应。**槽位变化**：widgets header 槽 app`+0x34`→`+0x3c`，框架 vtable `+0x18`→`+0x1c`，入参 `[r0+8]`→`[r0+0xc]`。beta.23 的清槽逻辑偏移必须随之改，且描述符尺寸已变（`0x40`→`0x50`），type=3/style=`0x12` 假设须重新推导。home.db/layout_v001 字符串仍在 |
| lua_page_size | `0x2ccb64` | `0x0c38cb65` | 高（升级） | 与 Band10 `0x1ccc76` 逐指令对应；亦出现在 create 链中 |
| lua_page_prepare | `0x43c59c` | `0x0c4fc59d` | 高（升级） | 与 Band10 `0x2e26f0` 近乎相同 |
| lua_page_init 核心（候选） | `0x2ca7d8` | `0x0c38a7d9` | 中 | 对应 Band10 核心 `0x1cc93c` 而非小包装 `0x1cc928`；包装未找到（字节模式仅 2 命中，均未证）；核心 0 个直接 BL 调用者，疑经 vtable/间接进入 |
| lua_page_obj | — | — | **未定位** | Band10 为极小包装（`movs r1,#0; BL core`）；Mi11 同形态候选 9 处均未证，**整表不可用** |
| miwear_lua_run | —（疑内联） | — | **未定位为独立函数** | 字符串仍在（文件 `0x9c402a`，经 rodata 视图引用）；`movs r0,#0x70`+zalloc 特征仅 2 处，其中偏移 `0x60ccba` 处结构（alloc `0x70`、strd 存参、`[ctx+0x60]`、后续 Lua helper 调用）与旧 run 对应，但位于更大函数（始于约 `0x60cb7c`，含 obj/init/size 链与级别 6 日志）内部，疑似内联；该函数引用的 Lua state 全局候选 `0x200c3680`（池 `0x60cdc4`），**中置信、未证** |
| stock on_create / ctx 回调对 | — | — | **未定位** | 旧回调 `0x0c2bbcf5/0x0c2b9019` 无对应确认；描述符回调字面量（池 `0x4cd9f4`–`0x4cda10`：`0x0c58817d/0x0c590575/0x0c590139/0x0c5901f1/0x0c587f29/0x0c5902c1/0x0c585ce1` 及 RAM `0x20084e30`）字段映射待对齐 |

### 3.5 MPU / umem / task_spawn 与基础函数（优先级 5）

| 函数/全局 | Mi11 偏移或地址 | 推定地址 | 置信 | 证据 |
|---|---|---|---|---|
| MPU configure_all | `0x86e59c` | `0x0c92e59d` | 高 | 与 Band10 `0x4ba300` 同构（`mvn r7,#0x63`、12 字节描述符步进、逐区配置）；bitmap 池值确认（见下） |
| MPU configure_region | `0x86e4f0` | `0x0c92e4f1` | 高 | 区号 `<=7`、尺寸/属性校验、写 MPU 寄存器（基址池 `0xe000ed00`） |
| MPU alloc | `0x86e668` | `0x0c92e669` | 高 | primask 临界区、bitmap 找空位、置位；与 Band10 `0x4ba3d0` 对应 |
| MPU free | `0x86e6d0` | `0x0c92e6d1` | 高 | 区号校验、bitmap 清位；与 Band10 `0x4ba428` 对应 |
| MPU enable | `0x86e570` | `0x0c92e571` | 高 | 写 MPU_CTRL（`[基址+0x94]`，置 bit0 并按条件置 PRIVDEFENA 类位），dsb/isb |
| MPU bitmap | RAM `0x200f4ff8` | — | 高 | alloc 与 configure_all 两处字面量池同值（池偏移 `0x86e6cc`、`0x86e650`）；Band10 为 `0x200c9970`。注：地址在 SRAM 高段，loader 假设须复核 |
| umem 槽 | RAM `0x200b2660` | — | 高 | zalloc 与 mm_malloc 两处池同值；Band10 `0x20093708` |
| SRAM 堆全局 | RAM `0x200b0298` | — | 高 | sram_malloc/sram_zalloc 池同值；Band10 `0x200935f4` |
| umem 描述符/堆界、SRAM 堆范围 | — | — | **未推导** | 不可沿用 Band10 描述符 `0x3c336f00`、堆 `0x3c337078–0x3cfefff8`；需追堆初始化表（槽引用见偏移 `0x83f014/0x85c54c` 等处） |
| zalloc（umem） | `0x2913e8` | `0x0c3513e9` | 高 | 池 `0x200b2660`，调清零核心 `0x0c350e5c`，失败置 errno 12；211 调用者 |
| mm_malloc（umem） | `0x291724` | `0x0c351725` | 高 | 池 `0x200b2660`，调 malloc 核心 `0x0c35056c`；1718 调用者；reg/builder/send_response 被调用者确认 |
| sram_malloc | `0x290748` | `0x0c350749` | 高 | 池 `0x200b0298`，无 errno 包装 |
| sram_zalloc | `0x290e78` | `0x0c350e79` | 高 | 池 `0x200b0298`；121 调用者；task_spawn 被调用者确认 |
| 另一分配器对 | `0x272754`（清零）/`0x272768`（malloc） | `0x0c332755`/`0x0c332769` | 中（身份未定） | 堆全局 `0x200b05b4`，勿与 SRAM 对混淆 |
| release/free | `0x28cd2c` | `0x0c34cd2d` | 高 | 3513 调用者；多处被调用者确认 |
| memcpy | `0x6613f0` | `0x0c7213f1` | 高 | BLE 包装遍布确认 |
| memset | `0x6612d8` | `0x0c7212d9` | 高 | instance_create 等确认 |
| errno getter 类 | `0x28c538` | `0x0c349539` | 中高 | 分配器存 errno 12 经此 |
| log / log-enabled | `0x290474` / `0x3b15f0` | `0x0c350475` / `0x0c4715f1` | 中高 | 与 Band10 对应位置/用法 |
| 链表 helper | first `0x3a6038`、next `0x3a6058`、data `0x3a607c`、create `0x3a5f52` | `0x0c466039` 起 | 高 | server/reg/notify/GATT 被调用者确认 |
| 链表 destroy/add（候选） | `0x3a5fe0`；`0x3a6514/0x3a6550` | `0x0c465fe1` 等 | 中 | 语义未完全分离，命名前须复核 |
| task_spawn | `0x80a930` | `0x0c8ca931` | 高 | 两版均恰 4 调用者；同帧；调 sram_zalloc 分配 TCB（尺寸 `0xb8`→`0x258`，结构变大）；属性字段偏移有变 |
| spawn_attr_init | `0x2896e8` | `0x0c3496e9` | 高 | 相似度 ngram 1.0；4 调用者 |
| delay_us | `0x28cc3c` | `0x0c34cc3d` | 高 | udiv/umull 换算 + `0x3e8` 乘法结构与 Band10 `0x7ed98` 逐段对应 |
| fw_open | `0x282c98` | `0x0c342c99` | 高 | 变参包装形态（push {r1,r2,r3}）与 Band10 `0x2f547c` 逐指令对应，errno 回填一致 |
| fw_write / fw_close | — | — | **未确认** | 形态候选多处，未逐一证伪/证实，不可用 |
| barrier | `0x00e676` | `0x0c0ce677` | 中高 | `dsb sy; isb sy; bx lr` 全固件仅 2 处（另一处在 MPU disable 内）；此为独立入口形态 |
| cache_clean（候选） | `0x880164` | `0x0c940165` | 中 | `cbz/cmp #1` 后写 `[SCB池+0x34]=1`，与 Band10 `0x4cb3f2` 形态对应；入口边界与 invalidate_i 对应关系未完全核实，**使用前须复核** |
| invalidate_i | — | — | **未定位** | SCB 池 `0xe000ed00` 多处，未分离确认 |

## 4. 结构/布局变化（只换地址不够的原因）

- BLE 消息：分配 `0x264`→`0x2c4`（栈帧约 +`0x60`）；载荷字段整体 +`0x10`
  （ID 栈偏移 `r7+0x30`→`r7+0x40`，数据 `r7+0x38`→`r7+0x48`，notify 对端地址/句柄/长度同移）；
  回复状态字节 msg`+4`→msg`+0xc`。
- 错误码：非法参数 Band10 返回 `5` → Mi11 返回 `7`（BLE/quickapp/send_response 一致）。
  bridge 诊断码与错误处理须审查。
- instance：分配 `0xb0`→`0xd4`；第二分配 `0x200`→`0x210`（字段 `+0x30`→`+0x34`）；
  消息缓冲 `0x264`→`0x2c4`（`+0x40`→`+0x44`）；自链字段 `+0x48`→`+0x4c`；
  关联对象 `+0x3c`→`+0x40`；客户端链表 `+0xac`→`+0xcc`。
- server 全局链表 `+0x1c/+0x20`→`+0x20/+0x24`；builder 元素步长仍 `0x34` 但字段待重推。
- client_connect 新增 `r2` 字节参数；get_attribute 输出拷贝 `0x20`→`0x1c`。
- quickapp 描述符 `0x40`→`0x50`、page `0x74`→`0x78`、widgets 槽 `+0x34`→`+0x3c`、
  eventbus ID `0x22`→`0x25`。
- task TCB `0xb8`→`0x258`；spawn 属性字段偏移有变。
- GATT 事件：旧单分发器（事件约 258–265）→ 新双分发器（262–276 与 341–346），
  消息头/事件位置随之变化，回调参数布局须重推。

## 5. 仍缺什么（关键阻塞）

1. **scan_start/scan_stop**：未定位，API 疑重构（见 3.1）。环聊发现对端依赖它。
2. **luapp 替代框架**：lua_page_obj、lua_page_init 包装、独立 miwear_lua_run、
   Lua state 全局（仅中置信候选 `0x200c3680`）、stock on_create、ctx 回调对均未确认。
   app/widget 的 Lua 页面打开路径无法照搬。
3. **bridge 写死 RAM 全局**：stock BLE 回调表（旧 `0x20090758`）、advertising opaque
   （旧 `0x200900d4`）与 manager/sentinel（旧 `0x200c3848` 一带）未定位；
   client/server 对象字段、element 结构、appinfo/描述符/page 布局待重推。
4. **server_notify 双份**哪份是 notify、哪份是 indicate 未分。
5. **umem 描述符/堆界、SRAM 堆范围、MAIR0/MPU_CTRL 初值**未推导（MPU 三函数与 bitmap 已定位）。
6. **fw_write/fw_close、invalidate_i** 未确认；cache_clean 仅中置信。
7. **q66 表盘模板容器缺失**（§6）——独立硬阻塞。

## 6. q66 模板缺失说明

现有安装器模板是 o66（手环10）设备相关容器，内含写死的哈希/设备标识，
不能改名套用到 q66（手环11）。在拿到 genuine q66 表盘/模板样本，
或完整逆向容器格式与签名/哈希字段之前，**无法生成可安装的环聊包**，
与 ABI 地址是否齐全无关。切勿把手环10 的包安装到手环11。

## 7. 离出包还差哪几步（顺序建议）

1. 定位 scan 新 API（追第二层 dispatch `0x3ac2d4` 的 stock 调用者与事件回路）。
2. 逆向 luapp 替代框架：create 链（约 `0x60cb7c`）全函数、Lua state 全局、
   on_create/ctx 回调、描述符回调字段映射。
3. 重推全部结构布局（§4）与 bridge RAM 全局（回调表/advertising opaque/manager）。
4. 分离 server_notify 双份；核对 builder element 布局与 get_attribute 输出结构。
5. 推导 umem/SRAM 堆界与 loader 的 MPU 区域规划（bitmap `0x200f4ff8` 的含义复核）。
6. 取得 q66 模板容器并逆向其格式/哈希。
7. 建 q66 profile/abi/loader/extra-fingerprints，Unicorn 跑通
   注册/连接/邮箱/widget 清槽路径（模拟 ≠ 真机）。
8. 备用手环11真机分步验证（先只读/无害探针，披露重启风险），再谈出包。

## 8. 低置信/不可用清单（明确标注，勿使用）

- lua_page_obj 九个形态候选（偏移 `0x28c714/0x28f72e/0x294af4/0x2b9452/0x2c310a/
  0x2eaf42/0x2f2f48/0x2f3570/0x46718c`）：未证，不可用。
- lua_page_init 包装字节模式两命中（`0x29296c/0x662220`）：池值/语义不符，未证。
- IPC216–219 四函数：已证不是 scan，身份未定，不可按 scan 使用。
- 链表 destroy/add、另一分配器对、框架表全局 `0x20084ec4`、
  Lua state 候选 `0x200c3680`、cache_clean 候选 `0x880164`：中/中高置信，
  仅作下一步核查线索。
