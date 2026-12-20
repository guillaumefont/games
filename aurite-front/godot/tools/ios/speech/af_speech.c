// Aurite Front voice orders, iOS: a tiny GDExtension in plain C (no godot-cpp) that exposes one
// static method to GDScript:  ClassDB.class_call_static("AfSpeech", "cmd", op, arg) -> String
// The speech work itself lives in af_speech_ios.m (Apple's on-device recognizer). This file only
// binds it to Godot. Build: tools/ios/speech/build.sh (the iOS workflow runs it on macOS).
#include <stdlib.h>
#include <string.h>
#include "gdextension_interface.h"

// The platform side: returns a UTF-8 string that stays valid until the next call.
const char *af_speech_cmd(const char *op, const char *arg);

static GDExtensionInterfaceGetProcAddress gp;
static GDExtensionClassLibraryPtr lib;
static GDExtensionInterfaceStringNewWithUtf8Chars s_new;
static GDExtensionInterfaceStringToUtf8Chars s_utf8;
static GDExtensionInterfaceStringNameNewWithUtf8Chars sn_new;
static GDExtensionPtrDestructor s_del;
static GDExtensionPtrDestructor sn_del;
static GDExtensionVariantFromTypeConstructorFunc v_from_s;
static GDExtensionTypeFromVariantConstructorFunc s_from_v;

typedef struct { _Alignas(8) unsigned char b[16]; } Opaque; // String / StringName are one pointer

static char *to_c(GDExtensionConstStringPtr s) {
	GDExtensionInt n = s_utf8(s, NULL, 0);
	char *out = malloc((size_t)n + 1);
	s_utf8(s, out, n);
	out[n] = 0;
	return out;
}

static const char *run(GDExtensionConstStringPtr op, GDExtensionConstStringPtr arg) {
	char *o = to_c(op), *a = arg ? to_c(arg) : NULL;
	const char *r = af_speech_cmd(o, a ? a : "");
	free(o); free(a);
	return r ? r : "";
}

static void cmd_call(void *ud, GDExtensionClassInstancePtr inst, const GDExtensionConstVariantPtr *args,
		GDExtensionInt argc, GDExtensionVariantPtr ret, GDExtensionCallError *err) {
	(void)ud; (void)inst;
	if (argc < 1) { err->error = GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS; err->expected = 1; return; }
	if (argc > 2) { err->error = GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS; err->expected = 2; return; }
	Opaque op, arg, out;
	s_from_v(&op, (GDExtensionVariantPtr)args[0]);
	if (argc > 1) s_from_v(&arg, (GDExtensionVariantPtr)args[1]);
	s_new(&out, run(&op, argc > 1 ? &arg : NULL));
	v_from_s(ret, &out);
	s_del(&op); s_del(&out);
	if (argc > 1) s_del(&arg);
	err->error = GDEXTENSION_CALL_OK;
}

static void cmd_ptrcall(void *ud, GDExtensionClassInstancePtr inst, const GDExtensionConstTypePtr *args, GDExtensionTypePtr ret) {
	(void)ud; (void)inst;
	const char *r = run(args[0], args[1]);
	s_del(ret);
	s_new(ret, r);
}

static void free_inst(void *ud, GDExtensionClassInstancePtr inst) { (void)ud; (void)inst; }

static void init(void *ud, GDExtensionInitializationLevel lv) {
	(void)ud;
	if (lv != GDEXTENSION_INITIALIZATION_SCENE) return;
	s_new = (GDExtensionInterfaceStringNewWithUtf8Chars)gp("string_new_with_utf8_chars");
	s_utf8 = (GDExtensionInterfaceStringToUtf8Chars)gp("string_to_utf8_chars");
	sn_new = (GDExtensionInterfaceStringNameNewWithUtf8Chars)gp("string_name_new_with_utf8_chars");
	GDExtensionInterfaceVariantGetPtrDestructor dtor = (GDExtensionInterfaceVariantGetPtrDestructor)gp("variant_get_ptr_destructor");
	s_del = dtor(GDEXTENSION_VARIANT_TYPE_STRING);
	sn_del = dtor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
	v_from_s = ((GDExtensionInterfaceGetVariantFromTypeConstructor)gp("get_variant_from_type_constructor"))(GDEXTENSION_VARIANT_TYPE_STRING);
	s_from_v = ((GDExtensionInterfaceGetVariantToTypeConstructor)gp("get_variant_to_type_constructor"))(GDEXTENSION_VARIANT_TYPE_STRING);

	Opaque cls, parent, mname, rname, a0, a1, empty_s, empty_sn;
	sn_new(&cls, "AfSpeech"); sn_new(&parent, "Object"); sn_new(&mname, "cmd");
	sn_new(&rname, ""); sn_new(&a0, "op"); sn_new(&a1, "arg"); sn_new(&empty_sn, ""); s_new(&empty_s, "");

	GDExtensionClassCreationInfo6 ci;
	memset(&ci, 0, sizeof ci);
	ci.is_abstract = 1;
	ci.is_exposed = 0; // hidden from the editor docs (exposed, the 4.7 editor crashes on quit); GDScript calls still work
	ci.free_instance_func = free_inst;
	ci.icon_path = &empty_s;
	((GDExtensionInterfaceClassdbRegisterExtensionClass6)gp("classdb_register_extension_class6"))(lib, &cls, &parent, &ci);

	GDExtensionPropertyInfo ret = { GDEXTENSION_VARIANT_TYPE_STRING, &rname, &empty_sn, 0, &empty_s, 6 };
	GDExtensionPropertyInfo args[2] = {
		{ GDEXTENSION_VARIANT_TYPE_STRING, &a0, &empty_sn, 0, &empty_s, 6 },
		{ GDEXTENSION_VARIANT_TYPE_STRING, &a1, &empty_sn, 0, &empty_s, 6 },
	};
	GDExtensionClassMethodArgumentMetadata meta[2] = { 0, 0 };
	Opaque defv; // default "" for arg
	_Alignas(8) unsigned char dvar[48];
	s_new(&defv, "");
	v_from_s(dvar, &defv);
	GDExtensionVariantPtr defs[1] = { dvar };
	GDExtensionClassMethodInfo mi;
	memset(&mi, 0, sizeof mi);
	mi.name = &mname;
	mi.call_func = cmd_call;
	mi.ptrcall_func = cmd_ptrcall;
	mi.method_flags = GDEXTENSION_METHOD_FLAG_NORMAL | GDEXTENSION_METHOD_FLAG_STATIC;
	mi.has_return_value = 1;
	mi.return_value_info = &ret;
	mi.argument_count = 2;
	mi.arguments_info = args;
	mi.arguments_metadata = meta;
	mi.default_argument_count = 1;
	mi.default_arguments = defs;
	((GDExtensionInterfaceClassdbRegisterExtensionClassMethod)gp("classdb_register_extension_class_method"))(lib, &cls, &mi);
	((GDExtensionInterfaceVariantDestroy)gp("variant_destroy"))(dvar);
	s_del(&defv); s_del(&empty_s);
	sn_del(&cls); sn_del(&parent); sn_del(&mname); sn_del(&rname); sn_del(&a0); sn_del(&a1); sn_del(&empty_sn);
}

static void deinit(void *ud, GDExtensionInitializationLevel lv) { (void)ud; (void)lv; }

__attribute__((visibility("default")))
GDExtensionBool af_speech_init(GDExtensionInterfaceGetProcAddress p, GDExtensionClassLibraryPtr l, GDExtensionInitialization *r) {
	gp = p; lib = l;
	r->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
	r->userdata = NULL;
	r->initialize = init;
	r->deinitialize = deinit;
	return 1;
}
