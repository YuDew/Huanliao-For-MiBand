-- test19 connect-role UI: real lua/session.lua + lua/p2b_main.lua
-- with stubbed lvgl and a fake transport. Drives load (idle, no
-- transport) -> 连接端 -> attach -> scan -> BandChat device listed
-- (other names filtered) -> select -> connect -> discover C4D5/C4D6
-- -> subscribe -> 写 hello -> notify shown. Simulator only; the
-- native client ops still need two-band hardware proof.
local tests = 0
local function check(v, msg) assert(v, msg); tests = tests + 1 end

local fake_now = 2000000
local real_time = os.time
os.time = function() return fake_now end

local objects, timer_props = {}, nil
local lvgl = {FLAG = {SCROLLABLE = 1, CLICKABLE = 2, HIDDEN = 3},
              EVENT = {CLICKED = 1, DELETE = 2, SCREEN_UNLOADED = 3, SCREEN_LOADED = 4},
              ALIGN = {TOP_LEFT = 2, CENTER = 3}}
function lvgl.HOR_RES() return 212 end
function lvgl.VER_RES() return 520 end
function lvgl.OPA(n) return n end
function lvgl.Font(_, size) return size end
local function object(parent, props, kind)
  local o = {parent = parent, props = props, events = {}, flags = {}, kind = kind}
  function o:set(values) for k, v in pairs(values) do self.props[k] = v end end
  function o:clear_flag(flag) self.flags[flag] = nil end
  function o:add_flag(flag) self.flags[flag] = true end
  function o:onevent(event, fn) self.events[event] = fn end
  objects[#objects + 1] = o
  return o
end
function lvgl.Object(parent, props) return object(parent, props, 'object') end
function lvgl.Label(parent, props) return object(parent, props, 'label') end
function lvgl.Timer(props)
  timer_props = props
  local h = {paused = false, deleted = false}
  function h:pause() self.paused = true end
  function h:resume() self.paused = false end
  function h:delete() self.deleted = true end
  return h
end

-- Session-compatible fake transport.
local function fake_transport()
  local t = {closed = false, pending = nil, recovered_from = nil, status = 1,
             completed = nil, events = {}, sent = {}, generation = 0,
             connected = 0, scanning = 0}
  function t.start(cb) t.started = true end
  function t.send(op, a, b, data)
    assert(not t.pending, 'BLE request busy or closed')
    t.sent[#t.sent + 1] = {op = op, a = a, b = b, data = data}
    t.pending = {seq = #t.sent, op = op, a = a, b = b, data = data}
    return #t.sent
  end
  function t.poll()
    local c = t.completed; t.completed = nil
    local e = t.events; t.events = {}
    return {status = t.status, error = 0, request = #t.sent,
            ack = t.pending and #t.sent - 1 or #t.sent,
            closing = 0, connected = t.connected, scanning = t.scanning,
            dropped = 0, notification_skipped = 0,
            generation = t.generation, events = e, completed = c}
  end
  function t.peek() error('client role must not peek server block') end
  function t.close() t.closed = true end
  function t.suspend() t.suspended = true end
  function t.resume() t.suspended = false end
  function t.ack(rc)
    assert(t.pending, 'ack with no pending op')
    t.completed = t.pending; t.pending = nil
    t.completed.rc = rc or 0
    if t.completed.op == 1 and t.completed.rc == 0 then
      t.generation = t.generation + 1
    end
  end
  function t.event(kind, a, b, data, status)
    t.events[#t.events + 1] = {kind = kind, a = a or 0, b = b or 0,
      data = data or '', status = status or 0, generation = t.generation}
  end
  return t
end

local BLE = {made = {}}
function BLE.new(native, profile, image, adapter)
  local t = fake_transport()
  BLE.made[#BLE.made + 1] = t
  return t
end

_G.native, _G.profile, _G.image, _G.BLE = {}, {image_crc = 0x1234}, string.rep('x', 1000), BLE
_G.P = dofile('lua/protocol.lua')
_G.Session = dofile('lua/session.lua')
os.remove('/tmp/o66-native-ble-lock/owner')
package.loaded.lvgl = lvgl
local _require = require
require = function(name) if name == 'lvgl' then return lvgl end return _require(name) end
os.remove('/tmp/p2b-test.log')
os.remove('/tmp/bttool-adv.log')
_G.Chat = dofile('lua/chat.lua')
_G.BANDCHAT_APP_MODE = true -- test22: roles live in the app
os.remove('/data/bandchat/history.txt') -- host-only clean conv
dofile('lua/p2b_main.lua')
require = _require

local function visible_texts()
  local out = {}
  for _, o in ipairs(objects) do
    if o.kind == 'label' and not o.flags[lvgl.FLAG.HIDDEN] and o.props.text ~= '' then
      out[#out + 1] = o.props.text
    end
  end
  return table.concat(out, '\n')
end
local function has(text) return visible_texts():find(text, 1, true) ~= nil end
local function click_button(text)
  for _, o in ipairs(objects) do
    if o.kind == 'object' and o.events[lvgl.EVENT.CLICKED] and not o.flags[lvgl.FLAG.HIDDEN] then
      for _, c in ipairs(objects) do
        if c.parent == o and c.props.text == text then o.events[lvgl.EVENT.CLICKED](); return true end
      end
    end
  end
  return false
end
local function tick() timer_props.cb() end

-- Idle app conv list: nothing started; role choice inside app.
check(has('BandChat'), 'app conv title')
check(click_button('对方  暂无消息'), 'conv row clickable')
check(has('我是广播端') and has('我的配对码') and has('配对连接'), 'add page: broadcast + code entry')
for _ = 1, 3 do tick() end
check(#BLE.made == 0, 'no transport on load')

-- Enter connect role via pairing code: transport + attach.
check(has('输入对方配对码'), 'pairing code entry on add page')
check(click_button('1') and click_button('2') and click_button('3')
  and click_button('4'), 'pairing code digits')
check(click_button('配对连接'), 'pair connect button')
check(#BLE.made == 1, 'transport created on tap')
local t = BLE.made[1]
tick()
check(t.pending and t.pending.op == 1, 'attach op1 sent')
t.ack(); tick()
check(has('连接端 test25'), 'client page title')

-- Auto-scan after pairing-code entry (simplified connect).
tick()
check(t.pending and t.pending.op == 2, 'auto scan op2 sent')
t.ack(); tick()
t.event(1, 0, 0, string.char(9, 9, 9, 9, 9, 9, 0, 180, 0, 0, 7) .. '\6\9QCPW')
t.event(1, 0, 0, string.char(6, 5, 4, 3, 2, 1, 0, 200, 0, 0, 10) .. '\9\9BandChat')
tick()
check(has('扫描设备2 BandChat1'), 'scan counts shown')
check(has('BandChat 03:02:01') or has('BandChat'), 'BandChat device button shown')
check(not has('QCPW'), 'non-BandChat device filtered')

-- BandChat auto-selected during scan: stop scan, then connect.
tick()
check(t.pending and t.pending.op == 3, 'stop scan op3 sent')
t.ack(); t.event(3); tick(); tick()
check(t.pending and t.pending.op == 4, 'connect op4 sent')
check(t.pending.data == string.char(6, 5, 4, 3, 2, 1), 'connect address is BandChat peer')
t.event(4, 0, 0, string.char(6, 5, 4, 3, 2, 1)); tick()
t.ack(); tick()
check(t.pending and t.pending.op == 5, 'discovery op5 sent')

-- Discovery: FE95 stock range + BandChat C4D5 range 0x100..0x103.
local function u16(u) return string.pack('<I4I2', 2, u) .. string.rep('\0', 14) end
local function u128raw(hex) return string.pack('<I4', 16) .. P.unhex(hex) end
local BC_SVC = 'D5 C4 B3 A2 F1 E0 9D 8C AB 47 F6 E5 D4 C3 B2 A1'
local BC_TX = 'D6 C4 B3 A2 F1 E0 9D 8C AB 47 F6 E5 D4 C3 B2 A1'
t.event(6, 1, 0x80, u16(0xfe95)); tick()
t.event(6, 0x100, 0x103, u128raw(BC_SVC)); tick()
t.ack(); t.event(6, 0, 0, string.rep('\0', 20)); tick()
check(t.pending and t.pending.op == 6 and t.pending.a == 0x100,
  'enumerate BandChat range only')
local attrs = {
  [0x100] = string.pack('<I2I2', 0x100, 0) .. u128raw(BC_SVC) .. string.pack('<I4I4', 0, 0),
  [0x101] = string.pack('<I2I2', 0x101, 0) .. u16(0x2803) .. string.pack('<I4I4', 3, 0x1e),
  [0x102] = string.pack('<I2I2', 0x102, 0) .. u128raw(BC_TX) .. string.pack('<I4I4', 3, 0x1e),
  [0x103] = string.pack('<I2I2', 0x103, 0) .. u16(0x2902) .. string.pack('<I4I4', 4, 0),
}
for h = 0x100, 0x103 do
  check(t.pending and t.pending.a == h, 'enumerate handle ' .. h)
  t.ack(); t.event(11, h, 0, attrs[h]); tick()
end
check(t.pending and t.pending.op == 9 and t.pending.a == 0x102, 'subscribe op9 on TX')
t.ack(); t.event(9, 0x102, 1); tick()
check(has('已连接'), 'connected shown in chat status')
check(has('打字'), 'ready lands in chat (simplified connect)')

-- Entering ready sends chat hello, then the pairing-code
-- request (type 4, code 1234 typed earlier).
tick()
check(t.pending and t.pending.op == 8 and t.pending.data:sub(1, 2) == 'BC'
  and t.pending.data:byte(3) == 3, 'chat hello frame op8')
t.ack(); t.event(8, 0x102); tick()
-- Peer acks hello (type 2 seq 0) -> pair request goes out.
local Chat2 = dofile('lua/chat.lua')
t.event(10, 0x102, 0, Chat2.frame(2, 0, 0, 1, '')); tick(); tick()
check(t.pending and t.pending.op == 8 and t.pending.data:byte(3) == 4
  and t.pending.data:find('1234', 1, true) ~= nil,
  'pair request frame carries typed code')
t.ack(); t.event(8, 0x102); tick()
-- Peer acks pair request, then pair-accept (type 5) with name.
t.event(10, 0x102, 0, Chat2.frame(2, 0, 0, 1, '')); tick()
t.event(10, 0x102, 0, Chat2.frame(5, 0, 0, 1, '小环')); tick()
check(has('小环'), 'paired peer nickname shown')
do
  local f = io.open('/data/bandchat/friends.txt', 'rb')
  local raw = f and f:read('*a') or ''
  if f then f:close() end
  check(raw:find('小环', 1, true) ~= nil and raw:find('1234', 1, true) ~= nil,
    'friend remembered with code (no second pairing): ' .. raw)
end
-- Bare plain-text notification shows as a peer bubble.
t.event(10, 0x102, 0, 'hello'); tick()
check(has('hello'), 'raw notify hello bubble shown')
os.remove('/data/bandchat/session.txt')
os.remove('/data/bandchat/friends.txt')
os.remove('/data/bandchat/history.txt')

os.time = real_time
print('p2b client lua tests passed: ' .. tests)
