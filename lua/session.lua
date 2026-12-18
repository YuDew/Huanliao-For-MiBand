-- BLE session and product controls. An acknowledgement is not a GATT completion.
local M={}
local names={[1]='scan',[2]='scan_started',[3]='scan_stopped',[4]='connected',[5]='disconnected',[6]='discovered',[7]='read',[8]='written',[9]='subscribed',[10]='notify',[11]='attribute',[12]='control'}
local base='fb349b5f8000008000100000'
-- BandChat 128-bit UUIDs as uuid() returns them (little-endian hex).
local BANDCHAT_SERVICE='d5c4b3a2f1e09d8cab47f6e5d4c3b2a1'
local BANDCHAT_TX='d6c4b3a2f1e09d8cab47f6e5d4c3b2a1'
local function require_state(value,message)
 if not value then error(message,0)end
 return value
end
local function uuid(data)
 if #data~=20 or data:byte(1)==0 then return nil end
 -- 0x0c4c5a18 / 0x0c4c5a78: type is byte length 2, 4, or 16.
 if data:byte(1)==2 then return string.unpack('<I2',data,5)end
 if data:byte(1)==4 then return string.unpack('<I4',data,5)end
 local h=(data:sub(5):gsub('.',function(c)return string.format('%02x',c:byte())end))
 -- Firmware bttool prints this exact 128-bit little-endian union in reverse.
 if h:sub(1,24)==base and h:sub(29,32)=='0000' then return tonumber(h:sub(27,28)..h:sub(25,26),16)end
 return h
end
local function ad_name(data)
 local i=1
 while i<=#data do
  local n=data:byte(i);if n==0 then break end
  if n<1 or i+n>#data then return nil end
  local t=data:byte(i+1)
  if t==8 or t==9 then return data:sub(i+2,i+n):gsub('[%z\1-\31]',''):sub(1,24)end
  i=i+n+1
 end
end
-- beta.9: a peer is BandChat by service UUID too, not only by
-- name. The name can be missing/truncated in a scan event while
-- the 128-bit UUID list (AD type 6/7) is in the same packet;
-- filtering on name alone read as 搜不到 on hardware.
local BANDCHAT_AD_UUID='\213\196\179\162\241\224\157\140\171\71\246\229\212\195\178\161'
local function ad_bandchat(data)
 local i=1
 while i<=#data do
  local n=data:byte(i);if n==0 then break end
  if n<1 or i+n>#data then return false end
  local t=data:byte(i+1)
  if (t==6 or t==7) and data:sub(i+2,i+n):find(BANDCHAT_AD_UUID,1,true) then
   return true
  end
  i=i+n+1
 end
 return false
end
function M.new(transport,protocol,log,clock)
 local s={phase='starting',message='启动原生 BLE',devices={},selected=1,notifications=0,notification_skipped=0,reads=0,writes=0,attributes=0,queue={},generation=nil,op=nil,closed=false,desired={0,0},confirmed=nil,control_state='unknown',controls_ready=false,bandchat_service=false,bandchat_services=0,bandchat_handle=nil,subscribed=false,service_count=0,last_notify_text='',cccd_handle=nil,stage_code='C0',last_rc=0,sub_attempt=0,subscribed_via=nil,conn_attempt=0,disc_attempt=0,retry_count=0,addr_type=nil,bandchat_range=nil,fallback=false,strategy=0,strategy_name='',link_up=false,trace_str='',direct=false,cccd_verified=false,cccd_read=nil,arm_done=false,arm_state=nil,rearming=false,rearm_count=0,poll_rx=0,poll_ok=0,poll_fails=0,poll_dead=false,poll_retry_at=0,mailbox_seq=nil,last_ok_at=0,dropped_target=nil}
 log=log or function()end;clock=clock or os.time
 local deadline=clock()+20
 local services,attrs={},{}
 local PHASE_STAGE={starting='INIT',attaching='ATTACH',scanning='SCAN',connecting='CONN',discovering='DISC',subscribing='SUB'}
 -- beta.11: one-line op/event trace for the connection page.
 -- DISC-107 alone could not say whether the link dropped, an
 -- op returned -107 (native guard: connected~=2), or discovery
 -- hung; the last ops/events in order can.
 local function trace(t)
  s.trace_str=(s.trace_str..' '..t):sub(-64)
 end
 -- beta.10: stage codes distinguish timeout (CONN-T / DISC-T /
 -- SUB-T) from a firmware error rc (CONN-16 ...), so a photo of
 -- the connection page localizes the break without guessing.
 local function fail(message,rc,timed_out)
  local stage=PHASE_STAGE[s.phase] or 'BLE'
  if timed_out then stage=stage..'-T' elseif rc then stage=stage..rc end
  s.stage_code=stage;s.last_rc=rc or s.last_rc
  s.phase='failed';s.message=message..'（'..stage..'）';s.queue={};s.op=nil;s.recovering=nil;s.control_pending=nil;s.controls_ready=false;s.confirmed=nil;s.control_state='unknown';s.closed=true;pcall(transport.close);log('ERROR '..s.message)
 end
 local function enqueue(cmd,a,b,data,event,done,allow_error,opts)
  local q={cmd=cmd,a=a or 0,b=b or 0,data=data or '',event=event,done=done,allow_error=allow_error}
  if opts then q.timeout=opts.timeout;q.on_timeout=opts.on_timeout end
  s.queue[#s.queue+1]=q
 end
 local function service_for(h)
  for _,v in ipairs(services)do if h>=v.first and h<=v.last then return v.uuid end end
 end
 local function ready()
  s.phase='ready';s.message='已连接，熄屏保持'
 end
 local start_connect,start_discovery,conn_failed,disc_failed,start_strategy,is_bandchat_target
 -- beta.10: our own server registration layout is fixed and
 -- hardware-observed (service 60..62, TX value h62, CCCD h63):
 -- the TX value handle is the service range end and the CCCD
 -- sits at value+1. When enumeration stalls part-way (beta.9
 -- photo: DISC-110 after 1 attribute) this known layout is the
 -- fallback instead of wasting the whole round.
 local function apply_fallback(force_cccd)
  if s.bandchat_service and s.bandchat_range and not s.notify_handle then
   local h=s.bandchat_range.last
   s.bandchat_handle=h;s.write_handle=h;s.notify_handle=h
   if not s.cccd_handle then s.cccd_handle=h+1 end
   s.fallback=true;log('fallback handles TX='..h..' CCCD='..s.cccd_handle)
  elseif force_cccd and s.bandchat_service and s.notify_handle
    and not s.cccd_handle then
   s.cccd_handle=s.notify_handle+1;s.fallback=true
   log('fallback CCCD='..s.cccd_handle)
  end
 end
 -- beta.7: hardware dual-band (2026-12-16) discovered the
 -- BandChat service and TX value handle h62 with only 3
 -- attributes enumerated, then subscribe(value handle) failed
 -- status 6 and no notification arrived. The service range
 -- ends at the TX value handle, so the CCCD descriptor
 -- (value+1) is never enumerated, and the firmware subscribe
 -- entry evidently wants the CCCD handle (a phone writes the
 -- CCCD directly). Capture a discovered 0x2902 descriptor,
 -- probe value+1/+2 when the range hid it, then try bounded
 -- subscribe forms instead of dying on the first failure.
 -- beta.12: hardware beta.11 one-way link. Direct strategy
 -- (skip discovery) subscribe op9(CCCD h63) reported success
 -- and the session went ready: pair/message writes reached
 -- the broadcast band, but no notify (accept/message) ever
 -- came back. Without a discovered attribute cache the
 -- firmware subscribe entry can evidently succeed without an
 -- ATT CCCD write reaching the peer. A phone enables notify
 -- by writing the CCCD directly (proven since test10), so
 -- that exact ATT write goes FIRST now; op9 forms are the
 -- fallbacks. After any form reports success, read the CCCD
 -- back: value 01 00 verifies, an explicit 00 00 exposes a
 -- false success and advances to the next form, and a read
 -- error/timeout (handler-backed CCCD may not reply) leaves
 -- the subscription unverified; the first notify verifies it.
 -- beta.13 keeps this notify fix but drops beta.12's pairing
 -- escalation: hardware beta.12 churned direct -> UUID -> full
 -- discovery and the link died CONN-107 before any message.
 -- beta.25: hardware beta.24 photo: connecting band showed
 -- 订write验 收0 while the broadcast band showed 通26/0
 -- (26 notifies queued rc=0, CCCD handler count 1). The CCCD
 -- direct write therefore DID enable the peer (read-back 01)
 -- and the server DID send, but no notify event ever reached
 -- this client: the direct write alone does not arm the local
 -- firmware notify dispatch. Beta.11 proved the converse
 -- (op9 alone can false-succeed without the ATT write). So
 -- both are now done, in order, on the same pinned direct
 -- link: CCCD write + read-back (peer enable, proven), then
 -- op9 subscribe on value and CCCD handles (local arm,
 -- allow-error, rc recorded), then CCCD write + read-back
 -- again so an op9 side effect cannot leave the peer CCCD
 -- cleared. No strategy switch, no discovery.
 local function arm_local(done)
  if s.arm_done or not is_bandchat_target() then done();return end
  s.arm_done=true;s.stage_code='SUB-A';s.message='武装通知'
  local vrc,crc=nil,nil
  local function finish()
   s.arm_state=string.format('A%s/%s',tostring(vrc),tostring(crc))
   trace(s.arm_state)
   if (vrc==0 or crc==0) and s.subscribed_via
     and s.subscribed_via:sub(1,5)=='write' then
    s.subscribed_via='write+arm'
   end
   log('notify arm value rc='..tostring(vrc)..' cccd rc='..tostring(crc))
   done()
  end
  enqueue(9,s.notify_handle,1,'',9,function(rc)vrc=rc end,true,
   {timeout=4,on_timeout=function()vrc=-110;return true end})
  if s.cccd_handle then
   enqueue(9,s.cccd_handle,1,'',9,function(rc)crc=rc end,true,
    {timeout=4,on_timeout=function()crc=-110;return true end})
   enqueue(8,s.cccd_handle,0,'\1\0',8,function()end,true,
    {timeout=4,on_timeout=function()return true end})
   s.last_read_raw=nil
   enqueue(7,s.cccd_handle,0,'',7,function(rc)
    local raw=s.last_read_raw
    if rc==0 and raw and #raw>=1 then
     s.cccd_read=raw:byte(1)
     if raw:byte(1)==1 then s.cccd_verified=true;trace('V1') end
    end
    finish()
   end,true,{timeout=4,on_timeout=function()finish();return true end})
  else
   -- no CCCD handle known: arm value only, then finish via a
   -- zero-length marker op is not available; finish on the
   -- value op completion by chaining a read of the value.
   enqueue(7,s.notify_handle,0,'',7,function()finish()end,true,
    {timeout=4,on_timeout=function()finish();return true end})
  end
 end
 -- beta.25: PAIR-T re-arm on the same link (no reconnect, no
 -- strategy switch): if pairing timed out with zero notifies
 -- received, re-run the local arm + CCCD write before the
 -- pair request is resent, so the resent accept has an armed
 -- dispatch to land on. Queued ahead of the pair frame write.
 function s.rearm()
  if s.phase~='ready' or s.rearming or not is_bandchat_target() then
   return false end
  s.rearming=true;s.rearm_count=s.rearm_count+1;s.arm_done=false
  log('pair re-arm '..s.rearm_count)
  arm_local(function()s.rearming=false end)
  return true
 end
 -- beta.26 mailbox poll: hardware beta.25 (订write验 收0
 -- A9/9) proved local arm does not revive notify dispatch.
 -- The broadcast band now also stores every op37 frame in a
 -- mailbox its TX read handler replies with ('BM'+seq+len+
 -- frame, send_response), so this client pulls accept/ack/
 -- message frames by reading TX h62. Notify stays armed and
 -- counted separately (收 = notify, 轮 = poll). Bounded:
 -- caller paces ~1 Hz, only on an idle ready link, 3 s read
 -- timeout, and 3 consecutive failures stop polling for this
 -- link (old resident without the reply path must not wedge
 -- the queue every second). Stop-and-wait chat pacing means
 -- the latest-frame mailbox cannot skip a needed frame.
 function s.poll_mailbox()
  -- beta.27: poll failure is a cooldown, never permanent.
  -- beta.26 stopped polling for the whole link after 3 fails;
  -- a transient stall then killed ack/accept delivery and
  -- the link supervision traffic with it (连接一会儿就发不出).
  if s.poll_dead and clock()>=(s.poll_retry_at or 0) then
   s.poll_dead=false;s.poll_fails=0
   log('mailbox poll revived after cooldown')
  end
  if s.phase~='ready' or s.poll_dead or s.rearming or s.op
    or #s.queue>0 or not is_bandchat_target()
    or not s.notify_handle then return false end
  s.last_read_raw=nil
  local function fail_poll(why)
   s.poll_fails=s.poll_fails+1
   log('mailbox poll fail '..why..' x'..s.poll_fails)
   if s.poll_fails>=3 then
    s.poll_dead=true;s.poll_retry_at=clock()+20
    log('mailbox poll cooldown 20s (no reply path)')
   end
  end
  enqueue(7,s.notify_handle,0,'',7,function(rc)
   local raw=s.last_read_raw
   if rc==0 and raw and #raw>=4 and raw:sub(1,2)=='BM' then
    s.poll_ok=s.poll_ok+1;s.poll_fails=0;s.last_ok_at=clock()
    local seq,n=raw:byte(3),raw:byte(4)
    if n>0 and #raw>=4+n and seq~=s.mailbox_seq then
     s.mailbox_seq=seq
     local frame=raw:sub(5,4+n)
     if frame:sub(1,2)=='BC' then
      s.poll_rx=s.poll_rx+1
      log('mailbox poll rx seq='..seq..' total='..s.poll_rx)
      if s.on_notify then s.on_notify(frame) end
     end
    elseif n==0 then s.mailbox_seq=seq end
   else fail_poll('rc='..rc) end
  end,true,{timeout=3,on_timeout=function()
   fail_poll('timeout');return true end})
  return true
 end
 local function subscribe_attempts(on_fail)
  local tries={}
  if s.cccd_handle then tries[#tries+1]={cmd=8,a=s.cccd_handle,b=0,data='\1\0',event=8,via='write'}end
  if s.cccd_handle then tries[#tries+1]={cmd=9,a=s.cccd_handle,b=1,event=9,via='cccd'}end
  tries[#tries+1]={cmd=9,a=s.notify_handle,b=1,event=9,via='value'}
  if s.cccd_handle then tries[#tries+1]={cmd=8,a=s.cccd_handle,b=0,data='\1\0',event=8,via='write2'}end
  local function attempt(i)
   local t=tries[i]
   if not t then
    if on_fail and s.link_up then on_fail();return end
    fail('订阅失败，请靠近对方重试',s.last_rc,
     s.sub_timeout and s.last_rc==-110);return
   end
   s.sub_attempt=i;s.stage_code='SUB'..i
   s.message='订阅通知 '..i..'/'..#tries
   local function arm_then_ready()
    if t.via=='write' or t.via=='write2' then
     arm_local(function()s.stage_code='SUB-OK';ready()end)
    else s.stage_code='SUB-OK';ready() end
   end
   local function verify()
    if not (s.cccd_handle and is_bandchat_target()) then
     arm_then_ready();return
    end
    s.stage_code='SUB-V';s.message='验证订阅'
    s.last_read_raw=nil
    enqueue(7,s.cccd_handle,0,'',7,function(rc)
     local raw=s.last_read_raw
     if rc==0 and raw and #raw>=1 then
      s.cccd_read=raw:byte(1)
      if raw:byte(1)==1 then
       s.cccd_verified=true;trace('V1')
       arm_then_ready()
      else
       trace('V0');s.subscribed=false;s.subscribed_via=nil
       log('subscribe via '..t.via..' false success, CCCD reads '..
        raw:byte(1))
       attempt(i+1)
      end
     else
      trace('V?');s.cccd_verified=false
      log('CCCD read-back rc='..rc..', subscription unverified')
      arm_then_ready()
     end
    end,true,{timeout=4,on_timeout=function()
     trace('V?');s.cccd_verified=false
     log('CCCD read-back timeout, subscription unverified')
     arm_then_ready();return true
    end})
   end
   enqueue(t.cmd,t.a,t.b,t.data or '',t.event,function(rc)
    s.last_rc=rc
    if rc==0 then
     s.subscribed=true;s.subscribed_via=t.via;trace('SUB:'..t.via)
     verify()
    else
     log('subscribe attempt '..i..' via '..t.via..' handle '..t.a..' rc='..rc)
     attempt(i+1)
    end
   end,true,{timeout=8,on_timeout=function()
    s.last_rc=-110;s.sub_timeout=true
    log('subscribe attempt '..i..' via '..t.via..' timeout')
    attempt(i+1);return true
   end})
  end
  attempt(1)
 end
 local function finish_discovery()
  apply_fallback(false)
  local function sub_failed()
   fail('订阅失败，请靠近对方重试',s.last_rc,
    s.sub_timeout and s.last_rc==-110)
  end
  if s.notify_handle then
   s.phase='subscribing';s.message='订阅通知';s.stage_code='SUB0'
   if s.bandchat_service and not s.cccd_handle then
    -- CCCD may sit just past the reported service range.
    local probes={s.notify_handle+1,s.notify_handle+2}
    local function probe(i)
     if i>#probes then subscribe_attempts(sub_failed);return end
     enqueue(6,probes[i],0,'',11,function()probe(i+1)end,true,
      {timeout=6,on_timeout=function()
       apply_fallback(true);subscribe_attempts(sub_failed);return true
      end})
    end
    probe(1)
   else
    subscribe_attempts(sub_failed)
   end
  elseif s.target and (s.target.bandchat or s.target.name=='BandChat') then
   -- Discovery completed without our service: retry instead of
   -- landing in an unusable ready state.
   disc_failed(0,false)
  else
   ready()
   if s.bandchat_service and not s.bandchat_handle then s.message='已连接，未发现 C4D6' end
  end
 end
 local function enumerate()
  s.enumerating=true
  -- BandChat peer: enumerate only its service range. Walking every
  -- stock service (FE95/FDAB/...) risks the 256-attribute cap and
  -- slows discovery; the service list is complete before this runs.
  local targets=services;local bc=nil
  for _,v in ipairs(services)do
   if v.uuid==BANDCHAT_SERVICE then targets={v};bc=v;s.bandchat_service=true;s.bandchat_range=v end
  end
  if not bc and s.target and (s.target.bandchat
    or s.target.name=='BandChat') then
   s.enumerating=false;disc_failed(0,false);return
  end
  local cand={}
  for _,v in ipairs(targets)do
   if v.last<v.first or v.last-v.first>255 then fail('服务范围异常');return end
   if bc then
    -- beta.10: probe the range tail first. TX/CCCD live at the
    -- end (h62/h63); beta.9 enumerated from the head and hung
    -- on a declaration handle (DISC-110, attributes=1) before
    -- ever reaching TX. Once TX is known, handles below it
    -- cannot hold the CCCD, so they are skipped entirely.
    for h=v.last,v.first,-1 do cand[#cand+1]=h end
   else
    for h=v.first,v.last do cand[#cand+1]=h end
   end
  end
  if #cand==0 then s.enumerating=false;disc_failed(0,false);return end
  if #cand>256 then fail('属性过多，详情见日志');return end
  local function probe(i)
   if bc and s.bandchat_handle and s.cccd_handle then
    s.enumerating=false;finish_discovery();return
   end
   if bc and s.bandchat_handle and not s.cccd_handle
     and (i>#cand or cand[i]<s.bandchat_handle) then
    s.enumerating=false;finish_discovery();return
   end
   if i>#cand then s.enumerating=false;finish_discovery();return end
   local h=cand[i]
   if attrs[h] then probe(i+1);return end
   attrs[h]=true
   enqueue(6,h,0,'',11,function()probe(i+1)end,true,
    {timeout=6,on_timeout=function()
     s.enumerating=false
     if s.bandchat_service then
      apply_fallback(true);s.phase='subscribing'
      s.message='订阅通知';subscribe_attempts(function()disc_failed(s.last_rc,false)end)
     elseif s.notify_handle then finish_discovery()
     else disc_failed(-110,true) end
     return true
    end})
  end
  probe(1)
 end
 -- beta.10 connect/discovery robustness. Hardware beta.9: scan
 -- found the peer both ways, then CONN-110 (op4 event never
 -- arrived in 15 s) or DISC-110 (op6 hung). One timeout used
 -- to fail the session and close the transport. Now: connect
 -- gives up at 12 s (before the native 15 s pending-connect
 -- watchdog sets closing), cleans up with op10, waits for the
 -- link/scan state to clear, re-attaches (op1) and reconnects,
 -- bounded x3. Discovery retries on the same link once, then
 -- via a full reconnect; partial discovery with C4D5 already
 -- seen proceeds to enumeration/fallback instead of waiting
 -- for a completion callback that may never come.
 -- beta.11 direct path, beta.13 pinned. Hardware beta.11:
 -- skipping discovery and subscribing/writing the known
 -- handles (TX h62, CCCD h63) connected and client->server
 -- messages landed; only server notify was missing. Beta.12
 -- added the CCCD notify fixes (kept, above) but also
 -- escalated direct -> UUID discovery -> full discovery on
 -- pairing timeout, and hardware regressed to CONN-107 with
 -- no connection at all. So a BandChat peer always uses the
 -- direct known handles: no mid-link strategy switch, no
 -- discovery churn. A failed attempt retries the SAME direct
 -- strategy on a fresh link, bounded by conn_attempt (<3);
 -- discovery remains only for non-BandChat targets.
 is_bandchat_target=function()
  return s.target and (s.target.bandchat or s.target.name=='BandChat')
 end
 local function direct_handles()
  s.strategy=1;s.strategy_name='直连';s.direct=true
  s.bandchat_service=true;s.bandchat_services=1
  s.bandchat_handle=62;s.write_handle=62;s.notify_handle=62
  s.cccd_handle=63;s.fallback=true;s.attributes=0
  s.phase='subscribing';s.stage_code='SUB-D'
  s.message='直连已知句柄订阅'
  trace('DIR')
  subscribe_attempts(function()
   if s.conn_attempt<3 then
    log('direct subscribe failed, same-strategy reconnect')
    conn_failed(s.last_rc or 6,false)
   else
    fail('订阅失败，请靠近对方重试',s.last_rc,
     s.sub_timeout and s.last_rc==-110)
   end
  end)
 end
 start_strategy=function(n)
  if is_bandchat_target() or n<=1 then direct_handles()
  elseif n==2 then
   s.strategy=2;s.strategy_name='UUID发现';s.direct=false
   start_discovery('uuid')
  else
   s.strategy=3;s.strategy_name='全发现';s.direct=false
   start_discovery('full')
  end
 end
 conn_failed=function(rc,timed_out)
  if s.closed or s.disconnect_requested then return end
  s.last_rc=rc
  if s.conn_attempt<3 then
   s.retry_count=s.retry_count+1
   s.phase='connecting';s.stage_code='CONN-R'..(s.conn_attempt+1)
   s.message=(timed_out and '连接超时' or '连接失败')..'，清理后重试'
   s.queue={};s.recovering='connect';s.recover_at=clock()+2
   s.recover_tries=0
   log('connect attempt '..s.conn_attempt..' failed rc='..rc..
    (timed_out and ' timeout' or '')..', scheduling retry')
   enqueue(10,0,0,'',nil,function()end,true,
    {timeout=5,on_timeout=function()return true end})
  else
   s.phase='connecting'
   fail(timed_out and '连接超时，请靠近对方重试'
    or '连接失败，请靠近对方重试',rc,timed_out)
  end
 end
 disc_failed=function(rc,timed_out)
  if s.closed or s.disconnect_requested then return end
  s.last_rc=rc
  -- beta.11: link already dropped (DISC-107 shape): same-link
  -- rediscovery only earns native -107s; reconnect instead,
  -- into the next strategy.
  if not s.link_up then conn_failed(rc,timed_out);return end
  if s.disc_attempt<2 then
   s.retry_count=s.retry_count+1
   s.phase='discovering';s.stage_code='DISC-R'..(s.disc_attempt+1)
   s.message=(timed_out and '发现服务超时' or '发现服务失败')..'，重试中'
   s.queue={};s.recovering='discover';s.recover_at=clock()+2
   log('discovery attempt '..s.disc_attempt..' failed rc='..rc..
    (timed_out and ' timeout' or '')..', scheduling retry')
  elseif s.conn_attempt<3 then
   log('discovery exhausted on this link, full reconnect')
   conn_failed(rc,timed_out)
  else
   s.phase='discovering'
   fail(timed_out and '发现服务超时，请靠近对方重试'
    or '发现服务失败，请靠近对方重试',rc,timed_out)
  end
 end
 start_discovery=function(mode)
  s.disc_attempt=s.disc_attempt+1
  s.phase='discovering';s.stage_code='DISC'..s.disc_attempt
  s.message='发现 GATT 服务'
  s.disc_mode=mode or 'full'
  trace('DISC-'..s.disc_mode)
  services,attrs={},{}
  s.bandchat_service=false;s.bandchat_services=0;s.bandchat_handle=nil
  s.bandchat_range=nil;s.cccd_handle=nil;s.write_handle=nil
  s.notify_handle=nil;s.read_handle=nil;s.service_count=0
  s.attributes=0;s.fallback=false;s.enumerating=false
  s.disc_since=clock()
  -- uuid20: type=16 at byte 0, 128-bit little-endian UUID at
  -- +4 (docs/abi.md); native op5 passes it to firmware
  -- discover() instead of NULL.
  local disc_data=s.disc_mode=='uuid'
   and ('\16\0\0\0'..BANDCHAT_AD_UUID) or ''
  enqueue(5,0,0,disc_data,6,function(rc)
   if rc~=0 and not s.bandchat_service then disc_failed(rc,false)
   else enumerate() end
  end,true,{timeout=15,on_timeout=function()
   if s.bandchat_service then enumerate() else disc_failed(-110,true) end
   return true
  end})
 end
 start_connect=function()
  s.phase='connecting';s.stage_code='CONN'..s.conn_attempt
  s.message='连接 '..(s.target.name or '')..' 第'..s.conn_attempt..'次'
  log('connect attempt '..s.conn_attempt..' addr '..
   (s.target.address or '')..' type '..tostring(s.addr_type))
  -- Stop our own scan/broadcast residue first: a leftover
  -- advertiser or scan on this band contends for the radio
  -- and reads as a peer connect timeout. Both ops are
  -- allow-error (rc=-22/-16 when nothing was running).
  enqueue(27,0,0,'',nil,function()end,true,
   {timeout=5,on_timeout=function()return true end})
  enqueue(3,0,0,'',nil,function()end,true,
   {timeout=5,on_timeout=function()return true end})
  enqueue(4,0,0,s.target.raw,4,function(rc)
   if rc~=0 then conn_failed(rc,false) end
  end,true,{timeout=12,on_timeout=function()
   conn_failed(-110,true);return true
  end})
 end
 local function handle(e)
  log(string.format('event=%s status=%d a=%04x b=%04x data=%s',names[e.kind] or e.kind,e.status,e.a,e.b,protocol.hex(e.data)))
  if e.generation~=s.generation then return end
  if e.kind==1 and #e.data>=11 then
   local raw=e.data:sub(1,6);local address={}
   for i=6,1,-1 do address[#address+1]=string.format('%02X',raw:byte(i))end
   address=table.concat(address,':')
   local adv=e.data:sub(12,11+e.data:byte(11))
   local name=ad_name(adv)
   local is_bc=ad_bandchat(adv) or name=='BandChat'
   local found
   for _,d in ipairs(s.devices)do if d.address==address then found=d end end
   if not found and #s.devices<24 then found={raw=raw,address=address};s.devices[#s.devices+1]=found end
   -- Scan event layout: address[6], address type, RSSI, ...
   -- client_connect takes only the 6 address bytes (no type
   -- parameter in the firmware entry), so the type is kept
   -- for diagnosis: a random-address peer that never connects
   -- would show here instead of looking like a timeout bug.
   if found then found.name=name or found.name or address;found.bandchat=found.bandchat or is_bc;found.addr_type=e.data:byte(7);found.rssi=e.data:byte(8);if found.rssi>=128 then found.rssi=found.rssi-256 end end
  elseif e.kind==2 and e.status~=0 then fail('扫描启动失败',e.status)
  elseif e.kind==3 then if s.phase=='scanning' or s.phase=='scan_stopping' then s.phase='idle';s.message='扫描结束'end
  elseif e.kind==4 then
   s.link_up=true;trace('e4')
   if s.phase=='connecting' and not s.recovering then
    if is_bandchat_target() then
     start_strategy(1)
    else start_discovery('full') end
   end
  elseif e.kind==5 then
   s.link_up=false;trace('e5')
   if s.recovering then
    -- Expected: our own cleanup disconnect. Keep the target
    -- and let the recovery state machine re-attach/reconnect.
    s.subscribed=false
   elseif not s.disconnect_requested and s.target
     and (s.phase=='connecting' or s.phase=='discovering'
      or s.phase=='subscribing') then
    -- Link dropped mid-handshake: retry instead of going idle
    -- with the target forgotten (beta.9 read as 对方没反应).
    s.queue={};s.op=nil;s.subscribed=false
    if s.phase=='connecting' then conn_failed(-107,false)
    else disc_failed(-107,false) end
   else
    -- beta.27: keep the dropped target so the app can auto-
    -- reconnect to the same friend; notify it once.
    local was_ready=s.phase=='ready'
    if s.target then s.dropped_target=s.target end
    s.phase=s.disconnect_requested and 'disconnecting' or 'idle';s.message='连接已断开';s.queue={};s.op=nil;s.target=nil
    if was_ready and not s.disconnect_requested and s.on_disconnect then
     pcall(s.on_disconnect,s.dropped_target)
    end
    s.write_handle,s.notify_handle,s.read_handle=nil,nil,nil;s.bandchat_handle=nil;s.subscribed=false
    s.control_pending=nil;s.confirmed=nil;s.controls_ready=false;s.control_state='unknown'
   end
  elseif e.kind==6 then trace('e6:'..e.status)
   if e.status==0 then
   local u=uuid(e.data)
   if u and not s.enumerating then services[#services+1]={first=e.a,last=e.b,uuid=u};s.service_count=#services;if u==BANDCHAT_SERVICE then s.bandchat_service=true;s.bandchat_services=s.bandchat_services+1;s.bandchat_range=services[#services] end end end
  elseif e.kind==11 and e.status==0 and #e.data==32 then
   s.attributes=s.attributes+1
   local h=string.unpack('<I2',e.data);local u=uuid(e.data:sub(5,24))
   local kind=e.data:byte(25);local props=string.unpack('<I4',e.data,29)
   -- bttool's type switch at 0x0c4d5744: 0 PRI, 1 SND, 2 INC, 3 CHR, 4 DES.
   if kind==4 and u==0x2902 and (service_for(h)==BANDCHAT_SERVICE or s.bandchat_service) then
    if not s.cccd_handle then s.cccd_handle=h end
   end
   if kind==3 then
    if props&2~=0 and not s.read_handle then s.read_handle=h end
    if service_for(h)==0x1000 then
     if u==0x1001 and props&8~=0 then
      if s.write_handle and s.write_handle~=h then fail('重复的 0x1001 特征');return end
      s.write_handle=h
     elseif u==0x1002 and props&16~=0 then s.notify_handle=h end
    end
    -- BandChat TX is one characteristic: write|write-without-response|notify.
    if service_for(h)==BANDCHAT_SERVICE and u==BANDCHAT_TX then
     s.bandchat_handle=h
     if props&12~=0 then s.write_handle=h end
     if props&16~=0 then s.notify_handle=h end
    end
   end
  elseif e.kind==7 then
   if e.status==0 then s.reads=s.reads+1;s.last_read=protocol.hex(e.data);s.last_read_raw=e.data end
  elseif e.kind==8 and e.status==0 then s.writes=s.writes+1;s.last_ok_at=clock()
  elseif e.kind==10 then trace('e10');s.cccd_verified=true
   s.notifications=s.notifications+1;s.last_ok_at=clock();s.last_notify=protocol.hex(e.data);s.last_notify_text=(e.data:gsub('.',function(c)local b=c:byte();if b>=32 and b<127 then return c end;return '.' end))
   -- test20 chat: raw notification bytes for the frame layer.
   if s.on_notify then s.on_notify(e.data) end
   local n=protocol.notification(e.data)
   if n then
    if n.battery~=nil then s.battery=n.battery end
    if n.adc~=nil then s.adc=n.adc end
   end
  end
  local op=s.op
  if op and op.event==e.kind and (e.kind==12 and e.b==op.seq or e.kind~=12 and (e.kind<7 or e.a==op.a)) then
   -- Discovery emits one callback per service and a zero-UUID completion.
   if e.kind~=6 or e.status~=0 or not uuid(e.data) then
    op.seen=true;op.event_rc=e.status
   end
  end
 end
 function s.tick()
  if s.closed or s.suspended_at then return end
  local r=transport.poll()
  s._connected=r.connected;s._scanning=r.scanning
  if s.disconnect_requested and r.connected==0 and r.scanning==0 then
   s.closed=true;s.phase='closed';s.message='已断开';s.target=nil;s.confirmed=nil;s.controls_ready=false;return
  end
  if r.status==2 then fail('原生 BLE 初始化失败 '..r.error);return end
  if r.dropped>0 then fail('BLE 控制事件丢失 '..r.dropped..'，已请求断开');return end
  if r.notification_skipped and r.notification_skipped~=s.notification_skipped then
   s.notification_skipped=r.notification_skipped
   log('notification samples skipped='..s.notification_skipped)
  end
  if s.phase=='starting' and r.status==1 and r.request==r.ack and not s.op then
   if r.connected~=0 or r.scanning~=0 then
    -- test24 restore: a previous client link/scan survived the
    -- app exit; op 1 attach would refuse -16 and leave closing
    -- set. Drop the old link first (op 10 is checked before
    -- the closing guard), then attach cleanly and reconnect
    -- to the known friend without a second pairing.
    if not s.restore_dropped then
     s.restore_dropped=true
     enqueue(10,0,0,'',nil,function()end,true)
    end
   else
    enqueue(1,0,0,'',nil,function(rc)
     s.phase='idle';s.message=rc==-16 and '已连接（复用会话）' or '原生 BLE 就绪'
    end,true)
    s.phase='attaching'
   end
  end
  if r.completed and s.op and r.completed.seq==s.op.seq then
   s.op.acked=true;s.op.rc=r.completed.rc
   if s.op.cmd==1 and r.completed.rc==0 then s.generation=r.generation end
  end
  for _,e in ipairs(r.events)do handle(e)end
  local op=s.op
  if op and op.acked and (op.rc~=0 or not op.event or op.seen) then
   s.op=nil
   local rc=op.rc~=0 and op.rc or (op.event_rc or 0)
   trace('o'..op.cmd..'='..rc)
   if rc~=0 and not op.allow_error then fail('BLE 操作 '..op.cmd..' 失败',rc);return end
   if op.done then op.done(rc)end
  elseif op and clock()>op.deadline then
   s.op=nil
   if op.on_timeout and op.on_timeout() then
    -- Recovery queued (retry/fallback); fall through to dispatch.
   else
    fail('BLE 操作 '..op.cmd..' 超时',-110,true);return
   end
  end
  if s.closed then return end
  -- beta.10 partial discovery: C4D5 already reported but the
  -- completion callback is missing after 8 s. Enumerate what
  -- we have (fallback handles cover a stalled enumeration)
  -- instead of waiting out the full discovery timeout.
  if s.phase=='discovering' and s.bandchat_service and s.op
    and s.op.cmd==5 and clock()-(s.disc_since or 0)>=8 then
   log('partial discovery: C4D5 seen, completion missing, enumerating')
   s.op=nil;s.queue={};enumerate()
  end
  -- beta.10 recovery state machine (connect/discovery retry).
  if s.recovering and not s.disconnect_requested
    and clock()>=(s.recover_at or 0) then
   if s.recovering=='discover' then
    if not s.op and #s.queue==0 and not transport.pending then
     s.recovering=nil;start_discovery()
    end
   elseif s.recovering=='connect' then
    if clock()>(s.recover_at or 0)+20 then
     s.phase='connecting'
     fail('连接清理超时，请重启手环后重试',-110,true);return
    elseif not s.op and #s.queue==0 and not transport.pending
      and s._connected==0 and s._scanning==0 then
     s.recovering=nil
     -- op1 attach clears the closing flag op10 set; only then
     -- may cleanup/connect ops run again.
     enqueue(1,0,0,'',nil,function(rc)
      if rc==0 then
       s.conn_attempt=s.conn_attempt+1;s.disc_attempt=0
       start_connect()
      elseif s.conn_attempt<3 then
       s.recovering='connect';s.recover_at=clock()+2
       s.phase='connecting';s.stage_code='CONN-R'..(s.conn_attempt+1)
       s.message='清理中，稍后重试'
       enqueue(10,0,0,'',nil,function()end,true,
        {timeout=5,on_timeout=function()return true end})
      else
       s.phase='connecting'
       fail('连接失败，请靠近对方重试',rc,false)
      end
     end,true,{timeout=10,on_timeout=function()
      s.recovering='connect';s.recover_at=clock()+2
      enqueue(10,0,0,'',nil,function()end,true,
       {timeout=5,on_timeout=function()return true end})
      return true
     end})
    end
   end
  end
  if s.control_pending and not transport.pending and (not s.op or s.op.cmd==11 or s.op.cmd==12) then
   local pending=s.control_pending;s.control_pending=nil
   s.op={cmd=pending.cmd,a=s.write_handle,b=0,data=pending.data,event=12,deadline=clock()+60}
   s.op.done=function()
    if not s.control_pending then
     s.confirmed=pending.levels;s.desired={pending.levels[1],pending.levels[2]};s.control_state='idle';s.controls_ready=true
     s.message=pending.cmd==12 and '已停止' or '强度已更新'
    end
   end
   s.op.seq=transport.send(s.op.cmd,s.op.a,0,s.op.data)
  elseif not s.op and not transport.pending and #s.queue>0 then
   s.op=table.remove(s.queue,1);s.op.seq=transport.send(s.op.cmd,s.op.a,s.op.b,s.op.data);s.op.deadline=clock()+(s.op.timeout or 15)
  end
  if s.phase=='starting' and clock()>deadline then fail('原生工作线程启动超时')end
 end
 function s.scan()
  require_state(s.phase=='idle' and not s.op,'请等待当前操作完成')
  s.devices={};s.target=nil;s.selected=1;s.phase='scanning';s.stage_code='SCAN';s.message='扫描 10 秒';enqueue(2)
 end
 function s.connect()
  require_state(s.phase=='idle' and not s.op,'请等待扫描结束')
  local d=require_state(s.devices[s.selected],'请先扫描并选择设备')
  s.target=d;s.notifications=0;s.reads=0;s.writes=0;s.attributes=0;s.read_handle=nil;s.write_handle=nil;s.notify_handle=nil;s.adc=nil;s.battery=nil
  s.controls_ready=false;s.confirmed=nil;s.desired={0,0};s.control_state='unknown';s.control_pending=nil;s.bandchat_service=false;s.bandchat_services=0;s.bandchat_handle=nil;s.subscribed=false;s.service_count=0;s.last_notify_text='';s.cccd_handle=nil;s.sub_attempt=0;s.subscribed_via=nil;s.last_rc=0
  s.conn_attempt=1;s.disc_attempt=0;s.retry_count=0;s.addr_type=d.addr_type
  s.bandchat_range=nil;s.fallback=false;s.sub_timeout=false;s.recovering=nil;s.strategy=0;s.strategy_name='';s.link_up=false;s.trace_str='';s.direct=false;s.cccd_verified=false;s.cccd_read=nil;s.poll_rx=0;s.poll_ok=0;s.poll_fails=0;s.poll_dead=false;s.poll_retry_at=0;s.mailbox_seq=nil;s.last_ok_at=clock();s.arm_done=false;s.arm_state=nil;s.rearming=false
  start_connect()
 end
 function s.read()
  require_state(s.phase=='ready' and not s.op and #s.queue==0,'请等待连接和当前操作完成')
  require_state(s.read_handle,'该设备没有可读特征')
  s.message='正在读取特征';enqueue(7,s.read_handle,0,'',7,function()s.message='读取成功\n'..(s.last_read~='' and s.last_read or '空数据')end)
 end
 function s.write_zero()
  require_state(s.phase=='ready' and not s.op and #s.queue==0,'请等待连接和当前操作完成')
  require_state(s.write_handle,'未找到 0x1001 可写特征')
  require_state(s.target and protocol.variants[s.target.name],'零值写入仅支持 QCPW/QCSW/QCVW')
  s.message='正在写入三条零值命令'
  for _,data in ipairs(protocol.stop())do enqueue(8,s.write_handle,0,data,8)end
  s.queue[#s.queue].done=function()s.message='三条零值命令写入完成'end
 end
 function s.write_text(text)
  require_state(s.phase=='ready' and not s.op and #s.queue==0,'请等待连接和当前操作完成')
  require_state(s.write_handle,'未找到可写特征')
  s.message='正在写入 '..text
  enqueue(8,s.write_handle,0,text,8,function()s.message='写入完成 '..text end)
 end
 -- test20 chat frame write: queued like any op 8, errors reported
 -- to done(rc) instead of failing the session (chat layer retries).
 function s.write_frame(data,done)
  if s.phase~='ready' or not s.write_handle then if done then done(-107)end;return false end
  -- beta.27: a chat write on a silently dead link must time
  -- out bounded and report rc, not fail() the whole session
  -- (default 15 s op timeout closed the transport, after
  -- which nothing could send until app restart).
  enqueue(8,s.write_handle,0,data,8,done,true,
   {timeout=6,on_timeout=function()
     if done then done(-110) end;return true end})
  return true
 end
 function s.close()
  s.closed=true;s.queue={};s.op=nil;s.recovering=nil;s.control_pending=nil;s.controls_ready=false;s.confirmed=nil;s.phase='closed';s.message='已请求停止扫描和断开';transport.close()
 end
 function s.stop_scan()
  if s.phase=='scanning' then s.phase='scan_stopping';enqueue(3)end
 end
 local function require_control()
  require_state(s.phase=='ready' and not s.closed and s.write_handle and s.target and protocol.variants[s.target.name],'设备尚未准备好')
 end
 function s.set_levels(a,b)
  require_control();require_state(s.controls_ready and s.control_state~='stopping','请等待设备停止')
  local frames=protocol.levels(s.target.name,a,b)
  s.desired={a,b};s.control_state='setting'
  s.control_pending={cmd=11,data=table.concat(frames)..table.concat(protocol.stop()),levels={a,b}}
 end
 function s.stop()
  require_control();s.desired={0,0};s.control_state='stopping'
  s.control_pending={cmd=12,data=table.concat(protocol.stop()),levels={0,0}}
 end
 function s.disconnect()
  s.disconnect_requested=true;s.queue={};s.op=nil;s.recovering=nil;s.control_pending=nil;s.controls_ready=false;s.confirmed=nil;s.phase='disconnecting'
  transport.close()
 end
 function s.suspend()
  if s.closed or s.suspended_at then return end
  -- A tap may precede SCREEN_OFF before the next 250 ms UI tick. Hand the
  -- latest batch to native before Lua pauses, including a stop behind an ACK.
  local submit_deadline=clock()+2
  for _=1,64 do
   if not s.control_pending or s.closed then break end
   s.tick()
   if clock()>=submit_deadline then break end
  end
  if s.control_pending then fail('控制指令提交超时，已请求停止并断开');return end
  if s.closed then return end
  transport.suspend();s.suspended_at=clock()
 end
 function s.resume()
  if s.closed or not s.suspended_at then return end
  transport.resume()
  -- Timers measure foreground waiting, not time spent with the Lua VM paused.
  -- Queued native completions are consumed on the first tick after resume.
  local elapsed=math.max(0,clock()-s.suspended_at)
  deadline=deadline+elapsed
  if s.op then s.op.deadline=s.op.deadline+elapsed end
  if s.recover_at then s.recover_at=s.recover_at+elapsed end
  if s.disc_since then s.disc_since=s.disc_since+elapsed end
  s.suspended_at=nil
 end
 M.uuid=uuid;M.ad_name=ad_name
 return s
end
return M
