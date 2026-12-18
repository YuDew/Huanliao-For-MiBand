-- beta.19 layout + interaction regression test.
-- Asserts, per page: visible clickable rectangles do not
-- overlap, stay on screen, bottom bar columns are equal and
-- disjoint; friend tap enters chat; widget page has no
-- probe entry; right-swipe pops exactly one page level.
-- Run: lua5.4 tests/layout-beta19.lua
local tests = 0
local function check(v, msg) assert(v, msg); tests = tests + 1 end
os.execute('mkdir -p /data/bandchat /tmp/o66-native-ble-lock')
local of = io.open('/tmp/o66-native-ble-lock/owner', 'wb')
of:write('3c800000 00001234 1000\n'); of:close()
-- Seed two friends (one legacy phone, one band) like hardware.
local ff = io.open('/data/bandchat/friends.txt', 'wb')
ff:write('phone\t手机\t0001\t好的\nAA:BB:CC:DD:EE:92\t小环\t2154\t你好\n')
ff:close()
os.remove('/data/bandchat/session.txt')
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
_G.BANDCHAT_VERSION = '1.0.0-beta.19'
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
local function rect(o)
  local a = o.props.align
  if not a or not o.props.w or not o.props.h then return nil end
  return {x = a.x_ofs or 0, y = a.y_ofs or 0,
          w = o.props.w, h = o.props.h}
end
local function label_of(o)
  for _, c in ipairs(objects) do
    if c.parent == o and c.props.text then return c.props.text end
  end
  return '?'
end
-- No two visible clickable root objects may overlap; all
-- must lie fully on the 212x520 panel.
local function check_layout(page)
  local rects = {}
  for _, o in ipairs(objects) do
    if o.kind == 'object' and o.parent == objects[1]
       and o.events[lvgl.EVENT.CLICKED]
       and not o.flags[lvgl.FLAG.HIDDEN] then
      local r = rect(o)
      if r then r.name = label_of(o); rects[#rects + 1] = r end
    end
  end
  for i, r in ipairs(rects) do
    check(r.x >= 0 and r.y >= 0 and r.x + r.w <= 212
      and r.y + r.h <= 520,
      page .. ' on-screen ' .. r.name)
    for j = i + 1, #rects do
      local q = rects[j]
      local overlap = r.x < q.x + q.w and q.x < r.x + r.w
        and r.y < q.y + q.h and q.y < r.y + r.h
      check(not overlap, string.format(
        '%s overlap %s(%d,%d,%d,%d) vs %s(%d,%d,%d,%d)',
        page, r.name, r.x, r.y, r.w, r.h,
        q.name, q.x, q.y, q.w, q.h))
    end
  end
  return rects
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

local function clickable_labels()
  local out = {}
  for _, o in ipairs(objects) do
    if o.kind == 'object' and o.events[lvgl.EVENT.CLICKED]
       and not o.flags[lvgl.FLAG.HIDDEN] then
      out[#out + 1] = label_of(o)
    end
  end
  return out
end
local function check_no_back(page)
  for _, t in ipairs(clickable_labels()) do
    check(t ~= '‹ 返回' and t ~= '返回',
      page .. ' has no back button')
  end
end
local function check_delete_visible(page)
  local found = false
  for _, o in ipairs(objects) do
    if o.kind == 'object' and o.events[lvgl.EVENT.CLICKED]
       and not o.flags[lvgl.FLAG.HIDDEN]
       and label_of(o) == '删除' then
      local r = rect(o); found = true
      check(r and r.x >= 0 and r.y >= 0 and r.x + r.w <= 212
        and r.y + r.h <= 520, page .. ' delete key fully on screen')
    end
  end
  check(found, page .. ' delete key visible')
end
local function bubble_on()
  return objects[1].flags[lvgl.FLAG.GESTURE_BUBBLE] == true
end

-- Home: sleep-style header, friend cards, NO bottom tab bar.
check(has('环聊') and has('小环') and has('手机'), 'home friends')
check(not has('设置') and not has('添加'), 'no bottom tab bar')
check(has('未连接') and not has('已配对'), 'truthful friend state')
check_layout('conv')
check_no_back('conv')
-- beta.19: home lets the system gesture bubble (exit app);
-- sub-pages clear it (raw-touch pops one level instead).
check(bubble_on(), 'home gesture bubble on (swipe exits app)')
-- Friend tap enters chat directly.
check(click('小环'), 'tap friend')
check(has('输入消息'), 'friend tap enters chat')
check_layout('chat')
check_no_back('chat')
check(not bubble_on(), 'chat gesture bubble off')
-- Right swipe pops one level back to friend list.
swipe_right()
check(has('小环') and not has('输入消息'), 'swipe back one level')
-- Menu via + capsule (empty label button above bar).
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
check(has('添加好友') and has('群聊') and has('设置') and not has('小组件'), 'menu page beta.28 order')
check_layout('menu')
swipe_right()
check(has('小环'), 'menu swipe back to conv')
-- Widget page: no probe entry anywhere.
point.x, point.y = 106, 464
plus.events[lvgl.EVENT.PRESSED](); plus.events[lvgl.EVENT.RELEASED]()
plus.events[lvgl.EVENT.CLICKED]()
check(click('设置'), 'settings for widget')
check(click('小组件'), 'open widget from settings')
check(not has('探针') or has('探针已停用'), 'probe entry removed')
check(has('注册系统小组件'), 'beta.23 widget register button')
check_layout('widget')
swipe_right()
swipe_right()
-- Add page via + menu: pairing code complete, keypad.
check(click('添加好友'), 'add via menu')
check(has('我的配对码') and has('我是广播端'), 'add page')
check_layout('add')
check(click('2') and click('1') and click('5') and click('4'),
  'keypad input')
check(has('2154'), 'pair input shown')
check_no_back('add')
check_delete_visible('add')
check(click('删除'), 'add delete key works')
check(has('215') and not has('2154'), 'add delete drops digit')
-- Settings page via + menu (swipe back to menu first).
swipe_right()
check(click('设置'), 'settings via menu')
check(has('昵称') and has('重置连接状态'), 'settings page')
check_layout('settings')
-- Confirm sub-page, swipe pops to settings only.
check(click('删除当前会话记录'), 'confirm page')
check_layout('confirm')
swipe_right()
check(has('昵称'), 'confirm swipe back to settings')
-- Group page via menu (beta.28 pulled out of settings).
swipe_right()
check(click('群聊'), 'group page')
check_layout('group')
swipe_right()
check(click('设置'), 'back to settings via menu')
check(has('昵称'), 'settings again')
-- IME page via nickname.
check(click('昵称'), 'ime page')
check_layout('ime')
swipe_right()
check(has('昵称') or has('设置'), 'ime swipe back one level')

-- Nine-grid IME: no QWERTY rows; en multi-tap via 中/英.
check(click('昵称'), 'ime again')
check(has('2 abc') and has('9 wxyz') and not has('qwertyuiop'),
  'nine-grid keys')
check_no_back('ime')
check_delete_visible('ime')
-- beta.19: 123 number mode commits literal digits incl. 0.
check(click('123'), 'enter number mode')
check(has('拼音'), 'number mode return key')
check(click('1') and click('2') and click('0'), 'type 120')
check(has('120'), 'digits committed literally')
check(click('删除'), 'ime delete works')
check(has('12') and not has('120'), 'ime delete drops digit')
check(click('拼音'), 'leave number mode')
check(has('2 abc'), 'back to nine-grid labels')
check(click('中'), 'toggle en')
check(has('英'), 'en mode label')
check(click('2 abc') and click('2 abc'), 'en multi-tap')
check(has('b'), 'en multi-tap cycles to b')
swipe_right()
-- Paircode page delete key: settings -> group -> role ->
-- paircode; delete fully visible, swipe pops one level.
check(click('重置连接状态'), 'reset role for paircode')
point.x, point.y = 106, 464
plus.events[lvgl.EVENT.PRESSED](); plus.events[lvgl.EVENT.RELEASED]()
plus.events[lvgl.EVENT.CLICKED]()
check(click('群聊'), 'group for paircode')
check(click('进群聊天'), 'role page')
check(has('我是连接端'), 'role page shown')
check_no_back('role')
check(click('我是连接端'), 'paircode page')
check_layout('paircode')
check_no_back('paircode')
check_delete_visible('paircode')
check(click('9') and click('9'), 'paircode digits')
check(click('删除'), 'paircode delete works')
swipe_right()
check(has('我是连接端'), 'paircode swipe back to role')
swipe_right()
check(has('群聊') or has('成员'), 'role swipe back to group')
swipe_right()
check(click('设置'), 'settings via menu again')
check(has('昵称'), 'group swipe back via menu to settings')
-- Clear all data really clears friends/history/session.
check(click('清空全部数据'), 'clear-all entry')
check(has('好友、聊天记录和会话都会删除'), 'clear-all confirm text')
check_layout('confirm-clear')
check(click('确认清空'), 'confirm clear')
check(has('暂无好友') and not has('手机'),
  'friends cleared')
local ff2 = io.open('/data/bandchat/friends.txt', 'rb')
local friends_raw = ff2 and ff2:read('*a') or ''
if ff2 then ff2:close() end
check(friends_raw == '', 'friends file emptied')
local sf = io.open('/data/bandchat/session.txt', 'rb')
local session_raw = sf and sf:read('*a') or ''
if sf then sf:close() end
check(not session_raw:find('paired_name', 1, true)
  and not session_raw:find('friend_addr', 1, true),
  'session cleared')

print('layout-beta19: ' .. tests .. ' checks passed')
