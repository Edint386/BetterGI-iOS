#pragma once
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>

// Synchronous. Events 0..5 = poll, publish, display PIN, store in Keychain, authenticated, installing.
// A false callback result cancels the operation. The byte pointer is valid only during the callback.
typedef bool (*BGIRecoveryCallback)(void *context, int32_t event, const uint8_t *data, size_t count);
int32_t bgi_recovery_run(int32_t action, const uint8_t *record, size_t count,
                         uint16_t port, const char *directory, BGIRecoveryCallback callback, void *context);
bool bgi_recovery_image_valid(const char *directory);
