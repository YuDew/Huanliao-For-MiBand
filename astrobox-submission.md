# 环聊 AstroBox 官方源提交准备

资源仓库：https://github.com/YuDew/Huanliao-For-MiBand（公开，GPL-3.0）
版本：1.0.0-beta.6（公开测试版）

## 资源 id 构成

`979867680101`（12 位占位，最终以官方源审核分配/确认为准）

- `9798`：表盘资源前缀
- `6768`：作者标识，取 Chengp 前两字母 Ch 的 ASCII 码（C=67，h=104→取后两位 68，拼为 6768）
- `01`：系列号（环聊为作者第 1 个系列）
- `01`：分支号（主分支）

## index_v2.csv 待加行

字段：`id,name,restype,repo_owner,repo_name,repo_commit_hash,icon,cover,tags,device_vendors,devices,paid_type`

```csv
979867680101,环聊,watchface,YuDew,Huanliao-For-MiBand,<REPO_COMMIT_HASH>,icon.png,cover.png,聊天,xiaomi,xmb10,
```

注意：

- `<REPO_COMMIT_HASH>`：把 manifest_v2.json、icon.png、cover.png、preview1.png、preview2.png 和安装包 .bin 上传到资源仓库后，填该次提交的完整 commit hash。
- `tags`、`device_vendors` 的取值与分隔符请对照官方源 index_v2.csv 现有行核对后再提交（此处 tags=聊天、device_vendors=xiaomi 为拟填值）。
- `paid_type` 留空 = 免费。
- `devices=xmb10`（小米手环 10）。

## 资源仓库根目录文件清单

- `manifest_v2.json` — 资源清单（id/restype/name/description/preview/icon/cover/author/links/downloads.xmb10）
- `icon.png` — 192×192 图标
- `cover.png` — 1200×800 头图（3:2）
- `preview1.png` / `preview2.png` — 900×1200 界面示意图（已标注「界面示意」）
- `o66cn-3.1.33-huanliao-1.0.0-beta.6.bin` — 安装包表盘（3,009,253 字节，SHA-256 `574c668ada6a59bea28629bf84204708dbada21b5445dff3e1c6b206939a3457`）

## PR 标题草稿

```
新增表盘资源：环聊（小米手环10 无手机蓝牙聊天）1.0.0-beta.6
```

## PR 正文草稿

```markdown
## 资源信息

- 名称：环聊（HuanLiao）
- 类型：表盘（watchface，表盘负责安装，聊天在应用列表 app 内）
- 设备：小米手环 10（xmb10），仅固件 3.1.33
- 版本：1.0.0-beta.6（公开测试版，免费）
- 作者：CoolApk@Chengp
- 资源仓库：https://github.com/YuDew/Huanliao-For-MiBand
- 源码与许可证：同仓库，GNU GPL-3.0 全文见仓库 LICENSE

## 功能

无需手机即可手环对手环蓝牙聊天：4 位配对码配对一次，好友列表点开直连；
1 对 1 聊天、好友列表、聊天记录保存（用户分区）、昵称自定义、删除记录、
中英文输入法（九宫格拼音 + 英文键盘）；支持手机连接模式（BLE 工具互发文本）。

## 安装方法

用 AstroBox 安装本表盘，打开表盘点「安装到应用列表」等进度走完，
再去应用列表打开「环聊」。

## 实现方式与权限说明（请审核留意）

官方 JS 蓝牙 API 在手环 10 上不可用，本资源表盘 Lua 加载一个原生驻留载荷
（源码 native/，C 编写，GPL-3.0 开源可审），由驻留实现 BLE 广播/GATT
服务与客户端连接，并在应用列表内存中注册「环聊」入口（不写 apps.json）。
聊天数据只存本机用户分区，不联网、不收集个人信息。
蓝牙广播名保留 BandChat 作发现兼容标识。

## 已知限制（已写入资源描述）

- 仅适配固件 3.1.33，其他固件请勿安装；
- 重启后 app 入口消失，需回表盘重新安装（记录与好友不丢）；
- 双环互通与群聊多台同时连接尚未完成真机证明，群聊为基础框架；
- 公开测试版，建议先在备用手环测试。

## 清单

- [x] 资源仓库根目录含 manifest_v2.json、icon.png（192×192）、cover.png（1200×800）、preview 图与安装包
- [x] index_v2.csv 已追加一行，repo_commit_hash 指向含上述文件的提交
- [x] 免费资源，paid_type 留空
```
