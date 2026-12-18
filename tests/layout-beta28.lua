-- beta.28: bottom 输入消息 capsule (no input box/快捷语 row),
-- phrases fused into IME, pixel-smooth scroll + inertia,
-- menu 添加好友/群聊/设置, widget in settings, author 酷安.
-- Run: lua5.4 tests/layout-beta28.lua
local tests = 0
local function check(v, msg) assert(v, msg); tests = tests + 1 end
os.execute('mkdir -p /data/bandchat /tmp/o66-native-ble-lock')
local of = io.open('/tmp/o66-native-ble-lock/owner', 'wb')
of:write('3c800000 00001234 1000\n'); of:close()
-- Seed two friends (one legacy phone, one band) like hardware.
local ff = io.open('/data/bandchat/friends.txt', 'wb')
ff:write('phone\t手机\t0001\t好的\nAA:BB:CC:DD:EE:92\t小环\t2154\t你好\nname:旧友\t旧友\t\t\n')
ff:close()
local sf0 = io.open('/data/bandchat/session.txt', 'wb')
sf0:write('role=client\nfriend_addr=AA:BB:CC:DD:EE:92\npaired_name=小环\n')
sf0:close()
local hf = io.open('/data/bandchat/history.txt', 'wb')
hf:write('meta\t13\t猫猫\n')
for i = 1, 12 do
  hf:write((i % 2 == 0 and 'me' or 'peer') .. '\tsent\t' .. i
    .. '\tmsg' .. i .. '\n')
end
hf:close()

local objects = {}
local point = {x = 0, y = 0}
local lvgl = {FLAG = {SCROLLABLE = 1, CLICKABLE = 2, HIDDEN = 3,
    GESTURE_BUBBLE = 4},
  EVENT = {CLICKED = 1, DELETE = 2, SCREEN_UNLOADED = 3,
    SCREEN_LOADED = 4, PRESSED = 5, PRESSING = 6, RELEASED = 7,
    PRESS_LOST = 8, GESTURE = 9},
  ALIGN = {TOP_MID = 1, TOP_LEFT = 2, CENTER = 3}}
function lvgl.HOR_RES() return 212 end
function lvgl.VER_RES() return 520 end
function lvgl.OPA(n) return n end
function lvgl.Font(_, size) return size end
lvgl.indev = {get_act = function()
  return {get_point = function() return point.x, point.y end,
          get_gesture_dir = function() return 2 end}
end}
local function object(parent, props, kind)
  local o = {parent = parent, props = props, events = {},
             flags = {}, kind = kind}
  function o:set(v) for k, val in pairs(v) do self.props[k] = val end end
  function o:clear_flag(f) self.flags[f] = nil end
  function o:add_flag(f) self.flags[f] = true end
  function o:onevent(e, fn) self.events[e] = fn end
  objects[#objects + 1] = o
  return o
end
function lvgl.Object(parent, props) return object(parent, props, 'object') end
function lvgl.Label(parent, props) return object(parent, props, 'label') end
local timer
local timers = {}
function lvgl.Timer(props)
  timer = {cb = props.cb, period = props.period}
  timers[#timers + 1] = timer
  function timer:pause() end
  function timer:resume() end
  function timer:delete() end
  return timer
end

local function fake_transport()
  local t = {closed = false, pending = nil, status = 0,
             completed = nil, sent = {}, srv = {}, app = {}}
  for i = 1, 62 do t.srv[i] = 0 end
  for i = 1, 14 do t.app[i] = 0 end
  function t.start() t.started = true end
  function t.send(op) t.sent[#t.sent + 1] = op; t.pending = {op = op}
    return #t.sent end
  function t.poll()
    local r = {status = t.status, completed = t.completed}
    if t.completed then t.completed = nil; t.pending = nil end
    return r
  end
  function t.peek(offset, count)
    if offset == 776 then return t.srv end
    if offset == 18872 then return t.app end
    error('unexpected peek ' .. offset)
  end
  function t.close() t.closed = true end
  function t.suspend() end
  function t.resume() end
  return t
end
local BLE = {made = {}}
function BLE.new()
  local t = fake_transport(); BLE.made[#BLE.made + 1] = t; return t
end
_G.native, _G.profile, _G.image, _G.BLE =
  {}, {image_crc = 0x1234, image_size = 1000},
  function() return string.rep('x', 1000) end, BLE
_G.APP_SHELL_SRC = '-- shell\n'
_G.BANDCHAT_APP_MODE = true
_G.BANDCHAT_RELEASE = true
_G.BANDCHAT_VERSION = '1.0.0-beta.28'
_G.P = dofile('lua/protocol.lua')
_G.Session = dofile('lua/session.lua')
_G.Chat = dofile('lua/chat.lua')
_G.Ime = dofile('lua/ime.lua')
package.loaded.lvgl = lvgl
local _require = require
require = function(n) if n == 'lvgl' then return lvgl end
  return _require(n) end
dofile('lua/p2b_main.lua')
require = _require

local function visible_text()
  local out = {}
  for _, o in ipairs(objects) do
    if o.kind == 'label' and not o.flags[lvgl.FLAG.HIDDEN]
       and not (o.parent and o.parent.flags[lvgl.FLAG.HIDDEN])
       and o.props.text and o.props.text ~= '' then
      out[#out + 1] = o.props.text
    end
  end
  return table.concat(out, '\n')
end
local function has(t) return visible_text():find(t, 1, true) ~= nil end

-- Every decorative object must have CLICKABLE explicitly
-- cleared, or it can swallow taps on hardware.
for _, o in ipairs(objects) do
  if o.kind == 'label' then
    check(o.flags[lvgl.FLAG.CLICKABLE] == nil,
      'label not clickable: ' .. tostring(o.props.text))
  end
end

local function abs_rect(o)
  local a = o.props.align
  if not a or not o.props.w or not o.props.h then return nil end
  local x, y = a.x_ofs or 0, a.y_ofs or 0
  if o.parent and o.parent ~= objects[1] then
    local pr = abs_rect(o.parent)
    if pr then x, y = x + pr.x, y + pr.y end
  end
  return {x = x, y = y, w = o.props.w, h = o.props.h}
end
local function shown(o)
  if o.flags[lvgl.FLAG.HIDDEN] then return false end
  if o.parent and o.parent ~= objects[1] then return shown(o.parent) end
  return true
end
-- LVGL-style hit test: topmost (latest-created) shown object
-- containing the point; non-clickable objects are skipped,
-- a clickable object without a CLICKED handler swallows.
local function tap_at(x, y)
  point.x, point.y = x, y
  local hit = nil
  for _, o in ipairs(objects) do
    if o ~= objects[1] and shown(o) then
      local r = abs_rect(o)
      if r and x >= r.x and x < r.x + r.w
         and y >= r.y and y < r.y + r.h
         and o.flags[lvgl.FLAG.CLICKABLE] then
        hit = o
      end
    end
  end
  check(hit ~= nil, 'tap hits something at ' .. x .. ',' .. y)
  check(hit.events[lvgl.EVENT.CLICKED] ~= nil,
    'topmost clickable has handler (not a swallowing label)')
  if hit.events[lvgl.EVENT.PRESSED] then hit.events[lvgl.EVENT.PRESSED]() end
  if hit.events[lvgl.EVENT.RELEASED] then hit.events[lvgl.EVENT.RELEASED]() end
  hit.events[lvgl.EVENT.CLICKED]()
end
local function swipe_right()
  point.x, point.y = 20, 260
  objects[1].events[lvgl.EVENT.PRESSED]()
  point.x, point.y = 140, 266
  objects[1].events[lvgl.EVENT.RELEASED]()
end

check(has('环聊') and has('小环'), 'home lists friend')
tap_at(40, 207) -- 小环 band friend card
check(has('输入消息') and not has('快捷语') and not has('发送')
  and not has('输入消息…'), 'chat bottom is 输入消息 only')
check(has('历史12条') and not has('订'), 'diag trimmed to history+one counter')
-- Bottom capsule: full width, big, labelled 输入消息.
local btn_rect
for _, o in ipairs(objects) do
  if o.kind == 'label' and o.props.text == '输入消息' and shown(o) then
    btn_rect = abs_rect(o.parent)
  end
end
check(btn_rect and btn_rect.y >= 400 and btn_rect.h >= 48
  and btn_rect.w >= 170, '输入消息 is big bottom capsule')
check(has('msg12') and has('msg7'), 'latest history visible in taller viewport')
local function bubble_y(txt)
  for _, o in ipairs(objects) do
    if o.kind == 'label' and o.props.text and o.props.text:sub(1,#txt)==txt and shown(o) then
      local r = abs_rect(o.parent); if r then return r.y end
    end
  end
end
local y0 = bubble_y('msg9')
-- Follow-finger drag: PRESSING moves bubbles pixel-by-pixel.
point.x, point.y = 106, 200
objects[1].events[lvgl.EVENT.PRESSED]()
point.x, point.y = 108, 230
objects[1].events[lvgl.EVENT.PRESSING]()
local y1 = bubble_y('msg9')
check(y1 and y0 and y1 - y0 == 30, 'drag follows finger 30px (not per-message)')
point.x, point.y = 108, 260
objects[1].events[lvgl.EVENT.PRESSING]()
point.x, point.y = 108, 290
objects[1].events[lvgl.EVENT.PRESSING]()
objects[1].events[lvgl.EVENT.RELEASED]()
-- Inertia: a 33ms fling timer exists and keeps moving.
local fling
for _, t in ipairs(timers) do if t.period == 33 then fling = t end end
check(fling ~= nil, 'inertia timer created')
local y2 = bubble_y('msg9')
fling.cb(); fling.cb()
local y3 = bubble_y('msg9')
check(y2 and y3 and y3 > y2, 'inertia keeps scrolling after release')
for _ = 1, 200 do fling.cb() end
check(has('msg1'), 'scroll clamps at oldest history')
-- Right swipe still backs out one level.
swipe_right(); timer.cb()
check(has('小环') and has('环聊') and not has('输入消息'),
  'right swipe backs to friend list')
local function tap_plus()
  local plus
  for _, o in ipairs(objects) do
    if o.kind == 'object' and o.events[lvgl.EVENT.CLICKED]
       and not o.flags[lvgl.FLAG.HIDDEN]
       and o.props.w == 127 and o.props.h == 64 then plus = o end
  end
  check(plus ~= nil, 'plus capsule present')
  -- beta.29 alarm-page size: ~60% width, 64 high, centred,
  -- bottom y424..488, full-pill radius, drawn + bars scaled.
  check(plus.props.align.x_ofs == 42
    and plus.props.align.y_ofs == 424
    and plus.props.radius == 32, 'plus capsule geometry')
  local bars = 0
  for _, o in ipairs(objects) do
    if o.kind == 'object' and not o.flags[lvgl.FLAG.HIDDEN]
       and ((o.props.w == 36 and o.props.h == 8)
         or (o.props.w == 8 and o.props.h == 36)) then
      bars = bars + 1
      check(o.flags[lvgl.FLAG.CLICKABLE] == nil, 'plus bar not clickable')
    end
  end
  check(bars == 2, 'plus bars scaled')
  point.x, point.y = 106, 456
  plus.events[lvgl.EVENT.PRESSED](); plus.events[lvgl.EVENT.RELEASED]()
  plus.events[lvgl.EVENT.CLICKED](); timer.cb()
end
-- Menu order: 添加好友 / 群聊 / 设置, no 小组件 row.
tap_plus()
check(has('添加好友') and has('群聊') and has('设置')
  and not has('小组件'), 'menu rows, widget not in menu')
local function label_y(txt)
  for _, o in ipairs(objects) do
    if o.kind == 'label' and o.props.text and o.props.text:sub(1,#txt)==txt and shown(o) then
      local r = abs_rect(o.parent); if r then return r.y end
    end
  end
end
check(label_y('添加好友') < label_y('群聊')
  and label_y('群聊') < label_y('设置'), 'menu order add/group/settings')
tap_at(106, label_y('群聊') + 20)
check(has('成员') or has('进群聊天'), 'group page from menu')
swipe_right(); timer.cb()
tap_at(106, label_y('设置') + 20)
check(has('小组件') and has('酷安：Chengp')
  and has('1.0.0-beta.28') and has('阶段'),
  'settings: widget inside, version+author+stage')
check(not has('CoolApk'), 'no CoolApk text')
tap_at(60, label_y('小组件') + 16)
check(has('注册系统小组件'), 'widget page from settings')
swipe_right(); timer.cb()
swipe_right(); timer.cb()
swipe_right(); timer.cb()
-- IME phrases fused: chips send directly; composing hides them.
tap_at(40, 207)
tap_at(106, 446)
check(has('你好') and has('好的') and has('6 mno'),
  'phrase chips on input page')
tap_at(139, 143) -- 好的 chip
check(has('输入消息') and has('好的'), 'phrase chip sends, back to chat')
tap_at(106, 446)
tap_at(106, 229) -- 6 mno
check(not has('好的'), 'chips hidden while composing')

print('layout-beta28: ' .. tests .. ' checks passed')
