// Minimal libmtp helper: send a file into a specific MTP folder by parent id.
// The stock mtp-sendfile can only write to the storage root, not GARMIN/Apps,
// so we set parent_id (and the storage id, auto-detected) on the file metadata.
//
//   clang send.c -I"$(brew --prefix libmtp)/include" \
//        -L"$(brew --prefix libmtp)/lib" -lmtp -o send
//   LANG=en_US.UTF-8 ./send bin/voidlog.prg voidlog.prg 16777221
//
// args: <local-path> <remote-name> <parent-folder-id> [storage-id]
#include <libmtp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(int argc, char **argv) {
    if (argc < 4) {
        fprintf(stderr, "usage: send <local> <remote-name> <parent-id> [storage-id]\n");
        return 2;
    }
    const char *local = argv[1];
    const char *remote = argv[2];
    uint32_t parent = (uint32_t) strtoul(argv[3], NULL, 0);

    FILE *fp = fopen(local, "rb");
    if (!fp) { fprintf(stderr, "cannot open %s\n", local); return 2; }
    fseek(fp, 0, SEEK_END);
    long size = ftell(fp);
    fclose(fp);

    LIBMTP_Init();
    LIBMTP_mtpdevice_t *dev = LIBMTP_Get_First_Device();
    if (!dev) { fprintf(stderr, "No MTP device found\n"); return 1; }

    if (dev->storage == NULL) {
        LIBMTP_Get_Storage(dev, LIBMTP_STORAGE_SORTBY_NOTSORTED);
    }
    uint32_t storage_id = (argc >= 5)
        ? (uint32_t) strtoul(argv[4], NULL, 0)
        : (dev->storage ? dev->storage->id : 0);

    LIBMTP_file_t *f = LIBMTP_new_file_t();
    f->filename = strdup(remote);
    f->filesize = (uint64_t) size;
    f->parent_id = parent;
    f->storage_id = storage_id;
    f->filetype = LIBMTP_FILETYPE_UNKNOWN;

    int ret = LIBMTP_Send_File_From_File(dev, local, f, NULL, NULL);
    if (ret != 0) {
        LIBMTP_Dump_Errorstack(dev);
        LIBMTP_Clear_Errorstack(dev);
    } else {
        printf("OK: sent %s -> parent %u, storage 0x%08x, %ld bytes\n",
               remote, parent, storage_id, size);
    }
    LIBMTP_destroy_file_t(f);
    LIBMTP_Release_Device(dev);
    return ret;
}
