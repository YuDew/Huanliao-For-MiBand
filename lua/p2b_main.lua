-- BandChat test25: T9 IME + header fix on the test24 base.
-- Bare plain-text writes show as peer bubbles (state raw);
-- reopening the app restores the session from /data + resident
-- state (no re-connect prompt, no ENABLE rc=-16 STEP-BUSY:
-- completed steps are idempotent/reused); connection is
-- simplified to a 4-digit pairing code (broadcast band shows
-- it, connect band types it once, friends are remembered in
-- /data and reconnect without the code); conversation list is
-- the friend list with correct 我/对方 preview; nickname is
-- editable with the built-in Chinese/English IME (lua/ime.lua)
-- which also types chat messages; group mode foundation
-- (roster + group frames + host relay logic) with simultaneous
-- multi-connection explicitly NOT hardware-proven. Installer
-- face and app pages show the time centred inside the top arc.
-- BandChat test25: installer watchface + injected app entry.
-- test22 hardware: install + BandChat name fixed, but tapping
-- the app black-screened/rebooted — native handler passed the
-- lua_page_init function pointer as its object (void(void)
-- declaration); test23 passes obj and adds boot.log stage
-- markers (I1/H1/H2/S1/S2/H3) shown by the installer.
-- Installer mode (watchface): install only — one button writes
-- the app shell to /data/bandchat/app.lua (user partition) and
-- the icon to the quickapp app dir, boots the resident, native
-- op 38 runtime registration + page patch; apps.json never
-- touched. No chat/role UI on the face. App mode
-- (BANDCHAT_APP_MODE, set by the shell): everything lives here —
-- WeChat-style conversation list, role select, stepwise
-- broadcast/connect, bubble chat (own green right, peer white
-- left, no avatars), phrases, diagnostics/log. The native page
-- handler runs the shell by absolute path, so switching
-- watchface after install no longer black-screens the app
-- (test21 hardware). Protocol/history unchanged from test20.
-- Entry vanishes on reboot (Azki form): re-run the installer.
-- Chat UI (message list, preset phrases, scroll), protocol layer
-- (20-byte frames, stop-and-wait ack/retry, lua/chat.lua) over
-- client write / server notify (new native op 37 with caller
-- data; op 36 unchanged), history + nickname in /data/bandchat.
-- Dual-band hardware test deferred (second band borrowed later);
-- single-band phone frame test in P2B-ONBAND-BUILD20.md.
-- BandChat test19: one package, two roles (broadcast / connect),
-- tested on separate bands. Broadcast role = test18 server form
-- (TX permission +0x20=0x03 proven on hardware 2026-12-13:
-- write#1 len5 h1 hello). Connect role = client scan/connect/
-- discover/subscribe/write via lua/session.lua (128-bit UUID).
-- Native payload unchanged. Idle home, manual taps, no auto-run.
-- P2b GATT-server on-band test, test17 (write discriminator).
-- test16 on-band (2026-12-13 05:14 CST, user confirmed):
-- c2 d2, peer 7910e7b9db7c, notify #1 rc=0 delivered, chain
-- 011111, evt4 last1, but write hello no 278, subscribe 0/0.
-- Firmware: trampoline sends OFFSET handle (absolute dead);
-- CCCD flag was 0 (subscribe acked, handler never called).
-- test17: TX props 0x1e (add write-without-response), CCCD+
-- service flag=1, raw handle/other on counts line. Sequence:
-- connect c1 -> read C4D6 -> subscribe -> write hello.
-- P2b GATT-server on-band test, test16 (single variable flag=1).
-- test15 on-band (2026-12-13 05:01 CST): reboot band, kill nRF
-- background, stepwise to broadcast, phone connected, hello
-- write no reaction; tap 检查存活, phone prompted reconnect,
-- after reconnect band showed c1 d1, notify delivered. Positive
-- control holds: fresh connection transition -> 272 arrives;
-- first connect likely reused an existing ACL (no transition).
-- Write silence = flag=0 static store, as designed. test16 =
-- test15 with TX flag +0x24 0->1 only (props 0x1a, static-value
-- fields kept but inert under flag=1). Expected: c1, subscribe,
-- write hello -> 写入#1 len5 h1 + 文本 hello; notify delivered.
-- P2b GATT-server on-band test, test15 (test10 element replica).
-- test14 on-band (2026-12-13 ~04:10-04:32 CST): chain 011111,
-- 首f380, 装新, phone Connected, band still 事0 c0 d0 peer0.
-- Shadow install + cb refresh exonerated. test15 reverts the
-- three test11 element deltas together (props 0x1a, flag=0,
-- static value "BandChat hello", test10 allocation sizes):
-- the client dispatcher never reads flag/props/value, so if
-- element form matters it is bluetoothd-side IPC132 message
-- shape, where the three cannot be ranked. Replica verdict:
-- c1 returns = element form was the breaker, re-add flag=1
-- next; still 事0 = element form exonerated, suspect ACL
-- ownership (MiWear ACL reuse) / post-test10 code. Read TX
-- returning "BandChat hello" is the positive control; write
-- handler is expected NOT to fire in this form (test10 fact).
-- P2b GATT-server on-band test, test14 (event chain restore).
-- test13 on-band (2026-12-13 ~02:34 CST, user confirmed reboot
-- before install, no REG-DUP-REBOOT): clean fresh registration,
-- phone connected + hello write ATT-ok, band c0 d0 peer0
-- 事0 末0 首e900 外0. IPC129/duplicate hypotheses dead. test10
-- connect events arrived; test11+ deltas are TX flag=1, shadow
-- svc mutation, (test13) cb refresh. test14 removes shadow
-- install + cb refresh, keeps flag=1, adds chain flags +
-- always-visible 事/末/首/链/装 line, preflight stale-header
-- refusal and register-time owner recheck.
-- P2b GATT-server on-band test, test12 (duplicate-service cleanup).
-- test11 on-band (2026-12-12 ~02:48 CST): nRF Connect discovery
-- showed TWO identical BandChat primary services; after a reboot
-- reconnect showed no connection on the band and no response.
-- Cause: IPC 128/132 append unconditionally (firmware has no UUID
-- dedupe); idempotence lived only in the resident State, so a
-- reinstall without reboot (payload CRC change -> fresh resident,
-- new instance, empty +0xac slot) registered a second service
-- while the old stayed in bluetoothd, and old-service events
-- updated the old State the new UI never polls. test12 preflight
-- finds the previous resident via the owner record and op 28
-- unregisters it (IPC 129) before registering; doubt -> refuse
-- and ask for a reboot, never stack a duplicate. The shadow table
-- is NOT the cause: IPC 132 copies 3 elements before it installs.
-- Connection display also derives from event counts/link_seen so
-- a missed connect callback cannot hide a live link.
-- test10 on-band (2026-12-12 ~02:06 CST): broadcast type5 up,
-- phone connected (c1 d1, peer shown), but the user's phone-side
-- send was the nRF Device Manager SMP ECHO screen ('SMP service
-- not found'), NOT a write to our C4D6 characteristic — so the
-- test10 write handler is UNTESTED on hardware, not proven dead.
-- Notify tap also showed nothing on the phone; whether CCCD
-- subscription was enabled first is unconfirmed. test11 adds
-- event counters (CCCD count/value, other-handle writes, last
-- read handle, notify rc always on screen) so one correct
-- nRF Connect run discriminates every stopping point, and fixes
-- step-6 line overlap (long lines wrapped into the next slot).
-- test10 (phone GATT read/write/notify).
-- test9f B5 (adv type 5) proved on air 2026-12-12: phone saw
-- BandChat, connected, service discovery showed our A1B2C3D4
-- service + TX write|notify + CCCD after stock FE95/FDAB; the band
-- rebooted after ~1 min connected (cause unknown). test10 makes
-- type 5 the only broadcast offered (type 0 / A'' not offered),
-- adds write/read/CCCD handler diagnostics, connect/disconnect
-- display, and a 发通知 button (op 36, IPC 137). First question:
-- does it stay up connected for minutes?
-- test9 (test8 + IPC 67 crash round 4).
-- test9e (P2B-ONBAND-BUILD9E.md): op 34 layout fix. test9d ran the
-- full flow on-band and the first 检查存活 tap showed "adv_ptr+8
-- 不在 SRAM: 0x3c3d08b8" (ALIVE-NODE) — N is a Umem heap node, not
-- SRAM, and the SAL list is a sentinel doubly-linked list (first
-- node [0x200c3854], next at +4), not singly-linked from
-- [0x200c3850] via +0. Native op 34 now walks it the way the
-- firmware does, checks the C->N->S->C pointer chain, and records
-- four more diag words (srv/last/id/timer); Lua shows them in the
-- log and problem messages. Native payload changes (op 34 only);
-- same face ID, same safety properties, same flow.
-- test8 on-band (2026-12-11 ~02:12 CST): A'' (stock-static opaque
-- 0x200900d4) STARTS with no reboot — the first IPC 67 broadcast
-- that does not reboot the band — but the phone apparently cannot
-- receive it, with the system Bluetooth connected throughout; B''
-- froze ~40 s then rebooted, log page showing <无文件> (bttool never
-- started: the block is in system()/NSH spawning, CRASH4 §5, so
-- bttool-from-Lua is abandoned, not reworked); stop -> restart
-- failed at IPC132 rc=5 (CRASH4 §4: a bluetoothd-side reply status
-- for a duplicate start of an already-started service).
-- test9d (P2B-ONBAND-BUILD9D.md): ROOT-CAUSE fix for the test9 boot
-- stuck. test9's B'' removal deleted adapter.run/remove/write along
-- with the bttool buttons — but those three are not bttool helpers,
-- they are the transport's io channel (lua/transport.lua calls
-- io.run/io.remove/io.write for every NSH `mw` memory access, and
-- the loader needs run/remove too). With them gone, transport.start()
-- threw a Lua runtime error at fresh_install's first io.remove(...)
-- ('attempt to call a nil value (field \'remove\')') on every 开始
-- tap, whatever the owner state. test9c froze that error on screen
-- (2026-12-12 photo) but only its location prefix fit the 48-char
-- window. test9d restores the three adapter functions verbatim from
-- test8 and makes show_error strip the 'path:line: ' prefix (keeping
-- the message tail when it still does not fit), so a runtime error
-- is readable in one photo. No native/profile change; same payload
-- as test9/test9b/test9c, same face ID, same safety properties.
-- test9c (P2B-ONBAND-BUILD9C.md): freeze the problem page on the
-- FIRST error. test9b showed the raw error from memory, but the
-- 250 ms timer still re-polled the half-made transport on the next
-- tick and overwrote it with the 'BLE not started' echo, so the
-- original error was only visible in a <=250 ms window (fast
-- double-tap needed). Now show_error sets app.error_frozen, update()
-- returns early while it is set, and the page stays until the user
-- taps a step button (boot_step / run_step / check_alive / stop_adv
-- clear it) or worker-up clears it. No native/profile change; same
-- payload as test9/test9b, same face ID, same safety properties.
-- test9b (P2B-TEST9-BOOT-STUCK.md): Lua-only diagnostic fix for the
-- test9 boot stuck (2026-12-11 ~02:42 CST): tapping 开始 showed a
-- codeless '设备未响应' page with an empty /tmp/p2b-test.log, and
-- retry looped forever. The problem page now shows the raw error
-- text (two 24-char lines, in memory — no /tmp dependency), a
-- '[启动] '/'[轮询] ' stage tag, and '日志写失败' when log() cannot
-- open/write the file. No native/profile change; same payload as
-- test9, same face ID, same safety properties.
-- test9 (CRASH4 §6) is one package, same shared steps, two items:
--   (a) A'' on-air verification: new native op 34 "adv alive"
--      walks the SAL advertiser list for N = *(adv_ptr+8) and
--      returns 1 (present) / 0 (absent). The steps page offers
--      检查存活 after a successful broadcast; tap twice — once
--      ~0.5 s after the broadcast tap and once after >=3 s — to
--      distinguish "controller refused immediately" (absent at
--      0.5 s) from "silent drop, 1 s timer removed the node"
--      (present at 0.5 s, absent at 3 s). Elapsed time is measured
--      in 250 ms timer ticks from the broadcast tap.
--   (b) Stop -> restart fix: op 29 is idempotent (native) — a
--      second start after a stop returns 0 with step=3 instead of
--      re-sending IPC 132. No new Lua flow: the same shared steps
--      re-run after a stop must now reach broadcast again.
-- B'' is REMOVED: no bttool buttons and no bttool execution in
-- test9 (the log page still shows the bttool log's first line as
-- a file read, for the record — it will read <无文件> on a fresh
-- test9 install). NOTE: adapter.run below still uses os.execute —
-- that is the transport's NSH `mw` command channel, NOT bttool;
-- deleting it (as test9 originally did) breaks boot entirely
-- (test9d, above). Ops 31/32 stay compiled but are NOT offered.
-- test3/test4 safety properties kept: NEVER runs anything on load,
-- one tap per step, idle on reboot, attach-first (test2 fix).
-- Server state block at State+776, 32 words (see native/bridge.c).
-- Log: /tmp/p2b-test.log. Reboot timing (§8): op 33 may return rc=0
-- with adv_ptr set (client struct; *(adv_ptr+8) = node N) and the
-- band reboot a moment later — note whether
-- the reboot is near-immediate (Gate-2/H10 or HCI notify) or ~1 s
-- after the tap (timer callback 0x0c4d1030, status 2; already dead
-- for A, still the discriminator for A'').
local lvgl=require('lvgl')
-- release build: BANDCHAT_RELEASE hides every diagnostic surface
-- (diag/log pages, frame counters, boot tail, internal codes) and
-- shows friendly errors + version instead. Test builds leave it nil.
local RELEASE=BANDCHAT_RELEASE==true
local VERSION=BANDCHAT_VERSION or 'test25'
-- beta.5: build.py passes the payload as a lazy thunk (function),
-- so #image throws on band when owner CRC matches (beta.3/4
-- broadcast/open false errors). Host tests used a string and
-- missed it. Always take the size from the profile.
local IMAGE_SIZE=(profile and profile.image_size) or (type(image)=='string' and #image or 0)
-- test24 IME: build.py inlines lua/ime.lua as local Ime before
-- this chunk; host harnesses may set _G.Ime. Fallback is an
-- English-only stub so old harnesses still load (package test
-- asserts the real module is inlined in the built main.lua).
local Ime=Ime or _G.Ime or {new=function()
 local st={text='',composing='',mode='en'}
 function st:key(ch)self.text=self.text..ch;return true end
 function st:space()self.text=self.text..' ';return true end
 function st:pick()return false end
 function st:backspace()self.text=self.text:sub(1,-2);return true end
 function st:toggle()return self.mode end
 function st:clear()self.text='';self.composing='' end
 function st:display()return self.text end
 function st:cands()return {} end
 function st:page_cands()return {},0,1 end
 function st:next_page()return 0 end
 function st:commit(s)self.text=self.text..s;self.composing='' end
 return st
end}
local width,height=lvgl.HOR_RES(),lvgl.VER_RES()
local C={bg=0x101416,card=0x20282b,text=0xf3f3eb,muted=0xa1b0ad,accent=0xafd6bf,dark=0x12241a,stop=0xa54f4e,wxbg=0xededed,wxbar=0xf7f7f7,wxtext=0x191919,wxmuted=0x888888,wxgreen=0x95ec69,wxprimary=0x07c160,wxwhite=0xffffff,wxred=0xfa5151}
local root=lvgl.Object(nil,{w=width,h=height,bg_color=C.bg,bg_opa=lvgl.OPA(100),border_width=0,pad_all=0})
-- Font objects are cached by size: creating one per label per
-- render leaked LVGL objects and cost time on every repaint.
local font_cache={}
local function font(size)
 local f=font_cache[size]
 if not f then f=lvgl.Font('MiSans-Regular',size);font_cache[size]=f end
 return f
end
root:clear_flag(lvgl.FLAG.SCROLLABLE)
local alive,active,busy,screen_on,visible=true,true,false,true,true
local transport,timer,client_session
-- STEPS: one tap per step, in order. step 1 boots the worker, step 2 is
-- the attach (op 1) that clears the closing flag left by
-- transport.start(); steps 3-5 are the staged server ops (native 23,
-- 28, 29). Track B skips the SHORT/BUILDER steps (ops 24/25):
-- the builder is the call that rebooted the band in test4.
-- Step 6 is variant A'' (test8): op 33 broadcasts IPC 67 with the
-- stock-static opaque 0x200900d4 — no prepare step (the opaque is a
-- constant). After a successful broadcast (step 6), the steps page
-- offers 检查存活 (test9, native op 34) instead of a second
-- variant. B'' (bttool) is REMOVED in test9 (CRASH4 §5/§6.4).
local STEPS={
 {key='boot',    name='启动 BLE',   op=nil},
 {key='attach',  name='附加 op 1',  op=1},
 {key='enable',  name='ENABLE',     op=23},
 {key='register',name='注册 IPC128',op=28},
 {key='start',   name='启动 IPC132',op=29},
 {key='advB5',   name='广播 type5', op=35},
}
local STEP_CODE={attach='ATTACH',enable='ENABLE',register='REG128',start='IPC132',advA='IPC67-A',advB5='IPC67-B5',alive='ALIVE',notify='NOTIFY',stop='IPC68',chatnotify='CHAT-NOTIFY'}
if RELEASE then for _,st in ipairs(STEPS) do st.name='连接准备' end end
-- The bttool log path is read-only evidence now (log page / home
-- auto-show, file reads only): test9 never executes bttool
-- (CRASH4 §5/§6.4). adapter.run's os.execute is the transport's
-- NSH `mw` channel, not bttool — see test9d note at the adapter.
local BTTOOL_LOG='/tmp/bttool-adv.log'
-- A'' stock-static opaque constant (CRASH3 §7.1), shown on the log
-- page and in the step-6 line so a photo captures it.
local STOCK_OPAQUE=0x200900d4
-- app.step = number of completed steps (0..6). app.lines = one short
-- line per completed step, shown on the steps page. app.work = the op
-- currently in flight, or nil.
-- app.bttool_log_first / app.boot_sram_opaque feed the home page and
-- the log page (CRASH3 §7.3); they are plain file/boot reads, never
-- a worker round-trip.
-- app.ticks counts update() calls (250 ms timer); app.adv_ticks is
-- the tick at which the broadcast finished, so the alive check can
-- show elapsed seconds with one decimal (CRASH4 §6.1 two-tap
-- protocol: ~0.5 s and >=3 s after the broadcast tap).
local app={page=BANDCHAT_APP_MODE and 'conv' or 'home',phase='idle',step=0,lines={},srv=nil,last_rc=nil,attached=false,work=nil,deadline=0,bttool_log_first=nil,boot_sram_opaque=nil,log_view=nil,ticks=0,adv_ticks=nil,alive_count=0,alive_elapsed=nil,alive_first_bit=nil,role=nil,client_pending=nil,unread=0,seen_hist=0,inject_code=nil,install_files=nil,pending_inject=false,
 friends={},session={},stage_code='S0',prev_stage=nil,restore_silent=false,restore_notice=nil,pair_code=nil,pair_input='',pair_target=nil,auto=false,auto_client=false,known_friend=nil,ime=nil,edit_target='chat',group_mode=false,group_members={},restored=false,phone_mode=false}
local render,protect,go
local server_chat,client_chat,chat_ep -- test20, defined with chat wiring below
local save_session,save_friends,remember_friend,auto_advance,chat_hello_once,boot_phone -- test24, below
local read_app -- test22: forward decl; finish_step (above) reads inject diag
local adapter={}
-- test9d: adapter.run/remove/write are the transport's io channel
-- (lua/transport.lua: io.run/io.remove/io.write for every NSH `mw`
-- access; lua/loader-3.1.33.lua needs run/remove/read). test9 deleted
-- them with the B'' bttool buttons and boot threw 'attempt to call a
-- nil value (field \'remove\')' at fresh_install on every 开始 tap.
-- Restored verbatim from test8. Do NOT delete again when removing
-- bttool/UI exec features — only the bttool callers go.
function adapter.run(cmd)local r=os.execute(cmd);return r==true or r==0 end
function adapter.read(path)local f=io.open(path,'rb');if not f then return nil end;local d=f:read(16385) or '';f:close();return d end
function adapter.remove(path)return os.remove(path)end
function adapter.write(path,data)local f=io.open(path,'wb');if not f then return false end;local r=f:write(data);local c=f:close();return r~=nil and c~=nil end
-- test23 boot.log stage markers (see bridge.c boot_mark):
-- installer captures the previous log for display, then
-- truncates to I1 at install; shell appends S1 (first line,
-- prepended by build.py) and S2 (UI ready, below).
local function boot_mark(line)
 if RELEASE then return end
 local ok,f=pcall(io.open,'/data/bandchat/boot.log','ab')
 if ok and f then pcall(function()f:write(line,'\n');f:close()end) end
end
local function boot_last()
 local raw=adapter.read('/data/bandchat/boot.log')
 if not raw or raw=='' then return nil end
 local last=nil
 for line in raw:gmatch('[^\n]+') do last=line end
 return last
end
local function log(line)
 if RELEASE then return end
 -- test9b: a failed open/write must be VISIBLE, not silent. test9 on
 -- band (2026-12-11 ~02:42 CST) showed an empty /tmp/p2b-test.log
 -- after a codeless boot error, and the log page cannot tell whether
 -- the file was wiped by a reboot or never written. Remember the
 -- failure in app state so the problem page can say so.
 local f=io.open('/tmp/p2b-test.log','ab')
 if not f then app.log_failed=true;return end
 if (f:seek('end') or 0)>65536 then f:close();f=io.open('/tmp/p2b-test.log','wb') end
 if not f then app.log_failed=true;return end
 local okw=f:write(tostring(os.time()),' ',line,'\n');f:close()
 if not okw then app.log_failed=true end
end

-- beta.5 readable stage marker: friendly short code only
-- (S0 open, R1 restoring, B1 broadcast, C1 connecting,
-- OK ready, R9 auto-recovered, E1 problem), persisted so
-- settings can show current + previous after a failure.
-- No internal paths/codes are exposed.
local function set_stage(code)
 if app.stage_code==code then return end
 app.stage_code=code
 if BANDCHAT_APP_MODE then
  pcall(function()
   if not adapter.write('/data/bandchat/stage.txt',code..'\n') then
    adapter.run('mkdir /data/bandchat')
    adapter.write('/data/bandchat/stage.txt',code..'\n')
   end
  end)
 end
end
-- beta.5: a failed silent restore must never hijack the
-- opening screen. Drop the half-made transport/session,
-- clear only the persisted role (friends/history/code/group
-- survive), and land on the friend list for a manual retry.
local function recover_to_conv()
 if client_session then pcall(client_session.close);client_session=nil end
 if transport then pcall(transport.close);transport=nil end
 app.phase='idle';app.step=0;app.work=nil;app.attached=false
 app.auto=false;app.auto_client=false;app.role=nil;app.srv=nil
 app.error_frozen=nil;app.restore_silent=false;app.pending_restore=nil
 app.restored=false;app.restore_notice='已自动恢复'
 if app.session then app.session.role=nil end
 if save_session then pcall(save_session) end
 set_stage('R9')
 if app.page=='conv' or app.page=='problem' or app.page=='running'
   or app.page=='chat' or app.page=='client' or app.page=='steps' then
  app.page='conv'
 end
 if render then render() end
end
local function short(value,n)
 local chars={};for ch in tostring(value or ''):gmatch('[\1-\127\194-\244][\128-\191]*')do chars[#chars+1]=ch end
 if #chars<=n then return table.concat(chars)end
 return table.concat(chars,'',1,n-1)..'…'
end
-- test9b: split a string into two UTF-8-safe chunks (n1, then n2
-- chars) for the problem page's two 24-char lines. Empty string when
-- the input runs out — never nil, never a half character.
local function split_chars(s,n1,n2)
 local chars={};for ch in tostring(s or ''):gmatch('[\1-\127\194-\244][\128-\191]*')do chars[#chars+1]=ch end
 local function join(a,b)if a>b then return '' end;return table.concat(chars,'',a,math.min(b,#chars))end
 return join(1,n1),join(n1+1,n1+n2)
end
-- test9d: last n chars of s, UTF-8-safe (same char model as
-- split_chars). Used to keep a long error message's informative tail
-- inside the problem page's 48-char window.
local function tail_chars(s,n)
 local chars={};for ch in tostring(s or ''):gmatch('[\1-\127\194-\244][\128-\191]*')do chars[#chars+1]=ch end
 if #chars<=n then return table.concat(chars)end
 return table.concat(chars,'',#chars-n+1,#chars)
end
-- Log page (CRASH3 §7.3): turn the bttool log's first line into one
-- short, photo-readable display value. A handle line shows just the
-- handle; a Commands: line shows that the probe reached the REPL;
-- anything else is shown as-is, truncated. The three file states
-- are distinguished explicitly — nil (no file) is NOT shown as an
-- empty line.
local function bttool_first_display(first)
 if first==nil then return '<无文件>' end
 if first=='' then return '<空文件>' end
 local h=first:match('Advertising handle:%s*0x(%x+)')
 if h then return 'handle 0x'..h end
 if first:find('Commands:',1,true) then return 'Commands: 已见' end
 return short(first,20)
end
-- Last n lines of /tmp/p2b-test.log, timestamps stripped, head-
-- truncated to fit the 212 px screen at font 16. Returns a list of
-- 0..n strings (fewer if the file is short or missing).
local function p2b_tail_lines(n)
 local raw=adapter.read('/tmp/p2b-test.log')
 if not raw or raw=='' then return {} end
 local lines={}
 for line in (raw..'\n'):gmatch('([^\n]*)\n') do
  if line~='' then
   local body=line:match('^%d+ (.*)$') or line
   lines[#lines+1]=short(body,24)
  end
 end
 local out={}
 for i=math.max(1,#lines-n+1),#lines do out[#out+1]=lines[i] end
 return out
end
-- Read the evidence files into app.log_view (plain file reads only —
-- no worker, so this works with transport == nil) and open the log
-- page. The log page is the retrieval path: the boot-time read only
-- writes to /tmp/p2b-test.log and never reaches any screen (C1).
local function open_log_page()
 local first=nil
 local raw=adapter.read(BTTOOL_LOG)
 if raw then first=raw:match('^([^\n]*)') or '' end
 app.bttool_log_first=first
 app.log_view={bttool=bttool_first_display(first),p2b=p2b_tail_lines(3),
  sram=app.boot_sram_opaque}
 go('log');render()
end
local function s32(v)if v>=0x80000000 then return v-0x100000000 end;return v end
local labels,buttons={},{}
for i=1,8 do labels[i]=lvgl.Label(root,{text='',w=width-24,h=30,text_color=C.text})end
-- test24 top time: centred inside the top arc on installer +
-- app pages. place() clamps x/w to the capsule inset, so at
-- y=14 the label is narrowed to the arc-safe chord and the
-- centred HH:MM is never clipped by the curved top edge.
local time_label=lvgl.Label(root,{text='',w=120,h=28,text_color=C.text})
-- Installer progress bar (release-2): track + fill, shown only
-- on the installing page.
local prog_track=lvgl.Object(root,{w=width-48,h=14,bg_color=C.card,bg_opa=lvgl.OPA(100),border_width=0,pad_all=0,radius=7})
prog_track:clear_flag(lvgl.FLAG.SCROLLABLE)
local prog_fill=lvgl.Object(root,{w=8,h=14,bg_color=C.accent,bg_opa=lvgl.OPA(100),border_width=0,pad_all=0,radius=7})
prog_fill:clear_flag(lvgl.FLAG.SCROLLABLE)
-- test24 keypad pool: IME letters/candidates, pairing-code
-- digits, small page actions. Same object+child-label shape
-- as buttons so host click-by-text works identically.
local keys={}
for i=1,40 do
 local b=lvgl.Object(root,{w=36,h=40,bg_opa=lvgl.OPA(100),border_width=0,pad_all=0,radius=10})
 b:clear_flag(lvgl.FLAG.SCROLLABLE);b:add_flag(lvgl.FLAG.CLICKABLE)
 local t=lvgl.Label(b,{text='',text_color=C.wxtext,align=lvgl.ALIGN.CENTER})
 local item={object=b,text=t};keys[i]=item
 b:onevent(lvgl.EVENT.CLICKED,function()if item.enabled and item.action then protect(item.action)end end)
end
for i=1,6 do
 local b=lvgl.Object(root,{w=width-24,h=48,bg_opa=lvgl.OPA(100),border_width=0,pad_all=0,radius=16})
 b:clear_flag(lvgl.FLAG.SCROLLABLE);b:add_flag(lvgl.FLAG.CLICKABLE)
 local t=lvgl.Label(b,{text='',text_color=C.text,align=lvgl.ALIGN.CENTER})
 local item={object=b,text=t};buttons[i]=item
 b:onevent(lvgl.EVENT.CLICKED,function()if item.enabled and item.action then protect(item.action)end end)
end
-- Fit each complete rectangle inside the capsule, with an 8 px arc margin.
-- On 212 x 520, the end caps have radius 106 and centres at y=106/414.
-- (Same geometry as lua/main.lua, the r3 client app, proven on hardware.)
-- LESSON FROM TEST3 (2026-12-10): the old place() treated the pill
-- screen as a circle of radius 106 centred at y=260, so any element
-- whose centre was more than ~98 px from y=260 got width 0 — the home
-- buttons (y=372/442), the title (y=86) and the back button (y=26)
-- were invisible and untappable, while only mid-screen lines showed.
-- test1/test2 never caught it because they auto-started on load and
-- never needed a tap. The correct dy is the distance into the end
-- caps, not from the vertical centre.
local function place(obj,x,y,w,h)
 y,h=math.floor(y*height/520),math.floor(h*height/520)
 local radius=width/2
 local dy=math.max(0,radius-y,y+h-(height-radius))
 local inset=math.max(16,math.ceil(radius-math.sqrt(math.max(0,(radius-8)*(radius-8)-dy*dy))))
 x=math.max(x or inset,inset);w=math.min(w or width-2*inset,width-inset-x)
 obj:set{w=w,h=h,align={type=lvgl.ALIGN.TOP_LEFT,x_ofs=x,y_ofs=y}}
 obj:clear_flag(lvgl.FLAG.HIDDEN)
end
local function text(i,value,y,size,h,color,x,w)
 local o=labels[i];place(o,x,y,w,h)
 o:set{text=value,text_font=font(size),text_color=color or C.text,text_align=2}
end
local function button(i,value,y,h,action,kind,enabled,x,w)
 local b=buttons[i];b.enabled=enabled~=false;b.action=action
 place(b.object,x,y,w,h)
 local wx=(app.page=='chat' or app.page=='conv' or app.page=='phrases' or app.page=='role'
  or app.page=='ime' or app.page=='paircode' or app.page=='group'
  or app.page=='add' or app.page=='settings' or app.page=='confirm')
 b.object:set{radius=24,bg_color=not b.enabled and (wx and 0xdcdcdc or 0x252b2d) or kind=='primary' and (wx and C.wxprimary or C.accent) or kind=='stop' and C.stop or (wx and C.wxwhite or C.card)}
 b.text:set{text=value,text_font=font(18),text_align=2,text_color=not b.enabled and (wx and 0xaaaaaa or 0x65706d) or kind=='primary' and (wx and C.wxwhite or C.dark) or (wx and C.wxtext or C.text)}
end
local function key(i,value,x,y,w,h,action,kind,enabled,size)
 local b=keys[i];if not b then return end
 b.enabled=enabled~=false;b.action=action
 place(b.object,x,y,w,h)
 b.object:set{radius=10,bg_color=not b.enabled and 0xdcdcdc or kind=='primary' and C.wxprimary or C.wxwhite}
 b.text:set{text=value,text_font=font(size or 16),text_align=2,text_color=not b.enabled and 0xaaaaaa or kind=='primary' and C.wxwhite or C.wxtext}
end
local function clock_text()
 local ok,s=pcall(os.date,'%H:%M')
 if ok and type(s)=='string' and s:match('^%d%d:%d%d$') then return s end
 return '--:--'
end
local function draw_time(wxpage)
 place(time_label,math.floor((width-120)/2),14,120,28)
 time_label:set{text=clock_text(),text_font=font(20),
  text_align=2,text_color=wxpage and C.wxtext or C.text}
end
-- test22 WeChat-style bubbles: 4 rows, bubble background + text
-- label, NO avatars (user request). The text label is a CHILD of
-- the bubble background, so it is positioned in bubble-local
-- coordinates; test21 placed it with absolute screen coordinates
-- (place()), which pushed it outside the bubble — own and peer
-- bubble text never showed on hardware. Created once, hidden
-- except on the chat page.
local bubbles={}
for i=1,4 do
 local bg=lvgl.Object(root,{w=140,h=44,bg_opa=lvgl.OPA(100),border_width=0,pad_all=0,radius=10})
 bg:clear_flag(lvgl.FLAG.SCROLLABLE)
 local t=lvgl.Label(bg,{text='',text_color=C.wxtext})
 bubbles[i]={bg=bg,text=t}
end
local function bubble(i,entry,peer,y)
 local b=bubbles[i]
 local mine=entry.dir=='me'
 local mark=mine and ((entry.state=='delivered' or entry.state=='sent') and ' ✓' or entry.state=='failed' and ' ✗' or ' …')
  or entry.state=='raw' and ' ·裸' or entry.state=='group' and ' ·群' or ''
 local body=short(entry.text..mark,11)
 place(b.bg,mine and width-156 or 16,y,140,44)
 b.bg:set{bg_color=mine and C.wxgreen or C.wxwhite}
 b.text:clear_flag(lvgl.FLAG.HIDDEN)
 b.text:set{text=body,w=120,h=26,text_font=font(16),text_align=2,text_color=C.wxtext,align={type=lvgl.ALIGN.TOP_LEFT,x_ofs=10,y_ofs=10}}
end
go=function(page)
 -- beta.5 silent restore stays on the friend list: background
 -- chain pages must not hijack the opening screen.
 if app.restore_silent and page=='problem' then recover_to_conv();return end
 if app.restore_silent and (page=='running' or page=='chat'
   or page=='steps' or page=='client') then app.page='conv'
 else app.page=page end
end
-- beta.3 bottom tab bar (user sketch): 1 friend list,
-- 2 add friend, 3 settings. y=430 keeps all three cells
-- inside the bottom arc chord (place() would crush the
-- outer cells any lower). Keys 37-39 are reserved for tabs.
local function draw_tabs()
 local tabs={{'好友','conv'},{'添加','add'},{'设置','settings'}}
 for i,t in ipairs(tabs) do
  local label,page=t[1],t[2]
  key(36+i,label,29+(i-1)*53,430,48,44,function()go(page)end,
   app.page==page and 'primary' or nil,true,16)
 end
end
local function problem(title,message)
 if app.restore_silent then log('restore degraded: '..tostring(title));recover_to_conv();return end
 set_stage('E1')
 app.problem_title=title;app.problem_message=message;app.problem_code=nil
 -- test9b: a named-step page must not show a stale raw error from an
 -- earlier show_error — every named page carries its own code.
 app.problem_raw1=nil;app.problem_raw2=nil;app.problem_stage=nil
 go('problem')
end
local function show_error(err)
 log('UI '..tostring(err))
 if app.restore_silent then recover_to_conv();return end
 set_stage('E1')
 -- test9b: the raw error text is shown on the problem page itself
 -- (in memory — no /tmp dependency). test9 on band showed a codeless
 -- '设备未响应' page with an empty log, so the error was invisible
 -- and the retry looped forever. The first line of the error, plus a
 -- stage tag when known, now fits the page's two 24-char lines.
 local raw=tostring(err):match('^([^\n]*)') or ''
 local code=raw:match('%[([A-Z][A-Z0-9%-]*)%]')
 if tostring(err):find('重启',1,true) then problem('请重启手环','重启后再打开测试')
 else problem('设备未响应','靠近后重试')end
 app.problem_code=code
 local stage=app.boot_stage or app.phase
 local tag=nil
 if stage=='start' then tag='[启动] '
 elseif stage=='poll' then tag='[轮询] ' end
 -- test9d: a Lua runtime error carries a location prefix
 -- ('.../watchface/market/000000399921//_lua/script.lua:NNN: msg')
 -- which ate the whole 48-char window on band (2026-12-12 photo:
 -- '[启动] ...pp/watchface/mar' / 'ket/000000399921//_lua/s'),
 -- hiding the actual message. Strip the 'path:line: ' prefix; if
 -- the message still does not fit beside the tag, keep its tail
 -- (the informative end, e.g. the nil field's name). Level-0 errors
 -- have no prefix and keep the old head display unchanged.
 local stripped=raw:match('^.-:%d+: (.*)$')
 local msg=stripped or raw
 local shown
 if tag then shown=tag..(stripped and tail_chars(msg,43) or msg)
 else shown=stripped and tail_chars(msg,48) or msg end
 app.problem_raw1,app.problem_raw2=split_chars(shown,24,24)
 app.problem_stage=stage
 -- test9c: freeze the problem page on the FIRST error. The 250 ms
 -- timer would otherwise re-poll the half-made transport on the next
 -- tick, throw 'BLE not started', and overwrite this page with the
 -- echo (plus log 'UI BLE not started' on every tick, pushing the
 -- original line out of the log tail). While frozen, update()
 -- returns early, so the original error stays on screen indefinitely
 -- until the user taps a step button. Cleared by boot_step /
 -- run_step / check_alive / stop_adv (a fresh user-initiated step)
 -- and on worker-up. Named problem pages (problem()) do NOT freeze:
 -- the transport is still up there and polling must continue.
 app.error_frozen=true
end
protect=function(fn)
 if not alive or not active or busy then return end
 busy=true;local ok,err=pcall(fn);busy=false
 if not ok then show_error(err)end
 render()
end
-- Server state block (State+776, 32 words; layout mirrors native/bridge.c).
-- test6 adds heap_opaque (word 22, variant A's mm_malloc opaque — Umem,
-- see P2B-IPC67-CRASH2.md §2) and adv_variant (word 23: 0 none, 26 op 26,
-- 30 op 30, 32 op 32). test7 adds sram_opaque (word 24, variant A' SRAM
-- opaque, expected 0x200eacf8-0x2015f274). test9 adds started (word 25,
-- op 29 idempotent flag, survives stop), start_fail_idx (word 26,
-- 0xFFFFFFFF = unknown element on a fresh-start failure), alive_node
-- (word 27, N = *(adv_ptr+8) from the last op 34) and alive_head
-- (word 28, SAL advertiser-list first node [0x200c3854] from the last
-- op 34; test9 recorded [0x200c3850] = sentinel.prev). test9e adds
-- alive_srv (word 29, S = *(N+8)), alive_last (word 30, sentinel.prev
-- [0x200c3850]), alive_id (word 31, adv id byte [N+0xc]) and
-- alive_timer (word 32, [N+0x1c]) — op 34 diagnostics; N/S/adv_ptr are
-- Umem heap pointers, not SRAM (see native/bridge.c srv_adv_alive).
local function read_srv()
 local w=transport.peek(776,62)
 -- test10 rx_data: words 46-53, little-endian bytes.
 local rxb={}
 for i=46,53 do
  local v=w[i]
  rxb[#rxb+1]=string.char(v%256,math.floor(v/256)%256,math.floor(v/65536)%256,math.floor(v/16777216)%256)
 end
 return {enable_rc=s32(w[1]),short_rc=s32(w[2]),builder_rc=s32(w[3]),ipc68_rc=s32(w[4]),cleanup_rc=s32(w[2]),old_reg=w[3],foreign_count=w[9],
  adv_ptr=w[5],cb_event=w[6],cb_status=w[7],record=w[8],handle_base=w[9],
  adv_running=w[10],step=w[11],opaque=w[17],
  reg_rc=s32(w[18]),reg_obj=w[19],start_rc=s32(w[20]),reg_slot=w[21],
  heap_opaque=w[22],adv_variant=w[23],sram_opaque=w[24],
  started=w[25],start_fail_idx=w[26],alive_node=w[27],alive_head=w[28],
  alive_srv=w[29],alive_last=w[30],alive_id=w[31],alive_timer=w[32],
  diag_gate=w[33],diag_hci_if=w[34],diag_mgr_en=w[35],diag_bitmap=w[36],
  diag_list=w[37],diag_cb1=w[38],diag_opq0=w[39],
  evt_total=w[33],last_evt=w[34],diag_inst=w[35],diag_head=w[36],
  diag_first=w[37],diag_btobj=w[38],diag_cb=w[39],
  chain_flags=w[8], -- test14: record word repurposed (see bridge.c)
  rx_count=w[40],rx_len=w[41],rx_handle=w[42],rx_arg=w[43],
  rx_peer0=w[44],rx_peer1=w[45],rx_data=table.concat(rxb),
  conn_count=w[54],disc_count=w[55],
  conn_state=w[56]%256,read_count=math.floor(w[56]/256)%256,
  notify_rc=s32(w[57]),notify_count=w[58],cb_table=w[59],
  cb_orig_conn=w[60],cb_orig_disc=w[61],
  -- test11 diag2 (word 62): cccd count/value, other-handle
  -- writes, last read handle (see native/bridge.c).
  cccd_count=(w[62] or 0)%256,cccd_val=math.floor((w[62] or 0)/256)%256,
  other_count=math.floor((w[62] or 0)/65536)%256,
  read_handle=math.floor((w[62] or 0)/16777216)%256}
end
-- Printable view of the last write (first 18 bytes) + hex view.
local function rx_text(s)
 if not s or (s.rx_count or 0)==0 then return '' end
 local n=math.min(s.rx_len or 0,18)
 return ((s.rx_data or ''):sub(1,n):gsub('.',function(c)
  local b=c:byte();if b>=32 and b<127 then return c end;return '.' end))
end
local function rx_hex(s)
 if not s or (s.rx_count or 0)==0 then return '' end
 local n=math.min(s.rx_len or 0,10);local out={}
 for i=1,n do out[#out+1]=string.format('%02x',(s.rx_data or ''):byte(i) or 0) end
 return table.concat(out,' ')
end
local function peer_hex(s)
 if not s then return '------------' end
 local p0,p1=s.rx_peer0 or 0,s.rx_peer1 or 0
 return string.format('%02x%02x%02x%02x%02x%02x',p0%256,math.floor(p0/256)%256,
  math.floor(p0/65536)%256,math.floor(p0/16777216)%256,p1%256,math.floor(p1/256)%256)
end
-- test14 chain flags (native record word): bits 5..0 =
-- shadow512 / svc-in-list / disc-slot / conn-slot / reg-cb /
-- first-is-ours. Shadow disabled in test14, so advertising +
-- connected expect 011111.
local function chain_text(s)
 local f=(s and s.chain_flags) or 0
 local out={}
 for i=5,0,-1 do out[#out+1]=(math.floor(f/2^i)%2==1) and '1' or '0' end
 return table.concat(out)
end
local function log_srv(tag)
 local s=app.srv
 log(string.format('%s rc=%d step=%d enable=%d ipc68=%d adv_ptr=0x%08x running=%d reg=%d obj=0x%08x start=%d started=%d variant=%d cb_table=0x%08x orig_conn=0x%08x orig_disc=0x%08x conn=%d disc=%d state=%d read=%d rx=%d len=%d handle=%d arg=%d peer=%s notify_rc=%d notify=%d cccd=%d/%d other=%d read_h=%d cleanup=%d old_reg=0x%08x foreign=%d',
  tag,app.last_rc or -999,s.step,s.enable_rc,s.ipc68_rc,s.adv_ptr,s.adv_running,s.reg_rc,s.reg_obj,s.start_rc,s.started or 0,s.adv_variant or 0,s.cb_table or 0,s.cb_orig_conn or 0,s.cb_orig_disc or 0,s.conn_count or 0,s.disc_count or 0,s.conn_state or 0,s.read_count or 0,s.rx_count or 0,s.rx_len or 0,s.rx_handle or 0,s.rx_arg or 0,peer_hex(s),s.notify_rc or 0,s.notify_count or 0,s.cccd_count or 0,s.cccd_val or 0,s.other_count or 0,s.read_handle or 0,s.cleanup_rc or 0,s.old_reg or 0,s.foreign_count or 0)
  ..string.format(' evt=%d last=%d inst=0x%08x head=0x%08x first=0x%08x btobj=0x%08x cb=0x%08x chain=%d',s.evt_total or 0,s.last_evt or 0,s.diag_inst or 0,s.diag_head or 0,s.diag_first or 0,s.diag_btobj or 0,s.diag_cb or 0,s.chain_flags or 0))
end
local function send_op(op,data)
 transport.send(op,0,0,data or '')
 app.deadline=os.time()+15
end
-- Start one step. Server steps attach first when needed (test2 fix):
-- op 1 is the only op that clears the closing flag set by
-- transport.start(); every other op is refused with -125 while
-- closing==1. Returns false (with a problem page shown) if the worker
-- is wedged.
local function run_step(idx)
 local step=STEPS[idx]
 if not step then return false end
 -- test9c: a user-initiated step unfreezes the timer (see show_error).
 app.error_frozen=nil
 if transport and transport.pending then
  problem('工作线程未响应','重启手环后重试');app.problem_code='WORKER-STUCK';return false
 end
 if step.key=='register' then
  -- test14: any-path guard. Preflight ran at boot; if the owner
  -- record no longer names THIS image (overwrite install / another
  -- resident took over since boot), registering now could stack a
  -- duplicate on a live old service. Refuse and require reboot.
  local saved=adapter.read('/tmp/o66-native-ble-lock/owner')
  local ocrc,osize
  if saved then local _,c,z=saved:match('^(%x+) (%x+) (%d+)\n$');if c then ocrc,osize=tonumber(c,16),tonumber(z) end end
  if ocrc~=(profile.image_crc or -1) or osize~=IMAGE_SIZE then
   log('register owner mismatch, refusing duplicate risk')
   app.problem_title='旧注册仍在';app.problem_message='请重启备用手环后再打开测试（勿直接重装覆盖）'
   app.problem_code='REG-DUP-REBOOT';go('problem');render();return false
  end
 end
 app.work={idx=idx,op=step.op,key=step.key,name=step.name,attaching=false,
  data=(step.key=='register' and app.old_reg) and string.pack('<I4',app.old_reg) or nil}
 if step.op and step.op~=1 and not app.attached then
  -- Attach first, then the wanted op (see update() 'working' phase).
  app.work.attaching=true
  send_op(1)
 else
  send_op(step.op,app.work.data)
 end
 app.phase='working';go('running');render()
 return true
end
-- test12 preflight: find a previous resident's GATT registration
-- through the transport owner record BEFORE creating a new
-- resident. Same CRC/size = same resident (attach, no duplicate).
-- Different CRC/size + live header (magic/version/size/crc match
-- the owner record) + reg_obj set = an old registration still in
-- bluetoothd: return it so op 28 unregisters it first. Header
-- mismatch = resident absent (reboot cleared bluetoothd; /tmp
-- owner record survived) -> proceed. Unreadable/unknown -> block:
-- registering blind is exactly how duplicates stacked up.
-- Old advertising/connected -> block and ask for reboot: deleting
-- a live advertiser's server is unproven and unnecessary.
local function mw_words(address,count)
 local path='/tmp/p2b-mw.txt'
 adapter.remove(path)
 if not adapter.run(string.format('mw %08x %x > %s',address,count*4,path)) then return nil end
 local text=adapter.read(path)
 if not text or #text>16384 then return nil end
 local out={}
 for line in text:gmatch('[^\r\n]+') do
  local a,v=line:match('^%s*([%xxX]+)%s*=%s*0[xX](%x+)%s*$')
  if not a or tonumber(a:gsub('^0[xX]',''),16)~=address+#out*4 or not v or #v>8 then return nil end
  out[#out+1]=tonumber(v,16)
 end
 if #out~=count then return nil end
 return out
end
local function old_registration()
 local saved=adapter.read('/tmp/o66-native-ble-lock/owner')
 if not saved then return nil end
 local ptr,crc,size=saved:match('^(%x+) (%x+) (%d+)\n$')
 -- beta.5: corrupt owner record must read as unknown, not
 -- throw tonumber(nil) into the opening error page.
 if not ptr then return {unknown=true} end
 ptr,crc,size=tonumber(ptr,16),tonumber(crc,16),tonumber(size)
 local lo=profile.heap_start or 0x3c337078
 local hi=profile.heap_end or 0x3cfefff8
 if ptr%4~=0 or ptr-size<=lo or ptr+18920>=hi or size<128 or size>32768 then
  return {unknown=true}
 end
 local header=mw_words(ptr+32,4)
 local live=header and (header[1]==0x36424c45 and header[2]==0x10004 and header[3]==size and header[4]==crc)
 local same=(crc==(profile.image_crc or -1) and size==IMAGE_SIZE)
 if live and same then return nil end -- attach to our own resident
 if same and not header then return nil end -- mw unreadable: transport decides
 -- test14: header mismatch used to mean "absent, proceed" — a
 -- bypass if the old resident image was overwritten/killed while
 -- its bluetoothd registration lived on (events then go to the
 -- old State; test13 overwrite-install report). The srv block
 -- sits in the same State: a plausible reg_obj + consistent
 -- step/started/cb_table means a registration may still exist
 -- in bluetoothd regardless of the header. Refuse; reboot is
 -- the only dedup. Inconsistent/zero srv = reboot cleared it.
 local w=mw_words(ptr+776,62)
 if not w then return {unknown=true} end
 local reg,adv_running,step,started=w[19],w[10],w[11],w[25]
 local conn_state=(w[56] or 0)%256
 local function plausible(p) return p and p%4==0 and p>lo and p<hi end
 if not plausible(reg) then
  if live then return nil end -- live resident, never registered
  return nil -- absent resident: reboot already cleared bluetoothd
 end
 if not live and not (step and step>=2 and step<=4 and plausible(w[59])) then
  return nil -- srv block inconsistent: reboot garbage, not a live reg
 end
 if adv_running==1 or step==4 or conn_state==1 then
  return {blocked=true,reg=reg,step=step,started=started,same=same}
 end
 return {reg=reg,state=ptr,step=step,started=started,stale_header=not live,same=same}
end
-- Boot the worker (step 1). Nothing else runs until the user taps.
-- beta.3 reuse: a previous resident still advertising /
-- connected is a live session, not a failure. Attach to it
-- (transport attach-only: no payload reinstall, no second
-- GATT registration) and let the normal worker-up path read
-- srv.step and restore. Returns true when attached.
local function try_reuse_old()
 local t=BLE.new(native,profile,image,adapter)
 local ok,err=pcall(function()t.start(nil,true)end)
 if not ok then log('attach-only reuse failed: '..tostring(err));return false end
 transport=t
 app.attached=false;app.work=nil
 app.phase='starting';app.deadline=os.time()+20
 log('reusing live old resident/broadcast (attach-only)')
 return true
end
local function boot_step(auto,from_restore,phone)
 if not from_restore then app.restore_silent=false end
 set_stage(app.restore_silent and 'R1' or 'B1')
 app.role='server'
 -- beta.6 phone mode is the same broadcast server; only the
 -- peer identity / plain-text notify / session kind differ.
 app.phone_mode=phone and true or (from_restore and app.session.kind=='phone') or false
 app.session.kind=app.phone_mode and 'phone' or 'band'
 if app.phone_mode then
  app.session.phone_name=app.session.phone_name or '手机'
  app.session.paired_name=app.session.phone_name
 end
 app.auto=auto and true or false
 app.auto_retries=0;app.attach_retries=0
 app.session.role='server';if save_session then save_session() end
 -- test9c: unfreeze — the user tapped a step, so the timer may poll
 -- again. Must clear BEFORE transport.start(): the ticks between
 -- start and worker-up are what detect status==1. Capture the old
 -- value first: a frozen half-made transport must NOT take the
 -- 'worker already up' branch below.
 local was_frozen=app.error_frozen
 app.error_frozen=nil
 -- beta.4: switching back to broadcast over a client session
 -- must not leave the client polling the same transport.
 if client_session and not client_session.closed then
  pcall(client_session.close);client_session=nil
 end
 -- beta.4: a tap while the auto chain is already in flight is
 -- not a stuck worker (beta.3 mapped it to 连接超时/对方未响应).
 if transport and (app.phase=='starting'
   or (app.phase=='working' and app.work and app.work.idx>=2)) then
  go('running');render();return
 end
 if transport and transport.pending
   and not (app.work and app.work.key=='chatnotify') then
  problem('工作线程未响应','重启手环后重试');app.problem_code='WORKER-STUCK';return
 end
 if transport and not transport.closed and not was_frozen then
  -- Worker already up: reuse the running session (test24
  -- restore — never re-run ENABLE into rc=-16 STEP-BUSY).
  -- (test9c: was_frozen above still forces a fresh transport.)
  if app.step>=6 then go('chat')
  elseif app.auto then auto_advance()
  else go('steps') end
  render();return
 end
 local old=old_registration()
 if old and (old.blocked or old.reg) then
  -- beta.3: reuse the live resident/broadcast instead of
  -- reporting 操作未完成 for a session that is actually up
  -- (beta.2 photo). beta.4: if attach-only fails but the old
  -- resident is our own image and not live-advertising/
  -- connected, fall through to the normal start below, which
  -- re-attaches to the same resident and resumes from
  -- srv.step — a clean rebuild, not an error page. Only a
  -- foreign live session still asks for a reboot, because
  -- registering over it could stack a duplicate service.
  log(string.format('preflight old registration reg=0x%08x step=%d blocked=%s, trying attach-only reuse',
   old.reg,old.step or -1,tostring(old.blocked)))
  if try_reuse_old() then
   server_chat();go('running');render();return
  end
  if old.blocked or not old.same then
   app.problem_title='旧会话仍在';app.problem_message='旧连接还在运行，请重启手环后重新打开'
   app.problem_code='REG-DUP-REBOOT';go('problem');render();return
  end
  log('attach-only failed on own resident, falling back to normal start')
 end
 -- old.unknown (owner record unreadable / mw silent) also falls
 -- through: transport.start parses/evicts/reinstalls itself,
 -- and a genuine failure is caught below with reboot wording.
 app.old_reg=nil
 -- beta.4: transport.start used to throw straight into
 -- show_error, whose codeless page release mapped to
 -- 对方未响应 — but broadcast needs no peer (beta.3 photo).
 -- Catch it, rebuild the transport once from scratch, and
 -- only then report 需要重启恢复.
 local started=false
 local start_err=nil
 -- Manual diagnostic boot keeps the raw error page (test9c);
 -- only the one-tap auto broadcast rebuilds and retries.
 for attempt=1,(app.auto and 2 or 1) do
  transport=BLE.new(native,profile,image,adapter)
  -- test9b: remember which half of the boot threw, so the problem
  -- page can tag the raw error '[启动] ' (inside transport.start) or
  -- '[轮询] ' (inside update()'s poll). Cleared on worker-up below.
  app.boot_stage='start'
  local ok,err=pcall(function()
   transport.start(function()if render then render()end end)
  end)
  if ok then started=true;break end
  start_err=err
  log('transport start failed attempt '..attempt..': '..tostring(err))
  -- Only close when rebuilding for another attempt; the
  -- manual diagnostic page keeps its half-made transport
  -- untouched for the frozen-page evidence (test9c).
  if attempt<(app.auto and 2 or 1) then pcall(transport.close) end
  -- Manual failure keeps the half-made transport reference:
  -- the problem page retry routing and frozen-page evidence
  -- depend on it, and was_frozen forces a fresh one on retry.
  if app.auto then transport=nil end
 end
 if not started then
  if not app.auto then error(start_err,0) end
  app.problem_title='需要重启恢复';app.problem_message='请重启手环后重新打开'
  app.problem_code='INIT-START';go('problem');render();return
 end
 app.boot_stage='poll'
 if transport.recovered_from then log('BLE recovered: '..transport.recovered_from) end
 -- test14: one-char install provenance on the broadcast page.
 -- 装覆 = fresh install over a different-CRC owner (overwrite
 -- without reboot), 装旧 = stale resident replaced, 装新 = no
 -- owner record, 装附 = attached to live same-image resident.
 app.install_tag=({['OWNER-CRC']='装覆',['ATTACH-STALE']='装旧',
  ['NO-OWNER']='装新',['OWNER-PARSE']='装坏'})[transport.recovered_from or ''] or '装附'
 app.attached=false;app.work=nil
 app.phase='starting';app.deadline=os.time()+20
 server_chat()
 go('running');render()
end
local function next_step()
 local idx=app.step+1
 if idx>6 then return end
 if idx==1 then boot_step() else run_step(idx) end
end
-- Test9 alive check (CRASH4 §6.1): native op 34 walks the SAL
-- advertiser list for N = *(adv_ptr+8) and returns 1 (present) /
-- 0 (absent). Offered only while advertising (step 6). Elapsed time
-- is captured at the TAP (250 ms ticks since the broadcast tap),
-- not at completion, so the two taps read ~0.5 s and >=3 s. The
-- result line and the node/head values are logged to
-- /tmp/p2b-test.log, so the log page retrieves them after a reboot.
local function check_alive()
 -- test9c: a user-initiated step unfreezes the timer (see show_error).
 app.error_frozen=nil
 if transport and transport.pending then
  problem('工作线程未响应','重启手环后重试');app.problem_code='WORKER-STUCK';return
 end
 local s=app.srv
 if not (s and s.adv_running==1 and (s.adv_ptr or 0)~=0) then
  app.problem_title='未在广播';app.problem_message='请先点「广播 type5」再检查存活'
  app.problem_code='ALIVE-NOADV';go('problem');render();return
 end
 app.alive_elapsed=((app.ticks or 0)-(app.adv_ticks or 0))*0.25
 app.work={idx=0,op=34,key='alive',name='检查存活',attaching=false}
 if not app.attached then
  app.work.attaching=true
  send_op(1)
 else
  send_op(34)
 end
 app.phase='working';go('running');render()
end
-- Test10 notify (op 36): IPC 137 'BandChat hello' to the peer the
-- handlers captured. Phone must subscribe to TX notifications first.
local function send_notify()
 app.error_frozen=nil
 if transport and transport.pending then
  problem('工作线程未响应','重启手环后重试');app.problem_code='WORKER-STUCK';return
 end
 app.work={idx=0,op=36,key='notify',name='发通知',attaching=false}
 if not app.attached then
  app.work.attaching=true;send_op(1)
 else
  send_op(36)
 end
 app.phase='working';go('running');render()
end
local function stop_adv()
 -- test9c: a user-initiated step unfreezes the timer (see show_error).
 app.error_frozen=nil
 if transport and transport.pending then
  problem('工作线程未响应','重启手环后重试');app.problem_code='WORKER-STUCK';return
 end
 -- §7 fix (P2B-IPC67-CRASH.md): after a reboot there is no running
 -- advertisement (adv_ptr==0), so there is nothing to stop. Do NOT
 -- send op 27: server_stop would return -22 and the old UI showed
 -- the bare 'IPC68 失败 rc=-22'. Say so instead.
 local ptr=app.srv and app.srv.adv_ptr or 0
 if ptr==0 then
  log('stop tapped with adv_ptr=0, no op sent (IPC68-NONE)')
  app.problem_title='没有正在运行的广播';app.problem_message='重启已清除广播，无需停止'
  app.problem_code='IPC68-NONE';go('problem');render();return
 end
 app.work={idx=0,op=27,key='stop',name='停止广播',attaching=false}
 if not app.attached then
  app.work.attaching=true
  send_op(1)
 else
  send_op(27)
 end
 app.phase='working';go('running');render()
end
-- Name a failed step. A -125 is the closing guard (attach missing),
-- never an ENABLE failure; a -22 on a staged op is a wrong-order tap.
-- A -30 on register means the client instance's +0xac slot is already
-- occupied by something that is not our registration list (see
-- native/bridge.c srv_register); a -16 on register means the service
-- is already registered this boot (idempotent re-run after a stop).
local function diagnose(work,rc)
 local s=app.srv or {}
 local code=STEP_CODE[work.key] or 'STEP'
 if rc==-125 then
  return '服务端未就绪','op '..work.op..' 被关闭守卫拒绝 rc=-125（未先发 attach op 1）',code..'-CLOSING'
 elseif rc==-22 and work.key=='stop' then
  -- §7 backstop: op 27 was somehow sent with nothing advertising
  -- (the stop_adv guard normally prevents this). -22 is correct
  -- behaviour, not a failure: name it instead of 'IPC68 失败'.
  return '没有正在运行的广播','重启已清除广播，无需停止','IPC68-NONE'
 elseif rc==-22 and work.key=='alive' then
  return '未在广播','请先点「广播 type5」再检查存活','ALIVE-NOADV'
 elseif rc==-5 and work.key=='alive' then
  return '存活节点异常','adv_ptr+8 不在 Umem 堆：0x'..string.format('%08x',s.alive_node or 0),'ALIVE-NODE'
 elseif rc==-6 and work.key=='alive' then
  return '存活指针异常','adv_ptr 不在 Umem 堆：0x'..string.format('%08x',s.adv_ptr or 0),'ALIVE-PTR'
 elseif rc==-7 and work.key=='alive' then
  return '存活链已断','不在链表 node=0x'..string.format('%08x',s.alive_node or 0)..' srv=0x'..string.format('%08x',s.alive_srv or 0)..' head=0x'..string.format('%08x',s.alive_head or 0)..' last=0x'..string.format('%08x',s.alive_last or 0),'ALIVE-CHAIN'
 elseif rc==-22 and (work.key=='enable' or work.key=='register' or work.key=='start' or work.key=='advB5') then
  return '步骤顺序错误','请按顺序点：先完成上一步（rc=-22）','STEP-ORDER'
 elseif rc==-16 then
  return '此步已在运行或已完成',work.name..' 拒绝 rc=-16','STEP-BUSY'
 elseif rc==-31 and work.key=='notify' then
  return '尚无手机地址','先让手机连接并写一次特征，再发通知','NOTIFY-NOPEER'
 elseif rc==-22 and work.key=='notify' then
  return '未在广播','请先完成广播 type5 再发通知','NOTIFY-NOADV'
 elseif rc==-32 and work.key=='register' then
  return '旧注册仍在','同会话注销已禁用，请重启备用手环后再测','REG-DUP-REBOOT'
 elseif rc==-34 and work.key=='register' then
  return '旧注册校验失败','旧对象形态异常，未注册新服务，请重启手环','REG-CLEAN-CHECK'
 elseif rc==-33 then
  return '注册状态不明','上次注册/启动失败可能已部分生效，请重启手环','REG-POISON'
 elseif rc==-30 and work.key=='register' then
  return '注册槽位被占用','实例 +0xac 槽位已有值 0x'..string.format('%08x',s.reg_slot or 0)..'，不是本测试的注册表','REG-SLOT'
 elseif work.key=='enable' and s.step==0 and s.enable_rc~=0 and s.enable_rc~=nil then
  return '启动服务端失败','ENABLE 失败 rc='..rc..' enable_rc='..s.enable_rc,'ENABLE'
 elseif work.key=='enable' and (s.enable_rc==0 or s.enable_rc==nil) then
  return '启动服务端失败','ENABLE 未执行 rc='..rc,'SRV-STEP0'
 else
  return '启动服务端失败',work.name..' 失败 rc='..rc,code
 end
end
local function finish_step(work,rc)
 app.last_rc=rc;app.srv=read_srv();log_srv('op'..work.op)
 if work.key=='chatnotify' then
  -- Chat frame notify: rc!=0 (e.g. -31 no peer yet) is not a
  -- problem page; the chat layer retries on ack timeout.
  if rc~=0 then log('chat notify rc='..rc) end
  app.phase='idle';app.work=nil;return
 end
 if work.key=='inject' then
  local ok_app,ad=pcall(read_app)
  if ok_app then app.app_diag=ad end
  local codes={[0]='APP-OK',[-43]='APP-NOPATCH',[-42]='APP-NODESC',
   [-41]='APP-IDBUSY',[-40]='APP-IDBAD',[-12]='APP-NOMEM'}
  app.inject_code=codes[rc] or ('APP-FAIL'..rc)
  log(string.format('inject rc=%d code=%s id=%d state=%d patch=%d desc=0x%08x page=0x%08x counter=%d->%d',
   rc,app.inject_code,(ad and ad.id) or 0,(ad and ad.state) or 0,
   (ad and ad.patch) or 0,(ad and ad.desc) or 0,(ad and ad.page) or 0,
   (ad and ad.counter_before) or 0,(ad and ad.counter_after) or 0))
  app.phase='idle';app.work=nil;go('installed');return
 end
 if work.key=='alive' then
  -- op 34 returns 1 (present) / 0 (absent) — both are valid
  -- outcomes, not errors; only a negative rc is a failure.
  if rc<0 then
   local title,msg,code=diagnose(work,rc)
   app.problem_title=title;app.problem_message=msg;app.problem_code=code;go('problem')
   app.phase='idle';app.work=nil
   return
  end
  local s=app.srv
  local found=(rc==1)
  local eltxt=string.format('%.1f秒',app.alive_elapsed or 0)
  log(string.format('alive found=%d node=0x%08x head=0x%08x last=0x%08x srv=0x%08x id=%d timer=0x%08x evt=%d last_evt=%d inst=0x%08x listhead=0x%08x first=0x%08x btobj=0x%08x cb=0x%08x reg=0x%08x %s',found and 1 or 0,s.alive_node or 0,s.alive_head or 0,s.alive_last or 0,s.alive_srv or 0,s.alive_id or 0,s.alive_timer or 0,s.evt_total or 0,s.last_evt or 0,s.diag_inst or 0,s.diag_head or 0,s.diag_first or 0,s.diag_btobj or 0,s.diag_cb or 0,s.reg_obj or 0,eltxt))
  app.diag_lines={string.format('事%d 末%d 首%04x 链%s',s.evt_total or 0,s.last_evt or 0,(s.diag_first or 0)%65536,chain_text(s)),
   string.format('inst%04x bt%04x',(s.diag_inst or 0)%65536,(s.diag_btobj or 0)%65536)}
  app.alive_count=(app.alive_count or 0)+1
  local bit=eltxt..(found and '在' or '不在')
  if app.alive_count==1 then
   app.alive_first_bit=bit
   -- adv id (slot+1) on the first line: id=2 means another
   -- advertiser (MiWear) holds slot 0 alongside ours.
   app.lines[#app.lines+1]='存活：'..(found and '在链表 ' or '不在链表 ')..eltxt..' id'..(s.alive_id or 0)
  else
   -- Second tap: one summary line keeps both results visible in
   -- the 7-line steps budget (6 step lines + 1 alive line).
   app.lines[#app.lines]='存活：'..(app.alive_first_bit or '')..' '..bit
  end
  app.phase='idle';app.work=nil;go('steps');return
 end
 if work.key=='notify' and rc==0 then
  local s=app.srv
  log('notify sent rc=0 count='..(s.notify_count or 0)..' peer='..peer_hex(s))
  app.notify_line='通知已发 #'..(s.notify_count or 0)..' rc=0'..(((s.rx_handle or 0)>2 and (s.rx_len or 0)~=2) and (' h'..s.rx_handle) or '')
  app.phase='idle';app.work=nil;go('steps');return
 end
 if rc==-16 and (work.key=='attach' or work.key=='enable' or work.key=='register'
   or work.key=='start' or work.key=='advB5') then
  -- test24 idempotent reuse: the resident already did this
  -- step (exit/reopen app). Treat as done, never STEP-BUSY.
  log('step '..work.key..' already running rc=-16, reusing session')
  app.attached=true
  app.step=math.max(app.step,work.idx)
  app.lines[#app.lines+1]=work.idx..' '..work.name..' 已运行（复用）'
  if work.key=='advB5' then app.adv_ticks=app.adv_ticks or app.ticks end
  app.phase='idle';app.work=nil
  if app.auto then auto_advance() else go('steps') end
  return
 end
 if rc~=0 and app.auto and app.role=='server' and work.idx>=2
   and work.key~='notify' then
  -- beta.4: the auto broadcast chain must not die on the first
  -- step rc. Lua app.step and native srv.step drift apart when
  -- an old resident/broadcast/connection is reused (exit/reopen,
  -- overwrite install, stopped advertising): the step then
  -- fails -22/-125/etc. even though the session is fine, and
  -- release mapped the code to 对方未响应 (beta.3 photo) —
  -- broadcast needs no peer. Resync from native srv.step
  -- (0 idle..4 advertising maps to Lua steps 2..6): already
  -- advertising goes straight to chat, a step native already
  -- did is skipped, a step native has not reached is retried
  -- from the right place. Bounded: 2 retries per tap.
  local s=app.srv or {}
  local lua_done=math.min(6,(s.step or 0)+2)
  if s.adv_running==1 then lua_done=6 end
  if lua_done>=6 then
   log('auto broadcast already advertising, entering chat')
   app.step=6;app.auto=false;app.restored=true
   app.adv_ticks=app.adv_ticks or app.ticks
   app.phase='idle';app.work=nil;set_stage('OK')
   if app.restore_silent then app.restore_silent=false;go('conv');return end
   chat_hello_once();go('chat');return
  end
  if work.idx<=lua_done then
   log('auto step '..work.key..' rc='..rc..' already done natively, skipping')
   app.step=lua_done;app.phase='idle';app.work=nil
   auto_advance();return
  end
  if (app.auto_retries or 0)<2 then
   app.auto_retries=(app.auto_retries or 0)+1
   if rc==-125 then app.attached=false end
   log('auto step '..work.key..' rc='..rc..' resync to step '..lua_done
    ..' retry '..app.auto_retries)
   app.step=lua_done;app.phase='idle';app.work=nil
   auto_advance();return
  end
 end
 if rc~=0 then
  -- test11: keep the notify rc visible on the steps page after
  -- returning from the problem page (rc distinguishes no-peer
  -- -31 / bluetoothd refusal / queued-but-undelivered rc=0).
  if work.key=='notify' then app.notify_line='通知失败 rc='..rc end
  local title,msg,code=diagnose(work,rc)
  app.problem_title=title;app.problem_message=msg;app.problem_code=code;go('problem')
  app.phase='idle';app.work=nil
  return
 end
 if work.key=='stop' then
  -- Advertising stopped: the staged run can start again from ENABLE
  -- (transport still up, attach still valid).
  app.lines={'已停止广播 IPC68 rc=0'};app.link_seen=nil
  app.auto=false -- manual diagnostic stop ends the auto chain
  app.alive_count=0;app.alive_first_bit=nil;app.adv_ticks=nil
  app.step=2;app.phase='idle';app.work=nil;go('steps');return
 end
 if work.key=='attach' then app.attached=true end
 local s=app.srv
 local line
 if work.key=='attach' then line='2 附加 rc=0'
 elseif work.key=='enable' then line='3 ENABLE rc=0 回调 '..(s.cb_event or '?')..','..(s.cb_status or '?')
 elseif work.key=='register' then
  line='4 注册 rc=0 对象 0x'..string.format('%08x',s.reg_obj or 0)
 elseif work.key=='start' then
  line=string.format('5 启动 rc=0 首%04x 链%s',(s.diag_first or 0)%65536,chain_text(s))
 elseif work.key=='advB5' then
  app.lines[#app.lines+1]='6 广播 type5 已开'
  app.adv_ticks=app.ticks or 0;app.alive_count=0;app.alive_first_bit=nil;app.link_seen=nil
  app.step=math.max(app.step,work.idx);app.phase='idle';app.work=nil
  if app.auto then auto_advance() else go('steps') end
  return
 end
 if line then app.lines[#app.lines+1]=line end
 app.step=math.max(app.step,work.idx);app.phase='idle';app.work=nil
 if app.auto then auto_advance() else go('steps') end
end

-- test19 connect role. The session owns transport polling while it
-- exists (update() delegates); the server path polls transport
-- itself. Roles are fixed per boot: switching role after a
-- disconnect requires a reboot, so a stale server registration can
-- never stack under a client session or vice versa.
local function boot_client(friend,code,manual,from_restore)
 if not from_restore then app.restore_silent=false end
 set_stage(app.restore_silent and 'R1' or 'C1')
 app.role='client'
 app.known_friend=friend
 app.pair_input=code or ''
 app.pair_sent=false;app.auto_scanned=false
 app.auto_client=not manual
 app.session.role='client'
 if friend and friend.addr then app.session.friend_addr=friend.addr end
 if save_session then save_session() end
 if client_session and not client_session.closed then go('client');render();return end
 if transport and transport.pending then
  problem('工作线程未响应','重启手环后重试');app.problem_code='WORKER-STUCK';return
 end
 local old=old_registration()
 local reused=false
 if old and (old.blocked or old.reg) then
  -- beta.3: same attach-only reuse as the server path; a live
  -- old broadcast must not read as a client failure.
  reused=try_reuse_old()
  if not reused then
   app.problem_title='旧会话仍在';app.problem_message='旧连接还在运行，请重启手环后重新打开'
   app.problem_code='REG-DUP-REBOOT';go('problem');render();return
  end
 elseif old and old.unknown then
  -- beta.5: unreadable owner/mw state across reboot must not
  -- demand another reboot (beta.4 photo). Fall through to the
  -- normal start, which parses/evicts/reinstalls itself.
  log('preflight unknown, falling back to normal start')
 end
 if not reused then
  -- beta.5: start throw rebuilds once; silent restore then
  -- degrades to the friend list instead of 需要重启恢复.
  local started=false
  for attempt=1,2 do
   transport=BLE.new(native,profile,image,adapter)
   app.boot_stage='start'
   local ok,err=pcall(function()
    transport.start(function()if render then render()end end) end)
   if ok then started=true;break end
   log('client transport start failed attempt '..attempt..': '..tostring(err))
   pcall(transport.close);transport=nil
  end
  if not started then
   app.problem_title='需要重启恢复';app.problem_message='请重启手环后重新打开'
   app.problem_code='INIT-START';go('problem');render();return
  end
 end
 app.boot_stage='poll'
 if transport.recovered_from then log('BLE recovered: '..transport.recovered_from) end
 app.install_tag=({['OWNER-CRC']='装覆',['ATTACH-STALE']='装旧',
  ['NO-OWNER']='装新',['OWNER-PARSE']='装坏'})[transport.recovered_from or ''] or '装附'
 client_session=Session.new(transport,P,log)
 app.client_pending=nil
 client_chat()
 client_session.on_notify=function(data)chat_ep.receive(data)end
 go('client');render()
end
local function client_devices()
 local out={}
 if client_session then
  for _,d in ipairs(client_session.devices or {})do
   if d.name=='BandChat' then out[#out+1]=d end
  end
 end
 return out
end
local function client_scan()
 if client_session and client_session.phase=='idle' and not client_session.op then
  app.client_pending=nil;client_session.scan()
 end
end
local function client_select(d)
 app.client_pending=d
 if client_session and client_session.phase=='scanning' then client_session.stop_scan() end
end
local function client_write()
 if client_session and client_session.phase=='ready' and client_session.write_handle then
  client_session.write_text('hello')
 end
end
local function client_disconnect()
 app.client_pending=nil
 if client_session then client_session.disconnect() end
end
-- test20 chat layer wiring. History/nickname live in the user
-- partition so they survive reboot and face removal; the store
-- is plain file io (watchface Lua may write /data). Directory is
-- created on first save (NSH mkdir has no -p; EEXIST is fine).
local chat_store={
 read=function()return adapter.read('/data/bandchat/history.txt')end,
 write=function(data)
  if adapter.write('/data/bandchat/history.txt',data) then return true end
  adapter.run('mkdir /data/bandchat')
  return adapter.write('/data/bandchat/history.txt',data)
 end}
-- test24 friends/session stores (same user partition).
local function file_store(name)
 return {read=function()return adapter.read('/data/bandchat/'..name)end,
  write=function(data)
   if adapter.write('/data/bandchat/'..name,data) then return true end
   adapter.run('mkdir /data/bandchat')
   return adapter.write('/data/bandchat/'..name,data)
  end}
end
local friends_store=file_store('friends.txt')
local session_store=file_store('session.txt')
save_friends=function()if BANDCHAT_APP_MODE then Chat.friends_save(friends_store,app.friends)end end
save_session=function()
 -- beta.5: installer face must never write the app session.
 -- It used to persist role=server + code 0000 over the user's
 -- session, so every app open auto-restored a broadcast the
 -- user never chose (and could hijack to an error page).
 if not BANDCHAT_APP_MODE then return false end
 app.session.code=app.pair_code
 return Chat.session_save(session_store,app.session)
end
remember_friend=function(addr,name,code,last)
 local f=Chat.friend_upsert(app.friends,
  {addr=addr or '',name=name or '',code=code or '',last=last or ''})
 save_friends()
 return f
end
-- Delete records (beta.3 settings): 'one' clears the current
-- conversation, 'all' clears every record. History file and
-- friend-list previews are updated together; friends and
-- nickname survive (records are not friends).
local function delete_records(kind)
 if chat_ep and chat_ep.clear_history then chat_ep.clear_history()
 else
  local _,meta=Chat.store_load(chat_store)
  Chat.store_save(chat_store,{},meta)
 end
 if kind=='all' then
  for _,f in ipairs(app.friends) do f.last='' end
 else
  local f=Chat.friend_find(app.friends,nil,chat_ep and chat_ep.peer_name)
   or app.friends[1]
  if f then f.last='' end
 end
 save_friends()
 app.unread=0;app.seen_hist=0;app.chat_scroll=0
 app.records_cleared=(app.records_cleared or 0)+1
 log('records deleted kind='..tostring(kind))
end
-- Auto step chain (simplified connection): one tap / reopen
-- runs only the steps the resident has not already done.
auto_advance=function()
 if app.step>=6 then
  app.auto=false;app.restored=true
  set_stage('OK')
  if app.restore_silent then
   app.restore_silent=false;go('conv');render();return
  end
  chat_hello_once()
  go('chat');render();return
 end
 run_step(app.step+1)
end
local function ensure_chat(send_fn)
 if chat_ep then return chat_ep end
 chat_ep=Chat.new({send=send_fn,now=function()return app.ticks or 0 end,
  store=chat_store,log=log,on_change=function()app.chat_scroll=0 end,
  on_pair=function(code,name)
   -- Broadcast band: accept only our displayed pairing code.
   if code~=app.pair_code then
    log('pair rejected code='..tostring(code));return false
   end
   if app.phone_mode then
    name=(name and name~='') and name or '手机'
    app.session.phone_name=name
    remember_friend('phone',name,code)
   else
    local addr=(app.srv and peer_hex(app.srv)) or ''
    if addr=='------------' then addr='name:'..(name or '') end
    remember_friend(addr,name,code)
   end
   app.session.paired_name=name;save_session()
   log('pair accepted name='..tostring(name))
   return true
  end,
  on_paired=function(name)
   local addr=(client_session and client_session.target
    and client_session.target.address) or (app.known_friend and app.known_friend.addr) or ''
   remember_friend(addr,name,app.pair_input)
   app.session.paired_name=name
   if addr~='' then app.session.friend_addr=addr end
   save_session()
   log('paired with '..tostring(name))
  end,
  on_group=function(text)
   -- Host relay foundation: with one live link there is no
   -- second member to forward to yet (multi-connection is
   -- not hardware-proven); relay logic itself is host-tested
   -- in Chat.relay_group.
   log('group message received: '..text)
  end})
 chat_ep.plain=app.phone_mode and true or false
 if app.phone_mode and not chat_ep.peer_name then
  chat_ep.peer_name=app.session.phone_name or '手机'
 end
 app.nickname=chat_ep.meta.nickname
 return chat_ep
end
-- Server send path: frames queue here, update() pumps one op 37
-- at a time while broadcasting (stop-and-wait paces the rest).
local chat_tx={}
server_chat=function()
 return ensure_chat(function(frame)
  -- Bounded queue: a dead link must not pile frames up forever.
  if #chat_tx>=32 then table.remove(chat_tx,1) end
  chat_tx[#chat_tx+1]=frame
 end)
end
-- beta.6 phone connection: same broadcast, phone is remembered
-- as the 'phone' friend so the list/session restore keep it.
boot_phone=function()
 app.phone_mode=true
 app.session.kind='phone'
 app.session.phone_name=app.session.phone_name or '手机'
 app.session.paired_name=app.session.phone_name
 remember_friend('phone',app.session.phone_name,app.pair_code)
 if chat_ep then
  chat_ep.plain=true
  if not chat_ep.peer_name then chat_ep.peer_name=app.session.phone_name end
 end
 boot_step(true,false,true)
end
client_chat=function()
 return ensure_chat(function(frame)
  if client_session then client_session.write_frame(frame) end
 end)
end
chat_hello_once=function()
 -- Phone mode speaks bare text; a BC hello frame would show
 -- as hex in the phone tool, so it is not sent there.
 if app.phone_mode or app.hello_sent or not chat_ep then return end
 app.hello_sent=true;chat_ep.hello()
end
local function cycle_nickname()
 local names=Chat.NICKNAMES
 local cur=app.nickname or names[1]
 local idx=1
 for i,n in ipairs(names)do if n==cur then idx=i end end
 local nxt=names[idx%#names+1]
 app.nickname=nxt
 if chat_ep then chat_ep.set_nickname(nxt)
 else
  local hist,meta=Chat.store_load(chat_store)
  meta.nickname=nxt;Chat.store_save(chat_store,hist,meta)
 end
end
do
 if BANDCHAT_APP_MODE then
 local _,meta=Chat.store_load(chat_store)
 app.nickname=meta.nickname
 -- test24: friends + session + pairing code from /data
 -- (file reads only; restore boot happens at chunk end in
 -- app mode, installer face stays idle).
 app.friends=Chat.friends_load(friends_store)
 app.session=Chat.session_load(session_store)
 -- beta.5 sanitize persisted session: /data survives reboot
 -- and overwrite installs, so a stale/corrupt role or address
 -- must be cleaned on open, not replayed into an error page.
 local dirty=false
 if app.session.role~='server' and app.session.role~='client'
   and app.session.role~=nil then app.session.role=nil;dirty=true end
 if app.session.friend_addr and (#app.session.friend_addr>64
   or app.session.friend_addr:find('[%z\1-\31]')) then
  app.session.friend_addr=nil;dirty=true end
 if app.session.kind~='phone' and app.session.kind~='band'
   and app.session.kind~=nil then app.session.kind=nil;dirty=true end
 app.phone_mode=app.session.kind=='phone'
 for _,k in ipairs({'paired_name','group','members','phone_name'}) do
  if app.session[k] and #app.session[k]>128 then
   app.session[k]=app.session[k]:sub(1,128);dirty=true end
 end
 app.pair_code=Chat.valid_code(app.session.code) and app.session.code
  or Chat.make_code(os.time())
 if app.session.code~=app.pair_code then dirty=true end
 local prev=adapter.read('/data/bandchat/stage.txt')
 if prev then prev=prev:match('^([A-Z][0-9])') end
 if prev then app.prev_stage=prev end
 if dirty then save_session() end
 if app.session.group then app.group_name=app.session.group end
 if app.session.members then
  for name in app.session.members:gmatch('[^,]+') do app.group_members[name]=true end
 end
 else
  app.nickname='小环';app.friends={};app.session={};app.pair_code='0000'
 end
end
-- test22 installer: write the app shell to /data/bandchat/app.lua
-- (user partition; the native page handler runs it by absolute
-- path, so no watchface dir is involved and switching faces
-- cannot black-screen the app) and the icon to the quickapp app
-- dir (the launcher derives the icon path from the package).
-- Boot the resident if needed, then native op 38 registers the
-- app entry in memory and patches its page (see bridge.c).
-- apps.json is never written.
read_app=function()
 local w=transport.peek(18872,14)
 return {state=w[1],id=w[2],rc=s32(w[3]),patch=w[4],desc=w[5],page=w[6],
  counter_before=w[7],counter_after=w[8],open_count=w[9],lua_rc=s32(w[10]),
  inst=w[11],names=w[12],stage=w[13],obj=w[14]}
end
local function mkdirs(path)
 local cur=''
 for part in path:gmatch('[^/]+') do cur=cur..'/'..part;adapter.run('mkdir '..cur) end
end
-- Install stages (release-2): each stage runs on its own tick
-- so the progress bar actually repaints between stages instead
-- of the face freezing for the whole synchronous install.
local function install_stage_prepare()
 if not APP_SHELL_SRC then return false,'SHELL-NOSRC' end
 mkdirs('/data/bandchat')
 mkdirs('/data/quickapp/app/com.bandchat.chat')
 if not RELEASE then app.prev_boot=boot_last() or app.prev_boot
 adapter.write('/data/bandchat/boot.log','I1 install test25\n') end
 return true
end
local function install_stage_shell()
 local ok=adapter.write('/data/bandchat/app.lua',APP_SHELL_SRC)
 if not ok then return false,'SHELL-NODATA' end
 return true
end
local function install_stage_icon()
 -- Embedded 环聊 icon (build.py inlines ICON_BIN hex when the
 -- asset exists); fall back to the stock launcher icon copy.
 local icon=nil
 if ICON_BIN_HEX then
  icon=(ICON_BIN_HEX:gsub('..',function(x)
   return string.char(tonumber(x,16)) end))
 else
  icon=adapter.read('/resource/app/media/launcher.bin')
 end
 local ok=false
 if icon and #icon>0 then
  ok=adapter.write('/data/quickapp/app/com.bandchat.chat/icon.bin',icon)
  adapter.write('/data/bandchat/icon.bin',icon)
 end
 if not ok then
  ok=adapter.write('/data/quickapp/app/com.bandchat.chat/icon.bin','BandChat')
 end
 if not ok then return false,'ICON-FAIL' end
 return true
end
local function write_install_files()
 local ok,code=install_stage_prepare()
 if not ok then return false,code end
 ok,code=install_stage_shell()
 if not ok then return false,code end
 ok,code=install_stage_icon()
 if not ok then return false,code end
 return true,'SHELL-OK'
end
local function send_inject()
 app.work={idx=0,op=38,key='inject',name='注入应用入口',attaching=false}
 if not app.attached then app.work.attaching=true;send_op(1)
 else send_op(38) end
 app.phase='working';go('running');render()
end
local function install_finish()
 local ok=true
 app.install_files='SHELL-OK'
 if transport and not transport.closed then send_inject();return end
 local old=old_registration()
 if old and (old.blocked or old.reg) and try_reuse_old() then
  -- Inject through the live resident; no duplicate service.
  app.pending_inject=true;go('running');render();return
 end
 if old and (old.unknown or old.blocked or old.reg) then
  app.problem_title='旧会话仍在';app.problem_message='旧连接还在运行，请重启手环后重新安装'
  app.problem_code='REG-DUP-REBOOT';go('problem');render();return
 end
 transport=BLE.new(native,profile,image,adapter)
 app.boot_stage='start'
 transport.start(function()if render then render()end end)
 app.boot_stage='poll'
 if transport.recovered_from then log('BLE recovered: '..transport.recovered_from) end
 app.install_tag=({['OWNER-CRC']='装覆',['ATTACH-STALE']='装旧',
  ['NO-OWNER']='装新',['OWNER-PARSE']='装坏'})[transport.recovered_from or ''] or '装附'
 app.attached=false;app.work=nil;app.pending_inject=true
 app.phase='starting';app.deadline=os.time()+20
 go('running');render()
end
-- Staged install driver: one stage per tick, progress page in
-- between. Stages: prepare 15% -> shell 45% -> icon 65% ->
-- resident/inject 85% (install_finish) -> installed page 100%.
local INSTALL_STAGES={
 {pct=15,label='正在准备…',fn=install_stage_prepare},
 {pct=45,label='正在写入应用…',fn=install_stage_shell},
 {pct=65,label='正在写入图标…',fn=install_stage_icon},
 {pct=85,label='正在启动服务…',fn=function() install_finish();return true end},
}
local function start_install()
 app.error_frozen=nil
 if transport and transport.pending then
  problem('工作线程未响应','重启手环后重试');app.problem_code='WORKER-STUCK';return
 end
 app.install_stage=0;app.install_pct=0;app.install_label='正在准备…'
 go('installing');render()
end
local function install_tick()
 local st=INSTALL_STAGES[app.install_stage+1]
 if not st then return end
 app.install_stage=app.install_stage+1
 app.install_pct=st.pct;app.install_label=st.label
 render()
 local ok,code=st.fn()
 if not ok then
  app.install_stage=nil
  app.problem_title='安装失败'
  app.problem_message=RELEASE and '请重试；仍失败请重启手环后重新安装' or ('代码 '..tostring(code)..'，拍屏发回')
  app.problem_code=code;go('problem');render();return
 end
 if app.install_stage>=#INSTALL_STAGES then app.install_stage=nil end
end
local CLIENT_PHASE={starting='启动中',attaching='附加中',idle='待扫描',
 scanning='扫描中',scan_stopping='停扫中',connecting='连接中',
 discovering='发现服务',subscribing='订阅中',ready='已连接',
 failed='失败',closed='已关闭',disconnecting='断开中'}
render=function()
 if not alive then return end
 for _,l in ipairs(labels)do l:add_flag(lvgl.FLAG.HIDDEN)end
 for _,b in ipairs(buttons)do b.enabled=false;b.object:add_flag(lvgl.FLAG.HIDDEN)end
 for _,b in ipairs(keys)do b.enabled=false;b.object:add_flag(lvgl.FLAG.HIDDEN)end
 for _,b in ipairs(bubbles)do b.bg:add_flag(lvgl.FLAG.HIDDEN);b.text:add_flag(lvgl.FLAG.HIDDEN)end
 prog_track:add_flag(lvgl.FLAG.HIDDEN);prog_fill:add_flag(lvgl.FLAG.HIDDEN)
 local wxpage=(app.page=='chat' or app.page=='conv' or app.page=='phrases' or app.page=='role'
  or app.page=='ime' or app.page=='paircode' or app.page=='group'
  or app.page=='add' or app.page=='settings' or app.page=='confirm')
 root:set{bg_color=wxpage and C.wxbg or C.bg}
 draw_time(wxpage)
 if app.page=='home' then
  -- test22: the face ONLY installs. Role/chat/phrases/diagnostics
  -- all live in the app; here just the install button, the last
  -- injection result and log/help diagnostics.
  text(1,RELEASE and '环聊' or 'BandChat test25',64,24,34)
  text(2,RELEASE and ('版本 '..VERSION) or '安装器表盘 · 不自动运行',108,18,30,C.muted)
  text(3,RELEASE and '点安装后，去应用列表打开环聊'
   or (app.inject_code and ('注入：'..app.inject_code) or '表盘只负责安装，聊天在 app 内'),140,16,28,C.accent)
  if app.prev_boot and not RELEASE then
   text(7,'上次启动：'..app.prev_boot,448,14,24,C.muted)
  end
  button(6,'安装到应用列表',180,60,start_install,'primary')
  if RELEASE then
   button(4,'使用说明',262,44,function()go('help')end)
  else
   button(3,'查看上次日志',262,44,open_log_page)
   button(4,'说明',318,44,function()go('help')end)
  end
  text(5,'重启后 app 入口消失，回表盘重装',384,14,24,C.muted)
  if RELEASE then text(8,'作者 CoolApk@Chengp',448,13,22,C.muted) end
  if app.bttool_log_first~=nil and not RELEASE then
   text(6,'上次：'..bttool_first_display(app.bttool_log_first),416,14,24,C.muted)
  end
 elseif app.page=='conv' then
  -- beta.3 sketch screen 1: arc-top time, friend rows,
  -- bottom tabs (1 friends / 2 add / 3 settings).
  local ep=chat_ep
  local peer=(ep and ep.peer_name) or '对方'
  local hist=(ep and ep.history) or {}
  local last=hist[#hist]
  text(1,RELEASE and '环聊' or 'BandChat',48,24,34,C.wxtext)
  text(2,'我是'..(app.nickname or '小环')..(app.restore_notice and (' · '..app.restore_notice) or (app.role and (app.role=='server' and (app.phone_mode and ' · 手机连接' or ' · 广播端') or ' · 连接端') or ''))
   ..(app.role=='server' and (' · 配对码'..(app.pair_code or '')) or ''),84,15,26,C.wxmuted)
  local linked=(app.role=='server' and app.step>=6)
   or (app.role=='client' and client_session and client_session.phase=='ready')
  local function open_friend(f)
   app.group_mode=false
   if f and f.addr=='phone' and not linked then boot_phone()
   elseif linked then go('chat')
   elseif app.role=='server' then boot_step(true,false,app.phone_mode)
   elseif app.role=='client' then go('client')
   elseif f and f.addr and f.addr:sub(1,5)~='name:' then boot_client(f)
   else go('add') end
  end
  if #app.friends==0 then
   local row=peer..'  '..Chat.preview(last,peer)
   if (app.unread or 0)>0 then row=row..'  ['..app.unread..'未读]' end
   button(1,row,118,58,function()open_friend(nil)end)
   text(3,'暂无好友，点下方「添加」用配对码配对',190,15,26,C.wxmuted)
  else
   for i=1,math.min(4,#app.friends) do
    local f=app.friends[i]
    local state=linked and '已连接' or '已配对'
    local row=(f.name~='' and f.name or '好友')..'  '..state
     ..(f.last~='' and ('  '..short(f.last,6)) or '')
    local friend=f
    button(i,row,116+(i-1)*58,50,function()open_friend(friend)end)
   end
   text(3,string.format('好友%d · 历史%d条 · 点好友直接聊',#app.friends,#hist),356,15,26,C.wxmuted)
  end
  if not RELEASE then
   key(1,'诊断',48,384,56,36,function()
    if not app.role then go('role')
    elseif app.role=='client' then go('client')
    else go('steps') end
   end)
   key(2,'日志',108,384,56,36,open_log_page)
  end
  draw_tabs()
 elseif app.page=='add' then
  -- beta.3 sketch screen 3: my pairing code, add-friend code
  -- input with numeric keypad, bottom tabs. Broadcast start
  -- lives here too (my code is what the peer types).
  text(1,'添加好友',44,24,34,C.wxtext)
  text(2,'我的配对码 '..(app.pair_code or ''),80,20,30,C.wxtext)
  local half_a=math.floor((width-44)/2)
  button(1,app.role=='server' and app.step>=6 and not app.phone_mode and '广播中' or '我是广播端',112,42,
   function()boot_step(true)end,'primary',true,16,half_a)
  button(6,app.phone_mode and app.step>=6 and '手机广播中' or '手机连接',112,42,
   function()boot_phone()end,'primary',true,28+half_a,half_a)
  text(3,'输入对方配对码 '..(app.pair_input=='' and '____' or app.pair_input),162,17,28,C.wxmuted)
  local digits={'1','2','3','4','5','6','7','8','9','','0','⌫'}
  for i,d in ipairs(digits) do
   if d~='' then
    local digit=d
    local col=(i-1)%3;local row=math.floor((i-1)/3)
    key(i,d,34+col*52,196+row*48,46,42,function()
     if digit=='⌫' then app.pair_input=app.pair_input:sub(1,-2)
     elseif #app.pair_input<4 then app.pair_input=app.pair_input..digit end
    end,nil,true,18)
   end
  end
  if RELEASE then
   button(2,'配对连接',392,42,function()
    if Chat.valid_code(app.pair_input) then boot_client(nil,app.pair_input) end
   end,'primary',Chat.valid_code(app.pair_input))
  else
   button(2,'配对连接',392,42,function()
    if Chat.valid_code(app.pair_input) then boot_client(nil,app.pair_input) end
   end,'primary',Chat.valid_code(app.pair_input),16,84)
   key(13,'手动分步',108,392,84,42,function()boot_step(false)end,nil,true,15)
  end
  draw_tabs()
 elseif app.page=='settings' then
  -- beta.3 sketch tab 3: nickname, delete records, group,
  -- help/about. Delete asks first (confirm page).
  text(1,'设置',48,24,34,C.wxtext)
  text(2,'我是'..(app.nickname or '小环'),84,15,26,C.wxmuted)
  button(1,'昵称：'..(app.nickname or '小环'),116,48,function()
   app.edit_target='nickname';app.edit_return='settings'
   app.ime=Ime.new();app.ime.text=app.nickname or ''
   go('ime')
  end)
  button(2,'删除当前会话记录',172,48,function()
   app.confirm_kind='one';go('confirm')
  end)
  button(3,'清空全部记录',228,48,function()
   app.confirm_kind='all';go('confirm')
  end)
  button(4,'群聊',284,48,function()go('group')end)
  button(5,'使用说明',340,48,function()app.help_return='settings';go('help')end)
  text(3,'环聊 '..VERSION..' · CoolApk@Chengp',386,13,22,C.wxmuted)
  text(4,'阶段 '..(app.stage_code or 'S0')..(app.prev_stage and (' · 上次 '..app.prev_stage) or ''),408,13,22,C.wxmuted)
  draw_tabs()
 elseif app.page=='confirm' then
  text(1,'确认删除',64,24,34,C.wxtext)
  text(2,app.confirm_kind=='all' and '清空全部聊天记录？' or '删除当前会话记录？',
   140,18,32,C.wxmuted)
  text(3,'删除后无法恢复，好友保留',186,15,28,C.wxmuted)
  local half_c=math.floor((width-44)/2)
  button(1,'确认删除',280,52,function()
   delete_records(app.confirm_kind or 'one');go('settings')
  end,'primary',true,16,half_c)
  button(2,'取消',280,52,function()go('settings')end,nil,true,28+half_c,half_c)
 elseif app.page=='group' then
  -- Group mode foundation: roster from friends, group frames
  -- (type 6) + host relay logic. Simultaneous multi-device
  -- connection is NOT hardware-proven yet — labelled as such.
  text(1,app.group_name or '群聊',52,24,34,C.wxtext)
  local n=0
  for _ in pairs(app.group_members) do n=n+1 end
  text(2,'成员'..n..'人 · 点好友加入/移出',90,15,26,C.wxmuted)
  if #app.friends==0 then
   text(3,'先添加好友，再建群',150,16,28,C.wxmuted)
  else
   for i=1,math.min(3,#app.friends) do
    local f=app.friends[i]
    local mark=app.group_members[f.name] and '✓ ' or ''
    local friend=f
    button(i,mark..(f.name~='' and f.name or '好友'),128+(i-1)*62,54,function()
     if app.group_members[friend.name] then app.group_members[friend.name]=nil
     else app.group_members[friend.name]=true end
     local names={}
     for name in pairs(app.group_members) do names[#names+1]=name end
     app.session.group=app.group_name or '群聊'
     app.session.members=table.concat(names,',')
     save_session()
    end)
   end
  end
  text(4,'多台同时连接真机未证',330,14,24,C.wxmuted)
  text(5,'当前单连接群发，协议已就绪',356,14,24,C.wxmuted)
  local half_g=math.floor((width-44)/2)
  button(4,'进群聊天',396,48,function()
   app.group_mode=true
   if not app.role then go('role')
   elseif app.role=='server' and app.step<6 then boot_step(true)
   else go('chat') end
  end,'primary',true,16,half_g)
  button(5,'‹ 返回',396,48,function()go('settings')end,nil,true,28+half_g,half_g)
 elseif app.page=='paircode' then
  text(1,'输入配对码',52,24,34,C.wxtext)
  text(2,'对方广播端屏幕上的4位数字',90,15,26,C.wxmuted)
  text(3,app.pair_input=='' and '____' or app.pair_input,126,30,40,C.wxtext)
  local digits={'1','2','3','4','5','6','7','8','9','','0','⌫'}
  for i,d in ipairs(digits) do
   if d~='' then
    local digit=d
    local col=(i-1)%3;local row=math.floor((i-1)/3)
    key(i,d,28+col*56,182+row*58,48,50,function()
     if digit=='⌫' then app.pair_input=app.pair_input:sub(1,-2)
     elseif #app.pair_input<4 then app.pair_input=app.pair_input..digit end
    end)
   end
  end
  local half_p=math.floor((width-44)/2)
  button(1,'配对连接',428,48,function()
   if Chat.valid_code(app.pair_input) then boot_client(nil,app.pair_input) end
  end,'primary',Chat.valid_code(app.pair_input),16,half_p)
  button(2,'‹ 返回',428,48,function()go('add')end,nil,true,28+half_p,half_p)
 elseif app.page=='ime' then
  -- test25 IME page: py mode is a T9 nine-grid (3 cols of
  -- ~60px keys; QWERTY at 212 wide gives ~17px keys, the
  -- test24 complaint). Candidate bar: 4 big candidates +
  -- paging key; association candidates show after a pick.
  -- EN mode keeps QWERTY for direct letters. Back key sits
  -- top-left below the arc time, title right of it: no
  -- overlap with time/title/status rows.
  local st=app.ime or Ime.new();app.ime=st
  key(35,'‹ 返回',12,46,64,36,function()
   go(app.edit_return or (app.edit_target=='nickname' and 'settings' or 'chat'))
  end,nil,true,15)
  text(1,app.edit_target=='nickname' and '改昵称' or '打字',80,48,20,30,C.wxtext,80,120)
  text(2,short(st:display(),16),86,18,28,C.wxtext,16,180)
  local page_cands,page,pages=st:page_cands(4)
  for i=1,4 do
   local cand=page_cands[i]
   if cand then
    local idx=page*4+i
    key(i,cand,14+(i-1)*40,120,36,44,function()st:pick(idx)end,nil,true,18)
   end
  end
  key(5,'›',174,120,24,44,function()st:next_page(4)end,nil,pages>1,18)
  local half_i=math.floor((width-44)/2)
  if st.mode=='py' then
   local grid={{'1，。？','1'},{'2 abc','2'},{'3 def','3'},
    {'4 ghi','4'},{'5 jkl','5'},{'6 mno','6'},
    {'7 pqrs','7'},{'8 tuv','8'},{'9 wxyz','9'}}
   for i,g in ipairs(grid) do
    local label,digit=g[1],g[2]
    local col=(i-1)%3;local row=math.floor((i-1)/3)
    key(5+i,label,14+col*64,172+row*54,58,48,function()
     if digit=='1' then
      local punct={'。','，','？','！'}
      st:commit(punct[(#st.text%4)+1])
     else st:key(digit) end
    end,nil,true,16)
   end
   key(15,'中/英',14,334,58,48,function()st:toggle()end,nil,true,16)
   key(16,'空格',78,334,58,48,function()st:space()end,nil,true,16)
   key(17,'⌫',142,334,58,48,function()st:backspace()end,nil,true,18)
  else
   local rows={'qwertyuiop','asdfghjkl','zxcvbnm'}
   local ki=5
   for r,row in ipairs(rows) do
    local kw=math.floor((width-24)/#row)
    for i=1,#row do
     ki=ki+1
     local ch=row:sub(i,i)
     key(ki,ch,12+(i-1)*kw,172+(r-1)*54,kw-4,48,function()st:key(ch)end)
    end
   end
   key(33,'中/英',14,334,58,48,function()st:toggle()end,nil,true,16)
   key(34,'空格',78,334,58,48,function()st:space()end,nil,true,16)
   key(36,'⌫',142,334,58,48,function()st:backspace()end,nil,true,18)
  end
  button(1,app.edit_target=='nickname' and '保存昵称' or '发送',398,48,function()
   local value=st.text
   if st.composing~='' then st:space();value=st.text end
   if value=='' then return end
   if app.edit_target=='nickname' then
    app.nickname=short(value,6)
    if chat_ep then chat_ep.set_nickname(app.nickname);chat_ep.hello()
    else
     local h,meta=Chat.store_load(chat_store)
     meta.nickname=app.nickname;Chat.store_save(chat_store,h,meta)
    end
    go(app.edit_return or 'settings')
   else
    if chat_ep then
     if app.group_mode then chat_ep.send_group(value)
     else chat_ep.send_text(value) end
    end
    app.ime=Ime.new()
    go('chat')
   end
  end,'primary',true,16,half_i)
  button(2,'短语',398,48,function()app.phrase_page=0;go('phrases')end,nil,true,28+half_i,half_i)
 elseif app.page=='role' then
  text(1,'添加好友',52,24,34,C.wxtext)
  text(2,'广播端显示配对码',96,16,28,C.wxmuted)
  text(3,'配对码 '..(app.pair_code or ''),128,26,36,C.wxtext)
  button(1,'我是广播端',182,56,function()boot_step(true)end,'primary')
  text(4,'连接端输入对方配对码',254,16,28,C.wxmuted)
  button(2,'我是连接端',290,56,function()app.pair_input='';go('paircode')end,'primary')
  text(5,'已配对好友在列表点开直连',362,14,24,C.wxmuted)
  button(3,'‹ 返回',404,48,function()go('add')end)
  if not RELEASE then
   key(1,'手动分步',16,462,84,40,function()boot_step(false)end)
   key(2,'手动连接',112,462,84,40,function()boot_client(nil,nil,true)end)
  end
 elseif app.page=='installing' then
  text(1,RELEASE and '环聊' or 'BandChat',64,24,34)
  text(2,'正在安装…',120,18,30,C.accent)
  text(3,(app.install_label or '')..' '..(app.install_pct or 0)..'%',170,16,28,C.muted)
  place(prog_track,24,230,width-48,14)
  prog_track:clear_flag(lvgl.FLAG.HIDDEN)
  local fw=math.max(8,math.floor((width-48)*(app.install_pct or 0)/100))
  place(prog_fill,24,230,fw,14)
  prog_fill:clear_flag(lvgl.FLAG.HIDDEN)
  text(4,'请勿息屏，稍候即可',280,14,24,C.muted)
 elseif app.page=='installed' then
  local ad=app.app_diag or {}
  if RELEASE then
   local ok=app.inject_code=='APP-OK'
   text(1,ok and '安装成功' or '安装未完成',60,24,34)
   text(2,ok and '去应用列表打开环聊' or '请重启手环后重新安装',130,17,30,C.accent)
   text(3,'版本 '..VERSION,190,15,26,C.muted)
   text(4,'重启后入口消失，回表盘重装',240,15,26,C.muted)
   button(2,'返回',396,48,function()go('home')end,'primary')
  else
  text(1,'安装结果',60,24,34)
  text(2,app.inject_code or 'APP-?',110,22,32,C.accent)
  text(3,string.format('id%d 状态%d patch%d',ad.id or 0,ad.state or 0,ad.patch or 0),152,16,28)
  text(4,string.format('desc %04x page %04x',(ad.desc or 0)%65536,(ad.page or 0)%65536),184,16,28,C.muted)
  text(5,string.format('计数器 %d->%d 名表%d rc%d',ad.counter_before or 0,ad.counter_after or 0,ad.names or 0,ad.rc or 0),216,16,28,C.muted)
  if app.inject_code=='APP-OK' then
   text(6,'去应用列表打开 BandChat（名字应为 BandChat）',252,15,30,C.accent)
  elseif app.inject_code=='APP-NOPATCH' then
   text(6,'入口已注册但未换 Lua 页',252,16,30,C.accent)
   text(7,'点开可能是 JS 错误页，拍屏',284,15,28,C.muted)
  else
   text(6,'注入未完成，拍屏发回',252,16,30,C.accent)
  end
  button(1,'查看上次日志',332,48,open_log_page)
  button(2,'返回安装器',396,48,function()go('home')end,'primary')
  text(8,string.format('阶段%d 打开%d 上次:%s',ad.stage or 0,ad.open_count or 0,app.prev_boot or '无'),448,14,24,C.muted)
  end
 elseif app.page=='help' then
  button(1,'‹ 返回',44,38,function()go(app.help_return or (BANDCHAT_APP_MODE and 'conv' or 'home'))end,nil,true,20,76)
  text(1,'说明',86,24,34)
  text(2,'先点安装到应用列表',164,18,40,C.muted)
  text(3,RELEASE and '再去应用列表打开环聊' or '再去应用列表打开 BandChat',224,18,40,C.muted)
  text(4,'添加好友：广播端显示配对码',284,18,40,C.muted)
  text(5,'手机连接：添加页点手机连接',344,16,40,C.muted)
  if RELEASE then
   text(6,'环聊 '..VERSION..' · CoolApk@Chengp',384,13,32,C.muted)
   text(7,'重启后回表盘重新安装',424,14,32,C.muted)
  else
   text(6,'a1b2c3d4-e5f6-47ab',384,14,32,C.muted)
   text(7,'-8c9d-e0f1a2b3c4d5',424,14,32,C.muted)
  end
  -- B'' is abandoned in test9 (CRASH4 §5): bttool cannot be
  -- started from a watchface — the block is in system()/NSH
  -- spawning, before bttool ever runs — so there is no B'' button
  -- and no bttool execution anywhere in this app.
  text(8,'好友点开直连，免二次配对',464,16,32,C.muted)
 elseif app.page=='log' then
  -- Evidence page (CRASH3 §7.3): large font, one short value per
  -- line so a photo captures each. Back + refresh are the only
  -- buttons; everything here is a file read (no worker needed).
  button(1,'‹ 返回',44,38,function()go(BANDCHAT_APP_MODE and 'conv' or 'home')end,nil,true,20,76)
  local v=app.log_view or {bttool='<无文件>',p2b={},sram=nil}
  text(1,'上次日志',60,24,34)
  text(2,'bttool 日志首行：',116,16,28,C.muted)
  text(3,v.bttool,146,18,28)
  local tail=v.p2b or {}
  for i=1,3 do
   text(3+i,tail[i] or '',176+(i-1)*30,16,28,C.muted)
  end
  if app.diag_lines then
   text(7,app.diag_lines[1],266,16,28,C.accent)
   text(8,app.diag_lines[2],296,16,28,C.accent)
  else
   local gs=app.srv
   if gs and ((gs.rx_count or 0)>0 or (gs.conn_count or 0)>0) then
    text(7,'连接'..(gs.conn_count or 0)..' 断'..(gs.disc_count or 0)..' 写'..(gs.rx_count or 0)..' len'..(gs.rx_len or 0),266,16,28,C.accent)
    text(8,short(rx_text(gs),20),296,16,28,C.accent)
   else
    text(7,string.format('SRAM opaque 0x%08x',v.sram or 0),266,16,28)
    text(8,'广播 type5 opaque 0x200900d4',296,16,28)
   end
  end
  button(2,'刷新',372,48,open_log_page,'primary')
 elseif app.page=='client' then
  local cs=client_session
  text(1,RELEASE and '连接' or '连接端 test25',60,24,34)
  if not cs then
   text(2,'未启动',164,18,32,C.muted)
   button(1,'启动连接端',332,56,boot_client,'primary')
  else
   local devs=client_devices()
   text(2,'状态：'..(CLIENT_PHASE[cs.phase] or cs.phase),116,16,28,C.accent)
   text(3,short(cs.message or '',20),146,16,28,C.muted)
   text(4,string.format('扫描设备%d BandChat%d',#(cs.devices or {}),#devs),176,16,28)
   if cs.bandchat_service then
    text(5,string.format('服务C4D5x%d TX h%s 订%d',cs.bandchat_services or 0,cs.bandchat_handle or '-',cs.subscribed and 1 or 0),206,16,28,C.accent)
   else
    text(5,'服务 未发现C4D5',206,16,28,C.muted)
   end
   text(6,string.format('通知#%d %s',cs.notifications or 0,short(cs.last_notify_text or '',12)),236,16,28)
   text(7,string.format('已写hello#%d 属性%d',cs.writes or 0,cs.attributes or 0),266,16,28,C.muted)
   text(8,cs.target and ('目标 '..short(cs.target.name or '',10)..' '..(cs.target.address or ''):sub(-5)) or '先扫描，再点BandChat',296,16,28,C.muted)
   if cs.phase=='ready' then
    button(1,'写 hello',332,48,client_write,'primary',cs.write_handle~=nil)
    local half=math.floor((width-44)/2)
    button(4,'进入聊天',392,48,function()go('chat')end,'primary',true,16,half)
    button(5,'断开连接',392,48,client_disconnect,'stop',true,28+half,half)
   elseif cs.phase=='scanning' or cs.phase=='scan_stopping' then
    button(1,'停止扫描',332,48,function()cs.stop_scan()end,'primary',cs.phase=='scanning')
    for i=1,2 do
     local d=devs[i]
     if d then
      local dev=d
      button(i+1,'BandChat '..(dev.address or ''):sub(-5)..' '..(dev.rssi or 0),392+(i-1)*52,44,function()client_select(dev)end)
     end
    end
   elseif cs.phase=='idle' then
    button(1,'扫描 BandChat',332,48,client_scan,'primary')
    for i=1,2 do
     local d=devs[i]
     if d then
      local dev=d
      button(i+1,'BandChat '..(dev.address or ''):sub(-5)..' '..(dev.rssi or 0),392+(i-1)*52,44,function()client_select(dev)end)
     end
    end
   elseif cs.phase=='failed' or cs.phase=='closed' or cs.phase=='disconnecting' then
    text(8,'请重启手环后再测',296,16,28,C.accent)
   end
  end
  button(6,'‹ 返回',44,38,function()go('conv')end,nil,true,20,76)
 elseif app.page=='chat' then
  -- test22 WeChat-style chat: peer white bubbles left, own green
  -- right, no avatars, bottom phrase/emoji bar. Last 4
  -- messages, scrollable; diagnostics one small line.
  app.unread=0
  local ep=chat_ep
  local peer=app.group_mode and (app.group_name or '群聊')
   or ((ep and ep.peer_name) or '对方')
  text(1,peer,48,20,30,C.wxtext,96,104)
  local status
  if app.role=='server' then
   local gs=app.srv or {}
   local linked=(gs.conn_state or 0)==1 or app.link_seen or (gs.conn_count or 0)>(gs.disc_count or 0)
   status=(app.phone_mode and (linked and '手机已连接' or '手机连接广播中') or (linked and '已连接' or '广播中，等待连接'))..' · 我是'..(app.nickname or '')
    ..' · 码'..(app.pair_code or '')
  else
   local cs=client_session
   status=((cs and CLIENT_PHASE[cs.phase]) or '未启动')..' · 我是'..(app.nickname or '')
  end
  if ep and ep.current then status=status..' · 发送中…' end
  text(2,short(status,20),84,14,24,C.wxmuted,16,180)
  local hist=(ep and ep.history) or {}
  local scroll=app.chat_scroll or 0
  local last=#hist-scroll
  if #hist==0 then text(3,'暂无消息，点短语发送',170,16,28,C.wxmuted) end
  for row=0,3 do
   local e=hist[last-3+row]
   if e then bubble(row+1,e,peer,114+row*50) end
  end
  local st=(ep and ep.stats) or {}
  if RELEASE then text(7,'历史'..#hist..'条',320,13,22,C.wxmuted)
  else text(7,string.format('帧 发%d 收%d 重发%d 历史%d',st.tx or 0,st.rx or 0,st.retry or 0,#hist),320,13,22,C.wxmuted) end
  -- Scroll / resend row above the input bar.
  if ep and ep.has_failed() then
   key(1,'重发',29,348,48,36,function()ep.resend_failed()end,'primary',true,15)
  else
   key(1,'上翻',29,348,48,36,function()app.chat_scroll=math.min((app.chat_scroll or 0)+4,math.max(0,#hist-4))end,nil,#hist>4,15)
  end
  key(2,'下翻',82,348,48,36,function()app.chat_scroll=math.max(0,(app.chat_scroll or 0)-4)end,nil,scroll>0,15)
  key(3,'打字',135,348,48,36,function()
   app.edit_target='chat';app.edit_return='chat';app.ime=app.ime or Ime.new();go('ime')
  end,nil,true,15)
  -- Sketch input bar: 快捷语 | input box (tap to type) | SEND.
  local draft=(app.ime and app.edit_target=='chat') and app.ime.text or ''
  button(1,'快捷语',396,46,function()app.phrase_page=0;go('phrases')end,nil,true,16,56)
  button(2,draft~='' and short(draft,5) or '输入消息…',396,46,function()
   app.edit_target='chat';app.edit_return='chat';app.ime=app.ime or Ime.new();go('ime')
  end,nil,true,76,72)
  button(3,'发送',396,46,function()
   local value=app.ime and app.ime.text or ''
   if value=='' then
    app.edit_target='chat';app.edit_return='chat';app.ime=app.ime or Ime.new();go('ime');return
   end
   if chat_ep then
    if app.group_mode then chat_ep.send_group(value)
    else chat_ep.send_text(value) end
   end
   app.ime=Ime.new()
  end,'primary',true,152,44)
  button(6,'‹ 返回',44,38,function()go('conv')end,nil,true,12,64)
 elseif app.page=='phrases' then
  local page=app.phrase_page or 0
  local per=4
  local pages=math.ceil(#Chat.PHRASES/per)
  text(1,'选短语发送',56,22,32,C.wxtext)
  text(2,string.format('第%d/%d页',page+1,pages),96,15,24,C.wxmuted)
  for i=1,per do
   local phrase=Chat.PHRASES[page*per+i]
   if phrase then
    local ph=phrase
    button(i,ph,138+(i-1)*62,52,function()
     if chat_ep then
      if app.group_mode then chat_ep.send_group(ph)
      else chat_ep.send_text(ph) end
     end
     go('chat')
    end)
   end
  end
  local half=math.floor((width-44)/2)
  button(5,'下一页',398,48,function()app.phrase_page=(page+1)%pages end,nil,true,16,half)
  button(6,'返回',398,48,function()go('chat')end,nil,true,28+half,half)
 elseif app.page=='steps' then
  text(1,'分步测试',60,24,34)
  if app.step==6 then
   -- test10 GATT status page: connection / write / notify state
   -- replaces the step lines once broadcasting (7-line budget).
   -- test11: every line here must fit ONE visual line at font 16
   -- on the 212-wide pill (~13 CJK / ~24 ASCII chars); test10's
   -- longer lines wrapped into the next 28-px slot and overlapped
   -- (2026-12-12 photo). Counts line carries the discriminators:
   -- read / CCCD subscribe count+value / notify count+rc.
   local gs=app.srv or {}
   local alive_line=nil
   for _,l in ipairs(app.lines) do if l:sub(1,6)=='存活' then alive_line=l end end
   text(2,'6 广播 type5 已开',116,16,28)
   local linked=(gs.conn_state or 0)==1 or app.link_seen or (gs.conn_count or 0)>(gs.disc_count or 0)
   text(3,(linked and '连接：已连接' or '连接：等待手机')..' c'..(gs.conn_count or 0)..' d'..(gs.disc_count or 0),146,16,28,C.accent)
   if (gs.rx_count or 0)>0 then
    text(4,'写入#'..gs.rx_count..' len'..(gs.rx_len or 0)..' h'..(gs.rx_handle or 0),176,16,28,C.accent)
    text(5,'文本：'..short(rx_text(gs),12),206,16,28)
    -- test14: notify result outranks hex (line 8 is diagnostics).
    text(6,app.notify_line or ('hex '..short(rx_hex(gs),17)),236,16,28,C.muted)
   else
    text(4,'写入：暂无',176,16,28,C.muted)
    -- test14: alive/notify lines move here; line 8 is ALWAYS the
    -- event diagnostic (test13 photo hid 事/末/首 behind 存活）.
    text(5,app.notify_line or alive_line or '先读再订阅写hello',206,16,28,C.muted)
    text(6,'peer '..peer_hex(gs),236,16,28,C.muted)
   end
   text(7,string.format('读%d订%d/%d通%d外%dh%d其%d',gs.read_count or 0,gs.cccd_count or 0,gs.cccd_val or 0,gs.notify_count or 0,gs.foreign_count or 0,gs.rx_handle or 0,gs.other_count or 0),266,16,28,C.muted)
   text(8,string.format('事%d 末%d 首%04x 链%s %s',(gs.evt_total or 0),(gs.last_evt or 0),(gs.diag_first or 0)%65536,chain_text(gs),app.install_tag or ''),296,16,28,C.accent)
   local adv_running6=(app.srv and app.srv.adv_running==1 and (app.srv.adv_ptr or 0)~=0)
   button(1,'检查存活',332,44,check_alive,'primary',adv_running6==true)
   local half6=math.floor((width-44)/2)
   button(4,'发通知',384,44,send_notify,nil,adv_running6==true,16,half6)
   button(5,'进入聊天',384,44,function()chat_hello_once();go('chat')end,'primary',adv_running6==true,28+half6,half6)
  else
   for i,line in ipairs(app.lines) do
    if i<=7 then text(i+1,line,116+(i-1)*30,16,28) end
   end
   if app.step==5 then
    -- test10: type 5 is the formal broadcast; type 0 (A'') is
    -- proven invisible on air and is no longer offered.
    button(1,'下一步：'..STEPS[6].name,332,44,next_step,'primary')
   elseif app.step<6 then
    button(1,'下一步：'..STEPS[app.step+1].name,380,48,next_step,'primary')
   end
  end
  -- §7 fix: gate the stop button on the pointer, not just the flag.
  -- button() treats nil as enabled, and adv_running is nil when
  -- app.srv is nil (fresh boot after a reboot) — the old code left
  -- 停止广播 tappable with nothing advertising, and the tap returned
  -- the bare 'IPC68 失败 rc=-22'. Pass an explicit boolean; do NOT
  -- change button()'s nil-means-enabled semantics globally.
  local adv_running=(app.srv and app.srv.adv_running==1 and (app.srv.adv_ptr or 0)~=0)
  local half=math.floor((width-44)/2)
  button(2,'停止广播',440,48,stop_adv,'stop',adv_running==true,28+half,half)
  button(3,'返回',440,48,function()go('conv')end,nil,true,16,half)
 elseif app.page=='running' then
  local w=app.work
  if RELEASE then
   text(1,'正在连接…',164,24,40)
   text(2,'请稍候',234,18,32,C.muted)
  elseif app.phase=='starting' then
   text(1,'正在启动 BLE…',164,24,40)
   text(2,'第 1 步 / 共 6 步',234,18,32,C.muted)
  else
   text(1,'正在'..(w and w.name or '')..'…',164,24,40)
   text(2,'第 '..(w and w.idx or 0)..' 步 / 共 6 步',234,18,32,C.muted)
  end
  text(3,'请勿灭屏',344,16,28,C.accent)
 elseif app.page=='problem' then
  button(1,'‹ 返回',44,38,function()go(BANDCHAT_APP_MODE and 'conv' or 'home')end,nil,true,20,76)
  if RELEASE then
   -- beta.3: one generic 操作未完成 hid every cause (beta.2
   -- photo). Map the internal code to a distinct friendly
   -- title/message; codes themselves stay hidden.
   local code=app.problem_code or ''
   -- beta.4: 对方未响应 is only for the client role waiting on
   -- a peer. Broadcast start needs no peer, so its failures
   -- (step rc, Lua throw, start failure) must never map there
   -- (beta.3 photo: 点我是广播端就报对方未响应).
   local title,msg
   if app.role=='client' then
    title,msg='对方未响应','请靠近对方后重试'
   else
    title,msg='广播启动失败','请返回重试；仍不行请重启手环'
   end
   if code:sub(1,4)=='REG-' then
    title,msg='旧会话仍在','旧连接还在运行，请返回重试；仍不行请重启手环'
   elseif code=='WORKER-STUCK' or code:find('TIMEOUT',1,true) then
    if app.role=='client' then title,msg='连接超时','请靠近对方后重试'
    else title,msg='启动超时','请返回重试；仍不行请重启手环' end
   elseif code=='ATTACH' or code:sub(1,5)=='INIT-'
     or (app.problem_title or '')=='设备未响应'
     or code:find('OWNER',1,true)
     or code:find('LOCK',1,true) or code:find('ATTACH',1,true)
     or (app.problem_title or ''):find('重启',1,true) then
    title,msg='需要重启恢复','请重启手环后重新打开'
   end
   text(1,title,164,24,40)
   text(2,msg,234,16,64,C.muted)
   text(3,'阶段 '..(app.stage_code or 'E1'),306,14,24,C.muted)
   button(2,'返回',372,56,function()go(BANDCHAT_APP_MODE and 'conv' or 'home')end,'primary')
  else
  text(1,app.problem_title or '测试失败',164,24,40)
  text(2,app.problem_message or '靠近后重试',234,18,64,C.muted)
  -- test9b: a codeless error shows its raw text (two 24-char lines,
  -- from memory — the file may be empty) instead of nothing; a
  -- failed log write is named instead of the misleading '见 …log'.
  local logline=app.log_failed and '日志写失败（/tmp 不可写）' or '见 /tmp/p2b-test.log'
  if app.problem_code then
   text(3,'代码 '..app.problem_code,306,14,24,C.muted)
   text(4,logline,338,14,24,C.muted)
  elseif app.problem_raw1 and app.problem_raw1~='' then
   text(3,app.problem_raw1,306,14,24,C.muted)
   if app.problem_raw2 and app.problem_raw2~='' then text(4,app.problem_raw2,338,14,24,C.muted)
   else text(4,logline,338,14,24,C.muted) end
  else
   text(4,logline,338,14,24,C.muted)
  end
  button(2,'再测一次',372,56,function()if BANDCHAT_APP_MODE and transport then go(app.role=='client' and 'client' or 'steps') else go(BANDCHAT_APP_MODE and 'conv' or 'home') end end,'primary')
  end
 end
end
-- release architecture: the 250 ms tick used to redraw the whole
-- page unconditionally. In release, redraw only when a cheap
-- state signature changes (user taps still render immediately
-- via protect()). Test builds keep the unconditional redraw.
local last_sig=nil
local function render_sig()
 local ep=chat_ep;local hist=(ep and ep.history) or {}
 local parts={}
 local function add(v)parts[#parts+1]=tostring(v or '')end
 add(app.page);add(app.phase);add(app.step);add(app.role)
 add(app.nickname);add(app.pair_code);add(app.pair_input);add(app.phone_mode and 1 or 0)
 add(app.unread);add(app.chat_scroll);add(app.phrase_page)
 add(app.edit_target);add(app.group_mode and 1 or 0);add(#hist)
 add(ep and ep.peer_name);add(ep and ep.current and 1 or 0)
 add(app.inject_code);add(app.problem_title);add(app.notify_line)
 add(app.confirm_kind);add(app.records_cleared);add(app.stage_code);add(app.prev_stage);add(app.restore_notice)
 add(app.link_seen and 1 or 0);add(app.attached and 1 or 0)
 add(clock_text())
 for i=math.max(1,#hist-3),#hist do
  local e=hist[i];parts[#parts+1]=e.dir..e.text..(e.state or '') end
 local fr=app.friends or {}
 parts[#parts+1]=#fr..':'..((fr[#fr] and fr[#fr].last) or '')
 local gc=0;for _ in pairs(app.group_members or {}) do gc=gc+1 end;parts[#parts+1]=gc
 local gs=app.srv
 if gs then parts[#parts+1]=table.concat({gs.conn_count or 0,
  gs.disc_count or 0,gs.rx_count or 0,gs.read_count or 0,
  gs.cccd_count or 0,gs.cccd_val or 0,gs.notify_count or 0,
  gs.conn_state or 0,gs.adv_running or 0},'/') end
 local cs=client_session
 if cs then parts[#parts+1]=table.concat({cs.phase or '',
  cs.message or '',#(cs.devices or {}),cs.notifications or 0,
  cs.writes or 0,cs.subscribed and 1 or 0},'/') end
 if app.ime then parts[#parts+1]=app.ime.mode..app.ime:display() end
 if app.work then parts[#parts+1]=app.work.key..(app.work.idx or 0) end
 parts[#parts+1]=#(app.lines or {})..':'..((app.lines or {})[#(app.lines or {})] or '')
 return table.concat(parts,'\1')
end
local function render_maybe()
 if not RELEASE then render();return end
 local sig=render_sig()
 if sig~=last_sig then last_sig=sig;render() end
end
local function update()
 if not alive or not active or busy then return end
 -- test9c: frozen after the first show_error — do not re-poll the
 -- half-made transport and do not re-show the echo. The page stays
 -- exactly as show_error left it until the user taps a step button
 -- (which clears the flag) or the face reloads. Ticks are not
 -- counted while frozen; the alive clock only runs while a broadcast
 -- is live, which cannot be the case on a frozen page.
 if app.error_frozen then return end
 -- Test9 alive clock: one tick per update() call (250 ms timer).
 app.ticks=(app.ticks or 0)+1
 -- Deferred session restore: first screen renders before the
 -- synchronous resident boot, so opening the app is instant.
 if app.pending_restore then
  local fn=app.pending_restore;app.pending_restore=nil
  local ok_r,err_r=pcall(fn)
  if not ok_r then
   log('restore failed: '..tostring(err_r));recover_to_conv();return
  end
 end
 if app.install_stage then install_tick();return end
 -- unread badge: peer messages arriving off the chat page.
 if chat_ep and chat_ep.history then
  local hist=chat_ep.history
  if #hist>(app.seen_hist or 0) then
   for i=(app.seen_hist or 0)+1,#hist do
    if hist[i].dir=='peer' and app.page~='chat' then app.unread=(app.unread or 0)+1 end
   end
   -- Friend-list last message follows the newest entry.
   local last=hist[#hist]
   if last and #app.friends>0 then
    local f=Chat.friend_find(app.friends,nil,chat_ep.peer_name) or app.friends[1]
    if f and f.last~=last.text then f.last=last.text;save_friends() end
   end
  end
  app.seen_hist=#hist
 end
 local ok,err=pcall(function()
  -- SAFETY (test3): nothing runs on load. No transport, no op 1, no
  -- op 20 until the user taps a button. After a reboot the face loads
  -- idle and the band stays usable.
  if not transport then render_maybe();return end
  if app.role=='client' and client_session then
   local prev_phase=client_session.phase
   -- Same poll diet on the client path once connected+idle.
   if client_session.phase=='ready' and not client_session.op
      and not (chat_ep and chat_ep.current) and (app.ticks%2)==1 then
    if chat_ep then chat_ep.tick() end
    render_maybe();return
   end
   client_session.tick()
   if client_session.phase=='ready' and prev_phase~='ready' then
    chat_hello_once()
    -- New pairing: send the typed code once. Known friends
    -- skip this entirely (no second pairing).
    if Chat.valid_code(app.pair_input) and not app.pair_sent then
     app.pair_sent=true
     if chat_ep then chat_ep.pair_request(app.pair_input) end
    end
    set_stage('OK')
    if app.restore_silent then app.restore_silent=false;go('conv')
    else go('chat') end
   end
   -- Simplified connect: auto-scan, auto-select the known
   -- friend by address (or any BandChat for a new pairing).
   if app.auto_client and (client_session.phase=='idle'
     or client_session.phase=='scanning')
     and not client_session.op and not app.client_pending then
    local match=nil
    for _,d in ipairs(client_devices()) do
     if app.known_friend and app.known_friend.addr
       and d.address==app.known_friend.addr then match=d end
    end
    if match then client_select(match)
    elseif client_session.phase=='idle' and not app.auto_scanned then
     app.auto_scanned=true;client_scan()
    elseif client_session.phase=='scanning' and #client_devices()>0
      and not app.known_friend then
     client_select(client_devices()[1])
    end
   end
   if chat_ep then chat_ep.tick() end
   if client_session.phase=='idle' and app.client_pending and not client_session.op then
    local d=app.client_pending;app.client_pending=nil
    client_session.devices={d};client_session.selected=1
    client_session.connect()
   end
   render_maybe();return
  end
  -- Poll diet (release-2): every poll is 3 synchronous `mw`
  -- shell spawns. While idle (no op in flight, no chat frame
  -- queued/sending) poll at 1 Hz instead of 4 Hz; the native
  -- heartbeat watchdog allows 5 s and serving never closes.
  if app.phase=='idle' and not transport.pending and #chat_tx==0
     and not (chat_ep and chat_ep.current)
     and (app.ticks%4)~=0 then
   if chat_ep then chat_ep.tick() end
   render_maybe();return
  end
  local r=transport.poll()
  -- The worker can set closing again on its own (silent watchdog, control
  -- timeout, op 10); if it does, the next op must re-attach first.
  if app.attached and r.closing==1 then app.attached=false;log('worker closing, attach cleared') end
  if app.phase=='starting' then
   if r.status==1 then
    app.phase='idle';app.boot_stage=nil;app.error_frozen=nil
    app.step=1;app.lines={'1 启动 BLE ok'}
    log('worker up, step 1 done')
    -- §7 item 4: log the server state at boot, so a post-reboot
    -- report shows whether the Umem State survived the reboot
    -- (adv_ptr / adv_running / step after a fresh boot).
    local ok_srv,bs=pcall(read_srv)
    if ok_srv and bs then
     app.srv=bs
     app.boot_sram_opaque=bs.sram_opaque
     -- test24 session restore: native srv.step 0 idle,1 enabled,
     -- 2 registered,3 started,4 advertising maps to Lua steps
     -- 3..6. A reopened app reuses the running broadcast instead
     -- of re-tapping ENABLE into rc=-16 STEP-BUSY.
     if (bs.step or 0)>=1 or bs.adv_running==1 then
      app.step=bs.adv_running==1 and 6 or math.min(6,(bs.step or 0)+2)
      app.restored=true
      app.lines={'会话已恢复（广播'..(app.step>=6 and '运行中' or '进行中')..'）'}
      log('session restored srv.step='..bs.step..' app.step='..app.step)
     end
     log(string.format('boot srv step=%d adv_ptr=0x%08x running=%d reg_obj=0x%08x heap_opaque=0x%08x variant=%d sram_opaque=0x%08x started=%d',
      bs.step or -1,bs.adv_ptr or 0,bs.adv_running or 0,bs.reg_obj or 0,bs.heap_opaque or 0,bs.adv_variant or 0,bs.sram_opaque or 0,bs.started or 0))
    end
    -- test8 (CRASH3 §7.3): if a bttool run froze the face and the
    -- band watchdog-rebooted, /tmp survives the reboot — read the
    -- first line of /tmp/bttool-adv.log at boot. The boot-time read
    -- still only WRITES to /tmp/p2b-test.log; the value is now ALSO
    -- kept in app.bttool_log_first, so the home page shows it
    -- directly and the log page displays it — that is the retrieval
    -- path (test7's read was never visible on any screen, C1).
    -- A prompt-only log ("bttool> ") confirms the REPL wedge; a
    -- "Commands:" line confirms stdin reached the REPL; a "handle:"
    -- line confirms bttool advertised.
    local btxt=adapter.read(BTTOOL_LOG)
    if btxt then
     local first=btxt:match('^([^\n]*)') or ''
     app.bttool_log_first=first
     log('boot bttool-adv-log: '..first)
    end
    if app.pending_inject then
     app.pending_inject=false;go('running');send_inject()
    elseif app.auto then
     -- Attach first (clears closing), then auto_advance chains
     -- only the steps the resident has not already done.
     if app.step<2 then app.step=2 end
     run_step(2)
    else go('steps') end
   elseif r.status==2 then
    app.problem_title='原生 BLE 初始化失败';app.problem_message='错误 '..r.error
    app.problem_code='INIT-'..r.error;go('problem')
   elseif os.time()>app.deadline then
    app.phase='idle';problem('工作线程启动超时','重启手环后重试');app.problem_code='START-TIMEOUT'
   end
  elseif app.phase=='working' then
   local w=app.work
   if not w then app.phase='idle'
   elseif r.completed and w.attaching and r.completed.op==1 then
    if r.completed.rc==0 or r.completed.rc==-16 then
     -- -16: a link/scan is already up (reopened app); the
     -- session is reused, not an attach failure.
     app.attached=true
     log('attach ok, sending op '..w.op)
     w.attaching=false
     send_op(w.op,w.data)
    elseif app.auto and app.role=='server'
      and (app.attach_retries or 0)<2 then
     -- beta.4: one attach rc must not kill broadcast start;
     -- re-attach (clears the closing guard) and continue.
     app.attach_retries=(app.attach_retries or 0)+1
     log('attach rc='..r.completed.rc..' retry '..app.attach_retries)
     app.attached=false;send_op(1)
    else
     app.phase='idle';app.work=nil
     app.problem_title='附加失败';app.problem_message='工作线程未就绪 attach 失败 rc='..r.completed.rc
     app.problem_code='ATTACH';go('problem')
    end
   elseif r.completed and r.completed.op==w.op then
    local done=app.work;app.work=nil
    finish_step(done,r.completed.rc)
   elseif os.time()>app.deadline then
    local name=w.name
    app.phase='idle';app.work=nil
    app.problem_title=name..' 超时';app.problem_message='工作线程未响应，需重启手环'
    app.problem_code=(STEP_CODE[w.key] or 'STEP')..'-TIMEOUT';go('problem')
   end
  end
  -- test10: while broadcasting, poll the srv block each tick so
  -- handler-written state (connect/disconnect/write/read) shows
  -- without a tap. Log each change once (counts are monotonic).
  if app.phase=='idle' and app.step==6 and transport and not transport.closed then
   local ok_srv,bs=pcall(read_srv)
   if ok_srv and bs then
    local old=app.srv or {}
    if (bs.conn_count or 0)~=(old.conn_count or 0) then
     app.conn_since=app.ticks;app.last_event='connect';app.link_seen=true
     log('gatt connect count='..bs.conn_count..' peer='..peer_hex(bs)) end
    if (bs.disc_count or 0)~=(old.disc_count or 0) then
     app.last_event='disconnect';app.link_seen=false
     log('gatt disconnect count='..bs.disc_count..' peer='..peer_hex(bs)) end
    if (bs.rx_count or 0)~=(old.rx_count or 0) then
     app.last_event='write';app.link_seen=true
     log('gatt write count='..bs.rx_count..' len='..(bs.rx_len or 0)..' handle='..(bs.rx_handle or 0)..' arg='..(bs.rx_arg or 0)..' text='..rx_text(bs)..' hex='..rx_hex(bs)..' peer='..peer_hex(bs))
     -- test20: TX writes may be chat frames (handle 1 only;
     -- CCCD writes are handle 2). Non-frames are ignored by parse.
     if chat_ep and (bs.rx_handle or 0)==1 then
      chat_ep.receive((bs.rx_data or ''):sub(1,math.min(bs.rx_len or 0,32)))
      if app.phone_mode then
       if not chat_ep.peer_name then chat_ep.peer_name=app.session.phone_name or '手机' end
       remember_friend('phone',chat_ep.peer_name,app.pair_code)
      end
      chat_hello_once()
     end
    end
    if (bs.read_count or 0)~=(old.read_count or 0) then
     app.last_event='read';app.link_seen=true
     log('gatt read count='..bs.read_count..' handle='..(bs.read_handle or 0)..' peer='..peer_hex(bs)) end
    if (bs.cccd_count or 0)~=(old.cccd_count or 0) then
     app.last_event='cccd';app.link_seen=true
     log('gatt cccd count='..bs.cccd_count..' val='..(bs.cccd_val or 0)..' peer='..peer_hex(bs)) end
    app.srv=bs
    -- Periodic alive log (30 s) while broadcasting: hardware
    -- rebooted ~460 s into a connection with screen on and no
    -- user action (2026-12-12), a purely time-related mechanism.
    -- Log lines are timestamped; after a reboot the log page tail
    -- shows the last alive line, connection duration, and last
    -- known event, narrowing which periodic event arrived.
    if (app.ticks or 0)%120==0 then
     local adv_s=app.adv_ticks and math.floor(((app.ticks-app.adv_ticks)*0.25)) or -1
     local conn_s=app.conn_since and math.floor(((app.ticks-app.conn_since)*0.25)) or -1
     log(string.format('gatt alive adv_s=%d conn_s=%d state=%d conn=%d disc=%d rx=%d read=%d cccd=%d/%d other=%d notify=%d/%d last=%s',
      adv_s,conn_s,bs.conn_state or 0,bs.conn_count or 0,bs.disc_count or 0,
      bs.rx_count or 0,bs.read_count or 0,bs.cccd_count or 0,bs.cccd_val or 0,
      bs.other_count or 0,bs.notify_count or 0,bs.notify_rc or 0,app.last_event or 'none'))
    end
   end
  end
  -- test20 server chat: tick the endpoint (ack timeout/retry)
  -- and pump one queued frame as op 37 while broadcasting.
  if app.role=='server' and chat_ep then
   chat_ep.tick()
   if app.phase=='idle' and app.step==6 and #chat_tx>0 and transport and not transport.closed and not transport.pending then
    local frame=table.remove(chat_tx,1)
    app.work={idx=0,op=37,key='chatnotify',name='聊天通知',attaching=false,data=frame}
    if not app.attached then app.work.attaching=true;send_op(1)
    else send_op(37,frame) end
    app.phase='working'
   end
  end
  render_maybe()
 end)
 if not ok then
  if transport then pcall(transport.close) end
  -- test9c: every error inside update()'s pcall is a poll-phase
  -- error (poll() itself, or handling its result in finish_step /
  -- read_srv). boot_stage was cleared to nil on worker-up, so
  -- without this the raw error would show with no stage tag at all
  -- — the [轮询] tag test9b promises would be lost for any poll
  -- error after a successful boot.
  app.boot_stage='poll'
  show_error(err);render()
 end
end
local function close()
 if not alive then return end
 alive=false;active=false
 if client_session then pcall(client_session.close) elseif transport then pcall(transport.close) end
 if timer then local t=timer;timer=nil;t:delete()end
end
if lvgl.EVENT.DELETE then root:onevent(lvgl.EVENT.DELETE,close)end
-- Singleton guard: if a previous instance of this chunk is
-- still alive in the same Lua state (page lifecycle patched to
-- noop can skip DELETE), stop its timer so two instances do
-- not both poll at 4 Hz and drag the whole band down.
if _G.__huanliao_timer then
 local old=_G.__huanliao_timer;_G.__huanliao_timer=nil
 pcall(function() old:delete() end)
end
timer=lvgl.Timer{period=250,repeat_count=-1,cb=update}
_G.__huanliao_timer=timer
local function visibility_changed()
 if not alive then return end
 local next_active=screen_on and visible;if next_active==active then return end
 active=next_active
 if not active then if timer then timer:pause()end end
 local ok,err=pcall(function()local o=client_session or transport;if o then if active then o.resume()else o.suspend()end end end)
 if not ok then
  if transport then pcall(transport.close)end
  show_error(err)
 end
 if active then if timer then timer:resume()end;update()end
end
if lvgl.EVENT.SCREEN_UNLOADED and lvgl.EVENT.SCREEN_LOADED then
 root:onevent(lvgl.EVENT.SCREEN_UNLOADED,function()visible=false;visibility_changed()end)
 root:onevent(lvgl.EVENT.SCREEN_LOADED,function()visible=true;visibility_changed()end)
end
function ScreenStateChangedCB(pre,now,reason)screen_on=now=='ON';visibility_changed()end
-- Load-time evidence read (CRASH3 §7.3): if a bttool log survived a
-- reboot, the home page shows its first line directly from load —
-- no tap, no worker. File read only; a missing file leaves nil.
do
 if not RELEASE then
 local ok,raw=pcall(adapter.read,BTTOOL_LOG)
 if ok and raw then app.bttool_log_first=raw:match('^([^\n]*)') or '' end
 -- test23: previous app-open stage tail, shown on installer
 -- home so a crash+reboot still reports where the open stopped.
 if not BANDCHAT_APP_MODE then app.prev_boot=boot_last() end
 end
end
-- test24 session restore (app mode only; installer face stays
-- idle on load): reopening the app reuses/rebuilds the saved
-- session instead of prompting to reconnect. Server: attach +
-- only the missing steps. Client with a known friend: auto
-- scan/connect by address, no pairing code again.
if BANDCHAT_APP_MODE and app.session.role=='server' then
 app.restore_silent=true;set_stage('R1')
 app.pending_restore=function() boot_step(true,true) end
elseif BANDCHAT_APP_MODE and app.session.role=='client'
  and app.session.friend_addr then
 local f=Chat.friend_find(app.friends,app.session.friend_addr)
 app.restore_silent=true;set_stage('R1')
 app.pending_restore=function()
  boot_client(f or {addr=app.session.friend_addr,name=app.session.paired_name or ''},nil,nil,true)
 end
end
render()
if BANDCHAT_APP_MODE then boot_mark('S2 ui-ready') end
