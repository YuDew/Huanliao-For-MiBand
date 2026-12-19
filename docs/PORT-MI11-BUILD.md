# 环聊小米手环 11（q66 / 4.100.211）适配构建报告

日期：2026-12-19（Asia/Shanghai）
基准：手环 10 beta.33（Release 第一版 v1.0.0 对应构建，包 SHA-256
`03faba6d…d6b`）。Lua 层与 beta.33 相同，仅小组件入口/页面文字改为
「实验性」标注（用户 2026-12-19 定）；未带入 beta.34/cleaner。
性质：**静态逆向 + Unicorn 模拟出包，未真机证明。模拟器 ≠ 真机。**
手环 10 包不得装手环 11，本包不得装手环 10。上传 GitHub 由主代理
审完产物后执行，本报告不含任何上传动作。

## 1. 产物

| 文件 | 大小 | SHA-256 |
|---|---:|---|
| `dist-q66/release-1/q66-4.100.211-huanliao-1.0.0.bin` | 1,301,986 | `76e53a96eba321488ae80ad8c386861e4de7928a1b9f24676ff9a74ddb4e1b82` |
| `dist-q66/release-1/payload.bin`（原生载荷） | 13,192 | `6ed38279edd7d9f6fcaa7541e8884a9665363f46667144eb20d479a7692b740d` |
| `dist-q66/release-1/main.lua`（安装器 chunk） | 439,520 | `ea09ee98c7d7cbbc10c1a9d17be025334fb4b665fb13a97d6c2d532659da1d7f` |
| `dist-q66/release-1/测试者说明.md` | — | 判读卡（备用环先测） |

表盘 ID `000000399922`，标题「环聊」，版本字符串 `1.0.0`
（与 Release 第一版对齐；设置页作者 酷安：Chengp）。
安装器 Lua 只 append 一份（beta.34 教训）；包 1.30 MB，主要体积是
模板容器本身（862 KB，素材已清零但偏移保留）+ 安装器 chunk。

构建命令（可复核）：

```sh
PATH=$HOME/workspace/.tools:$PATH python3 tools/build.py \
  --app p2b --release --no-obfuscate --version 1.0.0 \
  --firmware ~/workspace/user/files/69F7AA0C-C7B1-4274-84F2-421498363B02-vela_ap_Mi11.bin \
  --template band11-template/monika-band11.bin \
  --profile tools/target-profile-q66.json \
  --abi native/abi-q66.h --loader lua/loader-q66.lua \
  --bridge native/bridge-q66.c \
  --extra-fingerprints tools/extra-fingerprints-q66.json \
  --image-base 0x0c0c0000 --container q66 \
  --face-id 000000399922 --title 环聊 --icon assets/icon.bin \
  --package q66-4.100.211-huanliao-1.0.0.bin \
  --output dist-q66/release-1
```

新增/修改文件：`native/abi-q66.h`、`native/bridge-q66.c`（beta.33
bridge.c 副本 + q66 差异）、`lua/loader-q66.lua`、
`tools/target-profile-q66.json`、`tools/extra-fingerprints-q66.json`
（空表；abi 内每个 FW 地址由 build.py 自动指纹）、
`tools/watchface_q66.py`、`tools/build.py`（`--bridge/--image-base/
--container`，o66 默认路径不变——复核：beta.33 重建 payload 仍逐字节
相同 `15aaa26a…7e68`）、`lua/p2b_main.lua`（小组件实验性标注，手环
10 下一包同样继承）、`tests/package-q66.py`、`tests/q66-unicorn.py`、
`tests/widget-beta24.lua`（断言改实验性标注）。

## 2. 模板容器（Monika，GPL-3.0）

来源：`sf-yuzifu/Monika` 的 `release/monika-band11.bin`（GPL-3.0），
经 AstroBox 官方索引取得，见 `band11-template/SOURCE.md`；样本
862,424 B，SHA-256 `2d66ba48…0242`，xmb10/xmb11 文件逐字节相同，
容器不区分 o66/q66。**只借容器结构**：样本 Lua 从未执行、未复制；
repack（`tools/watchface_q66.py`）清零全部模板素材载荷（kind5 PNG、
AOD 位图、选择器预览像素，保留表头/偏移）、AOD draw count 置 0
（空白 AOD，不引用清零位图）、素材名 `monika` 同长改名、主屏 draw
节点指向的 Lua 条目改指一份 append 的环聊安装器 chunk
`_lua/huanliao/main.lua`，解析回读断言名称/载荷。已知取舍：选择器
预览空白、AOD 空白；append 在预览段之后（data_end 不变）沿用
beta.33 repack 形态，q66 真机未证。

## 3. 地址表与证据等级

固件：Mi11/Mi11Nfc vela_ap 逐字节相同，12,386,940 B，SHA-256
`88b17bc5…1126b`，代码 base `0x0c0c0000`，rodata 视图 `0x2c0c0000`，
屏幕 212×520。证据等级：高 = IPC 立即数/stock 调用者/结构体逐字段
交叉确认；中 = 形态对应但语义有未证点（见 §5）。全部未经真机。

### 3.1 BLE client / scan（IPC client/server 块 +7，scan 除外）

| 函数 | 地址 | IPC | 置信 | 备注 |
|---|---|---:|---|---|
| dispatch | `0x0c46abd9` | — | 高 | 111 个 BL 调用者 |
| instance_create | `0x0c46d655` | — | 高 | instance 0xd4 |
| client_create/delete | `0x0c46b581` / `0x0c46b625` | 116/117 | 高 | |
| client_connect | `0x0c46b689` | 118 | 高 | **新增 r2 地址类型，bridge 传 0xff（unknown/auto，bttool 同）** |
| client_disconnect | `0x0c46b6c9` | 119 | 高 | |
| discover | `0x0c46b6f9` | 120 | 高 | |
| get_attribute | `0x0c46b73d` | 121 | 高（结构变） | 输出 32→28 B，bridge 转回 beta.33 32 B 事件布局 |
| read_request | `0x0c46b77f` | 123 | 高 | |
| subscribe | `0x0c46b7b3` | 126 | 高 | |
| write_request | `0x0c46b9b5` | 125 内层 | 高 | 非法参数返回 7（手环 10 为 5） |
| **scan_start** | **`0x0c46c04f`** | **237** | 高 | 不在 +7 块；stock/bttool 调用者确认 |
| **scan_stop（wrapper）** | **`0x0c46c0f1`** | 238 内层 | 高 | NULL 安全，stock 用 wrapper |
| list_first/next/data | `0x0c466039/59/7d` | — | 高 | |

scan 参数 5 B `{mode,legacy,active,phy,filter_policy}`，bridge 传
`{1,1,1,0,0}`（beta.33 意图等价，中高置信，真机未证；stock 用
`{2,0,1,0,0}`，若无扫描结果这是对照实验变量，不要先改连接路径）。
filter 传 NULL（stock high-duty 同）。scan 回调表
`{16,on_scan,on_scan_started,on_scan_stopped}` 不变；事件
359/360/361。**on_scan 头 12 B**（addr6,type@6,rssi@7,phy@8,
advtype@9,AD len@10,AD@12），bridge 归一化回 11 B 布局，Lua 不变。
**固件在 started 失败/stopped 后释放 cookie**，bridge 已清
`s->scan`。gatt_cb 13 字顺序不变；client 对象 0x10；client
dispatcher 事件 289–300，instance **+0xc8** client 链表。

### 3.2 GATT server / advertising / 邮箱

| 函数/全局 | 地址 | 置信 | 备注 |
|---|---|---|---|
| reg_worker / unreg_worker | `0x0c46b9cd` / `0x0c46ba81` | 高 | IPC135/136 |
| start_worker | `0x0c46bb21` | 高 | IPC139，元素打包 Unicorn 验证（§4） |
| notify 公开包装 | `0x0c46bd2d` | 高 | IPC144（名 notify_ipc137 沿用） |
| send_response | `0x0c4726ed` | 高 | 邮箱轮询回复路径 |
| server_enable | `0x0c474de9` | 高 | |
| server_builder | `0x0c47515d` | 中高 | bridge 不走 builder 主路径 |
| server_notify | `0x0c475421` | 高 | 双份分辨：此为 notification（日志字符串），`0x0c4754cd` 为 indication；bridge 不调用 |
| server_short | `0x0c4768f5` | 高 | |
| ipc67_start / ipc68_stop | `0x0c46bf61` / `0x0c46c005` | 高 | IPC67/68 不变 |
| stock cb 表 | `0x20083780` | 高 | bttool reg 调用确认，0x28 |
| adv stock opaque | `0x20083a0c` | 高 | |
| adv manager / sentinel | `0x200bd9b4` / `0x200bd9bc,c0` | 高 | alive 检查 |
| instance server 链表 | **+0xcc** | 高 | 手环 10 +0xac；server dispatcher 事件 303–313 |

源 element 56 B 布局与手环 10 **完全一致**（handle/type/uuid16/
attr/props/perm@+0x20/flag/handlers/len/val），svc/reg_obj 字段
不变。**adv 参数 type 字节在 +6**（bridge `pm[6]=5`，其余字节
为 0 未证，含 tx-power/flags）。disconnect 回调 peer 比 connect
早 4 B，bridge 不再用 disconnect peer 覆盖记录（notify/邮箱用
connect/write peer）。未证：IPC139 bluetoothd 侧 handler
trampoline 安装未追踪，handler-backed read/write 在 q66 start
路径上不能宣称已证——真机判读点是广播后手机/对端写入与邮箱读。

### 3.3 app 注册 / Lua 页面 / 小组件 / 拉起

| 函数/全局 | 地址 | 置信 | 备注 |
|---|---|---|---|
| quickapp_register_app | `0x0c58d531` | 高 | `(id, appinfo 0x24)` 不变 |
| 框架表 | `0x20084ec4` | 高 | lookup `[[table+0x1c]+4](id)`；widget total u16 @table+0x0e |
| app ID 计数器 | `0x2008a0ac` | 高 | u16 自增 |
| page 五槽 | +0x4c/50/5c/64/68 | 高 | 偏移不变；stock 回调 `0x0c590575/139/1f1/2c1/ce1` 作指纹 |
| InstalledApp 字段 | package0/icon0x80/verName0xc0/verCode0x100/fp0x10c/names0x130/134 | 高 | 与手环 10 相同，总尺寸 ≥0x138 |
| lua_page_obj | `0x0c38310b` | 高 | |
| lua_page_prepare | `0x0c4fc59d` | 高 | |
| lua_page_size | `0x0c38cb65` | 高 | |
| Lua state 全局 | `0x200c3680` | 高 | |
| ctx 回调对 | `0x0c6c7d99 / 0x0c6c65ad` | 高 | stock ctx={obj,cb1,cb2,arg} |
| register_widgets | `0x0c6ae1a9` | 高 | 直接调用；框架表槽未定位，不沿用手环 10 table+0x34 |
| navigate_app | `0x0c6a4ee9` | 高 | action 0x2c，+6 id，+8 priority 1 |
| fw_open/write/close | `0x0c342c99/0x0c3404cf/0x0c3382c9` | 高 | boot.log 标记 |

q66 **没有独立 miwear_lua_run / lua_page_init**：stock 顺序
obj→prepare→size(212,520)，Lua 执行序列内联在
render_file_create（`0x0c6ccb7d`）。bridge `lua_run_q66` 按手环 10
miwear_lua_run 逐调用复刻内联序列：thread create `0x0c70a119` →
runctx zalloc(0x70)（+0 thread/+4 state/+0x60 ctx[0]）→ push
closure `0x0c709d8f(thread,0x0c6db181,0)` → pushstring path
`0x0c7092d1`（pmain 内部 loadfile）→ pushlightuserdata state/ctx
`0x0c70935b` → pcall `0x0c709755(thread,3,1,0,0,0)` → toboolean
`0x0c70913f(thread,-1)`；成功置 runctx+0x68=`0x0c6c65c5`，失败
l_message `0x0c6d9611` + free runctx `0x0c8fadad`。与手环 10
逐段对应（高置信），真机未证。不直接调用 render_file_create
（表盘资源渲染函数，路径由资源表拼成，无法指向 /data/bandchat）。
page 结果槽未定位（证据指向 ctx），bridge 不写手环 10 的
page+0x3c，也不写 stock ctx+0x30；runctx 分 app/widget 存 State，
destroy 按 q66 render 释放形态清理（reparent `0x0c38a1b5`/
parent `0x0c4fc30d`/clear flag `0x0c37a171`/free，清槽，
boot.log D1/D2、W9）。resume/pause 仍 noop，pageOnResume/Pause
hook 未接（中置信，待真机）。widget create 的 parent/sub 形态与
tile 尺寸未独立证实，沿用手环 10 (a,parent,sub)+212×520，
ctx[3]=0，实验性单独判读。

小组件（实验性）：header 槽 **app+0x3c**（构造为 0，无手环 10
flash 回调占槽问题，未知形状仍拒绝）；stub package 在 **stub+0x0c**
（手环 10 +8）；描述符 **d0 = app_id<<16**（低半 0，照搬手环 10
type3/style0x12 会被 home byte0 过滤）；其余字段偏移同手环 10；
header `{u16 count, pad, hashmap, desc*…}`。Unicorn 验证见 §4。
注意固件 append 时 total 增加的是新 header count（非增量），bridge
只在 fresh（header=0）注册并校验 total+1，幂等路径先查 widget_id。

### 3.4 堆 / MPU / cache / 运行时

| 项 | 值 | 置信 | 备注 |
|---|---|---|---|
| umem 槽/描述符 | `0x200b2660` / `0x3c356b40` | 高 | |
| umem heap_start/end | `0x3c356ca8` / `0x3cfefdf8` | 高 | 描述符+0x168（手环 10 +0x178）；独占顶 `0x3cfefe00` |
| zalloc/mm_malloc | `0x0c3513e9` / `0x0c351725` | 高 | umem |
| sram_malloc/zalloc | `0x0c350749` / `0x0c350e79` | 高 | SRAM 槽 `0x200b0298` |
| release/delay_us | `0x0c34cd2d` / `0x0c34cc3d` | 高 | |
| spawn_attr_init/task_spawn | `0x0c3496e9` / `0x0c8ca931` | 高 | TCB 0x258；attr 用法同手环 10 |
| MPU bitmap | `0x200f4ff8`，期望 `0x0f` | 高/中 | boot 表同手环 10 + 一动态区；后续 alloc 可能加位，loader 报 MPU-OWN |
| MPU_CTRL=5 / MAIR0=0x00447722 | 期望值 | **未证** | loader 分别以 MPU-CTRL/MAIR0 码停下拍照判读，不静默猜 |
| clean_d / invalidate_i | `0x0c940165` / `0x0c0c1801` | 高 | **r0 选控制器** 0=0x07ffa000、1=0x07ffc000、其它 no-op；bridge 双调，loader 用 profile cache_sync 内部无参入口 |
| barrier | `0x0c0ce677` | 高 | dsb/isb/bx lr |
| exec 别名 `(code-0x20000000)\|1` | 沿用手环 10 | **中，未证** | umem 仍 0x3c…、MPU 表相同、cache 控制器相同；早期表有 xor 0x04000000 别名对，消费者未追踪。关键真机判读点 |

loader 指纹：abi 内 56 个 FW 地址 + 3 个 cache span，安装时逐字
核对（FPRINT-… 码）；固件版本核对 `ro.build.version=4.100.211`；
target `xiaomi-band-11-4.100.211`。绝不写 apps.json/home.db
（包内 grep 0 命中，测试断言）。

## 4. 测试（模拟 ≠ 真机）

- `tests/package-q66.py` 3 项过：容器 repack 清零/AOD count/
  预览清零、建成包大小/SHA 与 manifest 一致、face ID、Lua 回读
  等于 main.lua、无 apps.json/home.db/CoolApk/cleaner、含实验性/
  q66 target/4.100.211、无手环 10 target、地址表一致性
  （56 地址在固件内+Thumb 位、profile/bridge 常量一致、无手环 10
  框架常量残留）。
- `tests/q66-unicorn.py` 8 项过（真固件函数体，模型化分配器/
  dispatch/lookup/memcpy veneer）：clean/invalidate 选择器语义与
  内部无参入口忽略 r0、barrier 返回、register_widgets fresh
  注册（header/count/total/desc）与 append realloc header（非
  flash 指针）、start_worker IPC139 元素打包（wire 0x24 布局
  逐字段、msg 头、list-add）。
- 现有 Lua 套件过：chat 71、session 254、ime 89、display 780、
  transport 20、layout-beta28 109、chat-entry-beta21 80、
  widget-beta24 20（断言已改实验性）、widget-beta29 22、
  widget-beta30 39、widget-beta31 23、widget-beta33 18、
  p2b-install 208、release 208、stability-beta20 76。
- o66 回归：beta.33 重建 payload 逐字节相同；main.lua 仅实验性
  标注 + SHELL_CRC 差异。
- 未跑 Unicorn：quickapp_register_app 全路径、Lua 内联序列、
  scan/connect 全链（需 bluetoothd 模型）；这些靠静态证据 +
  真机分步判读，不宣称已证。

## 5. 与 beta.33 的差异（连接路径钉住）

不变：direct TX h62/CCCD h63、CCCD 直写+回读+本地 arm 串行、
accept 重试、邮箱轮询兜底、协议/好友/历史/IME/UI、小组件
op39/op40 延时拉起逻辑、boot.log 标记。差异仅 q66 适配层：
地址/IPC、scan 参数与 12 B 头归一化、connect 地址类型 0xff、
get_attribute 28 B 转换、instance+0xcc、cb/opaque/sentinel RAM
地址、adv type@+6、disconnect peer 不覆盖、umem 界、cache 双
控制器、app 框架表/计数器/五槽指纹、Lua 内联序列复刻（无 init）、
widget 槽+0x3c/stub+0x0c/d0、navigate 地址、loader target/版本/
指纹/MPU 期望、容器 repack、版本 1.0.0、实验性标注。

## 6. 真机判读卡（备用手环 11 先，一步不过停步拍照）

0. 先装原样手环 11 Lua 表盘模板，验证 4.100.211 Lua 表盘入口与
   预览，再删除。
1. 备用环重启、充电、断手机蓝牙；装本包，同步完成不卡 100%/
   不黑屏重启；预览可能空白，能选并显示安装器即过，拍照记录。
2. 点安装到应用列表：成功（含 WIDGET 码）或拍错误码原文
   （TARGET/FW-VERSION/FPRINT/MPU-CTRL/MAIR0/MPU-OWN/CACHE/
   UMEM/MAILBOX/NATIVE-RC），不要反复重试。
3. 应用列表打开环聊进好友列表；设置页版本 1.0.0、作者酷安：Chengp。
4. 单环广播显示配对码；手机 nRF Connect 看到 BandChat（…c4d5）。
5. 双环都装、都重启：左广播右输码，双向昵称/已连接，各发一句
   对方收到变已达；只通一向记清方向与计数。
6. 实验性小组件单独判：系统添加列表有环聊→添加显示好友→点好友
   约 1 秒直达聊天不重启；重启后空白则打开环聊/重跑安装器恢复，
   仍空白删了重加。失败拍 WIDGET 码。

## 7. 未证与风险

- 全部真机行为未证：Lua 表盘 io/os 权限（4.100.211）、exec 别名、
  MPU_CTRL/MAIR0 期望、scan 参数等价、get_attribute 未知字节
  +4..7（短 UUID 信息可能丢失，需已知服务/特征/CCCD 核对）、
  IPC139 trampoline、adv 参数其余零字节、app 注册/page 指纹、
  Lua 内联序列、widget d0/home 过滤、navigate 线程亲和、
  预览清零与 append 偏移、包 1.30 MB 同步与存储。
- dispatcher B（事件 341–346，instance+0xa8）是另一 profile
  分发器，非 GATT server；server 回调走 303–313。disconnect peer
  偏移差异已用不覆盖规避，真机若 peer 异常先看 connect/write。
- 群聊多连接、熄屏驻留、长连接稳定性：与手环 10 同样未证。
- 若安装器以 MPU/MAIR0/MAILBOX 码停下，那是设计内的判读点，
  不是砖：重启恢复，拍照回报后再调整期望值/别名，不要强行重试。
