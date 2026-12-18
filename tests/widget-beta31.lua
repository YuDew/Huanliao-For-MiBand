-- beta.31 widget tap-to-app regression test.
-- User 2026-12-19: tapping a friend in the system widget
-- must jump straight into the app chat, no manual open.
-- Mechanism (firmware RE): Lua navigator only closes pages;
-- launcher icon short-press calls navigate_app 0x0c44f74d
-- with a zeroed 0x2c action (+6 id, +8 priority 1). Native
-- op40 replicates it; widget Lua posts op40 via mw.
-- Run: lua5.4 tests/widget-beta31.lua
local tests = 0
local function check(v, msg) assert(v, msg); tests = tests + 1 end

local srcf = io.open('lua/p2b_main.lua', 'rb')
local src = srcf:read('*a'); srcf:close()
local widget_src = src:match('local WIDGET_SRC=%[=%[(.-)%]=%]')
check(widget_src ~= nil, 'widget script extractable')
check(widget_src:find('launch_app', 1, true) ~= nil,
  'widget has launch path')
check(widget_src:find('mw_write%(base%+64,40%)') ~= nil,
  'widget posts native op40')
check(widget_src:find('req~=ack', 1, true) ~= nil,
  'widget refuses to clobber a pending request')
check(widget_src:find('WIDGET-', 1, true) ~= nil and widget_src:find('io.run(', 1, true) == nil,
  'launch failure degrades with a code, no traceback')
check(widget_src:find('打开环聊进聊天', 1, true) == nil,
  'old manual-open hint gone from tap path')
-- widget.txt is written before launch is posted.
local write_at = widget_src:find("widget.txt','wb'", 1, true)
local launch_at = widget_src:find('local launched=launch_app()', 1, true)
check(write_at and launch_at and write_at < launch_at,
  'friend pick persisted before launch')
-- beta.33: tap handler must not block the UI polling ack;
-- post is deferred past the click handler via one-shot
-- Timer and fire-and-forget (no ack_error +632 read).
check(widget_src:find('lvgl.Timer{period=250,repeat_count=1', 1, true) ~= nil,
  'launch post deferred by one-shot timer (beta.33)')
check(widget_src:find('base+632', 1, true) == nil,
  'no ack poll blocking UI thread (beta.33)')

local bf = io.open('native/bridge.c', 'rb')
local bridge = bf:read('*a'); bf:close()
check(bridge:find('op==40', 1, true) ~= nil, 'native op40 exists')
check(bridge:find('navigate_app(action)', 1, true) ~= nil,
  'navigate_app still the launch mechanism')
-- beta.33: op40 only queues; navigate runs from the worker
-- countdown tick, never synchronously inside app_launch.
local launch_fn = bridge:match('static int app_launch.-\n}')
check(launch_fn ~= nil and launch_fn:find('navigate_app', 1, true) == nil
  and bridge:find('launch_countdown=8', 1, true) ~= nil,
  'op40 queues instead of navigating synchronously (beta.33)')
check(bridge:find('launch_fire(s)', 1, true) ~= nil,
  'worker loop runs launch countdown (beta.33)')
local closing_gate = bridge:find("if(load(&s->closing))return -125;", 1, true)
local op40_at = bridge:find('if(op==40)return app_launch(s);', 1, true)
check(op40_at and closing_gate and op40_at < closing_gate,
  'op40 bypasses closing gate (app closed when widget tapped)')

local tf = io.open('lua/transport.lua', 'rb')
local transport = tf:read('*a'); tf:close()
check(transport:find('op<=40', 1, true) ~= nil,
  'transport accepts op40')

-- Behavioural: run the tile with a fake resident owner +
-- os.execute mw stub (beta.32: io.run does not exist in the
-- tile; stubbing it false-passed beta.31). Tap must write
-- widget.txt, post op40, see ack + rc 0.
local real_execute = os.execute
real_execute('mkdir -p /data/bandchat /tmp/o66-native-ble-lock')
local function write_file(path, data)
  local f = io.open(path, 'wb'); f:write(data); f:close()
end
write_file('/data/bandchat/friends.txt',
  'aa\t%E5%B0%8F%E7%8E%AF\t1234\t0\n')
write_file('/tmp/o66-native-ble-lock/owner',
  '20090000 deadbeef 12196\n')
local mem = {[0x20090000 + 56] = 7, [0x20090000 + 60] = 7,
  [0x20090000 + 596] = 100}
os.execute = function(cmd)
  local addr, val = cmd:match('^mw (%x+)=(%x+)$')
  if addr then
    local a = tonumber(addr, 16)
    mem[a] = tonumber(val, 16)
    if a == 0x20090000 + 56 then -- worker ack + rc 0
      mem[0x20090000 + 60] = mem[a]
      mem[0x20090000 + 632] = 0
    end
    return true
  end
  local raddr = cmd:match('^mw (%x+) 4 > ')
  if raddr then
    local a = tonumber(raddr, 16)
    write_file('/tmp/bandchat-widget-read.txt',
      string.format('%08x = 0x%08x\n', a, mem[a] or 0))
    return true
  end
  return false
end
local objects = {}
local lvgl = {FLAG = {SCROLLABLE = 1, CLICKABLE = 2},
  EVENT = {CLICKED = 1}, ALIGN = {TOP_LEFT = 2}}
function lvgl.HOR_RES() return 212 end
function lvgl.VER_RES() return 520 end
function lvgl.OPA(n) return n end
function lvgl.Font(_, size) return size end
local function object(parent, props, kind)
  local o = {parent = parent, props = props or {},
             kind = kind, cbs = {}, flags = {}}
  function o:set(v) for k, val in pairs(v) do self.props[k] = val end end
  function o:clear_flag(f) self.flags[f] = nil end
  function o:add_flag(f) self.flags[f] = true end
  function o:onevent(ev, fn) self.cbs[ev] = fn end
  objects[#objects + 1] = o
  return o
end
function lvgl.Object(p, props) return object(p, props, 'object') end
function lvgl.Label(p, props) return object(p, props, 'label') end
local timer_cb
function lvgl.Timer(props)
  timer_cb = props.cb
  local t = {props = props}
  function t:delete() self.deleted = true end
  return t
end
package.loaded.lvgl = lvgl
local chunk = assert(load(widget_src, 'widget'))
chunk()
local card
for _, o in ipairs(objects) do if o.cbs[1] then card = o end end
check(card ~= nil, 'friend card clickable')
card.cbs[1]()
local wf = io.open('/data/bandchat/widget.txt', 'rb')
local picked = wf:read('*a'); wf:close()
check(picked == '%E5%B0%8F%E7%8E%AF\n', 'widget.txt has escaped name')
-- beta.33: tap returns before posting; timer fire posts.
check(mem[0x20090000 + 64] == nil,
  'op40 not posted inside click handler (beta.33)')
check(timer_cb ~= nil, 'one-shot timer armed (beta.33)')
timer_cb()
check(mem[0x20090000 + 64] == 40, 'op40 posted to resident')
check(mem[0x20090000 + 56] == 8, 'request seq bumped once')
check(mem[0x20090000 + 596] == 101, 'heartbeat bumped')
local hint_ok=false
for _,o in ipairs(objects) do if o.props.text=='正在打开聊天' then hint_ok=true end end
check(hint_ok, 'opening hint shown')
os.execute = real_execute

print(string.format('widget-beta31: %d checks passed', tests))
