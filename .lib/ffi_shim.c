#include <janet.h>
extern void janet_lib_ffi(JanetTable *);
JANET_MODULE_ENTRY(JanetTable *env) {
    janet_lib_ffi(env);
}
