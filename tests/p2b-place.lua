-- Geometry regression test for lua/p2b_main.lua place().
--
-- LESSON FROM TEST3 (2026-12-10): test3 loaded to its idle home screen
-- fine and the band could switch faces, but no button could be tapped.
-- The photo showed only the three mid-screen lines — no title, no
-- buttons. The old place() treated the 212x520 pill as a circle of
-- radius 106 centred at y=260, so every element whose centre was more
-- than ~98 px from y=260 got width 0 (invisible, untappable). The fix
-- is the r3 main.lua pill geometry: dy is the distance into the end
-- caps (radius 106, centres y=106/414), not from the vertical centre.
--
-- This test extracts the REAL place() from the app source (first
-- argument, default lua/p2b_main.lua) and drives it directly, so it
-- fails against the old place() and passes against the new one. Run:
--   lua5.4 tests/p2b-place.lua [path/to/p2b_main.lua]
local tests = 0
local function check(v, msg) assert(v, msg); tests = tests + 1 end

local path = arg and arg[1] or 'lua/p2b_main.lua'
local f = assert(io.open(path, 'rb'), 'cannot read ' .. path)
local src = f:read('a'); f:close()
local body = src:match('local function place%(obj,x,y,w,h%)\n(.-)\nend\n')
assert(body, 'place() not found in ' .. path)
-- beta.17: place() is exact-grid, no arc-inset squeeze
-- (that crushed the bottom bar on hardware). Pages lay out
-- inside grid bands; tests/layout-beta17.lua asserts the
-- resulting rectangles never overlap.
assert(body:find('radius', 1, true) == nil,
  'place() must not arc-clamp rectangles')
local env = {math = math, width = 212, height = 520, DS = {margin = 16},
             lvgl = {ALIGN = {TOP_LEFT = 1}, FLAG = {HIDDEN = 1}}}
local chunk = assert(load('local function place(obj,x,y,w,h)\n' .. body .. '\nend\nreturn place',
  'place', 't', env))
local place = chunk()
local function w_at(y, h)
  local got = {}
  local obj = {set = function(_, v) got.w = v.w end, clear_flag = function() end}
  place(obj, nil, y, nil, h)
  return got.w
end

-- (a) The four elements named in the on-band report: title, home
-- buttons, back button. Exact numbers, old place() gave 0 for all.
check(w_at(372, 56) == 180, 'home boot button y=372 w=180')
check(w_at(442, 48) == 180, 'beta17 exact grid w=180 at bar band')
check(w_at(86, 34) == 180, 'title y=86 w=180')
check(w_at(26, 44) == 180, 'beta17 exact grid w=180 at top')

-- (b) Every (y,h) pair render() actually places, on every page
-- (home, help, steps, running, problem). All must be full-width
-- readable (>= 100 px). The old place() gave 0 for 14 of these 31.
local pairs = {
  {86, 34}, {164, 32}, {210, 32}, {260, 28}, {306, 28}, {316, 44}, {372, 56}, {442, 48}, -- home
  -- test8: the home page gains the permanent "查看上次日志" button
  -- (y=316 h=44) and, when a bttool log survived a reboot, its
  -- first line shown directly (y=306 h=28).
  {26, 44}, {164, 40}, {224, 40}, {284, 40}, {344, 40}, {384, 32}, -- help
  {424, 32}, {464, 32},
  {60, 34}, {116, 28}, {146, 28}, {176, 28}, {206, 28}, {236, 28}, -- steps
  {266, 28}, {296, 28}, {332, 44}, {384, 44}, {380, 48}, {440, 48},
  -- test6: at step 5 the next button is variant A (y=332 h=44) and
  -- variant B bttool (y=384 h=44); the single next button stays at
  -- y=380 for steps 1..4.
  -- test7: the same two stacked slots at step 5 are now variant A'
  -- tap 1 "准备 SRAM opaque" (y=332 h=44) and variant B' bttool
  -- (y=384 h=44); the single next button at y=380 is the broadcast
  -- A' tap 2 (op 32) at step 6. Same geometry, new labels — so the
  -- pairs below cover test7 with no new coordinates, and section (d)
  -- pins the three test7 buttons by name.
  -- test8: the same two stacked slots at step 5 are now variant A″
  -- (op 33, one tap, y=332 h=44) and variant B'' stage 1 probe
  -- (y=384 h=44; stage 2 reuses the same slot). The single next
  -- button at y=380 covers steps 1..4 only — there is no step 7.
  -- The log page (new in test8) reuses the steps-page label slots
  -- (y=116..296 h=28) plus its refresh button (y=372 h=48), so the
  -- pairs below cover it geometrically too; section (d) pins the
  -- log-page labels by name.
  {164, 40}, {234, 32}, {344, 28}, -- running
  -- test8: the running page gains the B'' probe warning at y=404
  -- (shown only while the probe runs). test9 removes the probe
  -- warning with B'' (CRASH4 §6.4), so y=404 is no longer placed.
  {234, 64}, {306, 24}, {338, 24}, -- problem
  {372, 48}, -- log page refresh button
}
for _, p in ipairs(pairs) do
  local w = w_at(p[1], p[2])
  check(w ~= nil and w >= 100,
    string.format('render pair y=%d h=%d w=%s (want >=100)', p[1], p[2], tostring(w)))
end

-- (c) Sweep the full y range at h=30: a full-width element stays
-- readable wherever the capsule allows it, and never collapses to 0
-- inside the app's used band. (At the extreme caps w must shrink —
-- that is the capsule, not a bug — so the sweep is bounded to the
-- range where w>=100 is geometrically possible: y 22..468.)
for y = 22, 468, 2 do
  local w = w_at(y, 30)
  check(w ~= nil and w >= 100,
    string.format('sweep y=%d h=30 w=%s (want >=100)', y, tostring(w)))
end
for y = 9, 481, 3 do
  local w = w_at(y, 30)
  check(w ~= nil and w > 0,
    string.format('sweep y=%d h=30 w=%s (want >0)', y, tostring(w)))
end

-- (d) test9 buttons by name: the steps page offers broadcast A″
-- (step 5, primary, y=332, STEPS[6]) and — after a successful
-- broadcast — the alive check (step 6, primary, y=332, same slot,
-- so the two can never collide) — and the single next button at
-- y=380 covers steps 1..4 only (there is no step 7). No B″ button
-- exists anywhere in test9 (CRASH4 §6.4). The home page gains
-- the permanent log button (y=316) and the log page shows its seven
-- evidence lines (y=116..296) plus a refresh button (y=372).
-- The alive summary line ('存活：0.5秒在 3.0秒不在') is the 7th
-- step line, at y=296 — already covered by the pairs above.
check(w_at(332, 44) >= 100, 'test9 A″ button y=332 w>=100')
check(w_at(384, 44) >= 100, "test9 B'' slot y=384 w>=100 (geometry only, no button)")
check(w_at(380, 48) >= 100, 'test9 single next button y=380 w>=100')
check(w_at(316, 44) >= 100, 'test9 home log button y=316 w>=100')
check(w_at(306, 28) >= 100, 'test9 home log first-line y=306 w>=100')
check(w_at(372, 48) >= 100, 'test9 log refresh button y=372 w>=100')
check(w_at(296, 28) >= 100, 'test9 alive summary line y=296 w>=100')
-- The step-5 branch offers A″ (STEPS[6]) alone; the step-6 branch
-- offers the alive check in the same y=332 slot.
check(src:find("button(1,'下一步：'..STEPS[6].name,332,44", 1, true) ~= nil,
  'step-5 primary button is STEPS[6] (A″ op 33) at y=332')
check(src:find("button(1,'检查存活',332,44", 1, true) ~= nil,
  "step-6 alive button '检查存活' at y=332")
check(src:find("button(4,'广播 B″", 1, true) == nil,
  "no B'' button at any slot in test9")
-- test9d: exactly one os.execute call must remain in the app
-- shell — adapter.run, the transport's NSH `mw` channel.
-- (test9 deleted it with B'' and boot nil-called io.remove
-- on band; see P2B-ONBAND-BUILD9D.md.) beta.32/33: the
-- system-widget tile script (WIDGET_SRC, a separate Lua
-- chunk run in the home tile) legitimately uses os.execute
-- for its mw post, and comments mention it; exclude both.
local shell_src = src:gsub('local WIDGET_SRC=%[=%[.-%]=%]', '')
shell_src = shell_src:gsub('%-%-[^\n]*', '')
local _, n_exec = shell_src:gsub('os%.execute%(', '')
check(n_exec == 1, 'exactly one os.execute call (adapter.run) in test9d')
-- The single next button covers steps 1..4 only (step < 6).
check(src:find("elseif app.step<6 then", 1, true) ~= nil,
  'steps page offers a single next button only through step 5')
-- The help page notes B″ is abandoned instead of warning about a
-- probe freeze.
check(src:find("text(8,'好友点开直连，免二次配对',464,16,32,C.muted)", 1, true) ~= nil,
  'help page says friends reconnect without pairing (test24)')
check(src:find('卡住约40秒后重启', 1, true) == nil,
  'no probe-freeze warning in test9')
-- The alive result lines are logged with node/head/last/srv/id/
-- timer/elapsed, so the log page's p2b tail (short, 24 chars) can
-- carry them.
check(src:find("'alive found=%d node=0x%08x head=0x%08x last=0x%08x srv=0x%08x id=%d timer=0x%08x evt=%d", 1, true) ~= nil,
  'alive log line records found/node/head/last/srv/id/timer/evt/diag')
check(src:find("'存活：'", 1, true) ~= nil,
  'alive summary line prefix present')
-- The home page has the permanent log entry, and the log page shows
-- the bttool first line, the SRAM opaque and the A″ constant.
check(src:find("button(3,'查看上次日志',254,48", 1, true) ~= nil,
  'installer log button at y=254 (test22 install-only face)')
check(src:find("text(3,v.bttool,162,17,28)", 1, true) ~= nil,
  'log page shows the bttool first line large (font 18)')
check(src:find("'SRAM opaque 0x%08x'", 1, true) ~= nil,
  'log page shows the boot sram opaque value')
check(src:find("text(8,'广播 type5 opaque 0x200900d4',320,15,26)", 1, true) ~= nil,
  "log page shows the type5 opaque")
-- The A″ step line names the constant, not an adv pointer.
check(src:find("'6 广播 type5 已开'", 1, true) ~= nil,
  "type5 step line is '6 广播 type5 已开'")
check(src:find("button(4,'发通知',384,44", 1, true) ~= nil,
  "step-6 notify button '发通知' at y=384")

print('p2b place tests passed: ' .. tests)
