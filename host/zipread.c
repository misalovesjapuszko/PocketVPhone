/* Reading one file out of an IPSW without unpacking it.

   The IPSWs Apple ships for current devices are ZIP64 archives: the central
   directory sits past 4 GiB and some members are larger than that. libzip is
   already part of the restore stack (idevicerestore reads its images with it),
   so it is the reliable small-member reader on iOS as well. This is used by
   the app for BuildManifest.plist, with vphone's libarchive reader as the
   first choice. */

#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <zip.h>

#define HENGE_ZIP_ERROR_SIZE 512

static void set_error(char *error, size_t error_size, const char *message) {
    if (error == NULL || error_size == 0) return;
    snprintf(error, error_size, "%s", message);
}

static void set_zip_error(char *error, size_t error_size, zip_t *zip, const char *what) {
    if (error == NULL || error_size == 0) return;
    const char *detail = zip_error_strerror(zip_get_error(zip));
    snprintf(error, error_size, "%s: %s", what, detail != NULL ? detail : "unknown zip error");
}

/* 0 and a malloc'd buffer on success; -1 and a message on failure. */
int henge_zip_read_member(const char *archive_path, const char *member,
                          void **data, size_t *size, char *error, size_t error_size) {
    if (data != NULL) *data = NULL;
    if (size != NULL) *size = 0;
    if (archive_path == NULL || member == NULL || data == NULL || size == NULL) {
        set_error(error, error_size, "invalid argument");
        return -1;
    }

    int open_error = 0;
    zip_t *zip = zip_open(archive_path, ZIP_RDONLY, &open_error);
    if (zip == NULL) {
        if (error != NULL && error_size != 0) {
            snprintf(error, error_size, "zip_open: error %d", open_error);
        }
        return -1;
    }

    zip_int64_t index = zip_name_locate(zip, member, 0);
    if (index < 0) {
        set_zip_error(error, error_size, zip, "file not found");
        zip_close(zip);
        return -1;
    }

    zip_stat_t stat;
    zip_stat_init(&stat);
    if (zip_stat_index(zip, index, 0, &stat) != 0) {
        set_zip_error(error, error_size, zip, "cannot stat member");
        zip_close(zip);
        return -1;
    }
    /* A manifest is small; refuse absurd entries before allocating. */
    if ((stat.valid & ZIP_STAT_SIZE) == 0 || stat.size > (zip_uint64_t)(64U << 20)) {
        set_error(error, error_size, "member size is missing or too large");
        zip_close(zip);
        return -1;
    }

    size_t wanted = (size_t)stat.size;
    unsigned char *buffer = malloc(wanted > 0 ? wanted : 1);
    if (buffer == NULL) {
        set_error(error, error_size, "out of memory");
        zip_close(zip);
        return -1;
    }

    zip_file_t *file = zip_fopen_index(zip, index, 0);
    if (file == NULL) {
        set_zip_error(error, error_size, zip, "cannot open member");
        free(buffer);
        zip_close(zip);
        return -1;
    }

    size_t done = 0;
    while (done < wanted) {
        zip_int64_t read = zip_fread(file, buffer + done, wanted - done);
        if (read < 0) {
            set_zip_error(error, error_size, zip, "cannot read member");
            zip_fclose(file);
            free(buffer);
            zip_close(zip);
            return -1;
        }
        if (read == 0) break;
        done += (size_t)read;
    }
    zip_fclose(file);
    zip_close(zip);

    if (done != wanted) {
        set_error(error, error_size, "member is shorter than its central-directory size");
        free(buffer);
        return -1;
    }

    *data = buffer;
    *size = wanted;
    return 0;
}

void henge_zip_free(void *data) {
    free(data);
}
