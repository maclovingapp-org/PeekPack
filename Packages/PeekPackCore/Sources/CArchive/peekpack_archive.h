// The small part of libarchive's public C interface that PeekPack uses to list an archive.
// macOS ships libarchive in /usr/lib but its SDK has no header for it, so the declarations
// PeekPack needs are written out here. Signatures follow libarchive 3.x (BSD licence).
#ifndef PEEKPACK_ARCHIVE_H
#define PEEKPACK_ARCHIVE_H

#include <stdint.h>
#include <stddef.h>
#include <sys/types.h>
#include <time.h>

struct archive;
struct archive_entry;

#define PEEK_ARCHIVE_EOF 1
#define PEEK_ARCHIVE_OK 0
#define PEEK_ARCHIVE_RETRY (-10)
#define PEEK_ARCHIVE_WARN (-20)
#define PEEK_ARCHIVE_FAILED (-25)
#define PEEK_ARCHIVE_FATAL (-30)

struct archive *archive_read_new(void);
int archive_read_support_filter_all(struct archive *);
int archive_read_support_format_all(struct archive *);
int archive_read_support_format_raw(struct archive *);
int archive_read_support_format_empty(struct archive *);
int archive_read_open_filename(struct archive *, const char *filename, size_t block_size);
int archive_read_next_header(struct archive *, struct archive_entry **);
int archive_read_data_skip(struct archive *);
ssize_t archive_read_data(struct archive *, void *buffer, size_t size);
int archive_read_free(struct archive *);
int archive_read_has_encrypted_entries(struct archive *);

const char *archive_error_string(struct archive *);
int archive_errno(struct archive *);
const char *archive_format_name(struct archive *);
const char *archive_filter_name(struct archive *, int index);
int archive_filter_count(struct archive *);

const char *archive_entry_pathname(struct archive_entry *);
const char *archive_entry_pathname_utf8(struct archive_entry *);
int64_t archive_entry_size(struct archive_entry *);
int archive_entry_size_is_set(struct archive_entry *);
time_t archive_entry_mtime(struct archive_entry *);
int archive_entry_mtime_is_set(struct archive_entry *);
mode_t archive_entry_filetype(struct archive_entry *);
const char *archive_entry_symlink(struct archive_entry *);
int archive_entry_is_encrypted(struct archive_entry *);
int archive_entry_is_data_encrypted(struct archive_entry *);
int archive_entry_is_metadata_encrypted(struct archive_entry *);

#endif
