-- beta.33 widget launch-queue + recovery-retry regression.
-- Hardware beta.32 (2026-12-19 01:28 CST): tapping a friend
-- in the system widget rebooted the band; after reboot the
-- tile was blank blue again.
-- Launch: beta.32 blocked the UI thread in the click
-- handler polling the ack while the worker synchronously
-- ran navigate_app. beta.33 defers the post past the click
-- handler (one-shot Timer, fire-and-forget) and op40 only
-- queues; the worker navigates ~700 ms later, UI idle.
-- Recovery: beta.30 latched widget_refreshed=true when the
-- background re-register was merely queued, so one failure
-- disabled recovery for the session. beta.33 latches only
-- on op39 rc==0 and retries every ~5 s from update().
-- Run: lua5.4 tests/widget-beta33.lua
local tests = 0
local function check(v, msg) assert(v, msg); tests = tests + 1 end

local srcf = io.open('lua/p2b_main.lua', 'rb')
local src = srcf:read('*a'); srcf:close()
local widget_src = src:match('local WIDGET_SRC=%[=%[(.-)%]=%]')
check(widget_src ~= nil, 'widget script extractable')

-- Launch path: deferred, fire-and-forget, no ack poll.
check(widget_src:find('lvgl.Timer{period=250,repeat_count=1', 1, true) ~= nil,
  'post deferred by one-shot timer')
check(widget_src:find('base+632', 1, true) == nil,
  'no ack_error poll on UI thread')
check(widget_src:find('if launching then return end', 1, true) ~= nil,
  'double-tap guard')
check(widget_src:find("hint:set{text='正在打开聊天'}", 1, true) ~= nil,
  'opening hint set in tap handler')

-- Recovery: no latch before success, retry in update().
local try_fn = src:match('local function try_widget_reregister%(%).-\nend')
check(try_fn ~= nil, 'try_widget_reregister extractable')
check(try_fn:find('app.widget_refreshed=true', 1, true) == nil,
  'no refreshed latch before success (beta.30 bug)')
check(try_fn:find('app.widget_refreshing=true', 1, true) ~= nil,
  'overlap guard while refreshing')
check(src:find('if rc==0 then app.widget_refreshed=true end', 1, true) ~= nil,
  'refreshed latched only on op39 rc==0')
check(src:find('(app.ticks%20)==0', 1, true) ~= nil
  and src:find('not app.widget_refreshed', 1, true) ~= nil,
  'update() retries recovery every ~5 s')
-- Failure paths clear the overlap guard so retry can run.
local _, clears = src:gsub('app%.widget_refreshing=false', '')
check(clears >= 3, 'refreshing cleared on finish/attach/timeout')

-- Native: op40 queues, worker tick navigates, markers.
local bf = io.open('native/bridge.c', 'rb')
local bridge = bf:read('*a'); bf:close()
local launch_fn = bridge:match('static int app_launch.-\n}')
check(launch_fn ~= nil
  and launch_fn:find('navigate_app', 1, true) == nil
  and bridge:find('if(op==40 && r==0)launch_countdown=8;', 1, true) ~= nil,
  'op40 queues countdown, no synchronous navigate')
check(bridge:find('static void launch_fire', 1, true) ~= nil
  and bridge:find('launch_fire(s)', 1, true) ~= nil,
  'worker loop fires launch_fire')
check(bridge:find('W6 launch-queued', 1, true) ~= nil
  and bridge:find('W7 launch-navigate', 1, true) ~= nil
  and bridge:find('W8 launch-returned', 1, true) ~= nil,
  'boot.log launch stage markers W6/W7/W8')
check(bridge:find('!launch_countdown', 1, true) ~= nil,
  'pending launch forces 100 ms worker tick')
local closing_gate = bridge:find('if(load(&s->closing))return -125;', 1, true)
local op40_at = bridge:find('if(op==40)return app_launch(s);', 1, true)
check(op40_at and closing_gate and op40_at < closing_gate,
  'op40 still bypasses closing gate')
-- Connection path untouched markers.
check(bridge:find('if(op==39)return widget_register(s);', 1, true) ~= nil,
  'op39 widget register unchanged')
check(src:find("write('/data/quickapp/apps.json'", 1, true) == nil
  and src:find('home.db', 1, true) == nil,
  'no apps.json/home.db write path added')

print(string.format('widget-beta33: %d checks passed', tests))
