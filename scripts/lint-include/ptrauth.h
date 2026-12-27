// Minimal ptrauth.h for syntax-only linting on Linux.
// The community iPhoneOS SDK mirror ships no ptrauth.h and Linux clang has no
// such header either; these intrinsics only need to type-check, never to
// produce real pointers. Never used for a real build.
#ifndef LINT_PTRAUTH_H
#define LINT_PTRAUTH_H
#include <stdint.h>

typedef enum {
    ptrauth_key_asia = 0,
    ptrauth_key_asib,
    ptrauth_key_asda,
    ptrauth_key_asdb,
    ptrauth_key_process_independent_code,
    ptrauth_key_process_dependent_code,
    ptrauth_key_process_independent_data,
    ptrauth_key_process_dependent_data,
    ptrauth_key_function_pointer,
    ptrauth_key_return_address,
    ptrauth_key_frame_pointer,
    ptrauth_key_block_function,
    ptrauth_key_cxx_vtable_pointer,
    ptrauth_key_method_list_pointer,
    ptrauth_key_block_descriptor_pointer,
    ptrauth_key_objc_isa_pointer,
    ptrauth_key_objc_super_pointer
} ptrauth_key;

static inline void *ptrauth_strip(const void *p, ptrauth_key k) { (void)k; return (void *)p; }
static inline uintptr_t ptrauth_string_discriminator(const char *s) { (void)s; return 0; }
static inline uintptr_t ptrauth_blend_discriminator(const void *p, uintptr_t d) { (void)p; (void)d; return 0; }
static inline void *ptrauth_sign_unauthenticated(void *p, ptrauth_key k, uintptr_t d) { (void)k; (void)d; return p; }
static inline void *ptrauth_auth_data(const void *p, ptrauth_key k, uintptr_t d) { (void)k; (void)d; return (void *)p; }
static inline void *ptrauth_auth_function(const void *p, ptrauth_key k, uintptr_t d) { (void)k; (void)d; return (void *)p; }

#endif
