# 环聊 (HuanLiao)

小米手环 10（固件 3.1.33）无手机蓝牙聊天：表盘负责安装，
聊天在应用列表的「环聊」app 内完成。两只手环通过配对码
配对一次，之后好友列表点开直连；支持 1 对 1 聊天、好友
列表、聊天记录保存、中英文输入法（九宫格拼音 + 英文键盘）。
beta.6 起支持手机连接：添加页点「手机连接」，手机用
nRF Connect 等 BLE 工具连上即可与手环互发文本。

作者：CoolApk@Chengp

> 状态：公开测试版 1.0.0-beta.6。双环互通与群聊多连接
> 仍在真机验证中；重启后 app 入口消失，回表盘重装即可，
> 聊天记录与好友保存在用户分区不丢失。

## 结构

- `lua/` — 表盘安装器与 app 界面/协议/输入法（Lua）
  - `p2b_main.lua` 安装器 + app UI（微信风会话/气泡）
  - `chat.lua` 分帧/确认/重发/历史/好友/会话
  - `ime.lua` 九宫格拼音 + 英文输入法
  - `transport.lua` 与原生驻留的共享内存通道
  - `session.lua` / `protocol.lua` 客户端会话
  - `loader-3.1.33.lua` 原生载荷加载
- `native/` — 原生驻留（C，PIC）：BLE 广播/GATT 服务与
  客户端、应用列表入口注册
- `tools/` — 构建脚本与目标固件指纹
- `tests/` — host 侧 Lua 测试（模拟器 ≠ 真机）
- `assets/` — 图标源图与转换脚本

## 构建

需要自备（不随仓库分发）：目标固件镜像 `vela_ap.bin` 与
原厂表盘容器模板，放入 `firmware/`。工具链：clang/lld
（arm-none-eabi）、lua5.4、python3。

```sh
python3 tools/build.py --app p2b --release --no-obfuscate \
  --version 1.0.0-beta.6 \
  --profile tools/target-profile-3.1.33.json \
  --abi native/abi-3.1.33.h --loader lua/loader-3.1.33.lua \
  --extra-fingerprints tools/extra-fingerprints-3.1.33.json \
  --face-id 000000399921 --title 环聊 \
  --package o66cn-3.1.33-huanliao-1.0.0-beta.6.bin \
  --output dist/release-5
```

## 使用

1. 用 AstroBox 等工具把安装包表盘装到手环（备用设备优先）。
2. 打开表盘，点「安装到应用列表」，等进度条走完。
3. 去应用列表打开「环聊」。
4. 底部三格：好友 / 添加 / 设置。添加页广播端显示配对码，
   连接端在数字键盘输码配对一次即可；之后在好友列表点开
   直连，无需二次配对。设置页可改昵称、删除聊天记录。
5. 手机连接：添加页点「手机连接」显示配对码并广播，手机
   扫描 `BandChat` 连接、订阅特征 `…c4d6` 通知、写入
   UTF-8 文本即可聊天；手机作为好友「手机」保留。协议与
   手机端步骤见 `docs/PROTOCOL.md`。

已知限制：重启后入口消失需回表盘重装；群聊多台同时连接
尚未真机证明；蓝牙广播名保留 `BandChat` 作发现兼容标识。

## 许可证

GNU General Public License v3.0（GPL-3.0），全文见 [LICENSE](LICENSE)。
