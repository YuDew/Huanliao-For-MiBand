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
-- beta.17: quality-first UI rewrite on a fixed grid
-- (stock sleep-page header, no overlap by construction,
-- friend tap enters chat, widget probe removed, raw-touch
-- right-swipe back). beta.16 audit/dedup; beta.15 rewrite: the whole presentation layer (design
-- tokens, components, every page) is rewritten to the stock
-- HyperOS look, using the system timer / hour-picker / book
-- search screens as reference (layout, colour, type scale,
-- corner radii only; no stock assets or code copied).
-- Firmware evidence: 212x520 capsule geometry (end-cap radius
-- 106, centres y=106/414), MiSans family with
-- Demibold>Medium>Regular fallback. Colours are matched from
-- the reference photos; the firmware carries no readable
-- colour constants for the stock UI.
-- Logic boundary: connection path (beta.11/13 direct known
-- handles), protocol, friends/history/session formats and the
-- native payload are untouched; pages only call the same
-- logic entry points with the same visible texts.
local DS={
 bg=0x000000,        -- stock black ground
 card=0x2b2f4a,      -- blue-purple list card
 card_press=0x3a4066,
 input=0x1a1d33,     -- recessed input / candidate bar
 accent=0x0b84ff,    -- stock primary blue capsule
 accent_press=0x0968cc,
 text=0xffffff,
 muted=0x9aa3c7,     -- secondary text on black/card
 faint=0x6b7299,
 danger=0xfa5151,
 stop=0x8e2f3c,
 disabled=0x23263d,
 radius_card=24,     -- big list card (not full capsule)
 radius_row=20,
 margin=16,
 -- beta.17 layout grid (212x520, stock sleep/timer pages):
 -- time y14, title y42, subtitle y80, content 108..436,
 -- home + capsule y424..488 (beta.29 alarm-page size);
 -- no bottom tab bar (beta.18).
 content_top=108, content_bottom=436,
}
-- Legacy alias: logic-adjacent code still reads C.* colours.
local C={bg=DS.bg,card=DS.card,text=DS.text,muted=DS.muted,
 accent=DS.accent,dark=DS.text,stop=DS.stop,wxbg=DS.bg,
 wxbar=DS.input,wxtext=DS.text,wxmuted=DS.muted,
 wxgreen=DS.accent,wxprimary=DS.accent,wxwhite=DS.card,
 wxred=DS.danger}
local root=lvgl.Object(nil,{w=width,h=height,bg_color=DS.bg,bg_opa=lvgl.OPA(100),border_width=0,pad_all=0})
-- Font objects cached by size+weight: creating one per label
-- per render leaked LVGL objects. Stock UI sets titles and
-- big numerals in MiSans-Demibold; fall back to Regular if a
-- weight name is unavailable so the page can never black out.
local font_cache={}
local function font(size,weight)
 local key=size..(weight or '')
 local f=font_cache[key]
 if not f then
  if weight then
   local ok,v=pcall(lvgl.Font,'MiSans-'..weight,size)
   if ok and v then f=v end
  end
  if not f then f=lvgl.Font('MiSans-Regular',size) end
  font_cache[key]=f
 end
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
 friends={},session={},stage_code='S0',prev_stage=nil,restore_silent=false,restore_notice=nil,pair_code=nil,pair_input='',pair_target=nil,auto=false,auto_client=false,known_friend=nil,ime=nil,edit_target='chat',group_mode=false,group_members={},restored=false,phone_mode=false,role_notice=nil,pair_tries=0,pair_deadline=0}
local render,protect,go,go_back
local server_chat,client_chat,chat_ep -- test20, defined with chat wiring below
local save_session,save_friends,remember_friend,auto_advance,chat_hello_once -- test24, below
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
-- beta.20: user-data writes go tmp+rename so a reboot mid-write
-- cannot truncate history/friends/session; fall back to direct.
function adapter.write_atomic(path,data)
 local tmp=path..'.tmp'
 if adapter.write(tmp,data) and os.rename and os.rename(tmp,path) then return true end
 if os.remove then pcall(os.remove,tmp) end
 return adapter.write(path,data)
end
-- test23 boot.log stage markers (see bridge.c boot_mark):
-- installer captures the previous log for display, then
-- truncates to I1 at install; shell appends S1 (first line,
-- prepended by build.py) and S2 (UI ready, below).
local function boot_mark(line)
 if RELEASE then return end
 local ok,f=pcall(io.open,'/data/bandchat/boot.log','ab')
 if ok and f then pcall(function()
  if (f:seek('end') or 0)>16384 then f:close();f=io.open('/data/bandchat/boot.log','wb') end
  if f then f:write(line,'\n');f:close() end end) end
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
 -- beta.21: never yank the user out of an open chat page;
 -- recovery only re-homes transient chain pages.
 if app.page=='problem' or app.page=='running'
   or app.page=='client' or app.page=='steps' then
  app.page='conv'
 end
 if app.page=='chat' then app.role_notice='已自动恢复 CHAT-R9' end
 if render then render() end
end
-- beta.16 dedup: one UTF-8 char splitter for every truncation.
local function utf8_chars(value)
 local chars={}
 for ch in tostring(value or ''):gmatch('[\1-\127\194-\244][\128-\191]*')do
  chars[#chars+1]=ch end
 return chars
end
local function short(value,n)
 local chars=utf8_chars(value)
 if #chars<=n then return table.concat(chars)end
 return table.concat(chars,'',1,n-1)..'…'
end
-- beta.17 width-aware truncation: CJK glyphs are ~1em wide,
-- ASCII ~0.55em. Char-count truncation cut 'BandChat test25'
-- and friend rows that actually fit.
local function fit_text(value,max_w,size)
 local chars=utf8_chars(value);local w=0;local out={}
 for i,ch in ipairs(chars) do
  local cw=(#ch>1) and size or size*0.55
  if w+cw>max_w then
   if i>1 then out[#out]=nil end
   return table.concat(out)..'…'
  end
  w=w+cw;out[#out+1]=ch
 end
 return value
end
-- test9b: split a string into two UTF-8-safe chunks (n1, then n2
-- chars) for the problem page's two 24-char lines. Empty string when
-- the input runs out — never nil, never a half character.
local function split_chars(s,n1,n2)
 local chars=utf8_chars(s)
 local function join(a,b)if a>b then return '' end;return table.concat(chars,'',a,math.min(b,#chars))end
 return join(1,n1),join(n1+1,n1+n2)
end
-- test9d: last n chars of s, UTF-8-safe (same char model as
-- split_chars). Used to keep a long error message's informative tail
-- inside the problem page's 48-char window.
local function tail_chars(s,n)
 local chars=utf8_chars(s)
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
-- beta.15 component pools. Everything is created once and
-- repositioned per page (no per-render allocation): 12 text
-- labels, 6 capsule/card buttons, 40 round keys, 4 chat
-- bubbles, 3 background panels, progress track/fill.
local labels,buttons,keys,panels={},{},{},{}
-- beta.21: decorative objects must never eat taps. On hardware
-- tapping a friend NAME did nothing (beta.16/17/19): the card's
-- child text label covers most of the card, and a clickable
-- child with no EVENT_BUBBLE swallows CLICKED before the card
-- sees it (host tests fired the parent handler directly, so
-- they false-passed). Clear CLICKABLE on every label, panel,
-- bar and bubble; only button/key objects take taps.
local function no_click(o)
 if lvgl.FLAG.CLICKABLE then o:clear_flag(lvgl.FLAG.CLICKABLE) end
 return o
end
-- beta.16 z-order fix: background panels are created FIRST so
-- labels/buttons created later render above them. beta.15
-- created panels after labels, so the add-page pairing code
-- and the whole client-page status card were covered by the
-- blank blue panel (hardware photo 2026-12-18).
for i=1,3 do
 local p=lvgl.Object(root,{w=width-32,h=56,bg_color=DS.input,bg_opa=lvgl.OPA(100),border_width=0,pad_all=0,radius=DS.radius_card})
 p:clear_flag(lvgl.FLAG.SCROLLABLE);no_click(p);panels[i]=p
end
for i=1,12 do labels[i]=no_click(lvgl.Label(root,{text='',w=width-24,h=30,text_color=DS.text}))end
-- beta.17 stock header clock: one centred small time label
-- above the title, exactly like the stock sleep page
-- (user photo 2026-12-18). The beta.16 five glyphs spread
-- along the arc read as scattered digits on hardware.
local time_label=no_click(lvgl.Label(root,{text='',w=120,h=24,text_color=DS.text}))
local prog_track=lvgl.Object(root,{w=width-48,h=12,bg_color=DS.card,bg_opa=lvgl.OPA(100),border_width=0,pad_all=0,radius=6})
prog_track:clear_flag(lvgl.FLAG.SCROLLABLE);no_click(prog_track)
local prog_fill=lvgl.Object(root,{w=8,h=12,bg_color=DS.accent,bg_opa=lvgl.OPA(100),border_width=0,pad_all=0,radius=6})
prog_fill:clear_flag(lvgl.FLAG.SCROLLABLE);no_click(prog_fill)
-- Press feedback like the stock UI: instant pressed colour,
-- restored on release/lost. Guarded: host mocks may not
-- expose PRESSED/RELEASED.
-- beta.17 right-swipe back, implemented from raw touch
-- points (PRESSED/RELEASED + indev get_point, the binding
-- proven in lua/main.lua): the firmware GESTURE event never
-- reached Lua on hardware and the system gesture exited the
-- whole app. Every pressable + root tracks the swipe; a
-- consumed swipe suppresses the CLICKED that follows it.
-- beta.28: chat history scrolls pixel-smooth, follow-finger
-- with inertia. app.chat_scroll is now a PIXEL offset from
-- the latest message (0 = pinned to newest), not a message
-- count; PRESSING drags it 1:1 and release flings it with
-- a decaying velocity on a short 33 ms timer that pauses
-- itself when settled (no idle cost). Vertical must dominate
-- horizontal so right-swipe back still wins.
local swipe={x=nil,y=nil,last_y=nil,total_dy=0,vel=0,
 dragging=false,consumed=false,consumed_tick=-99}
local fling_timer,fling_vel= nil,0
local function chat_scroll_max()
 local hist=(chat_ep and chat_ep.history) or {}
 -- viewport 104..398 (294px), pitch 48, bubble 42
 return math.max(0,#hist*48-6-294)
end
local function clamp_scroll()
 app.chat_scroll=math.max(0,math.min(app.chat_scroll or 0,
  chat_scroll_max()))
end
local function fling_stop()
 fling_vel=0
 if fling_timer then pcall(function()fling_timer:pause()end) end
end
local function fling_tick()
 if app.page~='chat' or math.abs(fling_vel)<0.6 then
  fling_stop();return end
 app.chat_scroll=(app.chat_scroll or 0)+fling_vel
 local before=app.chat_scroll;clamp_scroll()
 fling_vel=fling_vel*0.92
 if app.chat_scroll~=before then fling_stop() end
 if render then render() end
end
local function fling_start(v)
 fling_vel=math.max(-30,math.min(30,v))
 if math.abs(fling_vel)<2 then fling_vel=0;return end
 if not fling_timer then
  local ok,t=pcall(function()
   return lvgl.Timer{period=33,repeat_count=-1,cb=fling_tick} end)
  if ok then fling_timer=t end
 end
 if fling_timer then pcall(function()fling_timer:resume()end)
 else fling_vel=0 end
end
-- beta.19: right-swipe on the HOME page must exit the app.
-- beta.17 cleared GESTURE_BUBBLE everywhere, so the system
-- gesture never fired and home could not exit (hardware
-- 2026-12-18). Bubble is now page-dependent (set in
-- render): home lets the system gesture exit the app,
-- sub-pages keep it cleared and raw-touch pops one level.
local function set_gesture_bubble()
 if not lvgl.FLAG.GESTURE_BUBBLE then return end
 local home=(BANDCHAT_APP_MODE and app.page=='conv')
   or (not BANDCHAT_APP_MODE and app.page=='home')
 local function apply(o)
  if home then o:add_flag(lvgl.FLAG.GESTURE_BUBBLE)
  else o:clear_flag(lvgl.FLAG.GESTURE_BUBBLE) end
 end
 apply(root)
 for _,b in ipairs(keys) do apply(b.object) end
 for _,b in ipairs(buttons) do apply(b.object) end
end
local function swipe_point()
 if not (lvgl.indev and lvgl.indev.get_act) then return nil end
 local ok,x,y=pcall(function()
  local dev=lvgl.indev.get_act()
  if dev and dev.get_point then return dev:get_point() end
 end)
 if ok and type(x)=='number' and type(y)=='number' then return x,y end
 return nil
end
local function swipe_begin()
 local x,y=swipe_point()
 swipe.x,swipe.y,swipe.last_y=x,y,y
 swipe.total_dy,swipe.vel,swipe.dragging=0,0,false
 swipe.consumed=false;fling_stop()
end
local function swipe_pressing()
 if app.page~='chat' or not swipe.x then return end
 local x,y=swipe_point();if not x then return end
 local dx,dy=x-swipe.x,y-swipe.y
 if not swipe.dragging then
  if math.abs(dy)>=10 and math.abs(dy)>math.abs(dx) then
   swipe.dragging=true
  else return end
 end
 local step=y-(swipe.last_y or y)
 swipe.last_y=y;swipe.total_dy=dy
 -- drag down = older history (offset grows), 1:1 pixels
 app.chat_scroll=(app.chat_scroll or 0)+step;clamp_scroll()
 swipe.vel=step
 swipe.consumed=true;swipe.consumed_tick=app.ticks or 0
 if render then render() end
end
local function swipe_end()
 local x,y=swipe_point()
 if swipe.x and x and y then
  local dx,dy=x-swipe.x,y-swipe.y
  if app.page=='chat' and swipe.dragging then
   -- final segment + inertia fling
   local step=y-(swipe.last_y or y)
   app.chat_scroll=(app.chat_scroll or 0)+step;clamp_scroll()
   swipe.consumed=true;swipe.consumed_tick=app.ticks or 0
   fling_start((swipe.vel or 0)*1.4)
   if render then render() end
  elseif app.page=='chat' and math.abs(dy)>=48
    and math.abs(dy)>math.abs(dx) then
   -- No PRESSING events on this firmware path: fall back to
   -- the release delta, still pixel-based (not per-message).
   app.chat_scroll=(app.chat_scroll or 0)+dy;clamp_scroll()
   swipe.consumed=true;swipe.consumed_tick=app.ticks or 0
   if render then render() end
  elseif dx>=56 and math.abs(dy)<=56 then
   swipe.consumed=true;swipe.consumed_tick=app.ticks or 0
   if go_back then protect(go_back) end
  end
 end
 swipe.x,swipe.y,swipe.last_y,swipe.dragging=nil,nil,nil,false
end
local function pressable(item)
 local b=item.object
 -- Gesture bubbling is page-dependent (set_gesture_bubble
 -- in render): sub-pages must not bubble (system would exit
 -- the whole app), home must bubble so swipe exits.
 b:onevent(lvgl.EVENT.CLICKED,function()
  -- beta.21: a consumed swipe suppresses only the CLICKED that
  -- immediately follows it, never a later real tap.
  if swipe.consumed then
   swipe.consumed=false
   if (app.ticks or 0)-swipe.consumed_tick<=2 then return end
  end
  app.tap_count=(app.tap_count or 0)+1
  if item.enabled and item.action then protect(item.action)end end)
 if lvgl.EVENT.PRESSED then
  b:onevent(lvgl.EVENT.PRESSED,function()
   swipe_begin()
   if item.enabled and item.press_color then b:set{bg_color=item.press_color} end
  end)
 end
 if lvgl.EVENT.PRESSING then
  b:onevent(lvgl.EVENT.PRESSING,swipe_pressing)
 end
 local function release()
  swipe_end()
  if item.base_color then b:set{bg_color=item.base_color} end
 end
 if lvgl.EVENT.RELEASED then b:onevent(lvgl.EVENT.RELEASED,release) end
 if lvgl.EVENT.PRESS_LOST then b:onevent(lvgl.EVENT.PRESS_LOST,release) end
end
for i=1,40 do
 local b=lvgl.Object(root,{w=46,h=46,bg_opa=lvgl.OPA(100),border_width=0,pad_all=0,radius=23})
 b:clear_flag(lvgl.FLAG.SCROLLABLE);b:add_flag(lvgl.FLAG.CLICKABLE)
 local t=no_click(lvgl.Label(b,{text='',text_color=DS.text,align=lvgl.ALIGN.CENTER}))
 local item={object=b,text=t};keys[i]=item;pressable(item)
end
for i=1,6 do
 local b=lvgl.Object(root,{w=width-32,h=52,bg_opa=lvgl.OPA(100),border_width=0,pad_all=0,radius=DS.radius_card})
 b:clear_flag(lvgl.FLAG.SCROLLABLE);b:add_flag(lvgl.FLAG.CLICKABLE)
 local t=no_click(lvgl.Label(b,{text='',text_color=DS.text,align=lvgl.ALIGN.CENTER}))
 local item={object=b,text=t};buttons[i]=item;pressable(item)
end
-- beta.16: the + is a drawn icon (two white bars), not a
-- text glyph. Created after the button pool so it sits above
-- the blue capsule; hidden unless the home page shows it.
local plus_bars={}
for i=1,2 do
 local b=lvgl.Object(root,{w=26,h=6,bg_color=0xffffff,bg_opa=lvgl.OPA(100),border_width=0,pad_all=0,radius=3})
 b:clear_flag(lvgl.FLAG.SCROLLABLE);no_click(b);plus_bars[i]=b
end
-- beta.17 place(): exact grid coordinates, no arc-inset
-- squeeze. beta.16 clamped every rectangle into the capsule
-- chord, which crushed the bottom bar and cards into each
-- other on hardware (2026-12-18 photos). Pages now lay out
-- inside the DS grid bands by construction (layout test
-- asserts no overlap); place only scales y to the panel.
local function place(obj,x,y,w,h)
 y,h=math.floor(y*height/520),math.floor(h*height/520)
 x=x or DS.margin;w=w or width-2*DS.margin
 obj:set{w=w,h=h,align={type=lvgl.ALIGN.TOP_LEFT,x_ofs=x,y_ofs=y}}
 obj:clear_flag(lvgl.FLAG.HIDDEN)
 return x,w
end
-- Centred text line (stock title/body style). weight='Demibold'
-- for page titles and big numerals.
local function text(i,value,y,size,h,color,x,w,weight)
 local o=labels[i];local _,bw=place(o,x,y,w,h)
 -- beta.16: never more than two lines on screen; truncate
 -- with ellipsis at the two-line capacity for this width.
 value=fit_text(value,bw*2,size)
 o:set{text=value,text_font=font(size,weight),text_color=color or DS.text,text_align=2}
end
local function panel(i,y,h,x,w,color,radius)
 local p=panels[i];place(p,x or DS.margin,y,w or width-2*DS.margin,h)
 p:set{bg_color=color or DS.input,radius=radius or DS.radius_card}
end
-- Button kinds: primary = blue capsule, stop = dark red
-- capsule, card = big blue-purple list card (left-aligned
-- Demibold, radius 26 like the stock timer cards), row =
-- settings list row, input = recessed input field, nil =
-- secondary card capsule.
local function button(i,value,y,h,action,kind,enabled,x,w)
 local b=buttons[i];b.enabled=enabled~=false;b.action=action
 local bx,bw=place(b.object,x,y,w,h)
 local base,press
 if not b.enabled then base,press=DS.disabled,DS.disabled
 elseif kind=='primary' then base,press=DS.accent,DS.accent_press
 elseif kind=='stop' then base,press=DS.stop,DS.danger
 elseif kind=='input' then base,press=DS.input,DS.card
 else base,press=DS.card,DS.card_press end
 b.base_color,b.press_color=base,press
 -- beta.29: primary capsules are full pills at any height
 -- (home + is 64 high like the stock alarm page); only
 -- list cards keep the card radius.
 local radius=(kind=='card') and DS.radius_card or math.floor(h/2)
 b.object:set{radius=radius,bg_color=base}
 local left=(kind=='card' or kind=='row' or kind=='input')
 local size=(kind=='card' and 21) or 19
 if bw>=110 then
  while size>15 and fit_text(value,bw-12,size)~=value do size=size-2 end
  value=fit_text(value,bw-12,size)
 end
 if left then
  b.text:set{text=value,w=math.max(40,bw-32),h=28,
   text_font=font(size,kind=='card' and 'Demibold' or nil),
   text_align=0,text_color=not b.enabled and DS.faint or DS.text,
   align={type=lvgl.ALIGN.TOP_LEFT,x_ofs=16,y_ofs=math.floor((h-28)/2)}}
 else
  b.text:set{text=value,w=bw,h=28,text_font=font(size,'Demibold'),
   text_align=2,text_color=not b.enabled and DS.faint or DS.text,
   align={type=lvgl.ALIGN.TOP_LEFT,x_ofs=0,y_ofs=math.floor((h-28)/2)}}
 end
end
-- Round key (stock keyboard / keypad): full-round radius,
-- card fill, blue when primary.
local function key(i,value,x,y,w,h,action,kind,enabled,size)
 local b=keys[i];if not b then return end
 b.enabled=enabled~=false;b.action=action
 local bx,bw=place(b.object,x,y,w,h)
 local base,press
 if not b.enabled then base,press=0x171a2e,0x171a2e
 elseif kind=='primary' then base,press=DS.accent,DS.accent_press
 else base,press=DS.card,DS.card_press end
 b.base_color,b.press_color=base,press
 b.object:set{radius=math.floor(math.min(bw,h)/2),bg_color=base}
 if bw>=64 then value=fit_text(value,bw-6,size or 19) end
 b.text:set{text=value,w=bw,h=26,text_font=font(size or 19),
  text_align=2,text_color=not b.enabled and 0x565d85 or DS.text,
  align={type=lvgl.ALIGN.TOP_LEFT,x_ofs=0,y_ofs=math.floor((h-26)/2)}}
end
local function clock_text()
 local ok,s=pcall(os.date,'%H:%M')
 if ok and type(s)=='string' and s:match('^%d%d:%d%d$') then return s end
 return '--:--'
end
local function draw_time()
 time_label:clear_flag(lvgl.FLAG.HIDDEN)
 time_label:set{text=clock_text(),w=120,h=24,text_font=font(17,'Demibold'),
  text_align=2,text_color=DS.text,
  align={type=lvgl.ALIGN.TOP_LEFT,x_ofs=math.floor(width/2)-60,y_ofs=14}}
end
-- Stock page header (sleep page): small centred time,
-- Demibold title under it, optional muted subtitle.
local function header(title,subtitle)
 text(1,title,42,28,36,DS.text,nil,nil,'Demibold')
 if subtitle then text(2,subtitle,80,14,22,DS.muted) end
 return DS.content_top
end
-- Chat bubbles: own = stock blue right, peer = card left,
-- width follows text length, radius 20, no avatars. The text
-- label is a child in bubble-local coordinates (test21/22).
local bubbles={}
-- beta.28: 8 bubbles for pixel scrolling (viewport shows
-- ~6 rows plus one partial at each edge).
for i=1,8 do
 local bg=lvgl.Object(root,{w=140,h=46,bg_opa=lvgl.OPA(100),border_width=0,pad_all=0,radius=20})
 bg:clear_flag(lvgl.FLAG.SCROLLABLE);no_click(bg)
 local t=no_click(lvgl.Label(bg,{text='',text_color=DS.text}))
 bubbles[i]={bg=bg,text=t}
end
local function bubble(i,entry,peer,y)
 local b=bubbles[i]
 local mine=entry.dir=='me'
 local mark=mine and ((entry.state=='delivered' or entry.state=='sent') and ' 已达' or entry.state=='failed' and ' 失败' or ' …')
  or entry.state=='raw' and ' ·裸' or entry.state=='group' and ' ·群' or ''
 local body=short(entry.text..mark,11)
 local chars=#utf8_chars(body)
 local w=math.min(150,math.max(64,36+chars*15))
 -- beta.28 clip: crop partial bubbles at the viewport
 -- edges (104..398) instead of covering header/buttons.
 local h,ty=42,9
 if y<104 then h=42-(104-y);ty=9-(104-y);y=104 end
 if y+h>398 then h=398-y end
 if h<10 then return end
 place(b.bg,mine and width-DS.margin-w or DS.margin,y,w,h)
 b.bg:set{bg_color=mine and DS.accent or DS.card,radius=20}
 if h<26 then b.text:add_flag(lvgl.FLAG.HIDDEN);return end
 b.text:clear_flag(lvgl.FLAG.HIDDEN)
 b.text:set{text=body,w=w-20,h=26,text_font=font(17),text_align=2,text_color=DS.text,align={type=lvgl.ALIGN.TOP_LEFT,x_ofs=10,y_ofs=ty}}
end
-- beta.16 page stack: right-swipe pops ONE level, never
-- exits the whole app from a sub-page. beta.19: on-screen
-- back buttons removed (user: 可以右滑返回了就删返回按钮）;
-- home right-swipe exits via the system gesture.
local page_stack={}
local function go_raw(page) app.page=page end
go=function(page)
 -- beta.5 silent restore stays on the friend list: background
 -- chain pages must not hijack the opening screen.
 if app.restore_silent and page=='problem' then recover_to_conv();return end
 if app.restore_silent and (page=='running' or page=='chat'
   or page=='steps' or page=='client') then page='conv' end
 if page==app.page then return end
 if page=='conv' or page=='home' then
  page_stack={}
 elseif page_stack[#page_stack]==page then
  -- beta.18: navigating back to the page on top of the stack
  -- (ime->chat, confirm->settings) pops it instead of
  -- stacking a duplicate the swipe would land on again.
  table.remove(page_stack)
 elseif app.page and app.page~='running' and app.page~='problem'
   and app.page~='installing' and app.page~='installed' then
  page_stack[#page_stack+1]=app.page
  if #page_stack>8 then table.remove(page_stack,1) end
 end
 go_raw(page)
end
go_back=function()
 local prev=table.remove(page_stack)
 if prev then go_raw(prev);render();return true end
 if app.page~='conv' and BANDCHAT_APP_MODE then go_raw('conv');render();return true end
 if app.page~='home' and not BANDCHAT_APP_MODE then go_raw('home');render();return true end
 -- beta.19: already home. Returning false leaves the swipe
 -- to the system gesture (bubble enabled on home in
 -- render), which exits the app like a stock app.
 return false
end
-- beta.25: hardware photo both bands stuck on 需要重启恢复
-- 阶段 E1 with no code and no button (release problem page
-- hid problem_code and had no exit). A start failure after
-- the bounded rebuild retries is no longer a dead page: it
-- degrades to the friend list with the graded code in the
-- notice, role cleared, so broadcast/connect can be retried
-- by hand; reboot is only the last resort in the wording.
local function degrade_start(code,notice)
 app.error_frozen=nil;app.restore_silent=false
 app.auto=false;app.auto_client=false;app.role=nil
 app.problem_code=code;set_stage('E1')
 app.role_notice=notice
 log('degrade start '..code)
 go(BANDCHAT_APP_MODE and 'conv' or 'home');render()
end
-- beta.18: NO bottom tab bar (user: 不要那三个按钮底栏).
-- Navigation is the home blue + capsule -> menu （添加好友/
-- 群聊/设置）, and right-swipe pops one level; only the
-- home page swipe exits the app.
local function draw_plus()
 if not BANDCHAT_APP_MODE or app.page~='conv' then return end
 -- beta.29: stock alarm-page size (user photo 2026-12-19):
 -- wide blue pill ~60% of screen width, 64 high, centred at
 -- the bottom (y424..488, same bottom edge as before).
 -- Friend cards end at y368 (4 cards max), so no overlap.
 local w=math.floor(width*0.6)
 local x=math.floor((width-w)/2)
 button(6,'',424,64,function()go('menu')end,'primary',true,x,w)
 local cx=width/2
 place(plus_bars[1],cx-18,452,36,8)
 plus_bars[1]:set{bg_color=0xffffff,radius=4}
 place(plus_bars[2],cx-4,438,8,36)
 plus_bars[2]:set{bg_color=0xffffff,radius=4}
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
 if not alive or not active or busy then
  log('tap blocked alive='..tostring(alive)..' active='
   ..tostring(active)..' busy='..tostring(busy));return end
 local page_before=app.page
 busy=true;local ok,err=pcall(fn);busy=false
 if not ok then
  -- beta.20: a page-action error degrades to the friend list
  -- with a stage code instead of freezing on an error page;
  -- only repeated errors freeze for diagnosis.
  -- beta.21: if the action already navigated (friend tap ->
  -- chat) before a background step threw, STAY on that page;
  -- bouncing to conv read on hardware as 'tap does nothing'.
  app.ui_errors=(app.ui_errors or 0)+1
  log('ui error '..app.ui_errors..': '..tostring(err))
  if app.ui_errors>=3 then show_error(err)
  elseif app.page~=page_before then
   set_stage('E1');app.role_notice='后台失败 E1，聊天可看历史'
  else set_stage('E1');app.role_notice='已自动恢复';app.page='conv' end
 end
 local ok_r=pcall(render);if not ok_r then pcall(render) end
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
 -- beta.26 mailbox diag (State+18944: seq,len,resp_count,
 -- resp_rc). An attach-only old resident has no mailbox;
 -- masked values then are heap noise, diag only.
 local mb={0,0,0,0}
 local ok_mb,w_mb=pcall(transport.peek,18944,4)
 if ok_mb and w_mb then mb=w_mb end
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
  read_handle=math.floor((w[62] or 0)/16777216)%256,
  mailbox_seq=mb[1],mailbox_len=mb[2],mailbox_resp=mb[3],
  mailbox_rc=s32(mb[4])}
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
 -- beta.8 role lock, other direction: a live client session must
 -- not stack a broadcast under it. Switching role needs reboot
 -- (registration appends without dedup).
 if app.role=='client' and client_session and not client_session.closed
   and not from_restore then
  app.role_notice='你是连接端，输对方配对码即可；改广播请重启'
  go(client_session.phase=='ready' and 'chat' or 'client');render();return
 end
 if not from_restore then app.restore_silent=false;app.pending_restore=nil end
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
   degrade_start('REG-DUP','旧会话仍在 REG-DUP，稍后重试');return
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
  degrade_start('INIT-START','启动未完成 INIT-START，点广播重试');return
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
-- beta.9 role exit: the beta.8 role lock stopped accidental
-- flips but also trapped the user — both bands broadcasting,
-- reboot restored both into broadcast, no way out (2026-12-17
-- photo). The lock guards accidents, never a deliberate exit:
-- 停止广播 on the add page and 重置连接状态 in settings clear
-- the role and the persisted session role.
local function clear_role(notice)
 app.role=nil;app.phone_mode=false;app.auto=false
 app.auto_client=false;app.link_seen=false;app.pair_sent=false
 app.known_friend=nil;app.role_notice=notice
 app.session.role=nil;app.session.kind='band'
 if save_session then save_session() end
 if chat_ep then chat_ep.plain=false end
 set_stage('S0')
end
local function stop_broadcast()
 local ptr=app.srv and app.srv.adv_ptr or 0
 if app.role=='server' and app.step>=6 and ptr~=0 then
  -- Real advertising: op 27 first; finish_step clears the
  -- role and lands on the friend list when it completes.
  app.exit_role=true
  stop_adv()
  return
 end
 -- Nothing actually on air (restored role, reboot cleared
 -- advertising): clearing the role is the whole exit.
 clear_role('已退出广播')
 app.step=math.min(app.step,2);app.phase='idle';app.work=nil
 go('conv');render()
end
local function reset_connection()
 if client_session and not client_session.closed then
  pcall(client_session.disconnect)
  client_session=nil
  clear_role('已重置连接状态')
  app.step=0;app.phase='idle';app.work=nil
  go('conv');render();return
 end
 if app.role=='server' and app.step>=6 then
  stop_broadcast();return
 end
 clear_role('已重置连接状态')
 app.step=math.min(app.step,2);app.phase='idle';app.work=nil
 go('conv');render()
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
  return '尚无对方地址','先让对方连接并写一次特征，再发通知','NOTIFY-NOPEER'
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
 app.last_rc=rc
 -- beta.8: event counters are owned by the srv poll block in
 -- update(); refreshing app.srv here swallowed a write that
 -- arrived while an op was in flight (pair frame lost, peer
 -- showed no reaction). Preserve previous counters so the
 -- poll block still sees the transition.
 local prev_srv=app.srv;app.srv=read_srv()
 if prev_srv then
  for _,k in ipairs({'rx_count','conn_count','disc_count','read_count','cccd_count'}) do
   app.srv[k]=prev_srv[k]
  end
 end
 log_srv('op'..work.op)
 if work.key=='readv' then
  -- beta.11 re-advertise after peer disconnect: rc 0 = fresh
  -- advertiser on the same registration, -16 = still running.
  -- Either way stay on the current page, never steps/problem.
  log('readv rc='..rc)
  if rc==0 or rc==-16 then
   app.step=6;app.link_seen=false
   if not (chat_ep and chat_ep.paired) then
    app.role_notice='已恢复广播，等待对方输码'
   end
  else
   app.role_notice='恢复广播失败 READV'..rc
   set_stage('PAIR')
  end
  app.phase='idle';app.work=nil;return
 end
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
  app.phase='idle';app.work=nil
  -- beta.30: always re-register the widget after inject.
  -- Registration is RAM-only and vanishes on reboot while
  -- the home layout slot persists, leaving a blank tile
  -- (hardware 2026-12-19); native op39 is idempotent
  -- (state flag + widget_id scan), so repeating it cannot
  -- stack duplicates.
  if rc==0 then
   app.widget_tried=true
   app.work={idx=0,op=39,key='widget',name='注册系统小组件',attaching=false,from_install=true}
   app.phase='working'
   if app.attached then send_op(39) else app.work.attaching=true;send_op(1) end
   return
  end
  go('installed');return
 end
 if work.key=='widget' then
  -- beta.17: probe entry removed (rebooted on tap); this
  -- branch is unreachable from the UI. beta.16 probe
  -- unproven): report the native diag words on the widget
  -- page; reboot undoes the registration.
  local ok_w,wd=pcall(function()
   local w=transport.peek(18928,4)
   return {state=w[1],rc=s32(w[2]),desc=w[3],total=w[4]} end)
  if ok_w then app.widget_diag=wd end
  local codes={[0]='WIDGET-OK',[-45]='WIDGET-NOAPP',
   [-46]='WIDGET-NODESC',[-47]='WIDGET-NOFN',
   [-48]='WIDGET-NOAPPEND',[-49]='WIDGET-SLOT',
   [-12]='WIDGET-NOMEM'}
  app.widget_code=codes[rc] or ('WIDGET-FAIL'..rc)
  app.widget_note=app.widget_code
   ..(ok_w and string.format(' 总数%d',wd.total or 0) or '')
   ..' · 去系统添加小部件列表找环聊'
  log('widget register rc='..rc..' '..app.widget_note)
  app.phase='idle';app.work=nil
  -- beta.33: refreshed only on real success (see
  -- try_widget_reregister); failure stays retryable.
  app.widget_refreshing=false
  if rc==0 then app.widget_refreshed=true end
  -- beta.30: a background re-register (app open / wake) must
  -- never drag the user off the page they are on.
  if work.background then render();return end
  go(work.from_install and 'installed' or 'widget');return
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
 if rc~=0 and not (work.key=='stop' and app.exit_role and rc==-22) then
  -- test11: keep the notify rc visible on the steps page after
  -- returning from the problem page (rc distinguishes no-peer
  -- -31 / bluetoothd refusal / queued-but-undelivered rc=0).
  if work.key=='notify' then app.notify_line='通知失败 rc='..rc end
  local title,msg,code=diagnose(work,rc)
  app.problem_title=title;app.problem_message=msg;app.problem_code=code;go('problem')
  app.phase='idle';app.work=nil
  return
 end
 if work.key=='stop' and (rc==0 or (app.exit_role and rc==-22)) then
  -- Advertising stopped (or was already off): the staged run
  -- can start again from ENABLE (transport still up).
  app.lines={'已停止广播 IPC68 rc='..rc};app.link_seen=nil
  app.auto=false -- manual diagnostic stop ends the auto chain
  app.alive_count=0;app.alive_first_bit=nil;app.adv_ticks=nil
  app.step=2;app.phase='idle';app.work=nil
  if app.exit_role then
   app.exit_role=false
   clear_role('已退出广播')
   go('conv')
  else go('steps') end
  return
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
 -- beta.8: a chat notify (op37) completing must not yank the
 -- UI to the steps page; stay wherever the user is (chat).
 if work.key=='chatnotify' then return end
 if app.auto then auto_advance() else go('steps') end
end

-- test19 connect role. The session owns transport polling while it
-- exists (update() delegates); the server path polls transport
-- itself. Roles are fixed per boot: switching role after a
-- disconnect requires a reboot, so a stale server registration can
-- never stack under a client session or vice versa.
local function boot_client(friend,code,manual,from_restore)
 -- beta.8 role lock: a broadcasting band must not flip to client
 -- when the user also taps 配对连接 (beta.7 photo: both bands
 -- ended up clients, nobody advertising, peer never reacted).
 -- Single-sided pairing: the peer types OUR code, we do nothing.
 if app.role=='server' and app.step>=6 and not from_restore then
  app.role_notice='你是广播端，对方输你的配对码即可'
  set_stage('PAIR');go('chat');render();return
 end
 if not from_restore then app.restore_silent=false end
 set_stage(app.restore_silent and 'R1' or 'C1')
 app.role='client'
 app.known_friend=friend
 app.pair_input=code or ''
 app.pair_sent=false;app.auto_scanned=false;app.scan_tries=0;app.scan_since=0;app.scan_next=0;app.pair_tries=0;app.pair_deadline=0;app.role_notice=nil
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
   degrade_start('REG-DUP','旧会话仍在 REG-DUP，稍后重试');return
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
   degrade_start('INIT-START','启动未完成 INIT-START，点好友重试');return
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
 client_session.on_disconnect=function()
  app.hello_sent=false
  if not (chat_ep and chat_ep.paired) then app.pair_sent=false end
  app.scan_tries=0;app.scan_next=(app.ticks or 0)+8
  if app.auto_client then
   app.role_notice='连接断开，自动重连中 RECON';set_stage('CONN')
  end
  log('client link dropped, auto-reconnect armed')
 end
 go('client');render()
end
local function client_devices()
 local out={}
 if client_session then
  for _,d in ipairs(client_session.devices or {})do
   if d.bandchat or d.name=='BandChat' then out[#out+1]=d end
  end
 end
 return out
end
local function client_scan()
 if client_session and client_session.phase=='idle' and not client_session.op then
  app.client_pending=nil;app.scan_since=app.ticks or 0
  client_session.scan()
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
 app.client_pending=nil;app.auto_client=false
 if client_session then client_session.disconnect() end
end
-- beta.27: client chat writes are paced (>=3 ticks apart).
-- The broadcast band retains only the LAST write (rx_data)
-- and reads it at 1-2 Hz; an ack immediately followed by a
-- message fragment overwrote the ack before it was read,
-- so bubbles stayed … and the peer message never showed.
local client_tx={}
local function pump_client_tx()
 if app.role~='client' or not client_session
   or client_session.phase~='ready' or #client_tx==0 then return end
 if client_session.op or #(client_session.queue or {})>0 then return end
 if (app.ticks or 0)-(app.last_client_tx or -99)<4 then return end
 app.last_client_tx=app.ticks or 0
 client_session.write_frame(table.remove(client_tx,1))
end
-- beta.27: sending (or waking) on a dead/idle client link
-- kicks an automatic reconnect to the known friend instead
-- of queueing into a dead session forever. Bounded by the
-- scan retry cycle in update(); manual disconnect clears
-- auto_client so this never fights the user.
local function kick_reconnect(why)
 if app.role=='server' then
  if app.step>=6 and not app.link_seen then
   app.readv=true
   app.role_notice='已恢复广播，等待对方重连'
   log('server send/wake re-advertise '..tostring(why))
   return true
  end
  return false
 end
 if app.role~='client' then return false end
 if client_session and client_session.phase=='ready' then return false end
 if not (app.known_friend or (chat_ep and chat_ep.paired)
   or Chat.valid_code(app.pair_input)) then return false end
 app.auto_client=true
 app.scan_tries=0;app.scan_next=app.ticks or 0
 app.reconnect_at=app.ticks or 0
 app.hello_sent=false
 if not (chat_ep and chat_ep.paired) then app.pair_sent=false end
 app.role_notice='连接断开，自动重连中 RECON'
 set_stage('CONN')
 log('reconnect kick '..tostring(why))
 if client_session and (client_session.phase=='failed'
   or client_session.phase=='closed') then
  local page=app.page
  client_session=nil;transport=nil;app.attached=false
  boot_client(app.known_friend,
   Chat.valid_code(app.pair_input) and app.pair_input or nil,nil,true)
  if page=='chat' then go('chat') end
 end
 return true
end
-- test20 chat layer wiring. History/nickname live in the user
-- partition so they survive reboot and face removal; the store
-- is plain file io (watchface Lua may write /data). Directory is
-- created on first save (NSH mkdir has no -p; EEXIST is fine).
local chat_store={
 read=function()return adapter.read('/data/bandchat/history.txt')end,
 write=function(data)
  if adapter.write_atomic('/data/bandchat/history.txt',data) then return true end
  adapter.run('mkdir /data/bandchat')
  return adapter.write_atomic('/data/bandchat/history.txt',data)
 end}
-- test24 friends/session stores (same user partition).
local function file_store(name)
 return {read=function()return adapter.read('/data/bandchat/'..name)end,
  write=function(data)
   if adapter.write_atomic('/data/bandchat/'..name,data) then return true end
   adapter.run('mkdir /data/bandchat')
   return adapter.write_atomic('/data/bandchat/'..name,data)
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
-- beta.18: 清空全部数据 must really clear: friends, history
-- and session all go (beta.17 only cleared history, so the
-- friend list still showed 已配对 and the button looked dead).
-- Nickname (identity) survives in the history meta.
local function clear_all_data()
 if chat_ep and chat_ep.clear_history then chat_ep.clear_history()
 else
  local _,meta=Chat.store_load(chat_store)
  Chat.store_save(chat_store,{},meta)
 end
 if chat_ep then chat_ep.paired=false;chat_ep.peer_name=nil end
 app.friends={};save_friends()
 app.session={};app.pair_code=Chat.make_code(os.time()+7)
 save_session()
 app.group_members={};app.group_mode=false
 app.known_friend=nil;app.chat_peer=nil;app.pair_input=''
 app.unread=0;app.seen_hist=0;app.chat_scroll=0
 app.role_notice='已清空全部数据'
 adapter.write('/data/bandchat/widget.txt','')
 app.records_cleared=(app.records_cleared or 0)+1
 log('all data cleared (friends/history/session)')
end
local function delete_records(kind)
 if kind=='all' then clear_all_data();return end
 if chat_ep and chat_ep.clear_history then chat_ep.clear_history()
 else
  local _,meta=Chat.store_load(chat_store)
  Chat.store_save(chat_store,{},meta)
 end
 do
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
 if chat_ep then
  -- beta.8: rebind the send path to the CURRENT role. The
  -- endpoint is a singleton; without this a pair_request queued
  -- after a role switch went out the stale server notify queue
  -- (or vice versa) and the peer never saw it.
  chat_ep.send=send_fn
  chat_ep.plain=app.phone_mode and true or false
  return chat_ep
 end
 chat_ep=Chat.new({send=send_fn,now=function()return app.ticks or 0 end,
  store=chat_store,log=log,on_change=function()app.chat_scroll=0 end,
  on_pair=function(code,name)
   -- Broadcast band auto-accepts: no manual confirmation, the
   -- peer typing our displayed code is the whole handshake.
   -- A mismatch must be visible, not silent (无法接受好友):
   -- show both codes + PAIR-CODE on the chat page.
   if code~=app.pair_code then
    app.role_notice='配对码不符 PAIR-CODE 对方'..tostring(code)
    set_stage('PAIR');log('pair rejected code='..tostring(code))
    if render then render() end
    return false
   end
   app.role='server'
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
   -- beta.8 single-sided pairing: auto-accept and surface it.
   -- Broadcast band needs no code entry and no tap: jump to the
   -- chat, show the peer nickname as connected.
   app.link_seen=true;app.role_notice=nil;set_stage('PAIR')
   log('pair accepted name='..tostring(name))
   go('chat');if render then render() end
   return true
  end,
  on_paired=function(name)
   local addr=(client_session and client_session.target
    and client_session.target.address) or (app.known_friend and app.known_friend.addr) or ''
   remember_friend(addr,name,app.pair_input)
   app.session.paired_name=name
   if addr~='' then app.session.friend_addr=addr end
   save_session();set_stage('OK');app.role_notice=nil
   log('paired with '..tostring(name))
   go('chat');if render then render() end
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
-- beta.9: phone-connection entry removed at user request.
-- Bare plain-text writes still show as peer bubbles (chat
-- layer compat); no UI path enters a phone mode any more,
-- and a legacy 'phone' friend opens history only.
client_chat=function()
 return ensure_chat(function(frame)
  if #client_tx>=64 then table.remove(client_tx,1) end
  client_tx[#client_tx+1]=frame
  pump_client_tx()
 end)
end
chat_hello_once=function()
 -- Phone mode speaks bare text; a BC hello frame would show
 -- as hex in the phone tool, so it is not sent there.
 if app.phone_mode or app.hello_sent or not chat_ep then return end
 app.hello_sent=true;chat_ep.hello()
end
do
 if BANDCHAT_APP_MODE then
 local _,meta=Chat.store_load(chat_store)
 app.nickname=meta.nickname
 -- test24: friends + session + pairing code from /data
 -- (file reads only; restore boot happens at chunk end in
 -- app mode, installer face stays idle).
 app.friends=Chat.friends_load(friends_store)
 -- beta.18: drop nameless residue and dedupe by name (keep
 -- the record with a real address) so stale rows cannot
 -- masquerade as paired friends.
 do
  local seen,clean={},{}
  for _,f in ipairs(app.friends) do
   if f.name and f.name~='' then
    local old=seen[f.name]
    if not old then seen[f.name]=f;clean[#clean+1]=f
    elseif (old.addr=='phone' or old.addr:sub(1,5)=='name:')
      and f.addr~='phone' and f.addr:sub(1,5)~='name:' then
     for i,v in ipairs(clean) do if v==old then clean[i]=f end end
     seen[f.name]=f
    end
   end
  end
  if #clean~=#app.friends then app.friends=clean;save_friends() end
 end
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
 -- beta.9: phone-connection entry removed; a persisted
 -- kind=phone session opens as a plain band session (the
 -- phone friend record itself is kept and harmless).
 if app.session.kind~='band' and app.session.kind~=nil then
  app.session.kind='band';dirty=true end
 app.phone_mode=false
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

-- beta.23 system-widget page script, written to
-- /data/bandchat/widget.lua at install; the native widget
-- create callback runs it inside the home tile. Friend list
-- comes from friends.txt (addr<TAB>name<TAB>code<TAB>last,
-- fields %-escaped like chat.lua); tapping a friend writes
-- the escaped name to widget.txt and the app shell unescapes
-- it and jumps into that chat when opened (beta.24: a name
-- containing % used to display escaped and never match).
local WIDGET_SRC=[=[
-- beta.29: the home-tile environment is the same luavgl
-- binding the app shell uses (Object/Label props, :set{},
-- :onevent, :clear_flag/:add_flag). beta.23-28 used LVGL
-- C-style set_pos/set_style_text_font/add_event_cb/set_text,
-- which do not exist here: hardware showed a traceback
-- (widget.lua:12 set_pos nil) once the tile was added.
-- Everything runs under pcall; on any failure a plain
-- WIDGET-E1 page replaces the traceback.
local function main()
local lvgl=require('lvgl')
local W,H=212,520
pcall(function() W=lvgl.HOR_RES() or W;H=lvgl.VER_RES() or H end)
local opa=255
pcall(function() opa=lvgl.OPA(100) end)
local root=lvgl.Object(nil,{w=W,h=H,bg_color=0x000000,bg_opa=opa,border_width=0,pad_all=0})
local function flag(o,name,add)
 local f=lvgl.FLAG and lvgl.FLAG[name]
 if f and o then
  if add then pcall(function() o:add_flag(f) end)
  else pcall(function() o:clear_flag(f) end) end
 end
end
flag(root,'SCROLLABLE')
local function font(size)
 local ok,f=pcall(lvgl.Font,'MiSans-Demibold',size)
 if ok and f then return f end
 local ok2,f2=pcall(lvgl.Font,'MiSans-Regular',size)
 if ok2 then return f2 end
 return nil
end
local function place(o,x,y)
 local tl=lvgl.ALIGN and lvgl.ALIGN.TOP_LEFT
 if tl then
  local ok=pcall(function()
   o:set{align={type=tl,x_ofs=x,y_ofs=y}} end)
  if ok then return end
 end
 pcall(function() o:set{x=x,y=y} end)
end
local function label(parent,text,x,y,w,size,color)
 local o=lvgl.Label(parent,{text=text,w=w,h=34,
  text_color=color or 0xffffff})
 place(o,x,y)
 local f=font(size or 24)
 if f then pcall(function() o:set{text_font=f} end) end
 flag(o,'CLICKABLE')
 return o
end
-- beta.30: draw the visible degraded page FIRST (title +
-- 打开环聊恢复 hint), then load friends and upgrade it.
-- Hardware beta.29: after a reboot the tile was blank blue
-- (RAM registration gone, layout slot persisted); any create
-- that does run must never leave a blank tile, whatever
-- state friends.txt is in.
label(root,'环聊好友',16,36,W-32,28)
local hint=label(root,'打开环聊恢复小组件',16,76,W-32,20,0x9aa0b5)
local function unescape(s)
 return (s:gsub('%%(%x%x)',function(h)
  return string.char(tonumber(h,16)) end))
end
local names={}
pcall(function()
 local f=io.open('/data/bandchat/friends.txt','rb')
 if f then
  local raw=f:read(32768) or '';f:close()
  for line in (raw..'\n'):gmatch('([^\n]*)\n') do
   local name=line:match('^[^\t]*\t([^\t]*)')
   if name and name~='' and #names<5 then
    names[#names+1]={esc=name,show=unescape(name)} end
  end
 end
end)
pcall(function() hint:set{text=#names>0 and '点好友进聊天'
 or '暂无好友，先在环聊添加'} end)
-- beta.31/32/33: tap a friend -> write widget.txt, then post
-- native op40 (navigate_app) through the mw shared-memory
-- channel. beta.31 used io.run, which only exists inside the
-- app shell (adapter.run injected as transport io); the home
-- tile has plain Lua io, so launch died at io.run nil and
-- hardware showed WIDGET-LAUNCH. The host test stubbed
-- io.run, false-passing. Use os.execute exactly like
-- adapter.run. beta.32 then rebooted on tap: this handler
-- blocked the UI thread polling the ack (up to 40 mw
-- spawns) while the worker synchronously ran navigate_app
-- into a page transition racing the live click handler.
-- beta.33: the tap handler only writes widget.txt and
-- returns; a 250 ms one-shot luavgl Timer posts op40
-- fire-and-forget (no ack poll), and native op40 itself
-- only queues -- the worker navigates ~700 ms later with
-- the UI idle. Failure codes: L1 owner record, L2 mw read,
-- L3 channel busy, L4 mw write. Navigate rc lands in
-- boot.log W6/W7/W8 + app.desc34, not on this tile.
local function launch_app()
 local code='L1'
 pcall(function()
  local function run(cmd)
   local r=os.execute(cmd);return r==true or r==0 end
  local f=io.open('/tmp/o66-native-ble-lock/owner','rb')
  if not f then return end
  local saved=f:read(256) or '';f:close()
  local base=tonumber(saved:match('^(%x+) ') or '',16)
  if not base or base%4~=0 then return end
  local function mw_read(addr)
   os.remove('/tmp/bandchat-widget-read.txt')
   if not run(string.format(
     'mw %08x 4 > /tmp/bandchat-widget-read.txt',addr)) then
    return nil end
   local g=io.open('/tmp/bandchat-widget-read.txt','rb')
   if not g then return nil end
   local text=g:read(256) or '';g:close()
   local v=text:match('=%s*0[xX](%x+)')
   return v and tonumber(v,16) or nil
  end
  local function mw_write(addr,val)
   return run(string.format('mw %08x=%08x',addr,val))
  end
  local req,ack
  for _=1,3 do
   req=mw_read(base+56);ack=mw_read(base+60)
   if not req or not ack then code='L2';return end
   if req==ack then break end
  end
  if req~=ack then code='L3';return end
  if not mw_write(base+64,40) then code='L4';return end
  local beat=mw_read(base+596)
  if beat then mw_write(base+596,(beat+1)%4294967296) end
  if not mw_write(base+56,(req+1)%4294967296) then
   code='L4';return end
  code=true
 end)
 return code
end
local launching=false
local launch_timers={}
for i,entry in ipairs(names) do
 local card=lvgl.Object(root,{w=W-32,h=60,bg_color=0x2b2f4a,
  bg_opa=opa,border_width=0,pad_all=0,radius=24})
 place(card,16,124+(i-1)*70)
 flag(card,'SCROLLABLE');flag(card,'CLICKABLE',true)
 label(card,entry.show,16,13,W-64,26)
 local picked=entry
 local clicked=lvgl.EVENT and lvgl.EVENT.CLICKED
 if clicked then
  pcall(function() card:onevent(clicked,function()
   if launching then return end
   launching=true
   local w=io.open('/data/bandchat/widget.txt','wb')
   if w then w:write(picked.esc..'\n');w:close() end
   pcall(function() hint:set{text='正在打开聊天'} end)
   local function post()
    local launched=launch_app()
    if launched~=true then
     launching=false
     pcall(function()
      hint:set{text='打开失败 WIDGET-'..tostring(launched)}
     end)
    end
   end
   -- Defer the post past this click handler: the handler
   -- must return and the tile go idle before any mw spawn
   -- or page transition (beta.32 reboot). Timer is the
   -- same luavgl binding the app shell uses; if it is
   -- missing here, post directly rather than never.
   local deferred=false
   pcall(function()
    local t=lvgl.Timer{period=250,repeat_count=1,cb=function()
     pcall(function() launch_timers[1]:delete() end)
     post()
    end}
    if t then launch_timers[1]=t;deferred=true end
   end)
   if not deferred then post() end
  end) end)
 end
end
end
local ok=pcall(main)
if not ok then
 pcall(function()
  local lvgl=require('lvgl')
  local r=lvgl.Object(nil,{w=212,h=520,bg_color=0x000000,
   border_width=0,pad_all=0})
  local t=lvgl.Label(r,{text='环聊小组件\n打开环聊恢复\nWIDGET-E1',w=180,h=102,
   text_color=0xffffff})
  local tl=lvgl.ALIGN and lvgl.ALIGN.TOP_LEFT
  if tl then t:set{align={type=tl,x_ofs=16,y_ofs=200}} end
 end)
end
]=]

-- beta.30: widget recovery. Registration is RAM-only; a
-- reboot leaves the home layout slot pointing at a dead
-- descriptor and the tile renders blank blue (hardware
-- 2026-12-19). Opening the app rewrites widget.lua fresh
-- (a reboot mid-write can corrupt it) and, when the
-- transport is already alive, re-registers in the
-- background. Native op39 is idempotent, so this cannot
-- stack duplicates; failures only update the widget note.
local function refresh_widget_script()
 pcall(adapter.write,'/data/bandchat/widget.lua',WIDGET_SRC)
end
local function try_widget_reregister()
 -- beta.33: do not latch widget_refreshed before success.
 -- beta.30 set it when the background work was merely
 -- queued, so one attach failure / timeout / busy phase at
 -- app open disabled recovery for the whole session and
 -- the tile stayed blank after reboot. widget_refreshing
 -- only guards overlap; refreshed is set in finish_step
 -- when op39 actually returns 0, and update() retries
 -- every ~5 s until then.
 if app.widget_refreshed or app.widget_refreshing
   or app.work or app.phase~='idle' then
  return end
 if not transport or transport.closed then return end
 app.widget_refreshing=true
 app.work={idx=0,op=39,key='widget',name='注册系统小组件',
  attaching=false,background=true}
 app.phase='working'
 if app.attached then send_op(39)
 else app.work.attaching=true;send_op(1) end
end

local function install_stage_shell()
 local ok=adapter.write('/data/bandchat/app.lua',APP_SHELL_SRC)
 if not ok then return false,'SHELL-NODATA' end
 adapter.write('/data/bandchat/widget.lua',WIDGET_SRC)
 -- beta.24: a widget.txt left over from an older build must
 -- not make the first app open jump into a chat unasked.
 adapter.write('/data/bandchat/widget.txt','')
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
-- beta.17: tapping a friend ALWAYS opens that friend's chat
-- page first (history visible, status line shows link
-- state); connection work continues behind it. beta.16
-- routed the tap to client/role/add pages by role, so on
-- hardware tapping a friend name never entered chat.
local function open_friend(f)
 app.group_mode=false
 -- beta.21: a user tap is explicit navigation. A stuck
 -- silent-restore flag must not redirect chat->conv in go()
 -- (client restore that never completes left restore_silent
 -- set, so every friend tap bounced home: beta.16/17/19).
 app.restore_silent=false;app.pending_restore=nil
 if not f then
  if not app.role then go('add');return end
  go('chat');render()
  local ok,err=pcall(function()
   if not chat_ep then
    if app.role=='client' then client_chat() else server_chat() end
   end
   if app.role=='server' and (app.step or 0)<6 then boot_step(true) end
  end)
  if not ok then log('open_friend nil: '..tostring(err))
   app.role_notice='后台连接失败 CHAT-E1' end
  if app.page~='chat' then go_raw('chat') end
  render();return
 end
 app.chat_peer=(type(f.name)=='string' and f.name~='' and f.name) or '好友'
 app.known_friend=f
 app.role_notice=nil
 -- Chat page FIRST, unconditionally, before any endpoint or
 -- connection work; background failures only set the status
 -- line (CHAT-E1), they never close the chat.
 go('chat');render()
 local ok,err=pcall(function()
  if not chat_ep then
   if app.role=='client' then client_chat() else server_chat() end
  end
  local linked=(app.role=='server' and (app.step or 0)>=6)
   or (app.role=='client' and client_session
       and client_session.phase=='ready')
  if linked or f.addr=='phone' then return end
  if app.role=='server' then boot_step(true)
  elseif app.role=='client' and client_session
    and not client_session.closed then return
  elseif type(f.addr)=='string' and f.addr:sub(1,5)~='name:' then
   boot_client(f)
  end
 end)
 if not ok then
  log('open_friend background: '..tostring(err))
  set_stage('E1');app.role_notice='后台连接失败 CHAT-E1'
 end
 -- Background chain pages (running/client/problem) must not
 -- hijack the chat the user just opened.
 if app.page~='chat' then
  go_raw('chat')
  while page_stack[#page_stack]=='chat' do table.remove(page_stack) end
 end
 render()
end
-- beta.17 render: every page laid out on the DS grid
-- (time/title/subtitle/content/bottom-bar bands), stock
-- sleep/timer/search pages as reference. Page logic calls
-- and visible texts are unchanged from beta.16 except the
-- widget probe (removed: it rebooted the band) and friend
-- taps (always enter chat).
render=function()
 if not alive then return end
 for _,l in ipairs(labels)do l:add_flag(lvgl.FLAG.HIDDEN)end
 for _,b in ipairs(buttons)do b.enabled=false;b.object:add_flag(lvgl.FLAG.HIDDEN)end
 for _,b in ipairs(keys)do b.enabled=false;b.object:add_flag(lvgl.FLAG.HIDDEN)end
 for _,b in ipairs(bubbles)do b.bg:add_flag(lvgl.FLAG.HIDDEN);b.text:add_flag(lvgl.FLAG.HIDDEN)end
 for _,p in ipairs(panels)do p:add_flag(lvgl.FLAG.HIDDEN)end
 prog_track:add_flag(lvgl.FLAG.HIDDEN);prog_fill:add_flag(lvgl.FLAG.HIDDEN)
 for _,b in ipairs(plus_bars)do b:add_flag(lvgl.FLAG.HIDDEN)end
 root:set{bg_color=DS.bg}
 set_gesture_bubble()
 draw_time()
 if app.page=='home' then
  -- Installer face: install only, stock title stack.
  text(1,RELEASE and '环聊' or 'BandChat test25',62,28,38,DS.text,nil,nil,'Demibold')
  text(2,RELEASE and ('版本 '..VERSION) or '安装器表盘 · 不自动运行',106,16,26,DS.muted)
  text(3,RELEASE and '点安装后，去应用列表打开环聊'
   or (app.inject_code and ('注入：'..app.inject_code) or '表盘只负责安装，聊天在 app 内'),136,15,26,DS.accent)
  button(6,'安装到应用列表',182,56,start_install,'primary')
  if RELEASE then
   button(4,'使用说明',254,48,function()go('help')end)
  else
   button(3,'查看上次日志',254,48,open_log_page)
   button(4,'说明',312,48,function()go('help')end)
  end
  text(5,'重启后 app 入口消失，回表盘重装',384,14,24,DS.muted)
  if app.prev_boot and not RELEASE then
   text(7,'上次启动：'..app.prev_boot,416,14,24,DS.muted)
  end
  if RELEASE then text(8,'作者 酷安：Chengp',448,13,22,DS.muted) end
  if app.bttool_log_first~=nil and not RELEASE then
   text(6,'上次：'..bttool_first_display(app.bttool_log_first),416,14,24,DS.muted)
  end
 elseif app.page=='conv' then
  local ep=chat_ep
  local peer=(ep and ep.peer_name) or '对方'
  local hist=(ep and ep.history) or {}
  local last=hist[#hist]
  header(RELEASE and '环聊' or 'BandChat',
   '我是'..(app.nickname or '小环')..(app.role_notice and (' · '..app.role_notice) or (app.restore_notice and (' · '..app.restore_notice) or (app.role and (app.role=='server' and ' · 广播端' or ' · 连接端') or '')))
   ..(app.role=='server' and (' · 配对码'..(app.pair_code or '')) or ''))
  local linked=(app.role=='server' and app.step>=6)
   or (app.role=='client' and client_session and client_session.phase=='ready')
  if #app.friends==0 then
   local row=peer..'  '..Chat.preview(last,peer)
   if (app.unread or 0)>0 then row=row..'  ['..app.unread..'未读]' end
   button(1,row,112,60,function()open_friend(nil)end,'card')
   text(3,'暂无好友，点 + 添加配对',186,14,24,DS.muted)
  else
   for i=1,math.min(4,#app.friends) do
    local f=app.friends[i]
    -- beta.18: truthful state. 已连接 only for the live peer;
    -- everyone else is 未连接 (never a blanket 已配对 for
    -- records that may just be legacy residue).
    local is_peer=linked and ((ep and ep.peer_name and ep.peer_name==f.name)
     or app.known_friend==f)
    local state=is_peer and '已连接' or '未连接'
    local row=(f.name~='' and f.name or '好友')..'  '..state
     ..(f.last~='' and (' · '..short(f.last,4)) or '')
    local friend=f
    button(i,row,112+(i-1)*66,58,function()open_friend(friend)end,'card')
   end
  end
  if not RELEASE and #app.friends<2 then
   key(1,'诊断',29,338,72,36,function()
    if not app.role then go('role')
    elseif app.role=='client' then go('client')
    else go('steps') end
   end,nil,true,15)
   key(2,'日志',111,338,72,36,open_log_page,nil,true,15)
  end
  draw_plus()
 elseif app.page=='menu' then
  -- beta.28 menu order: 添加好友 / 群聊 / 设置. 小组件
  -- lives inside settings now, not as a menu row.
  header(RELEASE and '环聊' or 'BandChat')
  button(1,'添加好友',116,64,function()go('add')end,'card')
  button(2,'群聊',192,64,function()go('group')end,'card')
  button(3,'设置',268,64,function()go('settings')end,'card')
  draw_plus()
 elseif app.page=='widget' then
  -- beta.17: the beta.16 native probe rebooted the band on
  -- tap, so the probe entry is REMOVED. beta.24: the legacy
  -- snapshot button is removed too -- it wrote every friend
  -- name into widget.txt, so the next app open mis-jumped
  -- into the first friend's chat. Friend cards here enter
  -- chat directly and write nothing; only a tap on the real
  -- system widget writes widget.txt.
  header('好友小组件','系统小部件 · 实验性功能')
  if #app.friends==0 then
   button(1,'暂无好友',112,58,function()go('add')end,'card')
  else
   for i=1,math.min(3,#app.friends) do
    local f=app.friends[i];local friend=f
    button(i,(f.name~='' and f.name or '好友')..'  点开聊天',112+(i-1)*66,58,function()
     app.widget_friend=friend.name
     open_friend(friend)
    end,'card')
   end
  end
  text(3,app.widget_note or '重启后先打开环聊恢复小组件',322,14,24,DS.muted)
  button(4,'注册系统小组件',356,46,function()
   app.widget_tried=true
   app.work={idx=0,op=39,key='widget',name='注册系统小组件',attaching=false}
   app.phase='working'
   if transport and not transport.closed and app.attached then send_op(39)
   elseif transport and not transport.closed then
    app.work.attaching=true;send_op(1)
   else app.widget_note='请先回表盘重新安装环聊' end
  end,'primary')
  text(5,'实验性：添加后在系统小部件页点好友',418,14,24,DS.muted)
  draw_plus()
 elseif app.page=='add' then
  header('添加好友')
  panel(1,104,56)
  text(2,'我的配对码',110,14,22,DS.muted)
  text(3,app.pair_code or '----',130,26,32,DS.text,nil,nil,'Demibold')
  local half_a=math.floor((width-44)/2)
  if app.role=='server' and app.step>=6 then
   button(1,'广播中',168,44,function()go('chat')end,'primary',true,16,half_a)
   button(6,'停止广播',168,44,stop_broadcast,'stop',true,28+half_a,half_a)
  else
   button(1,'我是广播端',168,44,function()boot_step(true)end,'primary')
  end
  text(4,app.role_notice or (app.role=='server' and app.step>=6
   and '对方输你的码即可，你不用输'
   or ('输入对方配对码 '..(app.pair_input=='' and '____' or app.pair_input))),218,14,22,DS.muted)
  local digits={'1','2','3','4','5','6','7','8','9','','0','删除'}
  for i,d in ipairs(digits) do
   if d~='' then
    local digit=d
    local col=(i-1)%3;local row=math.floor((i-1)/3)
    key(i,d,28+col*56,240+row*40,50,36,function()
     if digit=='删除' then app.pair_input=app.pair_input:sub(1,-2)
     elseif #app.pair_input<4 then app.pair_input=app.pair_input..digit end
    end,nil,true,18)
   end
  end
  if RELEASE then
   button(2,'配对连接',404,32,function()
    if Chat.valid_code(app.pair_input) then boot_client(nil,app.pair_input) end
   end,'primary',Chat.valid_code(app.pair_input))
  else
   button(2,'配对连接',404,32,function()
    if Chat.valid_code(app.pair_input) then boot_client(nil,app.pair_input) end
   end,'primary',Chat.valid_code(app.pair_input),16,84)
   key(13,'手动分步',108,404,84,32,function()boot_step(false)end,nil,true,15)
  end
  draw_plus()
 elseif app.page=='settings' then
  header('设置','我是'..(app.nickname or '小环'))
  button(1,'昵称：'..(app.nickname or '小环'),108,42,function()
   app.edit_target='nickname';app.edit_return='settings'
   app.ime=Ime.new();app.ime.text=app.nickname or ''
   go('ime')
  end,'row')
  button(2,'删除当前会话记录',156,42,function()
   app.confirm_kind='one';go('confirm')
  end,'row')
  button(3,'清空全部数据',204,42,function()
   app.confirm_kind='all';go('confirm')
  end,'row')
  button(6,'重置连接状态',252,42,reset_connection,'stop')
  local half_s=math.floor((width-44)/2)
  button(5,'小组件·实验性',300,40,function()go('widget')end,nil,true,16,half_s)
  key(20,'使用说明',28+half_s,300,half_s,40,function()app.help_return='settings';go('help')end,nil,true,15)
  -- beta.28: bottom is version + author; stage code kept
  -- small underneath for photo diagnosis.
  text(3,'环聊 '..VERSION,352,13,20,DS.muted)
  text(4,'作者 酷安：Chengp',374,13,20,DS.muted)
  text(5,'阶段 '..(app.stage_code or 'S0')..(app.prev_stage and (' · 上次 '..app.prev_stage) or '')..' · 点'..(app.tap_count or 0),396,11,16,DS.muted)
  draw_plus()
 elseif app.page=='confirm' then
  header('确认删除')
  text(2,app.confirm_kind=='all' and '清空全部数据？' or '删除当前会话记录？',
   150,17,28,DS.text)
  text(3,app.confirm_kind=='all'
   and '好友、聊天记录和会话都会删除'
   or '删除后无法恢复，好友保留',190,15,26,DS.muted)
  button(1,app.confirm_kind=='all' and '确认清空' or '确认删除',252,50,function()
   local kind=app.confirm_kind or 'one'
   delete_records(kind)
   if kind=='all' then go('conv') else go('settings') end
  end,'primary')
  button(2,'取消',314,50,function()go('settings')end)
  draw_plus()
 elseif app.page=='group' then
  header(app.group_name or '群聊')
  local n=0
  for _ in pairs(app.group_members) do n=n+1 end
  text(2,'成员'..n..'人 · 点好友加入/移出',80,14,22,DS.muted)
  if #app.friends==0 then
   text(3,'先添加好友，再建群',150,16,28,DS.muted)
  else
   for i=1,math.min(3,#app.friends) do
    local f=app.friends[i]
    local mark=app.group_members[f.name] and '✓ ' or ''
    local friend=f
    button(i,mark..(f.name~='' and f.name or '好友'),112+(i-1)*62,54,function()
     if app.group_members[friend.name] then app.group_members[friend.name]=nil
     else app.group_members[friend.name]=true end
     local names={}
     for name in pairs(app.group_members) do names[#names+1]=name end
     app.session.group=app.group_name or '群聊'
     app.session.members=table.concat(names,',')
     save_session()
    end,'card')
   end
  end
  text(4,'多台同时连接真机未证',304,14,22,DS.muted)
  text(5,'当前单连接群发，协议已就绪',328,14,22,DS.muted)
  local half_g=math.floor((width-44)/2)
  button(4,'进群聊天',368,46,function()
   app.group_mode=true
   if not app.role then go('role')
   elseif app.role=='server' and app.step<6 then boot_step(true)
   else go('chat') end
  end,'primary')
  draw_plus()
 elseif app.page=='paircode' then
  header('输入配对码','对方广播端屏幕上的4位数字')
  text(3,app.pair_input=='' and '____' or app.pair_input,110,32,42,DS.text,nil,nil,'Demibold')
  local digits={'1','2','3','4','5','6','7','8','9','','0','删除'}
  for i,d in ipairs(digits) do
   if d~='' then
    local digit=d
    local col=(i-1)%3;local row=math.floor((i-1)/3)
    key(i,d,28+col*56,160+row*52,50,46,function()
     if digit=='删除' then app.pair_input=app.pair_input:sub(1,-2)
     elseif #app.pair_input<4 then app.pair_input=app.pair_input..digit end
    end,nil,true,20)
   end
  end
  local half_p=math.floor((width-44)/2)
  button(1,'配对连接',380,46,function()
   if Chat.valid_code(app.pair_input) then boot_client(nil,app.pair_input) end
  end,'primary',Chat.valid_code(app.pair_input))
  draw_plus()
 elseif app.page=='ime' then
  -- beta.18 nine-grid T9: recessed input card, candidate
  -- bar, round nine keys, 中/英·123·空格·删除 row, blue send.
  -- Dictionary parses lazily on first candidate lookup, so
  -- opening chat/IME never waits on it.
  local st=app.ime or Ime.new();app.ime=st
  text(1,app.edit_target=='nickname' and '改昵称' or '输入消息',42,20,30,DS.text,nil,nil,'Demibold')
  panel(1,78,42)
  text(2,short(st:display(),16),87,17,26,DS.text,28,156)
  -- beta.28: quick phrases fused into the input page as a
  -- chip row (tap = send, › rotates). Hidden while composing
  -- so candidates never compete with same-text phrases.
  if app.edit_target~='nickname' and st.composing=='' then
   local pp=app.phrase_page or 0
   local ppages=math.ceil(#Chat.PHRASES/3)
   for i=1,3 do
    local phrase=Chat.PHRASES[pp*3+i]
    if phrase then
     local ph=phrase
     key(20+i,short(ph,3),16+(i-1)*50,126,46,34,function()
      if chat_ep then
       if app.group_mode then chat_ep.send_group(ph)
       else chat_ep.send_text(ph) end
      end
      kick_reconnect('phrase')
      app.ime=Ime.new();go('chat')
     end,nil,true,13)
    end
   end
   key(24,'›',166,126,30,34,function()
    app.phrase_page=(pp+1)%ppages end,nil,ppages>1,16)
  end
  local page_cands,page,pages=st:page_cands(4)
  for i=1,4 do
   local cand=page_cands[i]
   if cand then
    local idx=page*4+i
    key(i,cand,16+(i-1)*40,166,36,36,function()st:pick(idx)end,nil,true,18)
   end
  end
  key(5,'›',176,166,24,36,function()st:next_page(4)end,nil,pages>1,18)
  -- beta.18: nine-grid T9 in BOTH modes (user: 改为九键）.
  -- py: digits compose pinyin candidates; en: same keys
  -- multi-tap letters. No QWERTY rows at 212 wide.
  local grid={{'1，。？','1'},{'2 abc','2'},{'3 def','3'},
   {'4 ghi','4'},{'5 jkl','5'},{'6 mno','6'},
   {'7 pqrs','7'},{'8 tuv','8'},{'9 wxyz','9'}}
  for i,g in ipairs(grid) do
   -- beta.19: 123 mode shows plain digits, taps commit them.
   local label,digit=st.mode=='num' and g[2] or g[1],g[2]
   local col=(i-1)%3;local row=math.floor((i-1)/3)
   key(5+i,label,16+col*62,208+row*48,56,42,function()
    if digit=='1' and st.mode=='py' then
     local punct={'。','，','？','！'}
     st:commit(punct[(#st.text%4)+1])
    else st:key(digit) end
   end,nil,true,16)
  end
  -- beta.19 bottom row: 中/英 | 123 | 空格（0 in num) | 删除.
  -- Four 42-wide keys inside the 16..196 content band, so
  -- 删除 is fully on screen (the old ⌫ glyph rendered blank
  -- and the key sat at the right edge).
  key(15,st.mode=='en' and '英' or '中',16,356,42,42,function()st:toggle()end,nil,true,16)
  key(18,st.mode=='num' and '拼音' or '123',62,356,42,42,function()st:toggle_num()end,nil,true,15)
  if st.mode=='num' then
   key(16,'0',108,356,42,42,function()st:key('0')end,nil,true,18)
  else
   key(16,'空格',108,356,42,42,function()st:space()end,nil,true,15)
  end
  key(17,'删除',154,356,42,42,function()st:backspace()end,nil,true,15)
  button(1,app.edit_target=='nickname' and '保存昵称' or '发送',406,46,function()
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
  end,'primary',true,16,180)
  draw_plus()
 elseif app.page=='role' then
  header('添加好友','广播端显示配对码')
  panel(1,108,56)
  text(3,'配对码 '..(app.pair_code or ''),120,24,32,DS.text,nil,nil,'Demibold')
  button(1,'我是广播端',176,50,function()boot_step(true)end,'primary')
  text(4,'连接端输入对方配对码',238,14,22,DS.muted)
  button(2,'我是连接端',268,50,function()app.pair_input='';go('paircode')end,'primary')
  text(5,'已配对好友在列表点开直连',330,14,22,DS.muted)
  if not RELEASE then
   key(1,'手动分步',16,440,84,40,function()boot_step(false)end,nil,true,15)
   key(2,'手动连接',112,440,84,40,function()boot_client(nil,nil,true)end,nil,true,15)
  end
 elseif app.page=='installing' then
  text(1,RELEASE and '环聊' or 'BandChat',62,28,38,DS.text,nil,nil,'Demibold')
  text(2,'正在安装…',124,18,30,DS.accent)
  text(3,(app.install_label or '')..' '..(app.install_pct or 0)..'%',172,16,28,DS.muted)
  place(prog_track,24,232,width-48,12)
  prog_track:clear_flag(lvgl.FLAG.HIDDEN)
  local fw=math.max(8,math.floor((width-48)*(app.install_pct or 0)/100))
  place(prog_fill,24,232,fw,12)
  prog_fill:clear_flag(lvgl.FLAG.HIDDEN)
  text(4,'请勿息屏，稍候即可',282,14,24,DS.muted)
 elseif app.page=='installed' then
  local ad=app.app_diag or {}
  if RELEASE then
   local ok=app.inject_code=='APP-OK'
   text(1,ok and '安装成功' or '安装未完成',62,28,38,DS.text,nil,nil,'Demibold')
   text(2,ok and '去应用列表打开环聊' or '请重启手环后重新安装',132,17,30,DS.accent)
   text(3,'版本 '..VERSION,192,15,26,DS.muted)
   text(4,'重启后入口消失，回表盘重装',242,15,26,DS.muted)
   -- beta.24: auto widget registration result must be
   -- readable here, not only inside the app (morning audit:
   -- list missing + no code = a wasted hardware round).
   text(5,'小组件 '..(app.widget_code or 'WIDGET-未试')
    ..(app.widget_diag and (' 总数'..(app.widget_diag.total or 0)) or ''),
    292,14,26,DS.muted)
  else
   text(1,'安装结果',60,26,36,DS.text,nil,nil,'Demibold')
   text(2,app.inject_code or 'APP-?',110,22,32,DS.accent)
   text(3,string.format('id%d 状态%d patch%d',ad.id or 0,ad.state or 0,ad.patch or 0),152,16,28)
   text(4,string.format('desc %04x page %04x',(ad.desc or 0)%65536,(ad.page or 0)%65536),184,16,28,DS.muted)
   text(5,string.format('计数器 %d->%d 名表%d rc%d',ad.counter_before or 0,ad.counter_after or 0,ad.names or 0,ad.rc or 0),216,16,28,DS.muted)
   if app.inject_code=='APP-OK' then
    text(6,'去应用列表打开 BandChat（名字应为 BandChat）',252,15,30,DS.accent)
   elseif app.inject_code=='APP-NOPATCH' then
    text(6,'入口已注册但未换 Lua 页',252,16,30,DS.accent)
    text(7,'点开可能是 JS 错误页，拍屏',284,15,28,DS.muted)
   else
    text(6,'注入未完成，拍屏发回',252,16,30,DS.accent)
   end
   button(1,'查看上次日志',332,48,open_log_page)
   text(8,string.format('阶段%d 打开%d 上次:%s',ad.stage or 0,ad.open_count or 0,app.prev_boot or '无'),456,14,24,DS.muted)
  end
 elseif app.page=='help' then
  text(1,'说明',42,24,34,DS.text,nil,nil,'Demibold')
  text(2,'先点安装到应用列表',152,17,36,DS.muted)
  text(3,RELEASE and '再去应用列表打开环聊' or '再去应用列表打开 BandChat',204,17,36,DS.muted)
  text(4,'添加好友：广播端显示配对码',256,17,36,DS.muted)
  text(5,'连接端输对方配对码即可',308,16,36,DS.muted)
  if RELEASE then
   text(6,'环聊 '..VERSION..' · 作者 酷安：Chengp',364,13,28,DS.muted)
   text(7,'重启后回表盘重新安装',398,14,28,DS.muted)
  else
   text(6,'a1b2c3d4-e5f6-47ab',364,14,28,DS.muted)
   text(7,'-8c9d-e0f1a2b3c4d5',398,14,28,DS.muted)
  end
  text(8,'好友点开直连，免二次配对',464,16,32,C.muted)
 elseif app.page=='log' then
  local v=app.log_view or {bttool='<无文件>',p2b={},sram=nil}
  text(1,'上次日志',42,22,32,DS.text,nil,nil,'Demibold')
  text(2,'bttool 日志首行：',134,15,26,DS.muted)
  text(3,v.bttool,162,17,28)
  local tail=v.p2b or {}
  for i=1,3 do
   text(3+i,tail[i] or '',194+(i-1)*30,15,26,DS.muted)
  end
  if app.diag_lines then
   text(7,app.diag_lines[1],290,15,26,DS.accent)
   text(8,app.diag_lines[2],320,15,26,DS.accent)
  else
   local gs=app.srv
   if gs and ((gs.rx_count or 0)>0 or (gs.conn_count or 0)>0) then
    text(7,'连接'..(gs.conn_count or 0)..' 断'..(gs.disc_count or 0)..' 写'..(gs.rx_count or 0)..' len'..(gs.rx_len or 0),290,15,26,DS.accent)
    text(8,short(rx_text(gs),20),320,15,26,DS.accent)
   else
    text(7,string.format('SRAM opaque 0x%08x',v.sram or 0),290,15,26)
    text(8,'广播 type5 opaque 0x200900d4',320,15,26)
   end
  end
  button(2,'刷新',380,52,open_log_page,'primary')
 elseif app.page=='client' then
  -- Connection page: status card + stage diagnostics, one
  -- photo localizes the break (beta.11 trace kept).
  local cs=client_session
  text(1,RELEASE and '连接' or '连接端 test25',42,20,30,DS.text,nil,nil,'Demibold')
  if not cs then
   text(2,'未启动',160,16,28,DS.muted)
   button(1,'启动连接端',320,50,boot_client,'primary')
  else
   local devs=client_devices()
   panel(1,108,188)
   text(2,'状态：'..(CLIENT_PHASE[cs.phase] or cs.phase),116,16,26,DS.accent)
   text(3,short(cs.message or '',20),144,14,24,DS.muted)
   text(4,string.format('扫描%d BandChat%d 第%d次 重试%d %s',#(cs.devices or {}),#devs,app.scan_tries or 0,cs.retry_count or 0,cs.stage_code or ''),170,13,22)
   if cs.bandchat_service then
    text(5,string.format('C4D5x%d TXh%s CCCDh%s 订%d %s',cs.bandchat_services or 0,cs.bandchat_handle or '-',cs.cccd_handle or '-',cs.subscribed and 1 or 0,cs.stage_code or ''),196,13,22,DS.accent)
   else
    text(5,'服务 未发现C4D5',196,14,24,DS.muted)
   end
   text(6,string.format('通知#%d %s',cs.notifications or 0,short(cs.last_notify_text or '',12)),222,14,22)
   text(7,string.format('%s 连接%d 发现%d 属性%d',cs.strategy_name~='' and cs.strategy_name or '待连接',cs.conn_attempt or 0,cs.disc_attempt or 0,cs.attributes or 0),248,13,22,DS.muted)
   text(8,short(cs.trace_str or '',22),272,12,20,DS.accent)
   if cs.phase=='ready' then
    button(1,'写 hello',308,42,client_write,'primary',cs.write_handle~=nil)
    local half=math.floor((width-44)/2)
    button(4,'进入聊天',358,42,function()go('chat')end,'primary',true,16,half)
    button(5,'断开连接',358,42,client_disconnect,'stop',true,28+half,half)
   elseif cs.phase=='scanning' or cs.phase=='scan_stopping' then
    button(1,'停止扫描',308,42,function()cs.stop_scan()end,'primary',cs.phase=='scanning')
    for i=1,2 do
     local d=devs[i]
     if d then
      local dev=d
      button(i+1,'BandChat '..(dev.address or ''):sub(-5)..' '..(dev.rssi or 0),358+(i-1)*40,36,function()client_select(dev)end,'row')
     end
    end
   elseif cs.phase=='idle' then
    button(1,'扫描 BandChat',308,42,client_scan,'primary')
    for i=1,2 do
     local d=devs[i]
     if d then
      local dev=d
      button(i+1,'BandChat '..(dev.address or ''):sub(-5)..' '..(dev.rssi or 0),358+(i-1)*40,36,function()client_select(dev)end,'row')
     end
    end
   elseif cs.phase=='failed' or cs.phase=='closed' or cs.phase=='disconnecting' then
    text(8,short((cs.trace_str or '')..' 拍此页',22),272,12,20,DS.accent)
    text(9,'靠近对方重试，仍失败拍此页',320,14,24,DS.muted)
   end
  end
  draw_plus()
 elseif app.page=='chat' then
  app.unread=0
  local ep=chat_ep
  local peer=app.group_mode and (app.group_name or '群聊')
   or ((ep and ep.peer_name) or app.chat_peer or '对方')
  text(1,peer,42,20,30,DS.text,nil,nil,'Demibold')
  local status
  if app.role=='server' then
   local gs=app.srv or {}
   local linked=(gs.conn_state or 0)==1 or app.link_seen or (gs.conn_count or 0)>(gs.disc_count or 0)
   -- beta.27: paired+linked wins over a stale role_notice.
   -- A reconnect conn_count bump after pairing re-set
   -- 对方已连接，等待配对 and nothing cleared it (beta.26
   -- photo: right band paired+chatting, title 等待配对).
   if ep and ep.paired and linked then
    status='已连接'..(ep.peer_name and (' · '..ep.peer_name) or '')
   elseif ep and ep.paired then
    status=app.role_notice or ('已配对，等待对方重连'
     ..(ep.peer_name and (' · '..ep.peer_name) or ''))
   else
    status=app.role_notice or (linked
     and ('已连接'..((ep and ep.peer_name) and (' · '..ep.peer_name) or ''))
     or '广播中，等待对方输码')
   end
   status=status..' · 我是'..(app.nickname or '')
    ..' · 码'..(app.pair_code or '')
  else
   local cs=client_session
   if ep and ep.paired and cs and cs.phase=='ready' then
    status='已连接'..(ep.peer_name and (' · '..ep.peer_name) or '')
   elseif app.role_notice then status=app.role_notice
   elseif ep and ep.paired then
    status='已配对，等待重连'..(ep.peer_name and (' · '..ep.peer_name) or '')
   elseif cs and cs.phase=='ready' and Chat.valid_code(app.pair_input) then
    status='已连接，配对确认中'
   else status=(cs and CLIENT_PHASE[cs.phase]) or '未启动' end
   status=status..' · 我是'..(app.nickname or '')
  end
  if ep and ep.current then status=status..' · 发送中…' end
  text(2,short(status,20),80,13,20,DS.muted,16,180)
  local hist=(ep and ep.history) or {}
  -- beta.28: pixel-smooth history. chat_scroll is a pixel
  -- offset from the newest message; bubbles are placed at
  -- fractional-pitch positions and clipped at the edges.
  clamp_scroll()
  local off=app.chat_scroll or 0
  if #hist==0 then text(3,'暂无消息，点输入消息发送',170,14,24,DS.muted) end
  local slot=0
  for i=#hist,1,-1 do
   local y=356-(#hist-i)*48+off
   if y+42<=104 then break end
   if y<=398 then
    slot=slot+1
    if slot<=8 then bubble(slot,hist[i],peer,math.floor(y+0.5)) end
   end
  end
  -- beta.28: diagnostics trimmed to history + one counter
  -- (full stage code stays in settings).
  if RELEASE then
   local diag=''
   if app.role=='server' then
    diag=' · 邮'..(((app.srv or {}).mailbox_seq or 0)%1000)
   elseif client_session then
    diag=' · 轮'..(client_session.poll_rx or 0)
     ..(client_session.poll_dead and '冷' or '')
   end
   text(7,'历史'..#hist..'条'..diag,402,12,16,DS.muted)
  else
   local st=(ep and ep.stats) or {}
   text(7,string.format('帧 发%d 收%d 历史%d',st.tx or 0,st.rx or 0,#hist),402,12,16,DS.muted)
  end
  if ep and ep.has_failed() then
   key(1,'重发',156,400,40,24,function()ep.resend_failed()end,'primary',true,13)
  end
  -- beta.28: no input box / 快捷语 row. The big blue bottom
  -- capsule IS 输入消息 and opens the nine-key page, where
  -- quick phrases now live as chips above the candidates.
  local draft=(app.ime and app.edit_target=='chat') and app.ime.text or ''
  button(3,draft~='' and short(draft,8) or '输入消息',420,52,function()
   app.edit_target='chat';app.edit_return='chat';app.ime=app.ime or Ime.new();go('ime')
  end,'primary',true,16,180)
  draw_plus()
 elseif app.page=='steps' then
  header('分步测试')
  if app.step==6 then
   local gs=app.srv or {}
   local alive_line=nil
   for _,l in ipairs(app.lines) do if l:sub(1,6)=='存活' then alive_line=l end end
   panel(1,108,204)
   text(2,'6 广播 type5 已开',118,15,26)
   local linked=(gs.conn_state or 0)==1 or app.link_seen or (gs.conn_count or 0)>(gs.disc_count or 0)
   text(3,(linked and '连接：已连接' or '连接：等待手机')..' c'..(gs.conn_count or 0)..' d'..(gs.disc_count or 0),146,15,26,DS.accent)
   if (gs.rx_count or 0)>0 then
    text(4,'写入#'..gs.rx_count..' len'..(gs.rx_len or 0)..' h'..(gs.rx_handle or 0),174,15,26,DS.accent)
    text(5,'文本：'..short(rx_text(gs),12),202,15,26)
    text(6,app.notify_line or ('hex '..short(rx_hex(gs),17)),230,15,26,DS.muted)
   else
    text(4,'写入：暂无',174,15,26,DS.muted)
    text(5,app.notify_line or alive_line or '先读再订阅写hello',202,15,26,DS.muted)
    text(6,'peer '..peer_hex(gs),230,15,26,DS.muted)
   end
   text(7,string.format('读%d订%d/%d通%d外%dh%d其%d',gs.read_count or 0,gs.cccd_count or 0,gs.cccd_val or 0,gs.notify_count or 0,gs.foreign_count or 0,gs.rx_handle or 0,gs.other_count or 0),258,14,24,DS.muted)
   text(8,string.format('事%d 末%d 首%04x 链%s %s',(gs.evt_total or 0),(gs.last_evt or 0),(gs.diag_first or 0)%65536,chain_text(gs),app.install_tag or ''),284,14,24,DS.accent)
   local adv_running6=(app.srv and app.srv.adv_running==1 and (app.srv.adv_ptr or 0)~=0)
   button(1,'检查存活',332,44,check_alive,'primary',adv_running6==true)
   local half6=math.floor((width-44)/2)
   button(4,'发通知',384,44,send_notify,nil,adv_running6==true,16,half6)
   button(5,'进入聊天',384,44,function()chat_hello_once();go('chat')end,'primary',adv_running6==true,28+half6,half6)
  else
   for i,line in ipairs(app.lines) do
    if i<=7 then text(i+1,line,116+(i-1)*30,15,26) end
   end
   if app.step==5 then
    button(1,'下一步：'..STEPS[6].name,332,44,next_step,'primary')
   elseif app.step<6 then
    button(1,'下一步：'..STEPS[app.step+1].name,380,50,next_step,'primary')
   end
  end
  local adv_running=(app.srv and app.srv.adv_running==1 and (app.srv.adv_ptr or 0)~=0)
  local half=math.floor((width-44)/2)
  button(2,'停止广播',440,48,stop_adv,'stop',adv_running==true)
 elseif app.page=='running' then
  local w=app.work
  if RELEASE then
   text(1,'正在连接…',170,24,38,DS.text,nil,nil,'Demibold')
   text(2,'请稍候',226,16,28,DS.muted)
  elseif app.phase=='starting' then
   text(1,'正在启动 BLE…',170,24,38,DS.text,nil,nil,'Demibold')
   text(2,'第 1 步 / 共 6 步',226,16,28,DS.muted)
  else
   text(1,'正在'..(w and w.name or '')..'…',170,24,38,DS.text,nil,nil,'Demibold')
   text(2,'第 '..(w and w.idx or 0)..' 步 / 共 6 步',226,16,28,DS.muted)
  end
  text(3,'请勿灭屏',320,15,26,DS.accent)
 elseif app.page=='problem' then
  if RELEASE then
   local code=app.problem_code or ''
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
    title,msg='启动未完成','可返回重试；仍不行请重启手环'
   end
   text(1,title,150,22,34,DS.text,nil,nil,'Demibold')
   text(2,msg,222,15,56,DS.muted)
   -- beta.25: the graded code rides the stage line (E1 alone
   -- localized nothing in the beta.24 photo), and the page
   -- always has a visible exit + retry, never a dead end.
   text(3,'阶段 '..(app.stage_code or 'E1')
    ..(code~='' and (' · '..code) or ''),292,13,22,DS.muted)
   button(1,'返回好友',356,48,function()
    app.error_frozen=nil;app.restore_silent=false
    go(BANDCHAT_APP_MODE and 'conv' or 'home')
   end,'primary')
   button(2,'重试',416,48,function()
    app.error_frozen=nil;app.restore_silent=false
    app.role_notice='已恢复，可重新广播或连接'
    go(BANDCHAT_APP_MODE and 'conv' or 'home')
   end)
  else
   text(1,app.problem_title or '测试失败',150,22,34,DS.text,nil,nil,'Demibold')
   text(2,app.problem_message or '靠近后重试',222,16,56,DS.muted)
   local logline=app.log_failed and '日志写失败（/tmp 不可写）' or '见 /tmp/p2b-test.log'
   if app.problem_code then
    text(3,'代码 '..app.problem_code,292,13,22,DS.muted)
    text(4,logline,320,13,22,DS.muted)
   elseif app.problem_raw1 and app.problem_raw1~='' then
    text(3,app.problem_raw1,292,13,22,DS.muted)
    if app.problem_raw2 and app.problem_raw2~='' then text(4,app.problem_raw2,320,13,22,DS.muted)
    else text(4,logline,320,13,22,DS.muted) end
   else
    text(4,logline,320,13,22,DS.muted)
   end
   button(2,'再测一次',356,54,function()if BANDCHAT_APP_MODE and transport then go(app.role=='client' and 'client' or 'steps') else go(BANDCHAT_APP_MODE and 'conv' or 'home') end end,'primary')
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
 add(app.unread);add(app.chat_scroll);add(app.phrase_page);add(app.tap_count);add(app.chat_peer)
 add(app.edit_target);add(app.group_mode and 1 or 0);add(#hist)
 add(ep and ep.peer_name);add(ep and ep.current and 1 or 0)
 add(app.inject_code);add(app.problem_title);add(app.notify_line)
 add(app.confirm_kind);add(app.records_cleared);add(app.stage_code);add(app.prev_stage);add(app.restore_notice)
 add(app.link_seen and 1 or 0);add(app.attached and 1 or 0);add(app.role_notice);add(ep and ep.paired and 1 or 0)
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
  gs.conn_state or 0,gs.adv_running or 0,gs.mailbox_seq or 0,gs.mailbox_resp or 0},'/') end
 local cs=client_session
 if cs then parts[#parts+1]=table.concat({cs.phase or '',
  cs.message or '',#(cs.devices or {}),cs.notifications or 0,
  cs.writes or 0,cs.subscribed and 1 or 0,cs.cccd_handle or 0,cs.stage_code or '',cs.attributes or 0,cs.poll_rx or 0,cs.poll_dead and 1 or 0},'/') end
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
 -- beta.33: widget recovery retry. App-open/wake attempts
 -- can lose to a busy phase, a closed transport or an
 -- attach failure; keep retrying every ~5 s until op39
 -- has really succeeded once this session.
 if BANDCHAT_APP_MODE and not app.widget_refreshed
   and (app.ticks%20)==0 then
  try_widget_reregister()
 end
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
   -- beta.26: mailbox poll ~1 Hz on the ready link (session
   -- bounds it: idle queue only, 3 s timeout, stops after 3
   -- consecutive failures). This is the PAIR-T fallback that
   -- pulls accept/ack/message frames when notify dispatch
   -- never fires; chat ack-wait is exactly when it must run.
   -- beta.27: poll at 2 Hz (also the link keepalive traffic)
   -- and pace server mailbox frames at 1 Hz, so every frame
   -- is visible to at least one poll before the single-slot
   -- mailbox is overwritten by the next ack/message.
   if (app.ticks%2)==0 and client_session.poll_mailbox then
    client_session.poll_mailbox()
   end
   pump_client_tx()
   -- Same poll diet on the client path once connected+idle.
   if client_session.phase=='ready' and not client_session.op
      and not (chat_ep and chat_ep.current) and (app.ticks%2)==1 then
    if chat_ep then chat_ep.tick() end
    render_maybe();return
   end
   client_session.tick()
   if client_session.phase=='ready' and prev_phase~='ready' then
    if app.link_ready_once then
     -- Reconnect: fresh hello + re-queue failed bubbles.
     app.hello_sent=false;app.role_notice=nil
     if chat_ep and chat_ep.resend_all_failed then
      local n=chat_ep.resend_all_failed()
      if n>0 then log('resent '..n..' failed after reconnect') end
     end
    end
    app.link_ready_once=true
    -- New pairing: pair_request FIRST (it carries our nickname);
    -- hello also uses seq 0 and queued ahead it delayed/confused
    -- the handshake. Known friends skip pairing, hello only.
    if Chat.valid_code(app.pair_input) and not app.pair_sent then
     app.pair_sent=true;app.pair_tries=1
     app.pair_deadline=(app.ticks or 0)+40
     set_stage('PAIR')
     if chat_ep then chat_ep.pair_request(app.pair_input) end
    else
     chat_hello_once();set_stage('OK')
    end
    if app.restore_silent then app.restore_silent=false;go('conv')
    else go('chat') end
   end
   -- Simplified connect: auto-scan, auto-select the known
   -- friend by address (or any BandChat for a new pairing).
   -- beta.9 scan retry: one 10 s scan that started before
   -- the peer began broadcasting (or while this band was
   -- itself restored into broadcast) found nothing and never
   -- rescanned — 搜不到 on hardware. Rescan bounded x6 with
   -- a short gap; a scan stuck past ~20 s is stopped first.
   if app.auto_client and client_session.phase=='scanning'
     and (app.ticks or 0)-(app.scan_since or 0)>80
     and #client_devices()==0 then
    client_session.stop_scan()
   end
   if app.auto_client and (client_session.phase=='idle'
     or client_session.phase=='scanning')
     and not client_session.op and not app.client_pending then
    local match=nil
    for _,d in ipairs(client_devices()) do
     if app.known_friend and app.known_friend.addr
       and d.address==app.known_friend.addr then match=d end
    end
    if match then client_select(match)
    elseif client_session.phase=='idle'
      and (app.scan_tries or 0)<6
      and (app.ticks or 0)>=(app.scan_next or 0) then
     app.auto_scanned=true
     app.scan_tries=(app.scan_tries or 0)+1
     app.scan_since=app.ticks or 0
     app.scan_next=(app.ticks or 0)+48
     set_stage('SCAN')
     client_scan()
    elseif client_session.phase=='scanning' and #client_devices()>0
      and not app.known_friend then
     client_select(client_devices()[1])
    elseif client_session.phase=='idle' and (app.scan_tries or 0)>=6
      and #client_devices()==0 then
     -- beta.27: retry cycles forever with a pause; a peer
     -- that comes back (wake/re-advertise) is picked up
     -- without the user tapping anything.
     if (app.ticks or 0)>=(app.scan_next or 0)+240 then
      app.scan_tries=0;app.scan_next=app.ticks or 0
      app.role_notice='自动重连中 RECON'
     else
      app.role_notice='未搜到对方，自动重连中 RECON'
     end
     set_stage('SCAN')
    end
   end
   if chat_ep then chat_ep.tick() end
   -- beta.8: no pair-accept within ~10 s -> resend the request
   -- (bounded x3). A lost frame must not read as 对方没反应.
   -- beta.13: beta.12 escalated the connect strategy here
   -- (direct -> UUID -> full discovery) and hardware regressed
   -- to CONN-107, worse than beta.11's one-way link. The direct
   -- path stays pinned; only the pair request is resent on the
   -- same link, then a stage-coded notice. The broadcast end
   -- never auto-exits broadcast here either: peer disconnect
   -- re-advertises (readv), only 停止广播/重置 clear the role.
   if client_session.phase=='ready' and app.pair_sent
     and chat_ep and not chat_ep.paired
     and (app.ticks or 0)>=(app.pair_deadline or 0) then
    if (app.pair_tries or 0)<3 then
     app.pair_tries=(app.pair_tries or 0)+1
     app.pair_deadline=(app.ticks or 0)+40
     log('pair request resend '..app.pair_tries)
     -- beta.25: zero notifies received means the local notify
     -- dispatch may never have armed (beta.24 订write验 收0);
     -- re-arm on the same link ahead of the resent pair frame.
     if client_session.notifications==0
       and (client_session.poll_rx or 0)==0
       and client_session.rearm then
      client_session.rearm()
     end
     chat_ep.pair_request(app.pair_input)
    else
     app.pair_deadline=(app.ticks or 0)+100000
     app.role_notice='配对未确认 PAIR-T，确认对方在广播后重试'
     set_stage('PAIR')
    end
   end
   if (client_session.phase=='failed' or client_session.phase=='closed')
     and app.auto_client
     and (app.ticks or 0)>=(app.reconnect_at or 0) then
    app.reconnect_at=(app.ticks or 0)+40
    kick_reconnect('failed-session')
   end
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
     and (app.ticks%(app.link_seen and 2 or 4))~=0 then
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
    elseif w.background then
     -- beta.30: background widget re-register failure is a
     -- note, never a problem page over the user's page.
     app.phase='idle';app.work=nil;app.widget_refreshing=false
     app.widget_note='小组件恢复失败 WIDGET-ATTACH'..r.completed.rc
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
    if w.background then
     app.widget_refreshing=false
     app.widget_note='小组件恢复超时 WIDGET-TIMEOUT'
    else
     app.problem_title=name..' 超时';app.problem_message='工作线程未响应，需重启手环'
     app.problem_code=(STEP_CODE[w.key] or 'STEP')..'-TIMEOUT';go('problem')
    end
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
     app.srv_activity=app.ticks
     if not (chat_ep and chat_ep.paired) then
      app.role_notice='对方已连接，等待配对'
      if not app.phone_mode then set_stage('PAIR') end
     else
      app.role_notice=nil;set_stage('OK');app.hello_sent=false
      if chat_ep and chat_ep.resend_all_failed then
       local n=chat_ep.resend_all_failed()
       if n>0 then log('server resent '..n..' failed on reconnect') end
      end
     end
     log('gatt connect count='..bs.conn_count..' peer='..peer_hex(bs)) end
    if (bs.disc_count or 0)~=(old.disc_count or 0) then
     app.last_event='disconnect';app.link_seen=false
     log('gatt disconnect count='..bs.disc_count..' peer='..peer_hex(bs))
     -- beta.11: peer left (or died mid-discovery, DISC-107 on
     -- the other band). The advertiser may be dead in
     -- bluetoothd while adv_running still reads 1, leaving
     -- this band unconnectable (无法接受好友). Re-advertise
     -- on the same registration; show why pairing stalled.
     if app.role=='server' and app.step>=6 then
      app.readv=true
      app.role_notice=string.format('对方断开，等待重连 PAIR-DISC c%d d%d',
       bs.conn_count or 0,bs.disc_count or 0)
      set_stage('PAIR')
     end
    end
    if (bs.rx_count or 0)~=(old.rx_count or 0) then
     app.last_event='write';app.link_seen=true;app.srv_activity=app.ticks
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
     app.last_event='read';app.link_seen=true;app.srv_activity=app.ticks
     log('gatt read count='..bs.read_count..' handle='..(bs.read_handle or 0)..' peer='..peer_hex(bs)) end
    if (bs.cccd_count or 0)~=(old.cccd_count or 0) then
     app.last_event='cccd';app.link_seen=true;app.srv_activity=app.ticks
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
  if app.role=='server' and app.readv and app.phase=='idle'
    and not app.work and transport and not transport.closed
    and not transport.pending then
   app.readv=false
   app.work={idx=6,op=35,key='readv',name='恢复广播',attaching=false}
   if not app.attached then app.work.attaching=true;send_op(1)
   else send_op(35) end
   app.phase='working'
  end
  -- beta.27 server watchdog: a paired/linked peer that goes
  -- silent (screen off, supervision drop without a disc
  -- event) leaves a dead advertiser; re-advertise on the
  -- same registration so the client auto-reconnect lands.
  -- Client mailbox polls increment read_count ~2 Hz while
  -- alive, so 45 s of no rx/read/cccd change means gone.
  if app.role=='server' and app.step>=6 and app.link_seen
    and app.srv_activity
    and (app.ticks or 0)-app.srv_activity>180
    and (app.ticks or 0)-(app.last_readv or -999)>240 then
   app.last_readv=app.ticks or 0;app.readv=true;app.link_seen=false
   app.role_notice='对方无响应，已恢复广播等待重连'
   log('server watchdog: peer silent, re-advertise')
  end
  if app.role=='server' and chat_ep then
   chat_ep.tick()
   -- beta.27 mailbox pacing: one op37 frame per second max.
   -- The mailbox is single-slot; ack+accept/message bursts
   -- overwrote each other before the client's poll saw them.
   if app.phase=='idle' and app.step==6 and #chat_tx>0
     and (app.ticks or 0)-(app.last_chat_tx or -99)>=4
     and transport and not transport.closed and not transport.pending then
    app.last_chat_tx=app.ticks or 0
    local frame=table.remove(chat_tx,1)
    app.work={idx=0,op=37,key='chatnotify',name='聊天通知',attaching=false,data=frame}
    if not app.attached then app.work.attaching=true;send_op(1)
    else send_op(37,frame) end
    app.phase='working'
   end
  end
  render_maybe()
 end)
 if ok then
  if (app.ticks or 0)%240==0 then app.ui_errors=0;app.poll_errors=0 end
  -- beta.20: incremental GC while idle keeps long sessions flat.
  if (app.ticks or 0)%120==0 and collectgarbage then
   pcall(collectgarbage,'step',64) end
 else
  app.poll_errors=(app.poll_errors or 0)+1
  log('poll error '..app.poll_errors..': '..tostring(err))
  if app.poll_errors<3 and BANDCHAT_APP_MODE then
   recover_to_conv();return
  end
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
if lvgl.EVENT.PRESSED then root:onevent(lvgl.EVENT.PRESSED,swipe_begin) end
if lvgl.EVENT.PRESSING then root:onevent(lvgl.EVENT.PRESSING,swipe_pressing) end
if lvgl.EVENT.RELEASED then root:onevent(lvgl.EVENT.RELEASED,swipe_end) end
if lvgl.EVENT.DELETE then root:onevent(lvgl.EVENT.DELETE,close)end
-- beta.16 right-swipe = back one menu level. Guarded: only
-- wired when the firmware binding exposes GESTURE + indev
-- direction; raw-touch swipe above is the primary path.
if lvgl.EVENT.GESTURE and lvgl.indev then
 root:onevent(lvgl.EVENT.GESTURE,function()
  local ok,dir=pcall(function()
   local dev=lvgl.indev.get_act()
   return dev and dev.get_gesture_dir and dev:get_gesture_dir()
  end)
  if ok and (dir==2 or dir==3 or dir=='RIGHT' or dir=='right') then
   protect(go_back)
  end
 end)
end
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
 if active then
  -- beta.20: after screen-off wake, a dead advertiser self-heals.
  if app.role=='server' and app.step>=6 and app.srv
    and app.srv.adv_running~=1 then app.readv=true end
  if app.role=='server' and app.step>=6 and chat_ep and chat_ep.paired
    and app.srv_activity
    and (app.ticks or 0)-app.srv_activity>180 then
   app.readv=true;app.link_seen=false
   app.role_notice='对方无响应，已恢复广播等待重连'
  end
  if app.role=='client' then kick_reconnect('wake') end
  -- beta.30: wake/reopen also refreshes the widget
  -- registration while the transport is alive.
  if BANDCHAT_APP_MODE then try_widget_reregister() end
  if timer then timer:resume()end;update()end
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
 -- beta.9: a remembered broadcast role must not auto-enter
 -- the broadcast lock on open/reboot (both bands restored
 -- into broadcast and could not exit, 2026-12-17 photo).
 -- Remember the role for friend-tap reconnect; broadcasting
 -- starts only on an explicit tap, and 停止广播/重置连接
 -- 状态 always exit it.
 app.role='server'
elseif BANDCHAT_APP_MODE and app.session.role=='client'
  and app.session.friend_addr then
 local f=Chat.friend_find(app.friends,app.session.friend_addr)
 app.restore_silent=true;set_stage('R1')
 app.pending_restore=function()
  boot_client(f or {addr=app.session.friend_addr,name=app.session.paired_name or ''},nil,nil,true)
 end
end
-- beta.23: widget tap wrote widget.txt; jump into that chat.
-- beta.24: the name is %-escaped (same scheme as friends.txt),
-- so names containing %/tab/newline still match exactly.
if BANDCHAT_APP_MODE then
 local raw=adapter.read('/data/bandchat/widget.txt')
 local picked=raw and raw:match('^([^\n]+)')
 if picked and picked~='' then
  adapter.write('/data/bandchat/widget.txt','')
  picked=(picked:gsub('%%(%x%x)',function(h)
   return string.char(tonumber(h,16)) end))
  for _,f in ipairs(app.friends or {}) do
   if f.name==picked then open_friend(f);break end
  end
 end
end
-- beta.30: opening the app is the widget recovery path
-- after a reboot (blank tile, layout slot persisted):
-- rewrite widget.lua fresh and re-register if possible.
if BANDCHAT_APP_MODE then
 refresh_widget_script()
 try_widget_reregister()
end
render()
if BANDCHAT_APP_MODE then boot_mark('S2 ui-ready') end
