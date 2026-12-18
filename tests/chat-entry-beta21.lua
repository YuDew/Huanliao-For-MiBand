-- beta.21 chat-entry regression (hardware: beta.19 tap friend
-- name cannot enter chat). Hit-tests like LVGL: topmost object
-- at tap point wins; seeds stuck silent client restore +
-- legacy residue friend. Run: lua5.4 tests/chat-entry-beta21.lua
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
os.remove('/data/bandchat/history.txt')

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
_G.BANDCHAT_VERSION = '1.0.0-beta.21'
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

check(has('环聊') and has('小环') and has('手机') and has('旧友'),
  'home lists all friend kinds')
-- Tap ON THE NAME TEXT of each card (x=40 is inside the child
-- label), with silent restore still pending (timer not run).
tap_at(40, 141) -- 手机 legacy phone friend
check(has('输入消息'), 'phone friend tap enters chat')
swipe_right()
check(has('小环') and has('旧友'), 'swipe back to friend list')
tap_at(40, 207) -- 小环 band friend
check(has('输入消息'), 'band friend tap enters chat')
swipe_right()
check(has('旧友'), 'swipe back again')
tap_at(40, 273) -- 旧友 name: residue record
check(has('输入消息'), 'residue friend tap enters chat')
swipe_right()
check(has('环聊'), 'back home after residue chat')

print('chat-entry-beta21: ' .. tests .. ' checks passed')
