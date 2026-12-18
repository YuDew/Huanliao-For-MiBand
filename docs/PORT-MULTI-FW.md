# 环聊多固件适配 — PORT-MULTI-FW.md

Date: 2026-12-18. 只读分析，未刷机、未安装、未发布。模拟/静态分析 ≠ 真机证明。

## 1. 三固件身份

| 文件 | 大小 | SHA-256 | 身份 |
|---|---|---|---|
| `vela_ap_Mi10Nfc.bin` | 7,522,928 | `f8d5e314c6297e43d24078c5dc1f3b7205612d9a49f8d29d2ec45a2f959b9df7` | 与现有 `firmware/vela_ap.bin` **逐字节相同**：Band 10（o66）3.1.33，base `0x0c0a0000` |
| `vela_ap_Mi11.bin` | 12,386,940 | `88b17bc5b6f7942985b59421ff0521ca37d14d51b388f0d8ad1ec2932e61126b` | Band 11（q66）4.100.211 |
| `vela_ap_Mi11Nfc.bin` | 12,386,940 | 同上 | 与 Mi11 **逐字节相同**：同一镜像运行时按 board_id 区分标准/NFC |

Mi11 证据：`ro.build.version=4.100.211`、`ro.build.id=user-4.100.211-cn-202611301900`（2026-11-30 构建）、`miwear.watch.q66cn/q66nfc/q66gl/…`、`Xiaomi Smart Band 11`、M2616B1（标准）/M2617B1（NFC）、best1503 + NuttX/Vela、pill 形屏、lcd_density=320、二进制 (212,520) 尺寸对 18 处 → **屏幕仍 212×520**，UI 网格可复用。flat AP 镜像，base **`0x0c0c0000`**（字面量 `0x0c0a0015→0x0c0c0015` 等、OTA_CODE_OFFSET=0xC0000、16 MB Flash；旧 8 MB），含约 2 MiB 零空洞。Lua 5.4、NSH、bluetoothd、quickapp（238 处字符串，旧 62）、`/data/app/home/home.db` + `layout_v001` + `home_update_widget_list` 均在——系统小组件路径大概率延续，但 `register_widgets` 无符号名（两版皆然）。

## 2. 适配结果

### Mi10 NFC（3.1.33）：已适配，无需新包
固件与现有完全相同，beta.26 包直接适用：
`dist-3.1.33/release-26/o66cn-3.1.33-huanliao-1.0.0-beta.26.bin`，3,351,633 字节，SHA-256 `ab2c81df4b0b7c3ee2d9af73b8ceaef179b4fb02ec940cf18862421bdda6f411`。

### Mi11 / Mi11 NFC（q66 4.100.211）：暂不能出包，卡点明确
代码布局全面重排、无统一平移：beta.26 的 59 条地址指纹在 Mi11 仅 11 条精确命中。掩码指纹搜索结果（地址按 base `0x0c0c0000` 修正）：

| 函数 | Mi11 偏移 | 推定地址 | 置信 |
|---|---|---|---|
| server_short | `0x3b68f4` | `0x0c4768f5` | 高（96B 唯一） |
| write_request | `0x3ab9b4` | `0x0c46b9b5` | 中（BLE 簇互证） |
| notify_ipc137 | `0x3abd2c` | `0x0c46bd2d` | 中 |
| lua_page_size | `0x2ccb64` | `0x0c38cb65` | 中高 |
| lua_page_prepare | `0x43c59c` | `0x0c4fc59d` | 中 |
| zalloc/mm_malloc 候选 | `0x2913e8/0x291724` | — | 低中，不可区分 |
| cache_clean 候选 | `0x880168` | — | 低 |

未定位：dispatch、client 全套（create/connect/discover/read/subscribe/scan）、GATT dispatcher、server enable/builder/notify、advertising IPC67/68、quickapp_register_app、luapp 一线（`luapp`/`com.xiaomi.miwear.lua` 字符串消失，框架可能重构）、register_widgets、send_response、task_spawn、MPU 三函数。RAM 全局全部失效：MPU bitmap `0x200c9970`、umem_slot `0x20093708` 在 Mi11 中 0 处——loader 的 MPU/Umem 路径不能移植。另缺 q66 表盘模板容器（现有模板 o66 设备相关，哈希写死）。

硬凑 profile 出包 = 在未知地址上执行原生代码，重启/砖风险不可接受，故不出包。下一步路径：以 BLE 簇锚点（偏移 `0x3ab9b4–0x3b68f4`）调用图扩散逐个重定位 42 个 ABI 地址 + bridge.c 硬编码常量，逆向 MPU/Umem 新布局，确认 quickapp/luapp 新框架与 register_widgets，取得 q66 表盘模板，再建 profile/abi/loader/extra-fingerprints 五件套并 Unicorn 验证。

## 3. 判读卡
- Band 10 / 10 NFC（3.1.33）：备用机重启装 beta.26，打开环聊、广播、添加小部件列表找环聊（同 RELEASE-BUILD26）。
- Band 11 / 11 NFC：暂无包，不要装 Band 10 的包；等 q66 profile 完成后再按备用机流程判读。
