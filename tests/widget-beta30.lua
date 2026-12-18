-- beta.30 widget recovery regression test.
-- Hardware beta.29 (2026-12-19): first add normal, band
-- rebooted later, tile blank blue, delete+re-add still
-- blank. Registration is RAM-only, layout slot persists.
-- Fix: inject always re-registers (op39 idempotent), app
-- open rewrites widget.lua + background re-register, tile
-- draws visible degraded page before loading friends.
-- Run: lua5.4 tests/widget-beta30.lua
local tests = 0
local function check(v, msg) assert(v, msg); tests = tests + 1 end

local srcf = io.open('lua/p2b_main.lua', 'rb')
local src = srcf:read('*a'); srcf:close()
local widget_src = src:match('local WIDGET_SRC=%[=%[(.-)%]=%]')
check(widget_src ~= nil, 'widget script extractable')

-- Inject success always chains op39 (no once-per-session
-- widget_tried guard on that path).
check(src:find('always re%-register the widget after inject')
  ~= nil, 'inject re-register comment present')
check(src:find('if rc==0 and not app%.widget_tried') == nil,
  'no widget_tried guard blocking re-register')
-- Background re-register never navigates / problem-pages.
check(src:find('work%.background then render%(%)') ~= nil,
  'background widget finish does not go()')
check(src:find('WIDGET%-ATTACH') ~= nil,
  'background attach failure is a note')
check(src:find('WIDGET%-TIMEOUT') ~= nil,
  'background timeout is a note')
-- App open refresh path exists and is app-mode only.
check(src:find('refresh_widget_script%(%)') ~= nil,
  'app open rewrites widget.lua')
check(src:find('try_widget_reregister%(%)') ~= nil,
  'app open/wake background re-register')
-- Never write the persisted layout/registry files.
check(src:find('home%.db') == nil or
  src:find('never write') ~= nil, 'no home.db write path')
for line in src:gmatch('[^\n]*') do
  if line:find('adapter%.write') then
    check(not line:find('home%.db') and
      not line:find('apps%.json'),
      'adapter.write never targets home.db/apps.json')
  end
end
-- Degraded page is drawn before friends parsing.
local degraded = widget_src:find('打开环聊恢复小组件', 1, true)
local parse = widget_src:find("io%.open%('/data/bandchat/friends%.txt'")
check(degraded ~= nil and parse ~= nil and degraded < parse,
  'degraded hint drawn before friends parse')
check(widget_src:find('打开环聊恢复\\nWIDGET-E1', 1, true) ~= nil,
  'E1 fallback tells user to open app')

os.execute('mkdir -p /data/bandchat')
local function write_file(path, data)
  local f = io.open(path, 'wb'); f:write(data); f:close()
end

local function run_tile()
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
    function o:set(v)
      for k, val in pairs(v) do self.props[k] = val end
    end
    function o:clear_flag(f) self.flags[f] = nil end
    function o:add_flag(f) self.flags[f] = true end
    function o:onevent(ev, fn) self.cbs[ev] = fn end
    objects[#objects + 1] = o
    return o
  end
  function lvgl.Object(p, props) return object(p, props, 'object') end
  function lvgl.Label(p, props) return object(p, props, 'label') end
  package.loaded.lvgl = lvgl
  local chunk = assert(load(widget_src, 'widget.lua'))
  local ok, err = pcall(chunk)
  package.loaded.lvgl = nil
  local texts = {}
  for _, o in ipairs(objects) do
    if o.kind == 'label' and o.props.text then
      texts[#texts + 1] = o.props.text end
  end
  return ok, err, table.concat(texts, '\n'), objects
end

-- Corrupt friends.txt: visible page, no traceback, no blank.
write_file('/data/bandchat/friends.txt', '\0\1\2garbage\n\t\n')
local ok, err, shown = run_tile()
check(ok, 'corrupt friends tile runs: ' .. tostring(err))
check(shown:find('环聊好友', 1, true) ~= nil,
  'corrupt friends still shows title')
check(shown:find('暂无好友', 1, true) ~= nil,
  'corrupt friends shows empty hint')

-- Missing friends.txt: same visible degraded/empty page.
os.remove('/data/bandchat/friends.txt')
ok, err, shown = run_tile()
check(ok, 'missing friends tile runs: ' .. tostring(err))
check(shown:find('环聊好友', 1, true) ~= nil,
  'missing friends still shows title')

-- Normal friends: upgraded hint + clickable cards.
write_file('/data/bandchat/friends.txt',
  'AA:BB:CC:DD:EE:92\t小环\t2154\t你好\n')
local objects
ok, err, shown, objects = run_tile()
check(ok, 'normal tile runs: ' .. tostring(err))
check(shown:find('点好友进聊天', 1, true) ~= nil,
  'normal tile hint upgraded')
local cards = 0
for _, o in ipairs(objects) do
  if o.kind == 'object' and o.cbs[1] then cards = cards + 1 end
end
check(cards == 1, 'one clickable friend card')

print('widget-beta30: ' .. tests .. ' checks passed')
