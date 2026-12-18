# 环聊协议

作者：CoolApk@Chengp。适配小米手环 10 / 固件 3.1.33。
beta.9 起移除手机连接入口；底层裸文本写入兼容保留
（非协议帧的 UTF-8 写入仍显示为对方气泡），但不再有
手机模式 UI，裸文本不校验配对码。

## BLE 服务

- 广播名：`BandChat`（发现兼容标识，应用名为「环聊」）
- 广播包含完整 128 位服务 UUID 列表 + 短名 `BandChat`；
  连接端按 UUID 或名字任一识别对方。
- 连接端稳健化（beta.10）：连接前停自身扫描/广播残留；
  连接 12 秒超时后断开清理、重新 attach 再重连（有界 3 次）；
  服务发现超时先同链重发现、再整链重连；已发现主服务但
  枚举卡住时按已知句柄布局（TX=服务范围末尾、CCCD=TX+1）
  兜底订阅。阶段码区分超时（CONN-T/DISC-T/SUB-T）与
  固件错误码（CONN<rc> 等）。
- 主服务 UUID：`a1b2c3d4-e5f6-47ab-8c9d-e0f1a2b3c4d5`
- 特征 UUID：`a1b2c3d4-e5f6-47ab-8c9d-e0f1a2b3c4d6`
  属性 Read / Write / Write Without Response / Notify，
  带 CCCD（`2902`）。读静态值返回 `环聊 hello`。

## 协议帧（手环↔手环 / 未来手机客户端）

帧长 ≤20 字节，适配默认 ATT MTU：

```
'B' 'C' type seq frag total payload[≤13] xor
```

- `xor`：前面所有字节的异或校验。
- type 1：消息分片；2：ack（frag = 被确认分片号）；
  3：hello（payload = 昵称）；4：配对请求
  （payload = `配对码|昵称`）；5：配对接受（payload =
  昵称）；6：群消息分片。
- 长文本按 ≤13 字节、UTF-8 安全分片，最多 8 片。
- 停等确认：逐片等 ack，3 秒超时重发，最多 6 次；
  接收方对每片都回 ack（含重复片），按 seq 去重。
- 广播端接受配对请求时校验屏幕上的 4 位配对码，
  通过后回 type 5 并互记好友，之后免码重连。
- 裸文本写入（非协议帧）显示为对方气泡，属兼容路径，
  不校验配对码。

实现参考：`lua/chat.lua`（分帧/确认/重发/历史/好友/
会话，纯 Lua，host 测试在 `tests/chat-lua.lua`）。
