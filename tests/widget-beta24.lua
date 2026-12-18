-- beta.24 widget stale-jump regression test.
-- Morning audit 2026-12-18 found three ways widget.txt could
-- mis-jump the next app open into a chat: the legacy
-- snapshot button wrote every friend name, the in-app widget
-- page friend tap wrote the name and also entered chat, and
-- a %-containing nickname never matched (friends.txt stores
-- it escaped, the widget displayed/wrote it escaped, the app
-- compared unescaped). beta.24 removes the button, writes
-- nothing from the in-app page, clears widget.txt at
-- install, and %-escapes the widget.txt name end to end.
-- Run: lua5.4 tests/widget-beta24.lua
local tests = 0
local function check(v, msg) assert(v, msg); tests = tests + 1 end
os.execute('mkdir -p /data/bandchat /tmp/o66-native-ble-lock')
local of = io.open('/tmp/o66-native-ble-lock/owner', 'wb')
of:write('3c800000 00001234 1000\n'); of:close()
-- Friend whose nickname contains %: stored escaped, as
-- chat.lua friends_save writes it.
local ff = io.open('/data/bandchat/friends.txt', 'wb')
ff:write('AA:BB:CC:DD:EE:92\t100%25环\t2154\t你好\n'
  .. 'AA:BB:CC:DD:EE:93\t小环\t2155\t在吗\n')
ff:close()
os.remove('/data/bandchat/session.txt')
os.remove('/data/bandchat/history.txt')
-- A real system-widget tap on that friend (escaped name).
local wf = io.open('/data/bandchat/widget.txt', 'wb')
wf:write('100%25环\n'); wf:close()
local function widget_txt()
  local f = io.open('/data/bandchat/widget.txt', 'rb')
  local raw = f and f:read('*a') or nil
  if f then f:close() end
  return raw
end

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
function lvgl.Timer(props)
  timer = {cb = props.cb}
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
_G.BANDCHAT_VERSION = '1.0.0-beta.26'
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
local function label_of(o)
  for _, c in ipairs(objects) do
    if c.parent == o and c.props.text then return c.props.text end
  end
  return '?'
end
local function click(text)
  for _, o in ipairs(objects) do
    if o.kind == 'object' and o.events[lvgl.EVENT.CLICKED]
       and not o.flags[lvgl.FLAG.HIDDEN]
       and label_of(o):find(text, 1, true) then
      point.x, point.y = 106, 260
      if o.events[lvgl.EVENT.PRESSED] then o.events[lvgl.EVENT.PRESSED]() end
      if o.events[lvgl.EVENT.RELEASED] then o.events[lvgl.EVENT.RELEASED]() end
      o.events[lvgl.EVENT.CLICKED](); return true
    end
  end
  return false
end
local function swipe_right()
  point.x, point.y = 20, 260
  objects[1].events[lvgl.EVENT.PRESSED]()
  point.x, point.y = 140, 266
  objects[1].events[lvgl.EVENT.RELEASED]()
end

-- Startup: escaped widget pick jumps into that friend's
-- chat (beta.23 silently did not match a % nickname) and
-- the pick is consumed exactly once.
check(has('输入消息'), 'widget pick enters chat')
check(has('100%环'), 'chat header shows unescaped nickname')
check(widget_txt() == '', 'widget pick consumed and cleared')
swipe_right()
check(has('小环') and not has('输入消息'), 'swipe back to friend list')
check(widget_txt() == '', 'no stale pick after leaving chat')

-- In-app widget page: no snapshot button, friend tap enters
-- chat and writes nothing (no mis-jump on next open).
local plus = nil
for _, o in ipairs(objects) do
  if o.kind == 'object' and o.events[lvgl.EVENT.CLICKED]
     and not o.flags[lvgl.FLAG.HIDDEN] and label_of(o) == '' then
    plus = o
  end
end
check(plus ~= nil, 'plus capsule present')
point.x, point.y = 106, 464
plus.events[lvgl.EVENT.PRESSED](); plus.events[lvgl.EVENT.RELEASED]()
plus.events[lvgl.EVENT.CLICKED]()
check(click('设置'), 'settings for widget')
check(click('小组件'), 'open widget page from settings')
check(has('注册系统小组件'), 'manual register entry kept')
check(has('beta.34'), 'widget page version beta.34')
check(not has('写入小组件数据'), 'snapshot button removed')
check(click('100%环'), 'tap friend on widget page')
check(has('输入消息'), 'widget page tap enters chat')
check(widget_txt() == '', 'in-app tap writes no widget pick')

-- The real system-widget script, extracted from p2b_main:
-- displays the unescaped name, writes the escaped pick.
local srcf = io.open('lua/p2b_main.lua', 'rb')
local src = srcf:read('*a'); srcf:close()
check(not src:find('写入小组件数据', 1, true),
  'snapshot label gone from source')
local widget_src = src:match('local WIDGET_SRC=%[=%[(.-)%]=%]')
check(widget_src ~= nil, 'widget script extractable')
local ff2 = io.open('/data/bandchat/friends.txt', 'wb')
ff2:write('AA:BB:CC:DD:EE:92\t100%25环\t2154\t你好\n')
ff2:close()
os.remove('/data/bandchat/widget.txt')
local wobjects = {}
-- beta.29: the fake exposes ONLY the luavgl binding the app
-- shell proves on hardware (set/onevent/flags). The old fake
-- invented C-style set_pos/add_event_cb and false-passed;
-- hardware tracebacked on set_pos nil (2026-12-19 photo).
local wlvgl = {FLAG = {SCROLLABLE = 1, CLICKABLE = 2},
  EVENT = {CLICKED = 1}, ALIGN = {TOP_LEFT = 2}}
function wlvgl.HOR_RES() return 212 end
function wlvgl.VER_RES() return 520 end
function wlvgl.OPA(n) return n end
function wlvgl.Font(_, size) return size end
local function wobject(parent, props, kind)
  local o = {parent = parent, props = props, kind = kind, cbs = {}}
  function o:set(v) for k, val in pairs(v) do self.props[k] = val end end
  function o:clear_flag() end
  function o:add_flag() end
  function o:onevent(ev, fn) self.cbs[ev] = fn end
  wobjects[#wobjects + 1] = o
  return o
end
function wlvgl.Object(parent, props) return wobject(parent, props, 'object') end
function wlvgl.Label(parent, props) return wobject(parent, props, 'label') end
package.loaded.lvgl = wlvgl
local chunk = assert(load(widget_src, 'widget.lua'))
chunk()
package.loaded.lvgl = lvgl
local shown, card = {}, nil
for _, o in ipairs(wobjects) do
  if o.kind == 'label' then shown[#shown + 1] = o.props.text end
  if o.kind == 'object' and o.cbs[1] then card = o end
end
local shown_text = table.concat(shown, '\n')
check(shown_text:find('100%环', 1, true) ~= nil,
  'widget tile shows unescaped nickname')
check(shown_text:find('100%25环', 1, true) == nil,
  'widget tile does not show escaped nickname')
check(card ~= nil, 'widget friend card clickable')
card.cbs[1]()
check(widget_txt() == '100%25环\n',
  'widget tap writes escaped pick the app can match')

print('widget-beta24: ' .. tests .. ' checks passed')
