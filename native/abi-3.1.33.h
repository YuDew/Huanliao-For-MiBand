/* o66cn 3.1.33 code-view Thumb entries used by the bridge. See PORT-3.1.33.md.
 * Re-derived from vela_ap.bin SHA-256 f8d5e314c6297e43d24078c5dc1f3b7205612d9a49f8d29d2ec45a2f959b9df7
 * (7,522,928 bytes). Do NOT use for 3.1.28 — see native/abi.h for that firmware.
 * Shifts vs 3.1.28: BLE cluster +0xFA8, client_connect/task_spawn +0x1150,
 * barrier/clean_d +0x1148, early system functions unchanged.
 * Confidence per entry is in PORT-3.1.33.md; all HIGH except clean_d (MEDIUM-HIGH).
 */
#ifndef O66_BLE_ABI_3133_H
#define O66_BLE_ABI_3133_H
#include <stdint.h>
#include <stddef.h>
#define FW(address, result, ...) ((result (*)(__VA_ARGS__))(uintptr_t)(address))
// 0x0c121d74 -> mm_zalloc (unchanged from 3.1.28). 0x0c121dc8 is mm_malloc, MUST NOT be used here.
#define zalloc FW(0x0c121d75, void *, uint32_t)
#define release FW(0x0c11eee9, void, void *)
#define delay_us FW(0x0c11ed99, int, uint32_t)
#define spawn_attr_init FW(0x0c11372d, int, void *)
#define task_spawn FW(0x0c510e39, int, const char *, int (*)(int,char **), const void *, const void *, char *const *, char *const *)
#define instance_create FW(0x0c4cd959, void *, void)
#define client_create FW(0x0c4c74d1, int, void *, void **, const void *)
#define client_connect FW(0x0c5065dd, int, void *, const void *)
#define client_disconnect FW(0x0c4c75cd, int, void *)
#define discover FW(0x0c4c75f9, int, void *, const void *)
#define get_attribute FW(0x0c4c7639, int, void *, uint16_t, void *)
#define read_request FW(0x0c4c7675, int, void *, uint16_t)
#define write_request FW(0x0c4c7873, int, void *, uint16_t, const void *, uint16_t)
#define subscribe FW(0x0c4c76a3, int, void *, uint16_t, uint16_t)
#define scan_start FW(0x0c4cd7d1, void *, void *, const void *, const void *, const void *)
#define scan_stop FW(0x0c4c7e6b, int, void *, void *)
#define clean_d FW(0x0c56b3f3, void, void)
#define invalidate_i FW(0x0c0a181f, void, void)
#define barrier FW(0x0c55a207, void, void)
/* IPC dispatch (not a public entry in 3.1.28 abi.h, but every wrapper BLs to it):
 * 0x0c4c6fe0, 612-byte message, IPC numbers 109-119 / 213-214 (client), 68-69 (gap/advertising path). */
/* GATT dispatcher (callbacks, events 258-265): 0x0c4c8db4 (re-derived, HIGH-MEDIUM). */
/* client_delete (not called by bridge): 0x0c4c756d, IPC 110. */

/* P2b GATT-server entries (3.1.33). Thumb-bit-set addresses; see P2B-UNICORN.md.
   enable takes a (event, status) callback; invoked with (10, 1) on success.
   short-fn registers the service and returns the server-instance record
   (clobbers the first 4 bytes of the element array it is given); the builder
   builds the handle tables from a PRISTINE element copy plus the service
   struct {count, elements}. notify needs a live connection object. */
#define server_enable FW(0x0c4caa15, int, void (*)(uint32_t, uint32_t))
#define server_short FW(0x0c4cacf5, int, void *, const void *, uint32_t)
#define server_builder FW(0x0c4caf3d, int, void *, const void *)
#define server_notify FW(0x0c4cb1f9, int, void *, void *, uint32_t, const void *, uint32_t)
/* P2b Track B (IPC path, test5): the register/start workers. reg_worker
   takes (client, flag-out, 0x20090758) and writes the registration
   object to *flag; start_worker takes (object, service {count, elements})
   and dispatches IPC 132 with a copy of the element table. The 0x20090758
   constant is what the bttool register handler 0x0c4d86c5 passes for all
   three services; the stock caller at 0x0c53bdf8 passes 0x20091624 for a
   different service. See P2B-BUILDER-CRASH.md section 6. */
#define reg_worker FW(0x0c4c788d, int, void *, void *, uint32_t)
#define start_worker FW(0x0c4c79d9, int, void *, const void *)
/* P2b test12 unregister worker (IPC 129): fn(reg_obj). Firmware
   0x0c4c7940 sends opcode 0x81 with [reg_obj+8] (bluetoothd server
   object), on reply 0 removes reg_obj from [instance+0xac] list
   (0x0c4c65cc, whose list destructor frees svc list + reg_obj),
   zeroes *([reg_obj+0xc]) (the flag-out word, our srv.reg_obj),
   and destroys the list if it emptied. Bluetoothd dispatch
   0x0c52120e calls SAL vtable+8 (delete) and frees the client
   reg_obj pointer. No UUID dedupe exists in register/start:
   IPC 128 always allocates a new reg_obj + server object and
   IPC 132 always adds the element table again. */
#define unreg_worker FW(0x0c4c7941, int, void *)
/* P2b test13 diagnostics: client list helpers the dispatcher itself
   uses to walk [instance+0xac] (0x0c4c8db4): first(list)->node,
   data(node)->reg_obj, next(list,node)->node (two args: head in
   r0, node in r1; disasm 0x0c4c643c — test13/14 called it with
   one arg, garbage r1, latent OOB read; fixed in test15).
   Read-only snapshot use. */
#define list_first FW(0x0c4c641d, void *, void *)
#define list_data FW(0x0c4c6461, void *, void *)
#define list_next FW(0x0c4c643d, void *, void *, void *)
/* P2b test10 notify (Track B): bttool notify_custom wrapper -> IPC 137.
   Disassembly (0x0c4c7baa -> sender 0x0c4c7b5a): (reg_obj, peer_addr_6,
   handle_offset, data, len_on_stack); len <= 0x202 else rc 5. IPC 137
   msg: +0x2c [reg_obj+8], +0x30 peer 6 bytes, +0x36 handle u16,
   +0x38 len u16, +0x3a data. Stock callers pass small handle offsets
   (2, 0x13, 0x1c, 0x1f), not absolute handles. rc is the bluetoothd
   reply status byte (0 = queued/accepted, not proof of delivery). */
#define notify_ipc137 FW(0x0c4c7bab, int, void *, const void *, uint32_t, const void *, uint32_t)
/* beta.26 mailbox poll: SAL send_response (P2B-WRITE-PATH.md sec.5,
   P2B-SERVER-HUNT.md: BL callers 0x0c4c6584/0x0c4ca7e2/0x0c4ca82a
   inside SAL). (peer_addr_6, request_key, data, len); the gatts
   submsg-3 static read replies exactly this way, and a
   handler-backed read handler is expected to call it itself.
   Our read handler never did, so a client read of TX h62 had no
   reply path. beta.26 replies with the latest op37 frame. */
#define send_response FW(0x0c4d3471, int, const void *, uint32_t, const void *, uint32_t)
/* Advertising: params is a 0x1c-byte struct (interval u32 at +0x10); the
   wrapper returns a 12-byte adv struct (handle at +8) for ipc68_stop. */
#define ipc67_start FW(0x0c4c7d85, void *, void *, const void *, const void *, uint32_t, const void *, uint32_t, uint32_t)
#define ipc68_stop FW(0x0c4c7e41, int, void *, void *)
/* P2b test6 variant A: mm_malloc (0x0c121dc8). CORRECTION (P2B-IPC67-CRASH2.md
   §2, C2): the test6 comment below was WRONG — mm_malloc is NOT the
   firmware (NuttX) heap allocator. It loads its heap descriptor from
   [0x20093708] (literal cell 0x0c121de8) — the Umem heap (descriptor
   base 0x3c336f00, heap_start 0x3C337078, heap_end 0x3CFEFFF8). So
   test6 variant A's "heap opaque" was a Umem (0x3c...) block, exactly
   like op 26's &srv.opaque — test6 A was a null test for H2. Op 30
   stays compiled (and its tests still pass) but the test7 UI no longer
   offers it. The SRAM heap is a second mm_initialize heap (descriptor
   base 0x200eab80, range 0x200eacf8-0x2015f274, global [0x200935f4]),
   reached ONLY via the SRAM allocators below. */
#define mm_malloc FW(0x0c121dc9, void *, uint32_t)
/* P2b test7 variant A' (H2, correctly this time): SRAM-heap allocators.
   Both load the heap descriptor from [0x200935f4] (literal cells
   0x0c121e6c / 0x0c121da8 — verified from vela_ap.bin in the test7
   build pass) and call the shared malloc core 0x0c121ba4 (SRAM malloc)
   or the malloc+memset core 0x0c121d0c (SRAM zalloc). Expected block
   range 0x200eacf8-0x2015f274. A block from either allocator is SRAM,
   never Umem. test7 uses sram_zalloc for the 64-byte opaque (already
   zeroed; bridge.c zeroes it again for safety). Never free the block:
   the advertiser template callback can fire after the adv call returns. */
#define sram_malloc FW(0x0c121e5d, void *, uint32_t)
#define sram_zalloc FW(0x0c121d99, void *, uint32_t)
/* P2b test21/22 app injection (APP-INJECTION-FW-NOTES.md): runtime
   in-memory registration only; never writes apps.json. register
   takes (uint16_t id, appinfo 0x24) and builds a quickapp page.
   test22: the page on_create handler replicates the stock luapp
   create (file 0x21bd38) step for step — parent object, init,
   prepare, size 212x520, ctx {obj, 0x0c2bbcf5, 0x0c2b9019} — but
   runs miwear_lua_run on the ABSOLUTE shell path
   /data/bandchat/app.lua. The stock create joins the CURRENT
   watchface dir with the script name, so switching watchface
   after install black-screened the app on hardware (test21);
   the absolute path decouples the app from the face entirely.
   Lua state global [0x200a2a98] as in the stock create. */
#define quickapp_register_app FW(0x0c2ebb9d, int, uint32_t, const void *)
#define lua_page_obj FW(0x0c23222f, void *, void *)
/* test23: lua_page_init takes the page object in r0 (stock luapp
   create leaves obj in r0 across the call; init forwards it with
   r1=0, r2=0xfffff). test22 declared it void(void), so the
   compiled handler loaded the function pointer itself into r0
   and blx'ed — init received 0x0c26c929 as its object and the
   band black-screened/rebooted on app open (hardware
   2026-12-14). The onband mock recorded no argument and
   repeated the wrong assumption, hence the simulator pass. */
#define lua_page_init FW(0x0c26c929, void, void *)
#define lua_page_prepare FW(0x0c3826f1, void, void *)
#define lua_page_size FW(0x0c26cc77, void, void *, uint32_t, uint32_t)
#define miwear_lua_run FW(0x0c463e8d, void *, void *, const char *, void *)
/* beta.31 widget tap-to-app: navigate_app is what the launcher
   icon short-press (0x0c2bb6f4, event 4) calls with a zeroed
   0x2c action, action+6 = app id (u16), action+8 = 1 priority,
   animation pairs at +0x14/+0x20 (omittable: stock minimal
   caller 0x0c2c8704 passes zero animation). It pre-checks the
   id via the framework table and abandons with an eventbus
   note instead of crashing when the page is gone; dispatch is
   [[0x200816a0]+4]+0x18(id, param, anim1, anim2). The Lua
   navigator module only has finish (close page), so there is
   no Lua-layer launch; op40 is the launch path. */
#define navigate_app FW(0x0c44f74d, int, void *)
/* test23 boot.log stage markers from the native handler. fd API
   verified in firmware: open(path,flags,mode) 0x0c39547c (the
   fopen core 0x0c1ca310 calls it), write(fd,buf,len)
   0x0c3955dc, close(fd) 0x0c394d10. Flags decoded from the
   fopen core mode parse: O_RDONLY=1, O_WRONLY=2, O_CREAT=4,
   O_EXCL=8, O_APPEND=0x10, O_TRUNC=0x20, binary 0x400; append
   write = 0x16, mode 0x1b6 (0666) as the core passes. */
#define fw_open FW(0x0c39547d, int, const char *, int, int)
#define fw_write FW(0x0c3955dd, int, int, const void *, uint32_t)
#define fw_close FW(0x0c394d11, int, int)
#endif
