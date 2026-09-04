#include <janet.h>
extern void janet_lib_net(JanetTable *);
JANET_MODULE_ENTRY(JanetTable *env) {
    janet_lib_net(env);
}
