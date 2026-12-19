#include "abi.h" /* q66: staged abi-q66.h as abi.h by build.py */
/* Band 11 (q66, 4.100.211) bridge, based on beta.33 bridge.c.
   Deltas are marked q66: scan params/payload, connect addr-type,
   get_attribute conversion, instance+0xcc, stock cb/opaque/sentinel
   RAM addresses, adv params type at +6, umem bounds, app/widget
   framework layout. Connection path pinned as beta.33: direct
   TX h62/CCCD h63, CCCD write+readback+local arm, mailbox poll. */
#include "o66_native.h"
#define MAGIC 0x36424c45u
#define VERSION 0x00010004u
#define COUNT 16u
#define LIMIT 514u
/* Shared layout is an explicit wire ABI; all mutable storage is owned Umem. */
typedef struct { uint32_t type,status,a,b,length,generation; uint8_t data[520]; } Event;
typedef struct { volatile uint32_t sequence; Event event; } Notification;
typedef struct {
 o66_mailbox box;
 uint32_t magic,version,image_size,image_crc;
 volatile uint32_t status,error,request,ack,command,a,b,length;
 uint8_t data[516];
 volatile uint32_t heartbeat,closing,connected,scanning,head,tail,dropped,generation,ack_generation;
 volatile uint32_t ack_error;
 volatile uint32_t notify_head,notify_dropped,notify_lock;
 volatile uint32_t ui_suspended;
 uint32_t control_seq,control_handle,control_count,control_pos;
 volatile uint32_t control_waiting;
 uint32_t control_inflight_seq,control_inflight_handle;
 volatile uint32_t control_done,control_result;
 uint32_t control_ticks,control_armed,control_shutdown,control_stop;
 uint8_t control_frames[36],stop_frames[36];
 /* P2b GATT-server test state. Read by Lua through transport.peek() at
    State+776; the layout is part of the Lua ABI (see lua/p2b_main.lua). */
 struct {
  /* test12: short_rc/builder_rc/handle_base are repurposed (Track B
     never runs short/builder): cleanup_rc (IPC 129 result, signed),
     old_reg_obj (previous resident registration cleaned at op 28),
     foreign_count (GATT events whose reg != current reg_obj). */
  volatile uint32_t enable_rc, short_rc, builder_rc, ipc68_rc;
  volatile uint32_t adv_ptr, cb_event, cb_status, record, handle_base, adv_running, step;
  void *elements, *pristine, *svc, *params, *adv;
  volatile uint32_t opaque;
  /* P2b Track B (test5): IPC 128 register / IPC 132 start state. The
     Lua block grows from 17 to 21 words (see lua/p2b_main.lua). */
  volatile uint32_t reg_rc, reg_obj, start_rc, reg_slot;
  /* P2b test6: the Lua block grows from 21 to 23 words. heap_opaque
     is the mm_malloc block variant A passes as the IPC 67 opaque
     (0 until allocated); adv_variant is which adv op ran last (0 none,
     26 = op 26 Umem opaque, 30 = op 30 mm_malloc opaque). CORRECTION
     (P2B-IPC67-CRASH2.md §2): mm_malloc allocates from the Umem heap,
     so heap_opaque is Umem, not SRAM — test6 A was a null test for H2.
     P2b test7: the Lua block grows from 23 to 24 words. sram_opaque
     is the SRAM-heap block variant A' passes as the IPC 67 opaque
     (0 until op 31 prepares it); adv_variant 32 = op 32. */
  volatile uint32_t heap_opaque, adv_variant, sram_opaque;
  /* P2b test8: adv_variant 33 = op 33 (variant A'', stock-static
     opaque 0x20083a0c, P2B-IPC67-CRASH3.md §7.1). No new State word:
     the opaque is a constant, not an allocation. */
  /* P2b test9 (P2B-IPC67-CRASH4.md §4.3/§6.1): 4 new words out of
     the pad, pad 152 -> 136, sizeof(State) stays 18872. The Lua
     block grows from 24 to 28 words (see lua/p2b_main.lua).
     started: set only by a successful op 29 (IPC 132 start);
     survives op 27 (stop) by design — the service is still
     started bluetoothd-side after a stop, and op 29 must not
     re-send IPC 132. Cleared only by a fresh State (reboot /
     reinstall). start_fail_idx: 0xFFFFFFFF on a fresh-start
     failure (start_worker is an opaque firmware function and does
     not expose which element's reply was nonzero, so the index
     is unknowable here — unknown, not a guess). alive_node /
     alive_head: last op 34 (adv alive) reading of N =
     *(adv_ptr+8) and the SAL advertiser-list first node
     [0x200bd9c0] (test9e semantics; test9 recorded [0x200bd9bc],
     which is sentinel.prev = last node — see srv_adv_alive).
     P2b test9e: 4 more diag words out of the pad, pad 136 -> 120,
     Lua block 28 -> 32 words. alive_srv: S = *(N+8). alive_last:
     sentinel.prev [0x200bd9bc] (last node, or the sentinel itself
     when the list is empty). alive_id: adv id byte [N+0xc]
     (slot+1, so 2 means another advertiser holds slot 0).
     alive_timer: [N+0x1c] 1 s start-timer handle. */
  volatile uint32_t started, start_fail_idx, alive_node, alive_head;
  volatile uint32_t alive_srv, alive_last, alive_id, alive_timer;
  /* P2b test13 event-path diagnostics (words 33-39, ex-test9f
     diag): diag_gate=evt_total (every handler entry), diag_hci_if=
     last_evt (1 conn 2 disc 3 read 4 write), diag_mgr_en=instance,
     diag_bitmap=[instance+0xcc] list head, diag_list=first reg_obj
     in that list, diag_cb1=[reg_obj+8] bluetoothd object,
     diag_opq0=cb_table. Snapshot by srv_diag_snapshot at register/
     start/adv/alive/notify. test12 photo: phone connected+write
     ATT-ok yet c0 d0 peer0 foreign0 — one photo must now show
     whether our reg_obj is in the dispatcher list at all. */
  volatile uint32_t diag_gate, diag_hci_if, diag_mgr_en, diag_bitmap;
  volatile uint32_t diag_list, diag_cb1, diag_opq0;
  /* P2b test10 GATT receive/notify diagnostics (words 40-61, pad
     52 -> 4; srv block stays 62 words, sizeof(State) 18872).
     Written by the dispatcher handlers (write/read/connect/
     disconnect) running in the socket task, read by Lua through
     transport.peek. Handlers only copy + count, never call Lua.
     rx_data holds the first 32 bytes of the last write; rx_len is
     the raw length the dispatcher reported (untrusted, may exceed
     32). conn_state_read packs conn_state (bits 0-7) and
     read_count (bits 8-15). cb_table is our copy of the stock
     callback table 0x20083780 with connect/disconnect wrapped;
     cb_orig_* are the stock slots we chain to (0 = none). */
  volatile uint32_t rx_count, rx_len, rx_handle, rx_arg;
  volatile uint32_t rx_peer0, rx_peer1;
  uint8_t rx_data[32];
  volatile uint32_t conn_count, disc_count, conn_state_read;
  volatile uint32_t notify_rc, notify_count;
  void *cb_table;
  volatile uint32_t cb_orig_conn, cb_orig_disc;
  /* P2b test11 diagnostics (word 62, the old pad): packed event
     counters so one photo discriminates where a phone write /
     subscribe / read stopped. Bits 0-7 cccd_count (write handler
     fired with handle==2), 8-15 cccd_val (first CCCD byte, 1 =
     subscribed), 16-23 other_write_count (handle neither 1 nor
     2 — e.g. an absolute handle if bluetoothd sends those),
     24-31 last_read_handle. rx_count/rx_handle still record
     every write, so rx_handle shows the raw handle value the
     dispatcher matched. */
  volatile uint32_t diag2;
 } srv;
 Event events[COUNT];
 void *instance,*client,*scan;
 uint32_t thread, scan_cb[4], gatt_cb[13];
 volatile uint32_t event_lock;
 struct { uint8_t address[6]; uint16_t used; uint32_t hash; } seen[24];
 Notification notifications[COUNT];
 /* P2b test21 app-injection diagnostics, read by Lua through
    transport.peek(18872, 12): state (0 none, 1 registered,
    2 registered+patched), id, register rc, patch result
    (0 not tried, 1 patched, 2 no page found), desc object,
    page object, id counter before/after, app open count,
    last luapp_on_create rc, desc+0x30, desc+0x34 raw words.
    Appended after notifications so every earlier offset is
    unchanged; sizeof(State) grows 18872 -> 18920. */
 struct {
  volatile uint32_t state,id,rc,patch,desc,page,counter_before,counter_after;
  volatile uint32_t open_count,lua_rc,desc30,desc34;
  /* test23: handler stage (1 entry, 2 obj+init+prepare+size,
     3 opening shell via miwear_lua_run, 4 lua_run returned)
     and the page object, so a black screen without reboot is
     still localizable from the installer. */
  volatile uint32_t stage,obj;
 } app;
 /* beta.16 widget probe diagnostics, read by Lua through
    transport.peek(18928, 4): state (0 none, 1 registered),
    rc, descriptor pointer, framework widget total after.
    Appended after app so every earlier offset is unchanged;
    sizeof(State) grows 18928 -> 18944. */
 struct {
  volatile uint32_t state,rc,desc,total;
 } widget;
 /* beta.26 mailbox (poll fallback for the broken notify
    dispatch, PAIR-T through beta.25: CCCD verified, arm A9/9,
    still receive 0). op37 stores the latest chat frame here
    BEFORE the notify attempt; the TX read handler replies to
    a client read of h62 with 'BM' + seq + len + frame via
    send_response, so the connecting band can pull accept /
    ack / message frames by polling read. Stop-and-wait chat
    pacing means only the latest frame is ever outstanding in
    this direction, so a latest-only mailbox loses nothing.
    Appended after widget; sizeof(State) grows 18944 -> 18992.
    Lua peeks seq/len/resp_count/resp_rc at State+18944. */
 struct {
  volatile uint32_t seq,len,resp_count,resp_rc;
  uint8_t data[32];
 } mailbox;
 /* q66: app/widget Lua runctx slots for destroy cleanup.
    Appended after mailbox; sizeof(State) grows 18992 -> 19000.
    Lua peek offsets unchanged. */
 struct {
  volatile uint32_t app_runctx, widget_runctx;
 } lua;
} State;
_Static_assert(offsetof(State,heartbeat)==596,"heartbeat ABI");
_Static_assert(offsetof(State,events)==1024,"event ABI");
_Static_assert(sizeof(Event)==544,"event size");
_Static_assert(offsetof(State,notify_head)==636,"notification counters ABI");
_Static_assert(offsetof(State,ui_suspended)==648,"UI suspend ABI");
_Static_assert(offsetof(State,control_frames)==704,"control batch ABI");
_Static_assert(offsetof(State,srv)==776,"server state ABI");
_Static_assert(offsetof(State,notifications)==10104,"notification buffer ABI");
_Static_assert(sizeof(Notification)==548,"notification slot ABI");
_Static_assert(offsetof(State,app)==18872,"app state ABI");
_Static_assert(offsetof(State,widget)==18928,"widget state ABI");
_Static_assert(offsetof(State,mailbox)==18944,"mailbox state ABI");
_Static_assert(sizeof(State)==19000,"state size ABI");
extern State *ble_state(void);
static void copy(void *d,const void *s,uint32_t n) { uint8_t *a=d; const uint8_t *b=s; while(n--) *a++=*b++; }
static void zero(void *d,uint32_t n) { uint8_t *a=d;while(n--) *a++=0; }
void __aeabi_memclr4(void *d,uint32_t n) { zero(d,n); }
void __aeabi_memclr(void *d,uint32_t n) { zero(d,n); }
static uint32_t crc(const void *p,uint32_t n) {
 const uint8_t *b=p;uint32_t c=~0u;while(n--) {c^=*b++;for(int i=0;i<8;i++)c=(c>>1)^(0xedb88320u&-(c&1));}return ~c;
}
static uint32_t load(volatile uint32_t *p) { return __atomic_load_n(p,__ATOMIC_ACQUIRE); }
static void save(volatile uint32_t *p,uint32_t v) { __atomic_store_n(p,v,__ATOMIC_RELEASE); }
/* Callback producers never wait for a lock held by a preempted lower-priority task. */
static void event(uint32_t type,uint32_t status,uint32_t a,uint32_t b,const void *data,uint32_t n) {
 State *s=ble_state();
 if(__atomic_exchange_n(&s->event_lock,1,__ATOMIC_ACQUIRE)) {__atomic_fetch_add(&s->dropped,1,__ATOMIC_RELAXED);return;}
 uint32_t h=load(&s->head),t=load(&s->tail);
 if(h-t>=COUNT || n>LIMIT) __atomic_fetch_add(&s->dropped,1,__ATOMIC_RELAXED);
 else {
  Event *e=&s->events[h%COUNT];e->type=type;e->status=status;e->a=a;e->b=b;e->length=n;e->generation=load(&s->generation);
  if(n)copy(e->data,data,n);save(&s->head,h+1);
 }
 save(&s->event_lock,0);
}
static void on_scan(void *cookie,const uint8_t *p) {
 (void)cookie;State *s=ble_state();if(load(&s->scanning)!=2 || load(&s->closing))return;
 /* q66 payload header is 12 bytes (extra unknown byte at p[11],
    AD at p+12, length still p[10]); normalize to the beta.33
    11-byte header so Lua parsing is unchanged. */
 uint8_t norm[11+255];
 uint32_t adlen=p[10];
 copy(norm,p,11);copy(norm+11,p+12,adlen);
 p=norm;
 uint32_t n=11u+adlen,hash=crc(p+8,n-8);int slot=-1;
 for(int i=0;i<24;i++) {
  if(!s->seen[i].used) {if(slot<0)slot=i;continue;}
  int same=1;for(int j=0;j<6;j++)if(s->seen[i].address[j]!=p[j])same=0;
  if(same) {if(s->seen[i].hash==hash)return;slot=i;break;}
 }
 if(slot<0)return;
 if(slot>=0) {copy(s->seen[slot].address,p,6);s->seen[slot].hash=hash;s->seen[slot].used=1;}
 event(1,0,0,0,p,n);
}
static void on_scan_started(void *cookie,uint8_t status) {
 State *s=ble_state();(void)cookie;save(&s->scanning,status?0:2);
 /* q66: firmware frees the cookie after a failed start. */
 if(status)s->scan=0;
 event(2,status,0,0,0,0);
}
static void on_scan_stopped(void *cookie) {
 State *s=ble_state();(void)cookie;save(&s->scanning,0);
 s->scan=0; /* q66: firmware frees the cookie after this callback */
 event(3,0,0,0,0,0);
 /* Firmware frees this cookie AFTER this callback (0x0c4c8388). */
}
static void on_connected(void *c,const uint8_t *address) {
 (void)c;save(&ble_state()->connected,2);event(4,0,0,0,address,6);
}
static void on_disconnected(void *c,const uint8_t *address) {
 (void)c;save(&ble_state()->connected,0);event(5,0,0,0,address,6);
}
static void on_discovered(void *c,uint8_t status,const uint8_t *uuid,uint16_t first,uint16_t last) {
 (void)c;event(6,status,first,last,uuid,uuid?20:0);
}
static void on_read(void *c,uint8_t status,uint16_t handle,const void *data,uint16_t length) {
 (void)c;event(7,status,handle,0,data,length);
}
static void on_write(void *c,uint8_t status,uint16_t handle) {
 (void)c;State *s=ble_state();event(8,status,handle,0,0,0);
 if(load(&s->control_waiting) && handle==s->control_inflight_handle) {
  save(&s->control_result,status);save(&s->control_done,1);
 }
}
static void on_subscribed(void *c,uint8_t status,uint16_t handle,uint8_t enabled) { (void)c;event(9,status,handle,enabled,0,0); }
static void on_notify(void *c,uint16_t handle,const void *data,uint16_t length) {
 (void)c;State *s=ble_state();
 /* Notifications are a bounded recent-history stream, not control completions.
    Never contend with the control queue or overwrite a slot without a sequence
    change: Lua may be reading this buffer across several shell invocations. */
 if(length>LIMIT) {__atomic_fetch_add(&s->notify_dropped,1,__ATOMIC_RELAXED);return;}
 if(__atomic_exchange_n(&s->notify_lock,1,__ATOMIC_ACQUIRE)) {
  __atomic_fetch_add(&s->notify_dropped,1,__ATOMIC_RELAXED);return;
 }
 uint32_t h=load(&s->notify_head),seq=(h+1)*2;
 Notification *slot=&s->notifications[h%COUNT];
 /* Full barrier after marking busy, before changing any payload word. */
 __atomic_store_n(&slot->sequence,seq|1,__ATOMIC_SEQ_CST);
 Event *e=&slot->event;
 e->type=10;e->status=0;e->a=handle;e->b=0;e->length=length;e->generation=load(&s->generation);
 if(length)copy(e->data,data,length);
 save(&slot->sequence,seq);save(&s->notify_head,h+1);save(&s->notify_lock,0);
}
static int stop_scan(State *s) {
 if(load(&s->scanning)!=2)return 0;
 save(&s->scanning,3);int rc=scan_stop(s->instance,s->scan);
 if(rc)save(&s->scanning,2);return rc;
}
static int close_link(State *s) {
 int rc=stop_scan(s);uint32_t c=load(&s->connected);
 if(c==1 || c==2) {save(&s->connected,3);int r=client_disconnect(s->client);if(r)save(&s->connected,c);if(!rc)rc=r;}
 return rc;
}
static void control_finish(State *s,int rc) {
 event(12,(uint32_t)rc,s->control_handle,s->control_seq,0,0);
 if((!rc && s->control_stop) || s->control_shutdown)s->control_armed=0;
 if(rc)save(&s->error,(uint32_t)rc);
 s->control_count=0;
}
static void control_begin(State *s,uint32_t seq,uint32_t handle,const uint8_t *frames,uint32_t count,uint32_t stop) {
 if(s->control_count)event(12,(uint32_t)-125,s->control_handle,s->control_seq,0,0);
 s->control_seq=seq;s->control_handle=handle;s->control_pos=0;s->control_count=count;s->control_stop=stop;
 copy(s->control_frames,frames,count*12);
 /* An earlier write may still be on air. Its callback is consumed before the
    replacement starts; its sequence cannot complete the replacement batch. */
}
static void control_tick(State *s) {
 if(load(&s->connected)!=2) {
  if(s->control_count)control_finish(s,-107);
  save(&s->control_waiting,0);save(&s->control_done,0);s->control_armed=0;s->control_shutdown=0;return;
 }
 if(load(&s->control_waiting)) {
  if(!load(&s->control_done)) {
   if(++s->control_ticks<150)return;
   control_finish(s,-110);s->control_armed=0;save(&s->closing,1);
   save(&s->control_waiting,0);return;
  }
  int rc=(int)load(&s->control_result);
  save(&s->control_done,0);save(&s->control_waiting,0);
  if(s->control_inflight_seq==s->control_seq && s->control_count) {
   if(rc) {control_finish(s,rc);save(&s->closing,1);return;}
   ++s->control_pos;
  }
 }
 if(!s->control_count)return;
 if(s->control_pos==s->control_count) {control_finish(s,0);return;}
 s->control_ticks=0;s->control_inflight_seq=s->control_seq;s->control_inflight_handle=s->control_handle;
 save(&s->control_done,0);save(&s->control_waiting,1);
 int rc=write_request(s->client,(uint16_t)s->control_handle,s->control_frames+s->control_pos*12,12);
 if(rc) {save(&s->control_result,(uint32_t)rc);save(&s->control_done,1);}
}
/* BandChat GATT service (P2b test). UUIDs are 128-bit, stored little-endian:
   service a1b2c3d4-e5f6-47ab-8c9d-e0f1a2b3c4d5, TX characteristic
   a2b3c4d5-e5f6-47ab-8c9d-e0f1a2b3c4d5 (write | notify), CCCD 0x2902.
   Element layout (56 bytes each, P2B-UNICORN.md section 2): +0 u16 handle
   offset, +4 u8 type (0x10 characteristic, 2 descriptor), +8 16-byte UUID,
   +0x18 u8 attribute flags, +0x1c/+0x20 u16 properties. */
static const uint8_t SRV_UUID[16]={0xd5,0xc4,0xb3,0xa2,0xf1,0xe0,0x9d,0x8c,0xab,0x47,0xf6,0xe5,0xd4,0xc3,0xb2,0xa1};
static const uint8_t TX_UUID[16]={0xd6,0xc4,0xb3,0xa2,0xf1,0xe0,0x9d,0x8c,0xab,0x47,0xf6,0xe5,0xd4,0xc3,0xb2,0xa1};
static const uint8_t CCCD_UUID[16]={0x02,0x29,0x00,0x00,0x00,0x00,0x10,0x00,0x80,0x00,0x00,0x80,0x5f,0x9b,0x34,0xfb};
/* Advertising packet: flags (LE general discoverable, no BR/EDR) + complete
   128-bit service UUID list + short local name "BandChat". */
static const uint8_t ADV_PACKET[31]={0x02,0x01,0x06,0x11,0x07,0xd5,0xc4,0xb3,0xa2,0xf1,0xe0,0x9d,0x8c,0xab,0x47,0xf6,0xe5,0xd4,0xc3,0xb2,0xa1,0x09,0x09,'B','a','n','d','C','h','a','t'};
static void srv_elem(uint8_t *e,uint16_t off,uint8_t type,const uint8_t *uuid,uint8_t attr,uint16_t props) {
 zero(e,56);
 e[0]=(uint8_t)off;e[1]=(uint8_t)(off>>8);e[4]=type;
 copy(e+8,uuid,16);
 e[0x18]=attr;
 e[0x1c]=(uint8_t)props;e[0x1d]=(uint8_t)(props>>8);
 e[0x20]=(uint8_t)props;e[0x21]=(uint8_t)(props>>8);
}
static void server_cb(uint32_t ev,uint32_t st) {
 State *s=ble_state();
 save(&s->srv.cb_event,ev);save(&s->srv.cb_status,st);
}
/* P2b test10 GATT handlers (Track B dispatcher 0x0c4c8db4,
   P2B-WRITE-PATH.md §1): event 278 write calls the element +0x2c
   handler as fn(reg_obj, peer_ptr, handle_offset, data, len, arg)
   with len/arg on the stack; event 277 read calls element +0x28
   as fn(reg_obj, peer_ptr, handle_offset, word44); events 272/273
   connect/disconnect call callback-table +4/+8 as
   fn(reg_obj, peer_ptr). peer_ptr points at 6 peer-address bytes
   in the envelope (env+0x3c). These run in the socket task, NOT
   the worker or Lua task: copy + count only, no malloc, no Lua,
   no logging. Lua polls the srv block and displays. The write
   length is untrusted (dispatcher does no validation): record it
   raw, copy at most 32 bytes. */
static void srv_note_evt(State *s,uint32_t code) {
 __atomic_fetch_add(&s->srv.diag_gate,1,__ATOMIC_RELEASE);
 save(&s->srv.diag_hci_if,code);
}
static void srv_note_reg(State *s,const void *reg) {
 /* test12: an event for a foreign (stale duplicate) registration
    still records peer/counts so the display cannot silently miss a
    live link, but is counted separately for diagnosis. */
 if((uint32_t)(uintptr_t)reg!=load(&s->srv.reg_obj))
  __atomic_fetch_add(&s->srv.handle_base,1,__ATOMIC_RELEASE);
}
static void srv_record_peer(State *s,const void *peer) {
 if(!peer)return;
 uint32_t w0=0,w1=0;
 copy(&w0,peer,4);copy(&w1,(const uint8_t *)peer+4,2);
 save(&s->srv.rx_peer0,w0);save(&s->srv.rx_peer1,w1);
}
static void srv_write_handler(void *reg,const void *peer,uint32_t handle,
                              const void *data,uint32_t len,uint32_t arg) {
 State *s=ble_state();srv_note_evt(s,4);srv_note_reg(s,reg);
 srv_record_peer(s,peer);
 save(&s->srv.rx_len,len);
 save(&s->srv.rx_handle,handle);
 save(&s->srv.rx_arg,arg);
 zero(s->srv.rx_data,32);
 if(data && len)copy(s->srv.rx_data,data,len<32?len:32);
 __atomic_fetch_add(&s->srv.rx_count,1,__ATOMIC_RELEASE);
 /* test11: classify by handle. 1 = TX write, 2 = CCCD subscribe
    write, anything else is counted separately — if bluetoothd
    sent absolute handles the dispatcher would not have matched
    our offsets at all, so a nonzero other count with rx_handle
    showing the value is the discriminator. */
 uint32_t d=load(&s->srv.diag2);
 if(handle==2) {
  uint32_t v=(data && len)?*(const uint8_t *)data:0;
  d=(d&~0xffffu)|(((d&0xffu)+1u)&0xffu)|((v&0xffu)<<8);
 } else if(handle!=1) {
  d=(d&~0xff0000u)|((((d>>16)&0xffu)+1u&0xffu)<<16);
 }
 save(&s->srv.diag2,d);
}
static void srv_read_handler(void *reg,const void *peer,uint32_t handle,
                             uint32_t arg) {
 State *s=ble_state();srv_note_evt(s,3);srv_note_reg(s,reg);
 srv_record_peer(s,peer);
 uint32_t v=load(&s->srv.conn_state_read);
 save(&s->srv.conn_state_read,(v&0xffu)|(((v>>8)+1&0xffu)<<8));
 uint32_t d=load(&s->srv.diag2);
 save(&s->srv.diag2,(d&0xffffffu)|((handle&0xffu)<<24));
 /* beta.26: TX (offset 1) read = mailbox poll. The stock
    handler-backed read contract (gatts submsg 3) is that the
    handler replies itself via send_response(peer, key, data,
    len); arg is the request key word. CCCD (offset 2) reads
    stay stack-internal (read-back 01 proven) and are NOT
    answered here. Runs in the socket task like the stock
    handler; bounded copy, no malloc of our own. */
 if(handle==1 && peer) {
  uint8_t buf[36];uint32_t n=load(&s->mailbox.len);
  if(n>32)n=32;
  buf[0]='B';buf[1]='M';
  buf[2]=(uint8_t)load(&s->mailbox.seq);buf[3]=(uint8_t)n;
  if(n)copy(buf+4,s->mailbox.data,n);
  int rc=send_response(peer,arg,buf,4+n);
  save(&s->mailbox.resp_rc,(uint32_t)rc);
  __atomic_fetch_add(&s->mailbox.resp_count,1,__ATOMIC_RELEASE);
 }
}
static void srv_conn_handler(void *reg,const void *peer) {
 State *s=ble_state();srv_note_evt(s,1);srv_note_reg(s,reg);
 srv_record_peer(s,peer);
 __atomic_fetch_add(&s->srv.conn_count,1,__ATOMIC_RELEASE);
 uint32_t v=load(&s->srv.conn_state_read);
 save(&s->srv.conn_state_read,(v&~0xffu)|1u);
 uint32_t orig=load(&s->srv.cb_orig_conn);
 if(orig)((void (*)(void *,const void *))(uintptr_t)orig)(reg,peer);
}
static void srv_disc_handler(void *reg,const void *peer) {
 State *s=ble_state();srv_note_evt(s,2);srv_note_reg(s,reg);
 /* q66: disconnect peer sits 4 bytes earlier in the message than
    connect peer; do not overwrite the recorded peer with possibly
    shifted bytes. Notify/mailbox keep the connect/write peer. */
 (void)peer;
 __atomic_fetch_add(&s->srv.disc_count,1,__ATOMIC_RELEASE);
 uint32_t v=load(&s->srv.conn_state_read);
 save(&s->srv.conn_state_read,v&~0xffu);
 uint32_t orig=load(&s->srv.cb_orig_disc);
 if(orig)((void (*)(void *,const void *))(uintptr_t)orig)(reg,peer);
}
/* Staged server ops (P2b test3): each stage is its own native op so the
   on-band test can run one step at a time and name the crashing call.
   srv.step tracks progress: 0 idle, 1 enabled, 2 short done, 3 builder
   done, 4 advertising. Out-of-order stages are refused with -22,
   re-running a completed stage with -16. srv_alloc() is idempotent. */
static int srv_alloc(State *s) {
 if(s->srv.elements)return 0;
 /* test15: allocation sizes/order exactly as test10 (the last
    build whose connect events arrived on hardware). test11+
    enlarged pristine to 168+512*56 for the shadow table and
    dropped the static-value buffer; test14 disabled the shadow
    install but kept the enlarged allocation, and events still
    never arrived (2026-12-13, chain 011111, evt 0, phone
    connected). Heap layout is an unlikely breaker, but a
    replica test must not leave it as a variable. */
 uint8_t *el=zalloc(168),*pr=zalloc(168),*sv=zalloc(8),*pm=zalloc(28),*ad=zalloc(31);
 uint8_t *cb=zalloc(0x28),*val=zalloc(16);
 if(!el||!pr||!sv||!pm||!ad||!cb||!val)return -12;
 /* test16: test15 element table with ONE byte changed — TX flag
    +0x24 0->1 (handler-backed). Everything else is test15/test10
    verbatim: service (offset 0), TX characteristic (offset 1,
    read|write|notify 0x1a), CCCD (offset 2), static-value fields
    (+0x30 len 14, +0x34 val ptr, 16B buffer, same allocation
    sizes/order). Keeping the value fields is deliberate single-
    variable control: firmware only reads them when flag==0
    (IPC 132 worker appends value data iff flag==0 && len!=0;
    builder mallocs the static buffer iff flag==0 && len!=0 —
    P2B-WRITE-PATH.md §3/§4), so with flag=1 they are inert and
    removing them would be a second, uncontrolled delta (and
    would change heap layout). The IPC 132 message consequently
    no longer carries the 14 appended bytes — that is a direct
    consequence of the flag, not a separate change.
    Why: test15 on hardware (2026-12-13 05:01 CST) proved the
    positive control — after a fresh connection transition the
    band showed c1 d1 and notify was delivered; write hello had
    no reaction, exactly the flag=0 static-store semantics
    (bluetoothd stores, never sends event 278). flag=1 is the
    firmware-proven necessary condition for the write handler
    (gatts submsg 4: flag!=0 calls handler; bluetoothd dispatch
    swaps in the 278 trampoline without checking flag).
    Expected: connect c1 (fresh ACL), subscribe, write hello ->
    band shows write #1 len5 h1 + text hello; notify still
    delivered. Read TX is no longer statically served (handler
    277 records only, no value reply path) — read result is
    recorded, not a pass/fail criterion this round. */
 copy(val,"\xe7\x8e\xaf\xe8\x81\x8a hello",12); /* 环聊 hello */
 srv_elem(el,0,0x10,SRV_UUID,0,0);
 /* test17: test16 on hardware (2026-12-13 05:14 CST) c2 d2,
    peer set, notify delivered, chain 011111, evt 4 — but write
    hello still produced no 278 and subscribe counters stayed
    0/0. Firmware re-verified this pass: IPC132 case replaces
    non-zero handlers with trampolines 0x0c4ce917/969 without
    checking flag; write trampoline sends event 278 with handle
    = handle^base (OFFSET, so absolute-handle mismatch is dead);
    builder copies flag/handlers verbatim; dispatcher matches
    offset. Two element-form gaps remain: (1) CCCD flag was 0,
    so gatts submsg4 acked CCCD writes without calling the
    handler — subscribe silence is thereby explained, and CCCD
    flag=1 makes subscribe a visible discriminator; (2) TX
    props 0x1a lacked write-without-response (0x04) — if nRF
    sent a write COMMAND it would be dropped silently with no
    ATT error. test17: TX props 0x1e, CCCD+service flag=1 with
    handlers (any offset write records raw handle), TX flag=1
    kept. Read (277) vs subscribe (278 h2) vs write (278 h1)
    now discriminate where bluetoothd stops forwarding. */
 srv_elem(el+56,1,0x10,TX_UUID,3,0x1e);
 el[56+0x24]=1; /* test16: TX flag=1, kept in test17 */
 /* test18: element +0x20 is PERMISSIONS, not a props copy.
    Firmware (2026-12-13 disassembly): builder copies source
    +0x1c/+0x20 to built +0x18/+0x1c (0x0c4cb058); ATT db
    builder 0x0c3ad8c0 reads only [entry+0x1c] as permissions
    (0x0c3ada40: bit0->0x01 read, bit1->0x10 write, bit2
    modifies write to 0x30, bit3->0x40, bit4->0x80), then
    calibrates against props (0x0c3adbbe: no read prop clears
    low nibble, no write-class prop clears high nibble).
    test17 TX +0x20=0x1e meant NO read permission and write
    with all auth/encryption modifiers (internal 0xf0): ATT
    layer dropped read/write before gatts submsg3/4, so
    277/278 never fired — while connect (instance event),
    CCCD subscribe (stack-internal 0x0c3add9c) and notify
    (no permission check) all worked. Hardware test17
    2026-12-13: c1 d1, notify delivered, read/subscribe/
    write counters all zero. test18 single variable: TX
    +0x20 0x1e->0x03 (read|write permission); props +0x1c,
    flag, handlers, CCCD/service unchanged (CCCD +0x20 stays
    0, subscribe may stay 0/0 this round — not a failure). */
 el[56+0x20]=0x03;el[56+0x21]=0;
 srv_elem(el+112,2,2,CCCD_UUID,4,0);
 el[0x24]=1;el[112+0x24]=1; /* test17: service+CCCD flag=1 */
 /* beta.12: CCCD permissions +0x20 were 0 (test18 left them;
    phone subscribe worked stack-internally). The band client
    now writes the CCCD directly and reads it back to verify
    the subscription (beta.11 one-way notify); give the CCCD
    the same read|write permission bits TX needed in test18
    so ATT does not drop those accesses before gatts. */
 el[112+0x20]=0x03;el[112+0x21]=0;
 { uint32_t rd=(uint32_t)(uintptr_t)srv_read_handler;
   uint32_t wr=(uint32_t)(uintptr_t)srv_write_handler;
   uint32_t vl=12,vp=(uint32_t)(uintptr_t)val;
   copy(el+0x28,&rd,4);copy(el+0x2c,&wr,4);
   copy(el+56+0x28,&rd,4);copy(el+56+0x2c,&wr,4);
   copy(el+56+0x30,&vl,4);copy(el+56+0x34,&vp,4);
   copy(el+112+0x28,&rd,4);copy(el+112+0x2c,&wr,4); }
 copy(pr,el,168);
 { uint32_t three=3,interval=0x140;copy(sv,&three,4);copy(sv+4,&pr,4);zero(pm,28);copy(pm+0x10,&interval,4); }
 copy(ad,ADV_PACKET,31);
 /* Callback table: copy the stock shared table 0x20083780 (what
    bttool passes to reg_worker) and wrap only connect (+4) /
    disconnect (+8), chaining to the stock slots. Every other
    slot keeps its stock value, so events we do not understand
    behave exactly as stock. Contents are runtime values, not
    statically recoverable; cb_orig_* record what was there. */
 copy(cb,(const void *)0x20083780u,0x28);
 { uint32_t oc=0,od=0,cc=(uint32_t)(uintptr_t)srv_conn_handler;
   uint32_t cd=(uint32_t)(uintptr_t)srv_disc_handler;
   copy(&oc,cb+4,4);copy(&od,cb+8,4);
   save(&s->srv.cb_orig_conn,oc);save(&s->srv.cb_orig_disc,od);
   copy(cb+4,&cc,4);copy(cb+8,&cd,4); }
 s->srv.elements=el;s->srv.pristine=pr;s->srv.svc=sv;s->srv.params=pm;s->srv.adv=ad;
 s->srv.cb_table=cb;
 return 0;
}
static int umem_heap(uint32_t p);
static void srv_diag_snapshot(State *s) {
 /* Read-only: instance, its registration-list head, first reg_obj
    in the list (dispatcher match target), bluetoothd object,
    callback table. Range-checked; never writes firmware memory.
    test14 chain flags (record word, ex-Track-A record pointer;
    Track A builder is proven-crash and unused): bit0 first reg
    in [instance+0xcc] list == our reg_obj, bit1 [reg_obj+4] ==
    our cb_table, bit2 cb_table[1] == srv_conn_handler, bit3
    cb_table[2] == srv_disc_handler, bit4 our svc struct is in
    [reg_obj+0x10] service list, bit5 svc count == 512 (shadow
    installed). test12/13 photo (connected+write ATT-ok, c0 d0,
    foreign 0) could not show whether the dispatcher list/cb
    chain was intact; one photo now can: expect chain 011111
    (bit5 shadow intentionally off in test14) while advertising. */
 save(&s->srv.diag_mgr_en,(uint32_t)(uintptr_t)s->instance);
 save(&s->srv.diag_opq0,(uint32_t)(uintptr_t)s->srv.cb_table);
 uint32_t head=0,first=0,btobj=0,flags=0;
 if(s->instance && umem_heap((uint32_t)(uintptr_t)s->instance))
  copy(&head,(const uint8_t *)s->instance+0xcc,4);
 save(&s->srv.diag_bitmap,head);
 if(head && umem_heap(head)) {
  void *node=list_first((void *)head);
  if(node && umem_heap((uint32_t)(uintptr_t)node))
   first=(uint32_t)(uintptr_t)list_data(node);
 }
 save(&s->srv.diag_list,first);
 uint32_t reg=load(&s->srv.reg_obj);
 if(reg && first==reg)flags|=1;
 if(reg && umem_heap(reg)) {
  uint32_t regcb=0,svclist=0;
  copy(&btobj,(const uint8_t *)reg+8,4);
  copy(&regcb,(const uint8_t *)reg+4,4);
  if(regcb && regcb==(uint32_t)(uintptr_t)s->srv.cb_table)flags|=2;
  copy(&svclist,(const uint8_t *)reg+0x10,4);
  if(svclist && umem_heap(svclist) && s->srv.svc) {
   void *node=list_first((void *)svclist);
   for(int i=0;i<8 && node && umem_heap((uint32_t)(uintptr_t)node);i++) {
    if((uint32_t)(uintptr_t)list_data(node)==(uint32_t)(uintptr_t)s->srv.svc) { flags|=16;break; }
    node=list_next((void *)svclist,node);
   }
  }
 }
 save(&s->srv.diag_cb1,btobj);
 if(s->srv.cb_table) {
  uint32_t slot=0;
  copy(&slot,(const uint8_t *)s->srv.cb_table+4,4);
  if(slot==(uint32_t)(uintptr_t)srv_conn_handler)flags|=4;
  copy(&slot,(const uint8_t *)s->srv.cb_table+8,4);
  if(slot==(uint32_t)(uintptr_t)srv_disc_handler)flags|=8;
 }
 if(s->srv.svc) {
  uint32_t count=0;copy(&count,s->srv.svc,4);
  if(count==512)flags|=32;
 }
 save(&s->srv.record,flags);
}
static int srv_enable(State *s) {
 if(load(&s->srv.adv_running))return -16;
 if(load(&s->srv.step)!=0)return -16;
 save(&s->srv.step,0);
 int rc=server_enable(server_cb);
 save(&s->srv.enable_rc,(uint32_t)rc);
 if(rc)return rc;
 /* Alloc after enable (test10): srv_alloc copies the stock
    callback table 0x20083780, whose runtime contents may only
    be populated once the server is enabled. Double enable is
    rc 0 (proven test9f-era), so an alloc failure here can be
    retried by tapping ENABLE again. */
 rc=srv_alloc(s);
 if(rc)return rc;
 srv_diag_snapshot(s); /* test14: cb slots wrapped? chain bits 2/3 */
 save(&s->srv.step,1);
 return 0;
}
static int srv_short(State *s) {
 if(load(&s->srv.step)!=1)return -22;
 /* The short function overwrites the first 4 bytes of the array it is given
    with the record pointer, so it gets the sacrificial working copy; the
    builder gets the pristine copy. Restore the working copy on every run. */
 copy(s->srv.elements,s->srv.pristine,168);
 int rc=server_short(s->instance,s->srv.elements,3);
 save(&s->srv.short_rc,(uint32_t)rc);
 if(rc)return rc;
 void *record=*(void **)s->srv.elements;
 save(&s->srv.record,(uint32_t)record);
 { uint16_t base=0;if(record)copy(&base,(uint8_t *)record+4,2);save(&s->srv.handle_base,base); }
 save(&s->srv.step,2);
 return 0;
}
static int srv_builder(State *s) {
 if(load(&s->srv.step)!=2)return -22;
 int rc=server_builder((void *)s->srv.record,s->srv.svc);
 save(&s->srv.builder_rc,(uint32_t)rc);
 if(rc)return rc;
 save(&s->srv.step,3);
 return 0;
}
/* P2b Track B (test5): register/start through IPC 128/132 instead of
   the direct SAL builder (op 25), which reboots the band on hardware
   (P2B-BUILDER-CRASH.md). The IPC 132 worker copies the element table
   into the IPC message, so no Umem pointer is handed to bluetoothd.
   srv.step for Track B: 0 idle, 1 enabled, 2 registered, 3 started,
   4 advertising (same numbers as Track A, different step 2/3 meaning).
   The register worker writes the registration object to *flag; the
   start worker takes (object, service {count, elements}). */
static int umem_heap(uint32_t p);
static int __attribute__((unused)) srv_cleanup_old(State *s,uint32_t old_reg) {
 /* test12 duplicate-service fix. Root cause (firmware): IPC 128/132
    append unconditionally; idempotence lived only in this State
    (reg_obj/started), so a fresh resident after a watchface
    reinstall (payload CRC change -> OWNER-CRC fresh install, new
    instance with empty +0xcc slot) registered a SECOND BandChat
    service while the old one stayed in bluetoothd. Events for the
    old service update the OLD State (old image ble_state), so the
    new UI showed no connection/write and notify used the new
    reg_obj/peer while the phone talked to the old characteristic.
    Lua preflight finds the previous resident via the owner record,
    validates its header, and passes its reg_obj here; we validate
    the object shape again before calling the firmware unregister
    worker (IPC 129). Any doubt -> refuse (-34/-32), never register
    a duplicate on top. */
 save(&s->srv.builder_rc,old_reg);
 if(!umem_heap(old_reg) || old_reg==load(&s->srv.reg_obj))return -34;
 uint32_t inst=0,cb=0,btobj=0,flagptr=0,svclist=0,flagval=0,list=0;
 copy(&inst,(const uint8_t *)old_reg,4);
 copy(&cb,(const uint8_t *)old_reg+4,4);
 copy(&btobj,(const uint8_t *)old_reg+8,4);
 copy(&flagptr,(const uint8_t *)old_reg+0xc,4);
 copy(&svclist,(const uint8_t *)old_reg+0x10,4);
 if(!umem_heap(inst)||!umem_heap(cb)||!umem_heap(btobj)||
    !umem_heap(flagptr)||(svclist&&!umem_heap(svclist)))return -34;
 copy(&flagval,(const uint8_t *)flagptr,4);
 copy(&list,(const uint8_t *)inst+0xcc,4);
 if(flagval!=old_reg || !umem_heap(list))return -34;
 int rc=unreg_worker((void *)old_reg);
 save(&s->srv.short_rc,(uint32_t)rc);
 return rc?-32:0;
}
static int srv_register(State *s,uint32_t old_reg) {
 if(load(&s->srv.step)!=1)return -22;
 /* Idempotent: the registration survives a stop (op 27), so a re-run
    after stopping reuses it instead of registering twice. */
 if(load(&s->srv.reg_obj)) { save(&s->srv.step,2);return 0; }
 /* test12 poison: a failed IPC 128 may still have created a
    bluetoothd server object (reply error != not created); retrying
    in this resident could append a duplicate. Require reboot. */
 if(load(&s->srv.reg_rc))return -33;
 /* test13: do NOT IPC129-unregister the old service in-session.
    test12 did, and the phone then connected+wrote ATT-ok while
    zero events reached this State (c0 d0, peer 0, foreign 0).
    Whether SAL delete disturbed bluetoothd event forwarding or
    the phone wrote a cached handle of the deleted service is
    unproven; either way same-session delete+re-register is the
    suspect step test10 never took. Refuse and require reboot:
    dedup by clean boot, never by delete. */
 if(old_reg) { save(&s->srv.builder_rc,old_reg);return -35; }
 if(!s->instance)return -5;
 /* Guard: the worker uses [instance+0xcc] as the registration-list
    head (creating it if NULL). If the slot is already occupied by
    something that is not our list, refuse instead of corrupting the
    client instance; the slot value is reported for diagnosis. */
 uint32_t slot=0;copy(&slot,(const uint8_t *)s->instance+0xcc,4);
 save(&s->srv.reg_slot,slot);
 if(slot)return -30;
 if(!s->srv.cb_table)return -5;
 /* test14: NO callback-table refresh at register. test13 added
    srv_refresh_cb (re-copy stock 0x20083780 + re-wrap) — the only
    conn-adjacent delta vs test10, whose connect events arrived.
    test12 also showed c0 but had IPC129; test13 removed IPC129
    yet c0 persisted, so refresh (or a duplicate/ACL-reuse
    environment) is the remaining suspect. Back to test10 exactly:
    copy+wrap once at alloc/enable. Chain flags in the snapshot
    prove the table the firmware holds is ours. */
 /* test10: pass our wrapped copy of the stock callback table
    (srv_alloc) instead of the stock table itself, so connect /
    disconnect are observable; all other slots are stock values. */
 int rc=reg_worker(s->instance,(void *)&s->srv.reg_obj,
                   (uint32_t)(uintptr_t)s->srv.cb_table);
 save(&s->srv.reg_rc,(uint32_t)rc);
 if(rc)return rc;
 srv_diag_snapshot(s);
 save(&s->srv.step,2);
 return 0;
}
/* test11 shadow table — DISABLED since test14, and in test15
   not even constructed (pristine is back to 168 bytes, srv_alloc
   replicates test10). Hardware: test14 (shadow off, cb refresh
   off, flag=1 kept) still evt 0 / c0 with chain 011111 and the
   phone connected (2026-12-13), so the shadow install and the
   cb refresh are both exonerated. Remaining variables are the
   test11 element form (props/flag/static value — reverted in
   test15) and ACL ownership environment. */
static void srv_install_shadow(State *s) {
 (void)s; /* test14: disabled, see above */
}
static int srv_start_ipc(State *s) {
 if(load(&s->srv.step)!=2)return -22;
 void *obj=(void *)load(&s->srv.reg_obj);
 if(!obj)return -5;
 /* P2b test9 (CRASH4 §4.3): idempotent, like srv_register. The
    service is still started bluetoothd-side after op 27 (stop
    never un-starts IPC 132), so a re-run after stopping must not
    re-send IPC 132 — on test8 the second start came back rc=5
    from bluetoothd. The idempotent path sets step=3 as well as
    returning 0, or op 33 (broadcast) would refuse the re-run
    with -22. started is set ONLY on a successful start_worker
    return and is NEVER cleared by srv_enable, srv_register or
    server_stop — clearing it in srv_enable would silently defeat
    the fix, because ENABLE runs before start in every re-run. */
 if(load(&s->srv.started)) { srv_install_shadow(s);save(&s->srv.step,3);return 0; }
 /* test12 poison: same reasoning as register — a failed IPC 132
    may have partially added the service; a retry could duplicate
    it in the ATT database. Require reboot instead. */
 if(load(&s->srv.start_rc))return -33;
 int rc=start_worker(obj,s->srv.svc);
 save(&s->srv.start_rc,(uint32_t)rc);
 if(rc) {
  /* Fresh-start failure: do not set started, propagate the error
     unchanged. start_worker does not expose which element's reply
     was nonzero, so the failing index is unknowable here and is
     recorded as 0xFFFFFFFF (unknown), never a guessed index. */
  save(&s->srv.start_fail_idx,0xffffffffu);
  return rc;
 }
 srv_install_shadow(s);
 srv_diag_snapshot(s);
 save(&s->srv.started,1);
 save(&s->srv.step,3);
 return 0;
}
/* P2b test9 native op 34 "adv alive" (CRASH4 §6.1), layout
   corrected in test9e after the first on-band run (2026-12-12
   ~00:26 CST: problem page "adv_ptr+8 不在 SRAM: 0x3c3d08b8",
   code ALIVE-NODE — the designed "wrong N is itself a finding"
   path). The CRASH4 design assumed N = *(adv_ptr+8) is an SRAM
   node in a singly-linked list headed at [0x200bd9bc] via +0.
   All three parts were wrong; firmware evidence (vela_ap.bin
   disassembly, this build pass):
   - adv_ptr is the wrapper's 12-byte client struct C
     (mm_malloc(12) at 0x0c520dda's counterpart 0x0c4c7da8;
     C+4 opaque, C+8 = IPC 67 reply word). mm_malloc is the Umem
     heap allocator, so C is Umem.
   - bluetoothd Stage A (0x0c520dda) mm_mallocs S (12 B) and the
     advertiser node N (0x20 B) too — S and N are Umem heap, not
     SRAM. Reply msg+4 = N (str r6,[r7,#0x38] at 0x520e94), so
     *(adv_ptr+8) IS N; the photographed 0x3c3d08b8 is N itself,
     inside the Umem heap 0x3c337078-0x3cfefff8.
   - Chain: *(N+8) = S (str r4,[r0,#8] at 0x520e0a), *(S+8) = C
     (str r3,[r0,#8] at 0x520de6), *(S+0) = session. The cycle
     C -> N -> S -> C is an identity check.
   - SAL list is a circular doubly-linked list with an embedded
     sentinel at 0x200bd9bc (manager 0x200bd9b4 + 8; init
     strd at 0x4d0b62 self-links it): sentinel.prev [0x200bd9bc]
     = last node, sentinel.next [0x200bd9c0] = first node; node
     +0 = prev, +4 = next, +8 = S, +0xc = adv id byte,
     +0x10..0x1b callback template, +0x1c timer. Stage B
     tail-appends (0x4d126e-80); the timer callback (0x4d1030)
     and stop handler (0x4d13b4) walk cur=[0x200bd9c0],
     cur=[cur+4], ending at cur == 0x200bd9bc. This op walks
     exactly like they do.
   Synchronous, read-only. Refuses -22 when not advertising.
   Distinct failures, each recording the actual values first:
   -6 adv_ptr outside the Umem heap, -5 N outside the Umem heap
   (the original ALIVE-NODE path), -7 node absent from the list
   AND the C->N->S->C chain broken (structs already torn down,
   e.g. the 1 s timer fired and freed them — teardown evidence,
   distinct from a clean absent). Returns 1 present (found in
   the list, whatever the chain says), 0 absent with chain
   intact. Every dereference is range-checked first (Umem heap
   0x3c336f00-0x3cff0000, descriptor base to heap end); reading
   freed-but-in-heap words cannot fault, it only goes stale.
   Walks twice (a concurrent mutation could in principle give a
   false "absent" — the list is quiescent seconds after start)
   and reports present if either walk finds N. Never writes to
   the list, never dereferences a callback pointer. */
static int umem_heap(uint32_t p) {
 return p>=0x3c356b40u && p<0x3cfefe00u; /* q66 umem */
}
static int srv_adv_alive(State *s) {
 if(!load(&s->srv.adv_running) || !load(&s->srv.adv_ptr))return -22;
 uint32_t adv_ptr=load(&s->srv.adv_ptr);
 save(&s->srv.alive_node,0);save(&s->srv.alive_srv,0);
 save(&s->srv.alive_head,0);save(&s->srv.alive_last,0);
 save(&s->srv.alive_id,0);save(&s->srv.alive_timer,0);
 srv_diag_snapshot(s); /* test13 event-path snapshot */
 if(!umem_heap(adv_ptr))return -6;
 uint32_t n=0;
 copy(&n,(const uint8_t *)adv_ptr+8,4);
 save(&s->srv.alive_node,n);
 if(!umem_heap(n))return -5;
 uint32_t srv=0,id=0,timer=0;
 copy(&srv,(const uint8_t *)n+8,4);
 save(&s->srv.alive_srv,srv);
 copy(&id,(const uint8_t *)n+0xc,1);
 save(&s->srv.alive_id,id);
 copy(&timer,(const uint8_t *)n+0x1c,4);
 save(&s->srv.alive_timer,timer);
 int chain_ok=0;
 if(umem_heap(srv)) {
  uint32_t back=0;
  copy(&back,(const uint8_t *)srv+8,4);
  chain_ok=(back==adv_ptr);
 }
 int found=0;
 for(int attempt=0;attempt<2 && !found;attempt++) {
  uint32_t first=0,last=0;
  copy(&last,(const void *)0x200bd9bcu,4);
  copy(&first,(const void *)0x200bd9c0u,4);
  save(&s->srv.alive_last,last);
  save(&s->srv.alive_head,first);
  uint32_t cur=first;
  for(int i=0;i<16 && cur!=0x200bd9bcu;i++) {
   if(cur==n)found=1;
   if(!umem_heap(cur))break;
   uint32_t nxt=0;
   copy(&nxt,(const void *)cur+4,4);
   if(nxt==cur)break;
   cur=nxt;
  }
 }
 if(found)return 1;
 return chain_ok?0:-7;
}
static int srv_adv(State *s) {
 if(load(&s->srv.adv_running))return -16;
 if(load(&s->srv.step)!=3)return -22;
 void *adv=ipc67_start(s->instance,s->srv.params,s->srv.adv,31,0,0,(uint32_t)&s->srv.opaque);
 save(&s->srv.adv_ptr,(uint32_t)adv);
 if(!adv)return -1;
 save(&s->srv.adv_variant,26);
 save(&s->srv.adv_running,1);save(&s->srv.step,4);
 return 0;
}
/* P2b test6 variant A (H2, P2B-IPC67-CRASH.md): broadcast IPC 67 with
   the opaque moved out of Umem. CORRECTION (P2B-IPC67-CRASH2.md §2):
   this did NOT move the opaque out of Umem. mm_malloc loads its heap
   descriptor from [0x20093708] — the Umem heap — so the block below
   is a Umem (0x3c...) block, exactly like op 26's &srv.opaque. Test6
   A was a null test for H2; op 30 stays compiled (its tests still
   pass) but the test7 UI never offers it. The true SRAM-opaque path
   is ops 31/32 below. The block is allocated once and never freed:
   the callback can fire on start error, the 1 s start timeout, or an
   HCI notify — i.e. after this call has returned. If the allocator
   fails, refuse with -12 instead of silently falling back to the
   Umem opaque: a fallback would run the wrong variant and the test
   result would mean nothing. */
static int srv_adv_heap(State *s) {
 if(load(&s->srv.adv_running))return -16;
 if(load(&s->srv.step)!=3)return -22;
 if(!load(&s->srv.heap_opaque)) {
  void *p=mm_malloc(64);
  if(!p)return -12;
  zero(p,64);
  save(&s->srv.heap_opaque,(uint32_t)p);
 }
 void *adv=ipc67_start(s->instance,s->srv.params,s->srv.adv,31,0,0,load(&s->srv.heap_opaque));
 save(&s->srv.adv_ptr,(uint32_t)adv);
 if(!adv)return -1;
 save(&s->srv.adv_variant,30);
 save(&s->srv.adv_running,1);save(&s->srv.step,4);
 return 0;
}
/* P2b test7 variant A' (H2, correctly this time — P2B-IPC67-CRASH2.md
   §10): two taps. Op 31 ("prepare") allocates the opaque from the
   SRAM heap via sram_zalloc (0x0c121d98, heap global [0x200935f4],
   expected range 0x200eacf8-0x2015f274) — NEVER mm_malloc (Umem).
   The address is shown on screen and logged by Lua BEFORE any
   broadcast is attempted (test6's evidence gap: the opaque address
   was never visible before the immediate reboot). Op 32 ("broadcast
   A'") is identical to op 26 / op 30 except the opaque is the saved
   SRAM block. Neither op frees the block: the template callback can
   fire after the adv call returns. Alloc failure refuses with -12,
   never falls back to a Umem opaque. Re-running prepare reuses the
   block (see below); broadcasting without preparing refuses with -22,
   broadcasting while running refuses with -16. */
static int srv_adv_prepare(State *s) {
 if(load(&s->srv.adv_running))return -16;
 if(load(&s->srv.step)!=3)return -22;
 /* Allocate once and reuse across stop/restart cycles (same shape as
    op 30's heap_opaque): after a stop the Lua flow re-taps prepare
    on the way back to broadcast, so a second prepare must succeed
    with the same block, not refuse with -16 — a -16 here would
    strand the rerun flow with no recovery short of reinstall. The
    -16 re-run refusal applies to op 32 (broadcast while running)
    and to the staged ops. */
 if(!load(&s->srv.sram_opaque)) {
  void *p=sram_zalloc(64);
  if(!p)return -12;
  zero(p,64);
  save(&s->srv.sram_opaque,(uint32_t)p);
 }
 return 0;
}
static int srv_adv_sram(State *s) {
 if(load(&s->srv.adv_running))return -16;
 if(load(&s->srv.step)!=3)return -22;
 if(!load(&s->srv.sram_opaque))return -22;
 void *adv=ipc67_start(s->instance,s->srv.params,s->srv.adv,31,0,0,load(&s->srv.sram_opaque));
 save(&s->srv.adv_ptr,(uint32_t)adv);
 if(!adv)return -1;
 save(&s->srv.adv_variant,32);
 save(&s->srv.adv_running,1);save(&s->srv.step,4);
 return 0;
}
/* P2b test8 variant A'' (P2B-IPC67-CRASH3.md §7.1): broadcast IPC 67
   with the opaque as the constant 0x20083a0c — bttool's own adv
   opaque (bttool passes it as an immediate at 0x0c4d9444 and never
   reads or writes that address itself, so reusing it while bttool
   is idle is extremely low-risk). Identical to op 32 in every other
   respect: same instance, same params, same 31-byte adv packet.
   No allocation, no prepare step. Guards: step==3, not running
   (re-run while running refuses -16). Records adv_variant=33.
   Ops 31/32 stay compiled but the test8 UI never offers them — A'
   already answered its question. */
static int srv_adv_stock(State *s) {
 if(load(&s->srv.adv_running))return -16;
 if(load(&s->srv.step)!=3)return -22;
 void *adv=ipc67_start(s->instance,s->srv.params,s->srv.adv,31,0,0,0x20083a0cu);
 save(&s->srv.adv_ptr,(uint32_t)adv);
 if(!adv)return -1;
 save(&s->srv.adv_variant,33);
 save(&s->srv.adv_running,1);save(&s->srv.step,4);
 return 0;
}
/* P2b test9f variant B5: single-variable change from A'' — params
   adv type 0 -> 5, everything else identical (same packet, interval
   0x140, tx byte 0, stock opaque). Rationale: every MiWear stock
   advertiser uses type 5/7/8 (HCI byte 0xd3/0xd2/0x90); type 0
   falls through Stage B's type mapping to 0x80, the same byte as
   an out-of-range type, and bttool's type-0 default has never been
   proven on air on this band. Node stayed listed 104 s with type 0
   yet no phone saw BandChat. If B5 is visible, type 0/0x80 was
   the breakpoint; if B5 is also invisible with clean diagnostics,
   the breakpoint is scanner-side or controller second-set policy.
   The params byte is restored after the call so a later A'' rerun
   is a true type-0 rerun. */
static int srv_adv_type5(State *s) {
 /* beta.11 re-advertise: after a peer disconnects the old
    advertiser may be dead in bluetoothd while adv_running
    still reads 1, so the broadcast band never becomes
    connectable again (无法接受好友). Stop the stale
    advertiser and start a fresh one on the SAME registration
    (no duplicate service). Only reached from Lua after a
    disconnect event, never while a link is up. */
 if(load(&s->srv.adv_running) && load(&s->srv.step)==4) {
  if(load(&s->srv.adv_ptr))
   ipc68_stop(s->instance,(void *)load(&s->srv.adv_ptr));
  save(&s->srv.adv_running,0);save(&s->srv.adv_ptr,0);
  save(&s->srv.step,3);
 }
 if(load(&s->srv.adv_running))return -16;
 if(load(&s->srv.step)!=3)return -22;
 uint8_t *pm=(uint8_t *)s->srv.params;
 pm[6]=5; /* q66: adv type byte at params+6 (Band 10: +0) */
 void *adv=ipc67_start(s->instance,s->srv.params,s->srv.adv,31,0,0,0x20083a0cu);
 pm[6]=0;
 save(&s->srv.adv_ptr,(uint32_t)adv);
 if(!adv)return -1;
 save(&s->srv.adv_variant,35);
 srv_diag_snapshot(s);
 save(&s->srv.adv_running,1);save(&s->srv.step,4);
 return 0;
}
static int server_start(State *s) {
 /* Legacy whole-sequence op 20 (test1/test2): only from idle, so it can
    never silently restart a half-finished staged run. */
 if(load(&s->srv.step)!=0)return -16;
 int rc=srv_enable(s);
 if(rc)return rc;
 rc=srv_short(s);
 if(rc)return rc;
 rc=srv_builder(s);
 if(rc)return rc;
 return srv_adv(s);
}
static int server_stop(State *s) {
 if(!load(&s->srv.adv_ptr))return -22;
 int rc=ipc68_stop(s->instance,(void *)load(&s->srv.adv_ptr));
 save(&s->srv.ipc68_rc,(uint32_t)rc);
 if(!rc) {save(&s->srv.adv_running,0);save(&s->srv.adv_ptr,0);save(&s->srv.step,0);save(&s->srv.adv_variant,0);}
 return rc;
}
/* P2b test10 op 36 "send notify": IPC 137 via the bttool
   notify_custom wrapper (0x0c4c7baa) with the peer address the
   handlers captured and handle offset 1 (TX). Refuses -22 when
   not advertising, -5 without a registration, -31 when no peer
   address has been captured yet (connect/write/CCCD/read first)
   — sending to a zero address would prove nothing. rc is the
   bluetoothd reply status byte: 0 means queued/accepted, NOT
   delivered; delivery is proven only by the phone showing it. */
static int srv_notify(State *s) {
 if(!load(&s->srv.adv_running) || load(&s->srv.step)!=4)return -22;
 void *obj=(void *)load(&s->srv.reg_obj);
 if(!obj)return -5;
 srv_diag_snapshot(s);
 uint32_t p0=load(&s->srv.rx_peer0),p1=load(&s->srv.rx_peer1);
 if(!p0 && !p1)return -31;
 uint8_t peer[6];
 copy(peer,&p0,4);copy(peer+4,&p1,2);
 /* test11: handle selection mirrors the write evidence. Stock
    callers pass small offsets, so default offset 1; but if a
    write arrived with an absolute handle (rx_handle > 2, via
    the shadow table), bluetoothd evidently speaks absolute
    handles for this service and IPC 137 gets that value. A CCCD
    write (handle 2, or TX+1 absolute) must not poison this: only
    a write whose data is not a 2-byte 01 00/00 00 subscribe
    pattern counts as TX evidence — approximated by requiring
    rx_len != 2 for the absolute case. */
 uint32_t handle=1,rh=load(&s->srv.rx_handle);
 if(rh>2 && load(&s->srv.rx_len)!=2)handle=rh;
 int rc=notify_ipc137(obj,peer,handle,"\xe7\x8e\xaf\xe8\x81\x8a hello",12);
 save(&s->srv.notify_rc,(uint32_t)rc);
 __atomic_fetch_add(&s->srv.notify_count,1,__ATOMIC_RELEASE);
 return rc;
}
/* test20 op 37: notify with caller data (chat frames, <=32 bytes
   to stay inside one ATT notification at default MTU and the
   rx_data slot size). Same peer/handle rules as op 36; op 36
   itself is unchanged (proven path). */
static int srv_notify_data(State *s) {
 if(!load(&s->srv.adv_running) || load(&s->srv.step)!=4)return -22;
 void *obj=(void *)load(&s->srv.reg_obj);
 if(!obj)return -5;
 if(!s->length || s->length>32)return -22;
 /* beta.26: mailbox first, notify second. Even when the peer
    is not yet recorded or the notify dispatch on the client
    never fires (PAIR-T), the frame stays pullable by a client
    read of TX h62. Seq bumps per frame so the poller can
    dedupe; chat-layer seq/dedupe handles replays. */
 zero(s->mailbox.data,32);copy(s->mailbox.data,s->data,s->length);
 save(&s->mailbox.len,s->length);
 __atomic_fetch_add(&s->mailbox.seq,1,__ATOMIC_RELEASE);
 uint32_t p0=load(&s->srv.rx_peer0),p1=load(&s->srv.rx_peer1);
 if(!p0 && !p1)return -31;
 uint8_t peer[6];
 copy(peer,&p0,4);copy(peer+4,&p1,2);
 int rc=notify_ipc137(obj,peer,1,s->data,s->length);
 save(&s->srv.notify_rc,(uint32_t)rc);
 __atomic_fetch_add(&s->srv.notify_count,1,__ATOMIC_RELEASE);
 return rc;
}
/* P2b test21/22 op 38 "inject app entry" (route B, Azki form):
   quickapp_register_app (0x0c2ebb9c) is pure-memory registration:
   it builds a quickapp page, inserts a launcher icon and bumps
   the id counter at 0x20087174; it writes no file, so the entry
   vanishes on reboot and the installer face must be re-run —
   exactly the Azki shape. apps.json is NEVER touched (a malformed
   registry could drop every installed quickapp at boot).
   The stock quickapp page on_create (+0x4c, 0x0c2efab1) launches
   a JS hap:// app, which cannot run our Lua shell, so after
   registering we locate the page object and repoint its lifecycle
   slots at our handlers: on_create replicates the stock luapp
   create (com.xiaomi.miwear.lua precedent) but runs the shell
   from the absolute path /data/bandchat/app.lua. test21 passed
   the bare script name to the stock create, which joins it to
   the CURRENT watchface dir — switching watchface after install
   black-screened the app on hardware (2026-12-13). The shell and
   its data live in the user partition, independent of any face.
   Page identification is strict: a candidate must carry ALL five
   known quickapp lifecycle callbacks at +0x4c/+0x50/+0x5c/+0x64/
   +0x68 before anything is patched; otherwise nothing is touched
   and rc -43 (APP-NOPATCH) tells Lua the entry exists but still
   points at the JS launcher. Candidates are the desc object the
   framework lookup returns and every plausible pointer inside it
   (one level). Diagnostics land in State.app for the screen.
   test21 hardware: injection + app open + chat all worked; the
   launcher name showed "NO NAME" because the name getter
   (0x0c4efea0, via desc+0x1c callback 0x0c2e80d1) reads the
   localized names from appinfo+0x20 InstalledApp* (+0x130 count,
   +0x134 names array of {lang[0x10], value[0x40]}), and test21
   passed NULL there. test22 builds a real InstalledApp block
   (0x138, package/icon/versionName/versionCode/names) and points
   appinfo at its fields exactly like the stock appinfo builder
   (0x0c2e8034), so the launcher shows the app name. */
#define APP_FRAMEWORK_TABLE 0x20084ec4u
#define APP_ID_COUNTER 0x2008a0acu
static void *app_lookup(uint32_t id) {
 uint32_t obj=0,fn=0;
 copy(&obj,(const void *)(APP_FRAMEWORK_TABLE+0x1c),4);
 if(!obj)return 0;
 copy(&fn,(const void *)(obj+4),4);
 if(!fn)return 0;
 return ((void *(*)(uint32_t))(uintptr_t)fn)(id);
}
static int app_noop(void *page,void *a,void *b) {
 (void)page;(void)a;(void)b;return 0;
}
/* test23: append one stage line to /data/bandchat/boot.log.
   Best effort only — a failed marker must never break app open.
   The installer truncates the file at install time and shows
   the previous contents, so after a crash+reboot the last line
   names where the open stopped: I1 installed, H1 handler
   entry, H2 opening shell, S1 shell first line, S2 UI ready,
   H3 lua_run returned. */
static void boot_mark(const char *line,uint32_t len) {
 int fd=fw_open("/data/bandchat/boot.log",0x16,0x1b6);
 if(fd<0)return;
 fw_write(fd,line,len);
 fw_close(fd);
}
/* q66 has no standalone miwear_lua_run: the sequence is inlined
   in render_file_create (0x0c6ccb7d). This replicates it 1:1
   against Band 10 miwear_lua_run (thread, runctx 0x70 with
   +0 thread/+4 state/+0x60 ctx[0], push closure 0x0c6db181,
   load file, push state, push ctx, pcall(3,1,0,0,0), gettop).
   Returns runctx on success, 0 on failure (thread cleaned and
   runctx freed, exactly as stock). */
static void *lua_run_q66(uint32_t lua_state,const char *path,uint32_t *ctx) {
 if(!lua_state)return 0;
 void *thread=lua_thread_create();
 if(!thread)return 0;
 uint32_t *runctx=zalloc(0x70);
 if(!runctx)return 0;
 runctx[0]=(uint32_t)(uintptr_t)thread;
 runctx[1]=lua_state;
 runctx[0x60/4]=ctx[0];
 lua_push_closure(thread,0x0c6db181u,0);
 lua_pushstring(thread,path);
 lua_push_ptr(thread,(void *)(uintptr_t)lua_state);
 lua_push_ptr(thread,ctx);
 int rc=lua_pcall(thread,3,1,0,0,0);
 int top=lua_toboolean(thread,-1);
 if(!rc && top) {runctx[0x68/4]=0x0c6c65c5u;return runctx;}
 lua_thread_cleanup(thread);
 lua_runctx_free(runctx);
 return 0;
}
/* q66 destroy cleanup (render runctx release 0x0c6c7779 shape):
   reparent obj, clear flag, free runctx, clear our slot. The
   Band 10 noop destroy leaked runctx per open; q66 stock keeps
   no page result slot for us, so State owns the runctx. */
static void lua_runctx_destroy(volatile uint32_t *slot) {
 uint32_t runctx=load(slot);
 if(!runctx)return;
 save(slot,0);
 uint32_t obj=0;
 copy(&obj,(const void *)(runctx+0x60),4);
 if(obj) {
  lua_obj_set_parent((void *)(uintptr_t)obj,lua_obj_parent());
  lua_obj_clear_flag((void *)(uintptr_t)obj,1);
 }
 lua_runctx_free((void *)(uintptr_t)runctx);
}
static int app_on_destroy(void *page,void *a,void *b) {
 (void)page;(void)a;(void)b;
 boot_mark("D1 destroy\n",11);
 lua_runctx_destroy(&ble_state()->lua.app_runctx);
 boot_mark("D2 destroy-freed\n",17);
 return 0;
}
static int app_on_create(void *page,void *parent,void *arg) {
 State *s=ble_state();
 __atomic_fetch_add(&s->app.open_count,1,__ATOMIC_RELEASE);
 save(&s->app.stage,1);
 boot_mark("H1 handler\n",11);
 (void)arg;
 /* Stock luapp create (file 0x21bd38) replicated, path absolute:
    ctx 0x10 zeroed, obj from parent, init(obj), prepare,
    212x520, ctx={obj,0x0c2bbcf5,0x0c2b9019,0}, miwear_lua_run
    on the shell in /data/bandchat (user partition), result
    stored at page+0x3c and returned, exactly as the stock
    create does. test22 crashed here: lua_page_init was
    declared void(void), so r0 held the function pointer
    0x0c26c929 instead of obj (see abi-3.1.33.h). */
 uint32_t ctx[4]={0,0,0,0};
 void *obj=lua_page_obj(parent);
 save(&s->app.obj,(uint32_t)(uintptr_t)obj);
 lua_page_prepare(obj);
 lua_page_size(obj,212,520);
 save(&s->app.stage,2);
 ctx[0]=(uint32_t)(uintptr_t)obj;
 ctx[1]=0x0c6c7d99u;
 ctx[2]=0x0c6c65adu;
 uint32_t lua_state=0;
 copy(&lua_state,(const void *)0x200c3680u,4);
 save(&s->app.stage,3);
 boot_mark("H2 open-shell\n",14);
 void *ret=lua_run_q66(lua_state,
  "/data/bandchat/app.lua",ctx);
 (void)page; /* q66: no page+0x3c result slot; rc in State */
 save(&s->app.lua_rc,(uint32_t)(uintptr_t)ret);
 save(&s->lua.app_runctx,(uint32_t)(uintptr_t)ret);
 save(&s->app.stage,4);
 boot_mark("H3 lua-returned\n",16);
 return (int)(uintptr_t)ret;
}
static int app_plausible(uint32_t p) {
 return p && !(p&3) && ((p>=0x20080000u && p<0x20200000u) ||
  (p>0x3c356ca8u && p<0x3cfefdf8u));
}
static int app_is_quickapp_page(uint32_t p) {
 static const uint32_t want[5]=
  {0x0c590575u,0x0c590139u,0x0c5901f1u,0x0c5902c1u,0x0c585ce1u};
 static const uint8_t off[5]={0x4c,0x50,0x5c,0x64,0x68};
 if(!app_plausible(p))return 0;
 for(int i=0;i<5;i++) {
  uint32_t v=0;copy(&v,(const void *)(p+off[i]),4);
  if(v!=want[i])return 0;
 }
 return 1;
}
static int app_inject(State *s) {
 if(load(&s->app.state))return load(&s->app.patch)==1?0:-43;
 uint32_t counter=0;
 copy(&counter,(const void *)APP_ID_COUNTER,2);
 save(&s->app.counter_before,counter);
 if(!counter || counter>0x0fff)return -40;
 if(app_lookup(counter))return -41;
 /* InstalledApp (0x138) + one names entry (0x50), allocated once
    and never freed: the framework copies appinfo into its ctx,
    but the strings and this block must outlive registration —
    the launcher name getter dereferences appinfo+0x20 on every
    list rebuild. Field offsets per scanInstalledApp / the stock
    appinfo builder (0x0c2e8034): package +0, icon +0x80,
    versionName +0xc0, versionCode +0x100, fingerprint +0x10c,
    names count +0x130, names ptr +0x134. */
 uint8_t *inst=zalloc(0x138);
 uint8_t *names=zalloc(0x50);
 if(!inst || !names)return -12;
 copy(inst,"com.bandchat.chat",18);
 copy(inst+0x80,"icon.bin",9);
 copy(inst+0xc0,"1.0.0-beta.1",13);
 *(uint32_t *)(inst+0x100)=1;
 *(uint32_t *)(inst+0x130)=1;
 *(uint32_t *)(inst+0x134)=(uint32_t)(uintptr_t)names;
 copy(names,"defaults",9);
 copy(names+0x10,"\xe7\x8e\xaf\xe8\x81\x8a",7); /* 环聊 */
 /* appinfo 0x24 exactly as the stock builder fills it: package,
    localized name (names[0].value), icon, versionName,
    fingerprint ptr, versionCode, flags bytes, -1, InstalledApp*. */
 uint32_t *info=zalloc(0x24);
 if(!info)return -12;
 info[0]=(uint32_t)(uintptr_t)inst;
 info[1]=(uint32_t)(uintptr_t)(names+0x10);
 info[2]=(uint32_t)(uintptr_t)(inst+0x80);
 info[3]=(uint32_t)(uintptr_t)(inst+0xc0);
 info[4]=(uint32_t)(uintptr_t)(inst+0x10c);
 info[5]=1;info[6]=0;info[7]=(uint32_t)-1;
 info[8]=(uint32_t)(uintptr_t)inst;
 save(&s->app.desc30,(uint32_t)(uintptr_t)inst);
 save(&s->app.desc34,1);
 save(&s->app.id,counter);
 int rc=quickapp_register_app(counter,info);
 save(&s->app.rc,(uint32_t)rc);
 copy(&counter,(const void *)APP_ID_COUNTER,2);
 save(&s->app.counter_after,counter);
 if(rc)return rc;
 save(&s->app.state,1);
 uint32_t desc=(uint32_t)(uintptr_t)app_lookup(load(&s->app.id));
 save(&s->app.desc,desc);
 if(!app_plausible(desc)) {save(&s->app.patch,2);return -42;}
 uint32_t page=0;
 if(app_is_quickapp_page(desc))page=desc;
 for(int i=0;i<16 && !page;i++) {
  uint32_t cand=0;copy(&cand,(const void *)(desc+i*4),4);
  if(app_is_quickapp_page(cand))page=cand;
  else if(app_plausible(cand)) {
   for(int j=0;j<16 && !page;j++) {
    uint32_t cand2=0;copy(&cand2,(const void *)(cand+j*4),4);
    if(app_is_quickapp_page(cand2))page=cand2;
   }
  }
 }
 if(!page) {save(&s->app.patch,2);return -43;}
 save(&s->app.page,page);
 uint32_t create=(uint32_t)(uintptr_t)app_on_create;
 uint32_t noop=(uint32_t)(uintptr_t)app_noop;
 copy((void *)(page+0x4c),&create,4);
 copy((void *)(page+0x50),&noop,4);
 copy((void *)(page+0x5c),&noop,4);
 { uint32_t destroy=(uint32_t)(uintptr_t)app_on_destroy;
   copy((void *)(page+0x64),&destroy,4); }
 copy((void *)(page+0x68),&noop,4);
 clean_d(0);clean_d(1);barrier();invalidate_i(0);invalidate_i(1);barrier();
 save(&s->app.patch,1);save(&s->app.state,2);
 return 0;
}
/* beta.23 op 39 "register system widget" (route C, RAM only).
   beta.16 reboot root cause (found 2026-12-18 by disassembly):
   quickapp_register_app builds the app descriptor on its stack
   with +0x34 = 0x0c2e922d, a log-and-return-1 callback, and
   register_pages copies the whole 0x40 descriptor into the app
   object. But app+0x34 is the framework's widgets header slot
   {u16 count, hashmap, desc*...} (stock apps carry 0 there;
   unregister reads its count). beta.16 called register_widgets
   (table+0x34, file 0x3d1e2c) with that callback still in the
   slot, so the firmware took the append path and realloc()ed a
   flash function pointer -> reboot. Fix: before registering,
   if app+0x34 holds a flash-range callback, clear it to 0 so
   register_widgets takes the fresh-alloc path exactly like a
   stock app; if it already holds a plausible heap header that
   contains our widget_id, registration is already done
   (idempotent); anything else is refused (-49) untouched.
   Descriptor shape mirrors stock media (file 0x71f6e4):
   type=3, style=0x12, app_id, widget_id=app_id<<16|1,
   sub_count=1, sub_id array, create/destroy/event/noop,
   get_name, get_preview. Create runs the Lua friend-list page
   /data/bandchat/widget.lua with the same lua_page machinery
   as app_on_create; tapping a friend writes widget.txt and
   the app shell jumps into that chat on open. No file layout
   is touched: home.db and apps.json are never written, RAM
   registration vanishes on reboot, re-running the installer
   (which re-registers after inject) restores it. Stage
   markers W1/W2/W3 land in boot.log. */
static int widget_noop(void *a,void *b,void *c) {
 (void)a;(void)b;(void)c;return 0;
}
static const char *widget_name(void *sub) {
 (void)sub;return "\xe7\x8e\xaf\xe8\x81\x8a"; /* 环聊 */
}
static const char *widget_preview(void *sub) {
 (void)sub;return "/resource/app/media/widget_dark21.bin";
}
static int widget_create(void *a,void *parent,void *sub) {
 (void)a;(void)sub;
 boot_mark("W4 widget-create\n",17);
 uint32_t ctx[4]={0,0,0,0};
 void *obj=lua_page_obj(parent);
 if(!obj)return 0;
 lua_page_prepare(obj);
 lua_page_size(obj,212,520);
 ctx[0]=(uint32_t)(uintptr_t)obj;
 ctx[1]=0x0c6c7d99u;
 ctx[2]=0x0c6c65adu;
 uint32_t lua_state=0;
 copy(&lua_state,(const void *)0x200c3680u,4);
 void *ret=lua_run_q66(lua_state,
  "/data/bandchat/widget.lua",ctx);
 save(&ble_state()->lua.widget_runctx,(uint32_t)(uintptr_t)ret);
 boot_mark("W5 widget-lua-returned\n",23);
 return (int)(uintptr_t)ret;
}
static int widget_destroy(void *a,void *b,void *c) {
 (void)a;(void)b;(void)c;
 boot_mark("W9 widget-destroy\n",18);
 lua_runctx_destroy(&ble_state()->lua.widget_runctx);
 return 0;
}
static int widget_register(State *s) {
 if(load(&s->widget.state))return 0;
 uint32_t id=load(&s->app.id);
 if(!load(&s->app.state) || !id || id>0x0fff)return -45;
 uint32_t app=(uint32_t)(uintptr_t)app_lookup(id);
 if(!app_plausible(app))return -46;
 boot_mark("W1 widget-lookup\n",17);
 /* The beta.16 crash slot: clear a flash callback, keep a
    real header, refuse anything unknown. */
 uint32_t slot=0;
 copy(&slot,(const void *)(app+0x3c),4);
 save(&s->widget.desc,slot);
 if(slot) {
  /* q66 descriptor +0x3c is constructed 0 (no Band 10 flash
     callback in the slot); anything non-zero must already be a
     plausible header containing our widget, else refuse. */
  if(!app_plausible(slot))return -49;
  uint16_t count=0;
  copy(&count,(const void *)slot,2);
  if(count>64)return -49;
  for(int i=0;i<count;i++) {
   uint32_t d=0,wid=0;
   copy(&d,(const void *)(slot+8+i*4),4);
   if(app_plausible(d))copy(&wid,(const void *)(d+4),4);
   if(wid==((id<<16)|1u)) {
    save(&s->widget.rc,0);save(&s->widget.state,1);
    save(&s->widget.desc,d);
    return 0;
   }
  }
 }
 uint8_t *desc=zalloc(0x38);
 uint32_t *sub=zalloc(4);
 uint8_t *stub=zalloc(0x10);
 uint8_t *pkg=zalloc(18);
 if(!desc || !sub || !stub || !pkg)return -12;
 copy(pkg,"com.bandchat.chat",18);
 *(uint32_t *)(stub+0xc)=(uint32_t)(uintptr_t)pkg;
 uint32_t *d=(uint32_t *)desc;
 d[0]=(id<<16);                     /* q66: app_id<<16, low half 0 (home filters byte0!=0) */
 d[1]=(id<<16)|1u;                  /* widget_id */
 d[3]=1;                            /* sub_count */
 d[4]=(uint32_t)(uintptr_t)sub;     /* sub_id array (zeroed) */
 d[6]=(uint32_t)(uintptr_t)widget_create;
 d[7]=(uint32_t)(uintptr_t)widget_destroy;
 d[8]=(uint32_t)(uintptr_t)widget_noop;
 d[9]=(uint32_t)(uintptr_t)widget_noop;
 d[10]=(uint32_t)(uintptr_t)widget_name;
 d[11]=(uint32_t)(uintptr_t)widget_preview;
 uint16_t total_before=0;
 copy(&total_before,(const void *)(APP_FRAMEWORK_TABLE+0x0e),2);
 uint32_t desc_ptr=(uint32_t)(uintptr_t)desc;
 clean_d(0);clean_d(1);barrier();
 register_widgets(stub,&desc_ptr,1);
 boot_mark("W3 widget-registered\n",21);
 uint16_t total_after=0;
 copy(&total_after,(const void *)(APP_FRAMEWORK_TABLE+0x0e),2);
 save(&s->widget.total,total_after);
 save(&s->widget.desc,desc_ptr);
 uint32_t header=0,last=0;uint16_t count=0;
 copy(&header,(const void *)(app+0x3c),4);
 if(app_plausible(header)) {
  copy(&count,(const void *)header,2);
  if(count)copy(&last,(const void *)(header+8+(count-1)*4),4);
 }
 if(total_after!=total_before+1 || last!=desc_ptr) {
  save(&s->widget.rc,(uint32_t)-48);return -48;
 }
 save(&s->widget.rc,0);save(&s->widget.state,1);
 return 0;
}
/* beta.33 op 40 "launch app from widget", queued: the tile
   friend tap writes widget.txt, then the widget Lua posts
   op40 through the mw shared-memory channel. beta.32 called
   navigate_app synchronously on this worker while the tile
   Lua click handler was still blocked on the UI thread
   polling the ack (up to 40 os.execute mw spawns) -- the
   band rebooted on tap (hardware 2026-12-19 01:28 CST).
   Page transition racing a live tile click handler / a
   blocked UI thread is the prime suspect; navigate_app's
   own dispatch (vtable+0x18) has unknown thread affinity,
   and every stock caller runs on the UI thread. So op40
   now only queues: the worker counts down ~700 ms of
   100 ms ticks (the widget Lua also defers its post by a
   250 ms one-shot timer and no longer polls the ack), then
   calls navigate_app exactly like a launcher icon
   short-press (zeroed 0x2c action, +6 id, +8 priority 1,
   no animation pairs, no param pointer) with the UI idle
   and the click handler long returned. navigate_app
   pre-checks the id and abandons cleanly when the page is
   gone. boot.log: W6 queued, W7 navigate, W8 returned;
   rc lands in app.desc34. If this still reboots, W7
   without W8 proves the dispatch itself cannot run off
   the UI thread and the next step is a UI-thread timer
   hook or degrade to widget.txt + hint. The countdown is
   a worker-local (the staged PIC image allows no BSS):
   app_launch validates and queues, the worker loop counts
   down and fires launch_fire. */
static int app_launch(State *s) {
 uint32_t id=load(&s->app.id);
 if(!load(&s->app.state) || !id || id>0x0fff)return -45;
 boot_mark("W6 launch-queued\n",17);
 return 0;
}
static void launch_fire(State *s) {
 uint32_t id=load(&s->app.id);
 if(!load(&s->app.state) || !id || id>0x0fff) {
  save(&s->app.desc34,(uint32_t)-45);return;
 }
 uint32_t action[11]={0,0,0,0,0,0,0,0,0,0,0};
 *(uint16_t *)((uint8_t *)action+6)=(uint16_t)id;
 action[2]=1;
 boot_mark("W7 launch-navigate\n",19);
 int rc=navigate_app(action);
 save(&s->app.desc34,(uint32_t)rc);
 boot_mark("W8 launch-returned\n",19);
}
static int command(State *s,uint32_t op) {
 if(op==1) { /* Attach only after the previous link and scan have finished. */
  if(load(&s->connected)||load(&s->scanning))return -16;
  save(&s->closing,0);__atomic_fetch_add(&s->generation,1,__ATOMIC_RELEASE);return 0;
 }
 if(op==10) {save(&s->closing,1);return s->control_armed?0:close_link(s);}
 /* beta.31: widget launch must work while the app is closed
    (closing may be set by the silence watchdog); it touches
    no BLE state, so it bypasses the closing gate. */
 if(op==40)return app_launch(s);
 if(load(&s->closing))return -125;
 /* P2b server test ops: no client connection is needed. */
 if(op==20)return server_start(s);
 if(op==21)return server_stop(s);
 /* P2b test3 staged ops (one server call per op, in order): 23 enable,
    24 short-fn registration, 25 builder, 26 IPC 67 adv start, 27 IPC 68
    stop. Out-of-order stages are refused (-22) by the stage functions.
    P2b test5 Track B: 28 IPC 128 register, 29 IPC 132 start — the
    builder-free path (P2B-BUILDER-CRASH.md). The staged sequence in
    test5 is 23 -> 28 -> 29 -> 26; ops 24/25 stay compiled but the
    test5 UI does not offer them.
    P2b test6: 30 is variant A (IPC 67 with an mm_malloc opaque,
    P2B-IPC67-CRASH.md H2); the test6 UI offers 30 instead of 26, and
    variant B (bttool adv start) runs in Lua via NSH exec, not as a
    native op. Op 26 stays compiled for the old tests.
    P2b test7: 31 prepares a true SRAM-heap opaque (sram_zalloc) and
    32 broadcasts IPC 67 with it (variant A', P2B-IPC67-CRASH2.md
    §10). Op 30 stays compiled but the test7 UI never offers it —
    its opaque is Umem, not SRAM. Variant B' (bttool via piped stdin)
    runs in Lua via NSH exec, not as a native op.
    P2b test8: 33 broadcasts IPC 67 with the stock-static opaque
    0x20083a0c (variant A'', P2B-IPC67-CRASH3.md §7.1) — identical
    to op 32 except the opaque is a constant, so there is no
    prepare step. Ops 31/32 stay compiled but the test8 UI never
    offers them. Variant B'' (bttool stdin probe, two stages) runs
    in Lua via NSH exec, not as a native op.
    P2b test9: op 29 is idempotent (CRASH4 §4.3 — a second start
    after a stop returns 0 with step=3 instead of re-sending IPC
    132, which bluetoothd refused with rc=5 on test8); op 34 is
    the "adv alive" check (CRASH4 §6.1 — walks the SAL advertiser
    list for N = *(adv_ptr+8), returns 1 present / 0 absent;
    test9e corrects the node/list layout — N is a Umem heap node
    in a sentinel doubly-linked list, see srv_adv_alive).
    Ops 31/32 stay compiled but the test9 UI never offers them.
    Variant B'' is ABANDONED in test9 (CRASH4 §5 — the block is
    in system()/NSH spawning, before bttool ever starts, so no
    Lua exec shape can work); test9 sends no os.execute at all. */
 if(op==23)return srv_enable(s);
 if(op==24)return srv_short(s);
 if(op==25)return srv_builder(s);
 if(op==26)return srv_adv(s);
 if(op==27)return server_stop(s);
 if(op==28) { uint32_t old_reg=0;if(s->length>=4)copy(&old_reg,s->data,4);return srv_register(s,old_reg); }
 if(op==29)return srv_start_ipc(s);
 if(op==30)return srv_adv_heap(s);
 if(op==31)return srv_adv_prepare(s);
 if(op==32)return srv_adv_sram(s);
 if(op==33)return srv_adv_stock(s);
 if(op==34)return srv_adv_alive(s);
 if(op==35)return srv_adv_type5(s);
 if(op==36)return srv_notify(s);
 if(op==37)return srv_notify_data(s);
 if(op==38)return app_inject(s);
 if(op==39)return widget_register(s);
 if(op==2) {
  if(load(&s->scanning)||load(&s->connected))return -16;
  /* q66 params are 5 bytes {mode,legacy,type,PHY,filter-policy};
     {1,1,1,0,0} is the beta.33 {mode1,legacy,active,PHY0} intent
     in q66 field order. Filter NULL (stock high-duty does this). */
  uint8_t params[5]={1,1,1,0,0};
  zero(s->seen,sizeof(s->seen));save(&s->scanning,1);
  void *p=scan_start(s->instance,params,0,s->scan_cb);
  if(!p) {save(&s->scanning,0);return -5;}
  s->scan=p;return 0;
 }
 if(op==3)return stop_scan(s);
 if(op==4) {
  if(load(&s->scanning)||load(&s->connected)||s->length!=6)return -16;
  save(&s->connected,1);int rc=client_connect(s->client,s->data,0xff); /* q66 addr type unknown/auto, as Band 10 hardcoded */
  if(rc)save(&s->connected,0);return rc;
 }
 if(load(&s->connected)!=2)return -107;
 if(op==5) {
  /* beta.11: 20-byte data = uuid20 -> discover only that
     service (docs/abi.md: discover(client, uuid20* or NULL)).
     Full discovery walks every stock service and the link
     died mid-walk on hardware (DISC-107/-110); a targeted
     discover is one ATT exchange. No data = full, as before. */
  if(s->length==20)return discover(s->client,s->data);
  return discover(s->client,0);
 }
 if(op==6) {uint8_t raw[28]={0},attr[32]={0};int rc=get_attribute(s->client,(uint16_t)s->a,raw);
  /* q66 attr is 28B {kind@0,handle@2,uuid16@8,props@24}; convert to
     the beta.33 32B event layout Lua parses. */
  copy(attr,raw+2,2);attr[4]=16;copy(attr+8,raw+8,16);attr[24]=raw[0];copy(attr+28,raw+24,4);
  event(11,rc,s->a,0,attr,32);return rc;}
 if(op==7)return read_request(s->client,(uint16_t)s->a);
 if(op==8) {if(s->control_count || load(&s->control_waiting))return -16;if(!s->length || s->length>LIMIT)return -22;return write_request(s->client,(uint16_t)s->a,s->data,(uint16_t)s->length);}
 if(op==9) {if(s->b>1)return -22;return subscribe(s->client,(uint16_t)s->a,(uint16_t)s->b);}
 if(op==11 || op==12) {
  if(!s->a || s->length!=(op==11?60u:36u))return -22;
  copy(s->stop_frames,s->data+(op==11?24:0),36);
  s->control_armed=1;
  control_begin(s,load(&s->request),s->a,s->data,op==11?2:3,op==12);return 0;
 }
 return -22;
}
static int worker(int argc,char **argv) {
 (void)argc;(void)argv;State *s=ble_state();
 s->scan_cb[0]=16;s->scan_cb[1]=(uintptr_t)on_scan;s->scan_cb[2]=(uintptr_t)on_scan_started;s->scan_cb[3]=(uintptr_t)on_scan_stopped;
 s->gatt_cb[0]=52;s->gatt_cb[1]=(uintptr_t)on_connected;s->gatt_cb[2]=(uintptr_t)on_disconnected;
 s->gatt_cb[3]=(uintptr_t)on_discovered;s->gatt_cb[4]=(uintptr_t)on_read;s->gatt_cb[5]=(uintptr_t)on_write;
 s->gatt_cb[6]=(uintptr_t)on_subscribed;s->gatt_cb[7]=(uintptr_t)on_notify;
 s->instance=instance_create();
 int rc=s->instance?client_create(s->instance,&s->client,s->gatt_cb):-5;
 if(rc) {save(&s->error,(uint32_t)rc);save(&s->status,2);return 0;}
 save(&s->status,1);
 uint32_t beat=load(&s->heartbeat),silent=0,scan_ticks=0,connect_ticks=0;
 uint32_t launch_countdown=0;
 for(;;) {
  uint32_t background=load(&s->ui_suspended);
  uint32_t now=load(&s->heartbeat);
  if(background || now!=beat){beat=now;silent=0;}else if(silent<50)++silent;
  /* test10 screen-off survival: on hardware (2026-12-12) the band
     rebooted ~1 min after a phone connected with the screen
     timing out, and stayed up 204 s connected with a 20-min
     screen timeout. Screen off stops the Lua timer; if the
     suspend callback does not run, heartbeat stops and this
     watchdog would set closing and tear down under an active
     GATT connection. While advertising (srv step 4), the
     resident must outlive Lua: never set closing from silence,
     never run teardown. Chat needs screen-off operation; the
     advertiser/registration live in bluetoothd, not Lua. */
  uint32_t serving=load(&s->srv.adv_running);
  if(silent>=50 && !serving)save(&s->closing,1);
  if(load(&s->closing) && !serving) {
   if(load(&s->connected)==2 && s->control_armed) {
    if(!s->control_shutdown) {s->control_shutdown=1;control_begin(s,0,s->control_handle,s->stop_frames,3,1);}
   }else {int r=close_link(s);if(r)save(&s->error,(uint32_t)r);}
  }
  uint32_t req=load(&s->request);
  if(req!=load(&s->ack)) {
   uint32_t op=load(&s->command);
   int r=command(s,op);save(&s->ack_error,(uint32_t)r);
   /* beta.33: op40 queued ok -> navigate after countdown. */
   if(op==40 && r==0)launch_countdown=8;
   save(&s->ack_generation,load(&s->generation));save(&s->ack,req);
  }
  if(load(&s->scanning)==2) {if(background || ++scan_ticks>=100)stop_scan(s);}else scan_ticks=0;
  if(load(&s->connected)==1) {if(++connect_ticks>=150)save(&s->closing,1);}else connect_ticks=0;
  control_tick(s);
  /* beta.33: queued widget launch counts down here so
     navigate_app runs ~700 ms after the tile tap, UI idle. */
  if(launch_countdown && --launch_countdown==0)launch_fire(s);
  /* BLE socket callbacks have their own thread. An established sleeping link
     needs no Lua heartbeat and no 10 Hz management polling. Keep fast polling
     during scan/connection teardown and pending commands. */
  uint32_t idle=(background || serving) && (!load(&s->closing) || serving) && !load(&s->scanning) &&
                load(&s->connected)!=1 && load(&s->connected)!=3 &&
                load(&s->request)==load(&s->ack) && !s->control_count && !load(&s->control_waiting) &&
                !launch_countdown;
  delay_us(idle?1000000:100000);
 }
}
int o66_payload(volatile o66_mailbox *m) {
 /* This bootstrap is synchronous; only a copied Umem image can outlive it. */
 uint32_t n=m->input;if(n<128 || n>32768 || (n&3))return -22;
 uint8_t *p=zalloc(n+sizeof(State));if(!p)return -12;
 uintptr_t addr=(uintptr_t)p;
 if((addr&7)||addr<=0x3c356ca8u || addr+n+sizeof(State)>0x3cfefdf8u) {release(p);return -14;}
 const uint8_t *source=(const uint8_t *)m+32;
 copy(p,source,n);State *s=(State *)(p+n);
 s->magic=MAGIC;s->version=VERSION;s->image_size=n;
 *(uint32_t *)(p+4)=0;s->image_crc=crc(p,n);*(uint32_t *)(p+4)=(uintptr_t)s;
 /* ble_state() in the copied image now resolves to persistent state. */
 clean_d(0);clean_d(1);barrier();invalidate_i(0);invalidate_i(1);barrier();
 uintptr_t fn=(uintptr_t)worker;
 uintptr_t source_code=(uintptr_t)source-0x20000000u;
 int (*entry)(int,char **)=(int (*)(int,char **))(fn-source_code+addr-0x20000000u);
 /* Independent NuttX task, following system() nxposix_spawn (not a pthread
    in the short-lived NSH task group). attr size/layout verified in firmware. */
 uint32_t attr[5]={0};int rc=spawn_attr_init(attr);
 if(rc) {release(p);return -rc;}
 ((uint8_t *)attr)[0]=4;((uint8_t *)attr)[1]=100;attr[3]=8192;
 char *args[1]={0};
 rc=task_spawn("q66_ble",entry,0,attr,args,0);
 if(rc<0) {release(p);return rc;}
 s->thread=(uint32_t)rc;
 m->output=(uintptr_t)s;return 0;
}
