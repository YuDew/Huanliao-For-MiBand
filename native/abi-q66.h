/* q66 (Xiaomi Band 11 / Band 11 NFC) firmware 4.100.211 code-view
 * Thumb entries used by the bridge. See PORT-MI11-BUILD.md for the
 * evidence grade of every entry. Firmware: vela_ap 12,386,940 bytes,
 * SHA-256 88b17bc5b6f7942985b59421ff0521ca37d14d51b388f0d8ad1ec2932e61126b,
 * code base 0x0c0c0000, rodata view base 0x2c0c0000.
 * Static/Unicorn evidence only; NOT hardware-proven. Do not use on
 * Band 10 (o66) firmware.
 */
#ifndef Q66_BLE_ABI_4100211_H
#define Q66_BLE_ABI_4100211_H
#include <stdint.h>
#include <stddef.h>
#define FW(address, result, ...) ((result (*)(__VA_ARGS__))(uintptr_t)(address))

/* Allocators / runtime. Umem slot 0x200b2660, SRAM slot 0x200b0298. */
#define zalloc FW(0x0c3513e9, void *, uint32_t)
#define mm_malloc FW(0x0c351725, void *, uint32_t)
#define sram_malloc FW(0x0c350749, void *, uint32_t)
#define sram_zalloc FW(0x0c350e79, void *, uint32_t)
#define release FW(0x0c34cd2d, void, void *)
#define delay_us FW(0x0c34cc3d, int, uint32_t)
#define spawn_attr_init FW(0x0c3496e9, int, void *)
#define task_spawn FW(0x0c8ca931, int, const char *, int (*)(int,char **), const void *, const void *, char *const *, char *const *)

/* BLE client (IPC 116-126, i.e. Band 10 numbers +7).
 * client_connect gained a third argument: address type byte,
 * 0xff = unknown/auto (bttool passes 0xff, stock passes the scan
 * result type). get_attribute output shrank 32 -> 28 bytes;
 * bridge-q66.c converts it back to the beta.33 event layout. */
#define instance_create FW(0x0c46d655, void *, void)
#define client_create FW(0x0c46b581, int, void *, void **, const void *)
#define client_connect FW(0x0c46b689, int, void *, const void *, uint32_t)
#define client_disconnect FW(0x0c46b6c9, int, void *)
#define discover FW(0x0c46b6f9, int, void *, const void *)
#define get_attribute FW(0x0c46b73d, int, void *, uint16_t, void *)
#define read_request FW(0x0c46b77f, int, void *, uint16_t)
#define write_request FW(0x0c46b9b5, int, void *, uint16_t, const void *, uint16_t)
#define subscribe FW(0x0c46b7b3, int, void *, uint16_t, uint16_t)
/* Scan is NOT in the +7 block: scan_start IPC237, scan_stop inner
 * IPC238. Use the scan_stop wrapper (NULL instance/cookie -> 0),
 * which is what stock callers use. Params are 5 bytes
 * {mode, legacy, active, phy, filter_policy}; the firmware frees
 * the cookie after started-failure and after stopped. */
#define scan_start FW(0x0c46c04f, void *, void *, const void *, const void *, const void *)
#define scan_stop FW(0x0c46c0f1, int, void *, void *)

/* Cache maintenance takes a controller selector on q66:
 * 0 = 0x07ffa000, 1 = 0x07ffc000, anything else is a no-op.
 * (Band 10 had separate no-arg interior entries.) Call both. */
#define clean_d FW(0x0c940165, int, int)
#define invalidate_i FW(0x0c0c1801, int, int)
#define barrier FW(0x0c0ce677, void, void)

/* GATT server. Source element layout (56 bytes) is identical to
 * Band 10; instance server-reg list moved +0xac -> +0xcc.
 * server_notify 0x0c475421 is the notification variant (log string
 * bt_sal_gatt_server_send_notification); 0x0c4754cd is indication.
 * The bridge does not call either; notify goes through the public
 * IPC144 wrapper (named notify_ipc137 after Band 10 IPC137). */
#define server_enable FW(0x0c474de9, int, void (*)(uint32_t, uint32_t))
#define server_short FW(0x0c4768f5, int, void *, const void *, uint32_t)
#define server_builder FW(0x0c47515d, int, void *, const void *)
#define server_notify FW(0x0c475421, int, void *, void *, uint32_t, const void *, uint32_t)
#define reg_worker FW(0x0c46b9cd, int, void *, void *, uint32_t)
#define start_worker FW(0x0c46bb21, int, void *, const void *)
#define unreg_worker FW(0x0c46ba81, int, void *)
#define list_first FW(0x0c466039, void *, void *)
#define list_data FW(0x0c46607d, void *, void *)
#define list_next FW(0x0c466059, void *, void *, void *)
#define notify_ipc137 FW(0x0c46bd2d, int, void *, const void *, uint32_t, const void *, uint32_t)
/* beta.26 mailbox poll reply path (SAL send_response). */
#define send_response FW(0x0c4726ed, int, const void *, uint32_t, const void *, uint32_t)
/* Advertising IPC67/68 unchanged. Params type byte moved to +6
 * (bridge sets pm[6]=5); stock opaque is 0x20083a0c. */
#define ipc67_start FW(0x0c46bf61, void *, void *, const void *, const void *, uint32_t, const void *, uint32_t, uint32_t)
#define ipc68_stop FW(0x0c46c005, int, void *, void *)

/* App injection / widget / launch framework.
 * quickapp_register_app(id, appinfo 0x24) as on Band 10; page
 * lifecycle slots +0x4c/+0x50/+0x5c/+0x64/+0x68 unchanged, stock
 * callbacks differ (see bridge-q66.c fingerprint). There is no
 * standalone miwear_lua_run / lua_page_init on q66: stock runs
 * obj -> prepare -> size and an inlined Lua sequence inside
 * render_file_create. Lua state global is 0x200c3680. */
#define quickapp_register_app FW(0x0c58d531, int, uint32_t, const void *)
#define lua_page_obj FW(0x0c38310b, void *, void *)
#define lua_page_prepare FW(0x0c4fc59d, void, void *)
#define lua_page_size FW(0x0c38cb65, void, void *, uint32_t, uint32_t)
/* Inlined miwear_lua_run sequence inside render_file_create
 * (0x0c6ccb7d), mapped 1:1 against Band 10 miwear_lua_run:
 * thread create, runctx zalloc(0x70), push C closure
 * 0x0c6db181, pushstring path (pmain loadfiles it), push state, push ctx,
 * pcall(3,1,0,0,0), toboolean(-1); error path cleans thread. */
#define lua_thread_create FW(0x0c70a119, void *, void)
#define lua_push_closure FW(0x0c709d8f, void, void *, uint32_t, uint32_t)
#define lua_pushstring FW(0x0c7092d1, void, void *, const char *)
#define lua_push_ptr FW(0x0c70935b, void, void *, void *)
#define lua_pcall FW(0x0c709755, int, void *, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t)
#define lua_toboolean FW(0x0c70913f, int, void *, int)
#define lua_thread_cleanup FW(0x0c6d9611, void, void *)
#define lua_runctx_free FW(0x0c8fadad, void, void *)
/* Destroy cleanup, same shape as q66 render runctx release
 * (0x0c6c7779): reparent obj, clear flag, free runctx. */
#define lua_obj_parent FW(0x0c4fc30d, void *, void)
#define lua_obj_set_parent FW(0x0c38a1b5, void, void *, void *)
#define lua_obj_clear_flag FW(0x0c37a171, void, void *, uint32_t)
#define register_widgets FW(0x0c6ae1a9, void, void *, uint32_t *, uint32_t)
#define navigate_app FW(0x0c6a4ee9, int, void *)
#define fw_open FW(0x0c342c99, int, const char *, int, int)
#define fw_write FW(0x0c3404cf, int, int, const void *, uint32_t)
#define fw_close FW(0x0c3382c9, int, int)
#endif
