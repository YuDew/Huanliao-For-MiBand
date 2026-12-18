local Session=dofile('lua/session.lua')
local P=dofile('lua/protocol.lua')
local tests=0
local function check(v,msg)assert(v,msg);tests=tests+1 end
local function fixture()
 local t={pending=nil,seq=0,closed=false,events={},connected=0,scanning=0,generation=0,now=0}
 function t.send(op,a,b,data)t.seq=t.seq+1;t.pending={seq=t.seq,op=op,a=a,b=b,data=data};return t.seq end
 function t.poll()
  local c=t.completed;t.completed=nil;local e=t.events;t.events={}
  return {status=1,error=0,request=t.seq,ack=t.pending and t.seq-1 or t.seq,connected=t.connected,scanning=t.scanning,dropped=t.dropped or 0,notification_skipped=t.notification_skipped or 0,generation=t.generation,events=e,completed=c}
 end
 function t.close()t.closed=true end
 function t.suspend()t.suspended=true end
 function t.resume()t.suspended=false end
 function t.ack(rc)
  assert(t.pending);t.completed=t.pending;t.pending=nil;t.completed.rc=rc or 0
  if t.completed.op==1 and t.completed.rc==0 then t.generation=t.generation+1 end
 end
 function t.event(kind,a,b,data,status,gen)t.events[#t.events+1]={kind=kind,a=a or 0,b=b or 0,data=data or '',status=status or 0,generation=gen or t.generation}end
 local s=Session.new(t,P,nil,function()return t.now end)
 s.tick();t.ack();s.tick();check(s.phase=='idle');return s,t
end
local function u16(u)return string.pack('<I4I2',2,u)..string.rep('\0',14)end
local function u128(u)return string.pack('<I4',16)..P.unhex('FB 34 9B 5F 80 00 00 80 00 10 00 00')..string.pack('<I4',u)end
-- Firmware bttool's actual type switch at 0x0c4d5744: 2=INC, 3=CHR, 4=DES.
local function attr(h,u,props,kind)return string.pack('<I2I2',h,0)..u16(u)..string.pack('<I4I4',kind or 3,props)end
-- beta.10: connect first stops own broadcast/scan residue
-- (op27/op3, allow-error), then sends op4.
local function ack_cleanup(s,t)
 check(t.pending.op==27,'pre-connect stop broadcast residue op27')
 t.ack(-22);s.tick()
 check(t.pending.op==3,'pre-connect stop scan residue op3')
 t.ack();s.tick()
 check(t.pending.op==4,'connect op4 after cleanup')
end
local s,t=fixture()
check(Session.uuid(u16(0x1000))==0x1000)
check(Session.uuid(u128(0x1001))==0x1001)
check(Session.uuid(string.pack('<I4I4',4,0x180f)..string.rep('\0',12))==0x180f)
check(not Session.ad_name('\7\9abc'))
s.scan();s.tick();check(t.pending.op==2);t.ack();s.tick()
t.event(1,0,0,string.char(6,5,4,3,2,1,0,200,0,0,6)..'\5\9QCPW');s.tick()
check(s.devices[1].name=='QCPW' and s.devices[1].address=='01:02:03:04:05:06')
t.event(3);s.tick();check(s.phase=='idle')
s.connect();s.tick();ack_cleanup(s,t);check(t.pending.data==string.char(6,5,4,3,2,1))
-- Completion can arrive before the synchronous request ack.
t.event(4,0,0,string.char(6,5,4,3,2,1));s.tick();check(s.op.cmd==4 and s.op.seen)
t.ack();s.tick();check(t.pending.op==5)
t.event(6,1,7,u16(0x1000));s.tick();check(not s.op.seen)
t.ack();t.event(6,0,0,string.rep('\0',20));s.tick();check(t.pending.op==6 and t.pending.a==1)
for h,kind in ipairs({0,1,2,4,3,3,3})do
 t.ack();t.event(11,h,0,attr(h,h<=5 and 0x1001 or h==6 and 0x1002 or 0x2a19,h<=4 and 26 or h==5 and 8 or h==6 and 16 or 2,kind));s.tick()
 if h<=4 then check(not s.read_handle and not s.write_handle and not s.notify_handle,'Only CHR may bind handles')end
end
check(t.pending.op==9 and t.pending.a==6)
t.ack();t.event(9,6,1);s.tick();check(s.phase=='ready' and s.write_handle==5 and s.read_handle==7)
s.write_zero()
local ok,err=pcall(s.write_zero);check(not ok and err=='请等待连接和当前操作完成' and #s.queue==3)
s.tick()
for i,data in ipairs(P.stop())do
 check(t.pending.op==8 and t.pending.data==data)
 t.ack();s.tick();check(s.op~=nil) -- Ack alone must not count as success.
 t.event(8,5);s.tick()
end
check(s.writes==3 and not s.op)
s.read();s.tick();check(t.pending.op==7 and t.pending.a==7)
t.ack();t.event(7,7,0,'\88');s.tick();check(s.reads==1 and s.message=='读取成功\n58')
t.event(10,6,0,string.rep('\0',12));s.tick();check(s.notifications==1)
local plain=string.char(0x23,0x5a,0xb3,0,0,4,0,0,0,0,0)
local sum=0;for i=1,#plain do sum=sum+plain:byte(i)end
t.notification_skipped=69;t.event(10,6,0,P.encrypt(plain..string.char(sum%256)));s.tick()
check(s.phase=='ready' and not t.closed and s.notification_skipped==69 and s.adc==1024)
s.read();s.tick();t.ack();t.event(7,7,0,'\89');s.tick();check(s.reads==2)
s.write_zero();s.tick()
for _=1,3 do t.ack();t.event(8,5);s.tick()end
check(s.writes==6 and s.phase=='ready' and not t.closed)
-- Preserve an in-flight read across hours with the UI timer stopped.
s.read();s.tick();s.suspend();t.now=3600;s.suspend()
t.ack();t.event(7,7,0,'\90');s.tick()
check(t.suspended and s.reads==2 and not t.closed and t.completed~=nil)
s.resume();s.tick();check(not t.suspended and s.reads==3 and s.phase=='ready' and not s.op)
-- Missing completion still times out after the remaining foreground deadline.
s.read();s.tick();s.suspend();t.now=7200;s.resume();s.tick()
check(s.phase=='ready' and not t.closed and s.op.deadline==7215)
t.ack();t.event(7,7,0,'\91');s.tick();check(s.reads==4)
-- Remote disconnect while asleep must clear handles and cancel queued writes.
s.write_zero();s.tick();s.suspend();t.now=10800;t.event(5);s.resume();s.tick()
check(s.phase=='idle' and not s.op and #s.queue==0 and not s.write_handle and not s.read_handle)
s.close();check(t.closed and s.closed)
local s2,t2=fixture();s2.scan();s2.tick();t2.ack(5);s2.tick();check(s2.phase=='failed' and t2.closed)
local s3,t3=fixture();s3.scan();s3.tick();t3.now=16;s3.tick();check(s3.phase=='failed' and t3.closed)
local asleep,ta=fixture();asleep.scan();asleep.tick();asleep.suspend();ta.now=3600;asleep.resume();ta.now=3616;asleep.tick()
check(asleep.phase=='failed' and ta.closed,'Foreground timeout must still work after resume')
local s4,t4=fixture();t4.dropped=1;s4.tick();check(s4.phase=='failed' and t4.closed)
local s5,t5=fixture();s5.phase='ready'
ok,err=pcall(s5.read);check(not ok and err=='该设备没有可读特征' and #s5.queue==0)
ok,err=pcall(s5.write_zero);check(not ok and err=='未找到 0x1001 可写特征' and #s5.queue==0)
s5.write_handle=5;s5.target={name='unknown'}
ok,err=pcall(s5.write_zero);check(not ok and err=='零值写入仅支持 QCPW/QCSW/QCVW' and #s5.queue==0)
local sc,tc=fixture();sc.phase='ready';sc.target={name='QCPW'};sc.write_handle=5
sc.stop();sc.tick();local seq=tc.pending.seq
check(tc.pending.op==12 and tc.pending.data==table.concat(P.stop()) and not sc.controls_ready)
tc.ack();sc.tick();check(not sc.controls_ready,'ACK must not announce stopped')
tc.event(12,5,seq);sc.tick();check(sc.controls_ready and sc.confirmed[1]==0)
sc.set_levels(10,20);sc.set_levels(30,40);sc.tick()
check(tc.pending.op==11 and tc.pending.data==table.concat(P.levels('QCPW',30,40))..table.concat(P.stop()))
local oldseq=tc.pending.seq;tc.ack();sc.tick();sc.stop();sc.tick();seq=tc.pending.seq
check(tc.pending.op==12 and sc.control_state=='stopping')
local accepted=pcall(sc.set_levels,50,60);check(not accepted)
tc.event(12,5,oldseq,'',-125);sc.tick();check(sc.phase=='ready' and sc.op.seq==seq)
tc.ack();tc.event(12,5,seq);sc.tick();check(sc.control_state=='idle' and sc.confirmed[1]==0 and sc.confirmed[2]==0)
sc.set_levels(100,0);sc.tick();seq=tc.pending.seq;tc.ack();tc.event(12,5,seq);sc.tick()
check(sc.confirmed[1]==100 and sc.confirmed[2]==0)
check(not pcall(sc.set_levels,101,0))
-- A tap followed immediately by screen off must reach native before pausing.
sc.set_levels(30,40);sc.suspend()
check(tc.suspended and tc.pending.op==11 and not sc.control_pending)
seq=tc.pending.seq;tc.ack();tc.event(12,5,seq);sc.resume();sc.tick()
sc.set_levels(70,80);sc.tick();oldseq=tc.pending.seq;sc.stop()
local poll=tc.poll;local polls=0
tc.poll=function()
 polls=polls+1
 if polls==3 then tc.ack()end
 return poll()
end
sc.suspend();seq=tc.pending.seq
check(polls==3 and tc.suspended and tc.pending.op==12 and not sc.control_pending and sc.control_state=='stopping')
tc.poll=poll;tc.ack();tc.event(12,5,oldseq,'',-125);tc.event(12,5,seq);sc.resume();sc.tick()
check(sc.controls_ready and sc.confirmed[1]==0 and sc.confirmed[2]==0)
sc.disconnect();check(tc.closed and sc.phase=='disconnecting');sc.tick();check(sc.closed and sc.phase=='closed')
local blocked,tb=fixture();blocked.phase='ready';blocked.target={name='QCVW'};blocked.write_handle=5;blocked.controls_ready=true
blocked.set_levels(20,30);blocked.tick();blocked.stop();blocked.suspend()
check(blocked.phase=='failed' and tb.closed and not tb.suspended,'Unsubmitted stop must request native shutdown instead of silently pausing')

-- test19 BandChat client: scan name, 128-bit service/TX match,
-- enumerate only the BandChat range, subscribe, write hello, notify.
local function u128raw(hex)return string.pack('<I4',16)..P.unhex(hex) end
local function attr128(h,hex,props,kind)
 return string.pack('<I2I2',h,0)..u128raw(hex)..string.pack('<I4I4',kind or 3,props)
end
local BC_SVC='D5 C4 B3 A2 F1 E0 9D 8C AB 47 F6 E5 D4 C3 B2 A1'
local BC_TX='D6 C4 B3 A2 F1 E0 9D 8C AB 47 F6 E5 D4 C3 B2 A1'
-- beta.13: BandChat always direct known handles (TX62/CCCD63),
-- the beta.11 path that connected. All subscribe forms failing
-- retries the SAME direct strategy on a fresh link (bounded),
-- never UUID/full discovery (beta.12 churn -> CONN-107).
local function fail_forms(sx,tx)
 for i,op in ipairs({8,9,9,8}) do
  check(tx.pending and tx.pending.op==op,'beta.13 direct form '..i)
  local h=tx.pending.a;tx.ack();tx.event(op,h,1,nil,6);sx.tick()
 end
end
local function reconnect_direct(sx,tx)
 check(tx.pending and tx.pending.op==10,'beta.13 cleanup op10')
 tx.ack();sx.tick();tx.now=tx.now+2;sx.tick()
 check(tx.pending and tx.pending.op==1,'beta.13 re-attach op1')
 tx.ack();sx.tick();ack_cleanup(sx,tx)
 tx.event(4,0,0,string.char(6,5,4,3,2,1));sx.tick();tx.ack();sx.tick()
 check(tx.pending and tx.pending.op==8 and tx.pending.a==63
  and sx.strategy==1 and sx.direct and sx.disc_attempt==0,
  'beta.13 reconnect is direct again, zero discovery')
end
local function bc_connect(sx,tx)
 sx.scan();sx.tick();tx.ack();sx.tick()
 tx.event(1,0,0,string.char(6,5,4,3,2,1,0,200,0,0,10)..'\9\9BandChat');sx.tick()
 tx.event(3);sx.tick();sx.connect();sx.tick();ack_cleanup(sx,tx)
 tx.event(4,0,0,string.char(6,5,4,3,2,1));sx.tick();tx.ack();sx.tick()
end

-- beta.25: after CCCD write+read-back, local notify arm runs
-- op9(value62) -> op9(CCCD63) -> CCCD write -> read-back,
-- only then ready. Hardware beta.24: 订write验 收0 with the
-- peer sending 26 notifies, so write alone did not arm the
-- local dispatch.
local function arm_sequence(sx,tx)
 check(tx.pending and tx.pending.op==9 and tx.pending.a==62,'beta.25 arm op9 value')
 tx.ack();tx.event(9,62,1);sx.tick()
 check(tx.pending and tx.pending.op==9 and tx.pending.a==63,'beta.25 arm op9 cccd')
 tx.ack();tx.event(9,63,1);sx.tick()
 check(tx.pending and tx.pending.op==8 and tx.pending.a==63
  and tx.pending.data=='\1\0','beta.25 arm CCCD rewrite')
 tx.ack();tx.event(8,63);sx.tick()
 check(tx.pending and tx.pending.op==7 and tx.pending.a==63,'beta.25 arm read-back')
 tx.ack();tx.event(7,63,0,'\1\0');sx.tick()
end
local sb,tbc=fixture()
sb.scan();sb.tick();check(tbc.pending.op==2);tbc.ack();sb.tick()
tbc.event(1,0,0,string.char(6,5,4,3,2,1,0,200,0,0,10)..'\9\9BandChat');sb.tick()
check(sb.devices[1].name=='BandChat','client scan recognizes BandChat name')
tbc.event(3);sb.tick();check(sb.phase=='idle')
sb.connect();sb.tick();ack_cleanup(sb,tbc);check(tbc.pending.data==string.char(6,5,4,3,2,1))
tbc.event(4,0,0,string.char(6,5,4,3,2,1));sb.tick();tbc.ack();sb.tick()
check(tbc.pending.op==8 and tbc.pending.a==63 and tbc.pending.data=='\1\0','beta.12 direct CCCD write first')
fail_forms(sb,tbc)
check(sb.stage_code=='CONN-R2' and sb.strategy==1,
 'beta.13 subscribe failure retries same direct strategy')
reconnect_direct(sb,tbc)
tbc.ack();tbc.event(8,63);sb.tick()
check(tbc.pending.op==7 and tbc.pending.a==63,'beta.12 CCCD read-back verify')
tbc.ack();tbc.event(7,63,0,'\1\0');sb.tick()
arm_sequence(sb,tbc)
check(sb.phase=='ready' and sb.subscribed and sb.subscribed_via=='write+arm' and sb.cccd_verified and sb.arm_state=='A0/0','beta.25 subscribed via CCCD write+arm, verified, ready')
sb.write_text('hello');sb.tick()
check(tbc.pending.op==8 and tbc.pending.a==62 and tbc.pending.data=='hello','write hello op8 h62')
tbc.ack();tbc.event(8,62);sb.tick()
check(sb.writes==3 and not sb.op,'write completion counted (CCCD write + arm rewrite + hello)')
tbc.event(10,62,0,'BandChat hello');sb.tick()
check(sb.notifications==1 and sb.last_notify_text=='BandChat hello','notify text captured')
sb.disconnect();check(tbc.closed)

-- Subscribe forms on the direct handles: CCCD write, op9(CCCD),
-- op9(value) fail rc6, CCCD write again succeeds + read-back.
local s7,t7=fixture();bc_connect(s7,t7)
check(t7.pending.op==8 and t7.pending.a==63 and t7.pending.data=='\1\0','beta.13 form1 CCCD write')
t7.ack();t7.event(8,63,0,nil,6);s7.tick()
check(t7.pending.op==9 and t7.pending.a==63,'form2 subscribe CCCD after rc6')
t7.ack();t7.event(9,63,1,nil,6);s7.tick()
check(t7.pending.op==9 and t7.pending.a==62,'form3 subscribe value after rc6')
t7.ack();t7.event(9,62,1,nil,6);s7.tick()
check(t7.pending.op==8 and t7.pending.a==63 and t7.pending.data=='\1\0','form4 CCCD write again')
t7.ack();t7.event(8,63);s7.tick()
check(t7.pending.op==7 and t7.pending.a==63,'beta.12 read-back after write')
t7.ack();t7.event(7,63,0,'\1\0');s7.tick()
arm_sequence(s7,t7)
check(s7.phase=='ready' and s7.subscribed and s7.subscribed_via=='write+arm' and s7.cccd_verified,'beta.25 subscribed via CCCD write2+arm, verified')
-- All forms fail on all 3 direct attempts: bounded SUB failure,
-- discovery never attempted.
local s8,t8=fixture();bc_connect(s8,t8)
fail_forms(s8,t8);reconnect_direct(s8,t8)
fail_forms(s8,t8);reconnect_direct(s8,t8)
fail_forms(s8,t8)
check(s8.phase=='failed' and s8.stage_code=='SUB6'
 and s8.disc_attempt==0 and s8.strategy==1
 and s8.message:find('订阅失败',1,true),
 'beta.13 bounded same-strategy subscribe failure')

-- beta.10: connect timeout -> op10 cleanup -> re-attach ->
-- reconnect (bounded), instead of failing the session.
local function bc_scan(sx,tx)
 sx.scan();sx.tick();tx.ack();sx.tick()
 tx.event(1,0,0,string.char(6,5,4,3,2,1,1,200,0,0,10)..'\9\9BandChat');sx.tick()
 check(sx.devices[1].addr_type==1,'beta.10 scan address type captured')
 tx.event(3);sx.tick();sx.connect();sx.tick();ack_cleanup(sx,tx)
end
local s9,t9=fixture();bc_scan(s9,t9)
t9.ack();s9.tick() -- op4 acked, connected event never comes
t9.now=t9.now+13;s9.tick()
check(s9.phase=='connecting' and s9.stage_code=='CONN-R2'
 and s9.retry_count==1,'beta.10 connect timeout schedules retry')
check(t9.pending and t9.pending.op==10,'beta.10 cleanup op10 sent')
t9.ack();s9.tick();t9.now=t9.now+2;s9.tick()
check(t9.pending and t9.pending.op==1,'beta.10 re-attach op1')
t9.ack();s9.tick()
check(s9.conn_attempt==2,'beta.10 second connect attempt')
ack_cleanup(s9,t9)
t9.event(4,0,0,string.char(6,5,4,3,2,1));s9.tick();t9.ack();s9.tick()
check(t9.pending.op==8 and t9.pending.a==63 and s9.disc_attempt==0 and s9.strategy==1,'beta.13 direct again after reconnect')

-- beta.10: three connect timeouts -> friendly CONN-T failure.
local s10,t10=fixture();bc_scan(s10,t10)
for attempt=1,3 do
 t10.ack();s10.tick();t10.now=t10.now+13;s10.tick()
 if attempt<3 then
  check(t10.pending.op==10,'beta.10 cleanup attempt '..attempt)
  t10.ack();s10.tick();t10.now=t10.now+2;s10.tick()
  check(t10.pending.op==1,'beta.10 re-attach attempt '..attempt)
  t10.ack();s10.tick();ack_cleanup(s10,t10)
 end
end
check(s10.phase=='failed' and s10.stage_code=='CONN-T'
 and s10.message:find('连接超时',1,true),'beta.10 final CONN-T stage')

-- beta.13: connect op itself errors -> same-strategy bounded
-- retry, direct again on the fresh link.
local s11,t11=fixture();bc_scan(s11,t11)
t11.ack(6);s11.tick()
check(s11.stage_code=='CONN-R2' and s11.retry_count==1,
 'beta.13 connect error schedules same-strategy retry')
reconnect_direct(s11,t11)
t11.ack();t11.event(8,63);s11.tick()
t11.ack();t11.event(7,63,0,'\1\0');s11.tick()
arm_sequence(s11,t11)
check(s11.phase=='ready' and s11.cccd_verified,'beta.13 ready after connect retry')


-- beta.11: direct known handles succeed -> ready with no
-- discovery at all (the beta.10 DISC-107/-110 walk skipped).
local s14,t14=fixture();bc_scan(s14,t14)
t14.event(4,0,0,string.char(6,5,4,3,2,1));s14.tick();t14.ack();s14.tick()
check(t14.pending.op==8 and t14.pending.a==63 and s14.direct,
 'beta.12 direct CCCD write h63')
t14.ack();t14.event(8,63);s14.tick()
check(t14.pending.op==7 and t14.pending.a==63,'beta.12 direct read-back')
t14.ack();t14.event(7,63,0,'\1\0');s14.tick()
arm_sequence(s14,t14)
check(s14.phase=='ready' and s14.write_handle==62 and s14.disc_attempt==0
 and s14.cccd_verified and s14.subscribed_via=='write+arm',
 'beta.25 direct ready verified+armed, zero discovery')
-- beta.13: no pairing-layer strategy escalation exists; the
-- direct link is pinned (beta.12 escalate -> CONN-107).
check(s14.escalate_strategy==nil and s14.strategy==1,
 'beta.13 no escalate_strategy, direct pinned')
check(s14.trace_str:find('DIR',1,true),'beta.11 trace recorded')
-- Link drop during direct subscribe reconnects into the same
-- direct strategy (beta.13), never discovery.
local s15,t15=fixture();bc_scan(s15,t15)
t15.event(4,0,0,string.char(6,5,4,3,2,1));s15.tick();t15.ack();s15.tick()
t15.event(5,0,0,string.char(6,5,4,3,2,1));s15.tick()
check(s15.stage_code=='CONN-R2','beta.11 drop during direct schedules reconnect')
t15.ack();s15.tick()
check(t15.pending and t15.pending.op==10,'beta.11 cleanup op10')
t15.ack();s15.tick();t15.now=t15.now+2;s15.tick()
check(t15.pending and t15.pending.op==1,'beta.11 re-attach')
t15.ack();s15.tick();ack_cleanup(s15,t15)
t15.event(4,0,0,string.char(6,5,4,3,2,1));s15.tick();t15.ack();s15.tick()
check(t15.pending.op==8 and t15.pending.a==63 and s15.strategy==1
 and s15.disc_attempt==0,'beta.13 reconnect direct again')


-- beta.12: subscribe form reports success but CCCD reads
-- back 00 00 (beta.11 one-way shape) -> false success exposed,
-- next form tried; read-back timeout -> ready but unverified.
local s16,t16=fixture();bc_scan(s16,t16)
t16.event(4,0,0,string.char(6,5,4,3,2,1));s16.tick();t16.ack();s16.tick()
check(t16.pending.op==8 and t16.pending.a==63,'beta.12 false-success CCCD write')
t16.ack();t16.event(8,63);s16.tick()
check(t16.pending.op==7,'beta.12 false-success read-back')
t16.ack();t16.event(7,63,0,'\0\0');s16.tick()
check(s16.phase=='subscribing' and t16.pending.op==9 and t16.pending.a==63,
 'beta.12 CCCD 00 exposes false success, next form')
t16.ack();t16.event(9,63,1);s16.tick()
check(t16.pending.op==7,'beta.12 read-back after op9')
t16.now=t16.now+5;s16.tick()
check(s16.phase=='ready' and not s16.cccd_verified
 and s16.subscribed_via=='cccd','beta.12 read-back timeout ready unverified')
t16.event(10,62,0,'x');s16.tick()
check(s16.cccd_verified,'beta.12 first notify verifies subscription')

-- beta.25: PAIR-T re-arm on the same ready link re-runs the
-- arm sequence without reconnect/discovery.
check(s14.rearm(),'beta.25 rearm accepted on ready link')
s14.tick();arm_sequence(s14,t14)
check(s14.phase=='ready' and s14.rearm_count==1 and not s14.rearming
 and s14.disc_attempt==0,'beta.25 rearm done, same link')
check(not s8.rearm(),'beta.25 rearm refused when not ready')

-- beta.26 mailbox poll on the ready direct link (s14):
-- empty mailbox, accept frame pull, seq dedupe, and the
-- 3-failure stop that keeps an old resident (no read reply
-- path) from wedging the queue.
local polled={}
s14.on_notify=function(data)polled[#polled+1]=data end
check(s14.poll_mailbox(),'beta.26 poll accepted on ready link')
s14.tick()
check(t14.pending and t14.pending.op==7 and t14.pending.a==62,
 'beta.26 poll reads TX h62')
t14.ack();t14.event(7,62,0,'BM\0\0');s14.tick()
check(s14.poll_ok==1 and s14.poll_rx==0 and #polled==0,
 'beta.26 empty mailbox ok, no frame fed')
local accept='BC\5\0\0\1abc\0'
check(s14.poll_mailbox(),'beta.26 second poll')
s14.tick();t14.ack()
t14.event(7,62,0,'BM\1'..string.char(#accept)..accept);s14.tick()
check(s14.poll_rx==1 and polled[1]==accept,
 'beta.26 accept frame pulled by poll, fed to chat')
check(s14.poll_mailbox(),'beta.26 third poll')
s14.tick();t14.ack()
t14.event(7,62,0,'BM\1'..string.char(#accept)..accept);s14.tick()
check(s14.poll_rx==1 and #polled==1,'beta.26 same seq deduped')
for i=1,3 do
 check(s14.poll_mailbox(),'beta.26 failing poll '..i)
 s14.tick();t14.ack();t14.now=t14.now+4;s14.tick()
end
check(s14.poll_dead and s14.poll_fails==3,
 'beta.26 poll stops after 3 read timeouts')
check(not s14.poll_mailbox(),'beta.26 dead poll stays stopped')
check(s14.phase=='ready','beta.26 poll failures never fail session')
check(not s8.poll_mailbox(),'beta.26 poll refused when not ready')


-- beta.27: poll cooldown revives, chat write timeout is
-- bounded (session survives), ready disconnect notifies and
-- keeps the dropped target for auto-reconnect.
t14.now=t14.now+21
check(s14.poll_mailbox(),'beta.27 poll revives after cooldown')
s14.tick();t14.ack();t14.event(7,62,0,'BM\2\0');s14.tick()
check(not s14.poll_dead and s14.poll_fails==0,'beta.27 poll alive again')
local write_rc=nil
check(s14.write_frame('BC-test',function(rc)write_rc=rc end),
 'beta.27 write_frame queued')
s14.tick();t14.ack();t14.now=t14.now+7;s14.tick()
check(write_rc==-110 and s14.phase=='ready' and not t14.closed,
 'beta.27 write timeout bounded, session survives')
local dropped=nil
s14.on_disconnect=function(tgt)dropped=tgt end
t14.event(5);s14.tick()
check(s14.phase=='idle' and dropped~=nil
 and s14.dropped_target==dropped,
 'beta.27 ready disconnect notifies, target kept')

print('BLE session: '..tests..' assertions passed')
