#include <stddef.h>

#include "Native/henge-ios-jit.h"
#include "Native/henge-vm.h"
#include "Native/henge-tl.h"
#include "Native/HuskRPPairing.h"
#include "hvsparse.h"

/* host/zipread.c: a ZIP64-safe member reader for IPSW BuildManifest.plist.
   Returns 0 with a malloc'd buffer (free with henge_zip_free) or -1 and a message. */
int henge_zip_read_member(const char *archive_path, const char *member,
                          void **data, size_t *size, char *error, size_t error_size);
void henge_zip_free(void *data);
