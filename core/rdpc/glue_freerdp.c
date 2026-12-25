//go:build linux && cgo && !android

#include <pthread.h>
#include <stdlib.h>
#include <string.h>

#include <freerdp/channels/cliprdr.h>
#include <freerdp/client.h>
#include <freerdp/client/cliprdr.h>
#include <freerdp/client/cmdline.h>
#include <freerdp/event.h>
#include <freerdp/codec/color.h>
#include <freerdp/freerdp.h>
#include <freerdp/gdi/gdi.h>
#include <freerdp/input.h>
#include <freerdp/settings.h>
#include <winpr/synch.h>
#include <winpr/wlog.h>

#include "_cgo_export.h"
#include "glue.h"

// The client context: FreeRDP's, plus the Go session it belongs to.
typedef struct {
	rdpClientContext common;
	uintptr_t handle;

	// The clipboard channel (NULL until the server opens it) and this
	// device's clipboard as the server gets it, in clipFormat: text as
	// UTF-16LE with a terminating 0, or an image as a DIB.
	CliprdrClientContext* cliprdr;
	pthread_mutex_t clipMu;
	BYTE* clip;
	size_t clipLen;
	UINT32 clipFormat;
	UINT32 requested; // the format asked of the server last

	// The desktop size Go was last told: the graphics pipeline can resize
	// the desktop (ResetGraphics) without DesktopResize.
	UINT32 width, height;
} pstContext;

#define CF_UNICODETEXT_ID 13
#define CF_DIB_ID 8

struct pst_session {
	rdpContext* ctx;
	HANDLE wake;
};

static uintptr_t handle_of(rdpContext* c) { return ((pstContext*)c)->handle; }

static BOOL pst_begin_paint(rdpContext* c) {
	rdpGdi* gdi = c->gdi;
	if (!gdi || !gdi->primary || !gdi->primary->hdc || !gdi->primary->hdc->hwnd)
		return TRUE;
	HGDI_WND w = gdi->primary->hdc->hwnd;
	if (w->invalid)
		w->invalid->null = TRUE;
	w->ninvalid = 0;
	return TRUE;
}

static BOOL pst_end_paint(rdpContext* c) {
	rdpGdi* gdi = c->gdi;
	if (!gdi || !gdi->primary || !gdi->primary->hdc || !gdi->primary->hdc->hwnd)
		return TRUE;
	HGDI_WND w = gdi->primary->hdc->hwnd;
	if (!w->invalid || w->invalid->null)
		return TRUE;
	pstContext* pc = (pstContext*)c;
	if (pc->width != gdi->width || pc->height != gdi->height) {
		pc->width = gdi->width;
		pc->height = gdi->height;
		pstResize(handle_of(c), (char*)gdi->primary_buffer, gdi->stride, gdi->width, gdi->height);
	}
	for (INT32 i = 0; i < w->ninvalid; i++) {
		HGDI_RGN r = &w->cinvalid[i];
		pstPaint(handle_of(c), (char*)gdi->primary_buffer, gdi->stride, gdi->width, gdi->height, r->x, r->y, r->w,
		         r->h);
	}
	w->invalid->null = TRUE;
	w->ninvalid = 0;
	return TRUE;
}

static BOOL pst_desktop_resize(rdpContext* c) {
	rdpGdi* gdi = c->gdi;
	rdpSettings* s = c->settings;
	if (!gdi || !gdi_resize(gdi, freerdp_settings_get_uint32(s, FreeRDP_DesktopWidth),
	                        freerdp_settings_get_uint32(s, FreeRDP_DesktopHeight)))
		return FALSE;
	((pstContext*)c)->width = gdi->width;
	((pstContext*)c)->height = gdi->height;
	pstResize(handle_of(c), (char*)gdi->primary_buffer, gdi->stride, gdi->width, gdi->height);
	return TRUE;
}

// --- clipboard (cliprdr, text only) ---------------------------------------

static UINT clip_send_format_list(pstContext* pc) {
	CliprdrClientContext* cl = pc->cliprdr;
	CLIPRDR_FORMAT f = {.formatId = 0, .formatName = NULL};
	CLIPRDR_FORMAT_LIST list = {0};
	list.common.msgType = CB_FORMAT_LIST;
	pthread_mutex_lock(&pc->clipMu);
	if (pc->clip) {
		f.formatId = pc->clipFormat;
		list.numFormats = 1;
		list.formats = &f;
	}
	pthread_mutex_unlock(&pc->clipMu);
	return cl->ClientFormatList(cl, &list);
}

static UINT clip_monitor_ready(CliprdrClientContext* cl, const CLIPRDR_MONITOR_READY* ready) {
	(void)ready;
	pstContext* pc = (pstContext*)cl->custom;
	CLIPRDR_GENERAL_CAPABILITY_SET general = {0};
	general.capabilitySetType = CB_CAPSTYPE_GENERAL;
	general.capabilitySetLength = CB_CAPSTYPE_GENERAL_LEN;
	general.version = CB_CAPS_VERSION_2;
	general.generalFlags = CB_USE_LONG_FORMAT_NAMES;
	CLIPRDR_CAPABILITIES caps = {0};
	caps.common.msgType = CB_CLIP_CAPS;
	caps.cCapabilitiesSets = 1;
	caps.capabilitySets = (CLIPRDR_CAPABILITY_SET*)&general;
	UINT rc = cl->ClientCapabilities(cl, &caps);
	if (rc != CHANNEL_RC_OK)
		return rc;
	return clip_send_format_list(pc);
}

static UINT clip_server_capabilities(CliprdrClientContext* cl, const CLIPRDR_CAPABILITIES* caps) {
	(void)cl;
	(void)caps;
	return CHANNEL_RC_OK;
}

// The server's clipboard changed: say so, and fetch its text, or else its
// image, if it has one.
static UINT clip_server_format_list(CliprdrClientContext* cl, const CLIPRDR_FORMAT_LIST* list) {
	pstContext* pc = (pstContext*)cl->custom;
	CLIPRDR_FORMAT_LIST_RESPONSE resp = {0};
	resp.common.msgType = CB_FORMAT_LIST_RESPONSE;
	resp.common.msgFlags = CB_RESPONSE_OK;
	UINT rc = cl->ClientFormatListResponse(cl, &resp);
	if (rc != CHANNEL_RC_OK)
		return rc;
	UINT32 want = 0;
	for (UINT32 i = 0; i < list->numFormats; i++) {
		UINT32 id = list->formats[i].formatId;
		if (id == CF_UNICODETEXT_ID)
			want = id;
		else if (id == CF_DIB_ID && want == 0)
			want = id;
	}
	if (want == 0)
		return CHANNEL_RC_OK;
	pc->requested = want;
	CLIPRDR_FORMAT_DATA_REQUEST req = {0};
	req.common.msgType = CB_FORMAT_DATA_REQUEST;
	req.requestedFormatId = want;
	return cl->ClientFormatDataRequest(cl, &req);
}

static UINT clip_server_format_list_response(CliprdrClientContext* cl, const CLIPRDR_FORMAT_LIST_RESPONSE* r) {
	(void)cl;
	(void)r;
	return CHANNEL_RC_OK;
}

// The server pastes: send this device's text.
static UINT clip_server_data_request(CliprdrClientContext* cl, const CLIPRDR_FORMAT_DATA_REQUEST* req) {
	pstContext* pc = (pstContext*)cl->custom;
	CLIPRDR_FORMAT_DATA_RESPONSE resp = {0};
	resp.common.msgType = CB_FORMAT_DATA_RESPONSE;
	resp.common.msgFlags = CB_RESPONSE_FAIL;
	BYTE* copy = NULL;
	pthread_mutex_lock(&pc->clipMu);
	if (pc->clip && req->requestedFormatId == pc->clipFormat) {
		copy = malloc(pc->clipLen);
		if (copy) {
			memcpy(copy, pc->clip, pc->clipLen);
			resp.common.msgFlags = CB_RESPONSE_OK;
			resp.common.dataLen = (UINT32)pc->clipLen;
			resp.requestedFormatData = copy;
		}
	}
	pthread_mutex_unlock(&pc->clipMu);
	UINT rc = cl->ClientFormatDataResponse(cl, &resp);
	free(copy);
	return rc;
}

// The server's text arrived.
static UINT clip_server_data_response(CliprdrClientContext* cl, const CLIPRDR_FORMAT_DATA_RESPONSE* resp) {
	pstContext* pc = (pstContext*)cl->custom;
	if (resp->common.msgFlags & CB_RESPONSE_OK && resp->requestedFormatData && resp->common.dataLen > 0)
		pstClipRemote(pc->handle, pc->requested, (char*)resp->requestedFormatData, resp->common.dataLen);
	return CHANNEL_RC_OK;
}

static void pst_channel_connected(void* context, const ChannelConnectedEventArgs* e) {
	pstContext* pc = (pstContext*)context;
	// FreeRDP's own handling: the graphics pipeline (rdpgfx) draws into
	// the GDI like bitmap updates do.
	freerdp_client_OnChannelConnectedEventHandler(context, e);
	if (strcmp(e->name, CLIPRDR_SVC_CHANNEL_NAME) != 0)
		return;
	CliprdrClientContext* cl = (CliprdrClientContext*)e->pInterface;
	cl->custom = pc;
	cl->MonitorReady = clip_monitor_ready;
	cl->ServerCapabilities = clip_server_capabilities;
	cl->ServerFormatList = clip_server_format_list;
	cl->ServerFormatListResponse = clip_server_format_list_response;
	cl->ServerFormatDataRequest = clip_server_data_request;
	cl->ServerFormatDataResponse = clip_server_data_response;
	pc->cliprdr = cl;
}

static void pst_channel_disconnected(void* context, const ChannelDisconnectedEventArgs* e) {
	pstContext* pc = (pstContext*)context;
	freerdp_client_OnChannelDisconnectedEventHandler(context, e);
	if (strcmp(e->name, CLIPRDR_SVC_CHANNEL_NAME) == 0) {
		if (pc->cliprdr)
			pc->cliprdr->custom = NULL;
		pc->cliprdr = NULL;
	}
}

int pst_clip_set(pst_session* s, uint32_t format, const char* data, size_t len) {
	pstContext* pc = (pstContext*)s->ctx;
	BYTE* copy = NULL;
	if (len > 0) {
		copy = malloc(len);
		if (!copy)
			return 0;
		memcpy(copy, data, len);
	}
	pthread_mutex_lock(&pc->clipMu);
	free(pc->clip);
	pc->clip = copy;
	pc->clipLen = len;
	pc->clipFormat = format;
	pthread_mutex_unlock(&pc->clipMu);
	if (!pc->cliprdr)
		return 1; // announced once the channel is up
	return clip_send_format_list(pc) == CHANNEL_RC_OK;
}

static BOOL pst_pre_connect(freerdp* instance) {
	rdpContext* c = instance->context;
	rdpSettings* s = c->settings;
	return freerdp_settings_set_uint32(s, FreeRDP_OsMajorType, OSMAJORTYPE_UNIX) &&
	       freerdp_settings_set_uint32(s, FreeRDP_OsMinorType, OSMINORTYPE_NATIVE_XSERVER) &&
	       PubSub_SubscribeChannelConnected(c->pubSub, pst_channel_connected) >= 0 &&
	       PubSub_SubscribeChannelDisconnected(c->pubSub, pst_channel_disconnected) >= 0;
}

static BOOL pst_post_connect(freerdp* instance) {
	rdpContext* c = instance->context;
	if (!gdi_init(instance, PIXEL_FORMAT_BGRA32))
		return FALSE;
	c->update->BeginPaint = pst_begin_paint;
	c->update->EndPaint = pst_end_paint;
	c->update->DesktopResize = pst_desktop_resize;
	rdpGdi* gdi = c->gdi;
	((pstContext*)c)->width = gdi->width;
	((pstContext*)c)->height = gdi->height;
	pstResize(handle_of(c), (char*)gdi->primary_buffer, gdi->stride, gdi->width, gdi->height);
	return TRUE;
}

static void pst_post_disconnect(freerdp* instance) { gdi_free(instance); }

// Every certificate (the server's, a gateway's, a redirection's) is
// decided in Go: FreeRDP's own store and prompts are never used.
static int pst_verify_x509(freerdp* instance, const BYTE* data, size_t length, const char* hostname, UINT16 port,
                           DWORD flags) {
	(void)port;
	return pstVerify(handle_of(instance->context), (char*)data, length, (char*)hostname, flags);
}

// Credentials come only from the host: FreeRDP asks only for what is
// missing, and then the session fails with the reason (never "cancelled").
static BOOL pst_authenticate(freerdp* instance, char** username, char** password, char** domain,
                             rdp_auth_reason reason) {
	(void)username;
	(void)password;
	(void)domain;
	pstAuthMissing(handle_of(instance->context), (int)reason);
	return FALSE;
}

static BOOL pst_client_new(freerdp* instance, rdpContext* context) {
	(void)context;
	instance->PreConnect = pst_pre_connect;
	// Static channels from the settings: only the clipboard is asked for.
	instance->LoadChannels = freerdp_client_load_channels;
	instance->PostConnect = pst_post_connect;
	instance->PostDisconnect = pst_post_disconnect;
	instance->VerifyX509Certificate = pst_verify_x509;
	instance->AuthenticateEx = pst_authenticate;
	return TRUE;
}

pst_session* pst_new(uintptr_t handle) {
	static int quiet;
	if (!quiet) {
		// FreeRDP logs some errors with a backtrace, and in the app that
		// crashes: libgcc's unwinder then calls the _Unwind_GetIP that
		// Flutter's engine brings, which does not fit it (SIGSEGV). So only
		// fatal messages, unless WLOG_LEVEL asks for more (outside the app:
		// tests, debugging). Why a session failed comes from
		// freerdp_get_last_error, not the log.
		if (!getenv("WLOG_LEVEL"))
			WLog_SetLogLevel(WLog_GetRoot(), WLOG_FATAL);
		quiet = 1;
	}
	RDP_CLIENT_ENTRY_POINTS ep;
	memset(&ep, 0, sizeof(ep));
	ep.Size = sizeof(ep);
	ep.Version = RDP_CLIENT_INTERFACE_VERSION;
	ep.ContextSize = sizeof(pstContext);
	ep.ClientNew = pst_client_new;
	pst_session* s = calloc(1, sizeof(*s));
	if (!s)
		return NULL;
	s->ctx = freerdp_client_context_new(&ep);
	s->wake = CreateEventA(NULL, TRUE, FALSE, NULL);
	if (!s->ctx || !s->wake) {
		pst_free(s);
		return NULL;
	}
	((pstContext*)s->ctx)->handle = handle;
	pthread_mutex_init(&((pstContext*)s->ctx)->clipMu, NULL);
	return s;
}

static BOOL set_str(rdpSettings* st, FreeRDP_Settings_Keys_String k, const char* v) {
	return !v || !*v || freerdp_settings_set_string(st, k, v);
}

int pst_configure(pst_session* s, const char* host, uint32_t port, const char* user, const char* domain,
                  const char* password, uint32_t width, uint32_t height) {
	rdpSettings* st = s->ctx->settings;
	return set_str(st, FreeRDP_ServerHostname, host) && freerdp_settings_set_uint32(st, FreeRDP_ServerPort, port) &&
	       set_str(st, FreeRDP_Username, user) && set_str(st, FreeRDP_Domain, domain) &&
	       set_str(st, FreeRDP_Password, password) &&
	       freerdp_settings_set_uint32(st, FreeRDP_DesktopWidth, width) &&
	       freerdp_settings_set_uint32(st, FreeRDP_DesktopHeight, height) &&
	       freerdp_settings_set_uint32(st, FreeRDP_ColorDepth, 32) &&
	       freerdp_settings_set_bool(st, FreeRDP_SoftwareGdi, TRUE) &&
	       // The graphics pipeline (a dynamic channel): GNOME Remote Desktop
	       // draws only through it; Windows uses it too when offered.
	       freerdp_settings_set_bool(st, FreeRDP_SupportGraphicsPipeline, TRUE) &&
	       freerdp_settings_set_bool(st, FreeRDP_SupportDisplayControl, FALSE) &&
	       freerdp_settings_set_bool(st, FreeRDP_DeviceRedirection, FALSE) &&
	       freerdp_settings_set_bool(st, FreeRDP_RedirectClipboard, TRUE) &&
	       freerdp_settings_set_bool(st, FreeRDP_AudioPlayback, FALSE) &&
	       freerdp_settings_set_bool(st, FreeRDP_AudioCapture, FALSE) &&
	       freerdp_settings_set_bool(st, FreeRDP_ExternalCertificateManagement, TRUE) &&
	       freerdp_settings_set_bool(st, FreeRDP_CertificateCallbackPreferPEM, TRUE) &&
	       freerdp_settings_set_bool(st, FreeRDP_AutoReconnectionEnabled, FALSE) &&
	       freerdp_settings_set_bool(st, FreeRDP_NegotiateSecurityLayer, TRUE);
}

int pst_set_gateway(pst_session* s, const char* host, uint32_t port, int bypass_local, int same_credentials,
                    const char* user, const char* domain, const char* password) {
	rdpSettings* st = s->ctx->settings;
	return set_str(st, FreeRDP_GatewayHostname, host) && freerdp_settings_set_uint32(st, FreeRDP_GatewayPort, port) &&
	       freerdp_settings_set_bool(st, FreeRDP_GatewayEnabled, TRUE) &&
	       freerdp_settings_set_uint32(st, FreeRDP_GatewayUsageMethod, bypass_local ? 2 : 1) &&
	       freerdp_settings_set_bool(st, FreeRDP_GatewayBypassLocal, bypass_local ? TRUE : FALSE) &&
	       freerdp_settings_set_bool(st, FreeRDP_GatewayUseSameCredentials, same_credentials ? TRUE : FALSE) &&
	       freerdp_settings_set_bool(st, FreeRDP_GatewayHttpTransport, TRUE) &&
	       freerdp_settings_set_bool(st, FreeRDP_GatewayRpcTransport, TRUE) &&
	       // With the same credentials FreeRDP still reads the gateway's
	       // own fields: the caller passes the host's user and password.
	       set_str(st, FreeRDP_GatewayUsername, user) && set_str(st, FreeRDP_GatewayDomain, domain) &&
	       set_str(st, FreeRDP_GatewayPassword, password);
}

int pst_add_drive(pst_session* s, const char* name, const char* path) {
	rdpSettings* st = s->ctx->settings;
	const char* params[] = {"drive", name, path};
	return freerdp_client_add_device_channel(st, 3, params) &&
	               freerdp_settings_set_bool(st, FreeRDP_DeviceRedirection, TRUE)
	           ? 1
	           : 0;
}

// FreeRDP's own channels do the work: with these settings its
// load_addins adds rdpsnd (and rdpdr, which Windows wants for sound) and
// audin, and they pick the first audio backend that opens (pulse, alsa).
int pst_set_audio(pst_session* s, int playback, int capture) {
	rdpSettings* st = s->ctx->settings;
	return freerdp_settings_set_bool(st, FreeRDP_AudioPlayback, playback ? TRUE : FALSE) &&
	               freerdp_settings_set_bool(st, FreeRDP_AudioCapture, capture ? TRUE : FALSE)
	           ? 1
	           : 0;
}

int pst_connect(pst_session* s) { return freerdp_connect(s->ctx->instance) ? 1 : 0; }

int pst_wait(pst_session* s, uint32_t timeout_ms) {
	HANDLE hs[MAXIMUM_WAIT_OBJECTS];
	DWORD n = freerdp_get_event_handles(s->ctx, hs, MAXIMUM_WAIT_OBJECTS - 1);
	if (n == 0)
		return 0;
	hs[n++] = s->wake;
	DWORD r = WaitForMultipleObjects(n, hs, FALSE, timeout_ms);
	ResetEvent(s->wake);
	return r == WAIT_FAILED ? 0 : 1;
}

int pst_check(pst_session* s) {
	if (freerdp_shall_disconnect_context(s->ctx))
		return 0;
	return freerdp_check_event_handles(s->ctx) ? 1 : 0;
}

uint32_t pst_last_error(pst_session* s) { return freerdp_get_last_error(s->ctx); }

const char* pst_error_string(uint32_t code) { return freerdp_get_last_error_string(code); }

void pst_wake(pst_session* s) { SetEvent(s->wake); }

void pst_abort(pst_session* s) {
	freerdp_abort_connect_context(s->ctx);
	SetEvent(s->wake);
}

void pst_free(pst_session* s) {
	if (!s)
		return;
	if (s->ctx) {
		pstContext* pc = (pstContext*)s->ctx;
		freerdp_disconnect(s->ctx->instance);
		free(pc->clip);
		pthread_mutex_destroy(&pc->clipMu);
		freerdp_client_context_free(s->ctx);
	}
	if (s->wake)
		CloseHandle(s->wake);
	free(s);
}

int pst_mouse(pst_session* s, uint16_t flags, uint16_t x, uint16_t y) {
	return freerdp_input_send_mouse_event(s->ctx->input, flags, x, y) ? 1 : 0;
}

int pst_xmouse(pst_session* s, uint16_t flags, uint16_t x, uint16_t y) {
	return freerdp_input_send_extended_mouse_event(s->ctx->input, flags, x, y) ? 1 : 0;
}

int pst_key(pst_session* s, int down, uint32_t scancode) {
	return freerdp_input_send_keyboard_event_ex(s->ctx->input, down ? TRUE : FALSE, FALSE, scancode) ? 1 : 0;
}

int pst_pause(pst_session* s) { return freerdp_input_send_keyboard_pause_event(s->ctx->input) ? 1 : 0; }
