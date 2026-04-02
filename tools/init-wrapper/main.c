#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

extern char **environ;

static const char *CACHE_DEV = "/dev/block/sda28";
static const char *USERDATA_DEV = "/dev/block/sda31";
static const char *STAGE1_LOG = "/cache/recovery/andr0vps-ramdisk-init.log";
static const char *STAGE2_LOG = "/system/var/log/andr0vps-boot.log";
static const char *STAGE1_PREFIX = "andr0vps-ramdisk-init";
static const char *STAGE2_PREFIX = "andr0vps-handoff";

static void pause_forever(void) {
  for (;;) {
    pause();
  }
}

static bool file_exists(const char *path) {
  struct stat st;
  return path != NULL && stat(path, &st) == 0;
}

static void ensure_dir(const char *path, mode_t mode) {
  char tmp[PATH_MAX];
  size_t len;
  char *cursor;

  if (path == NULL || path[0] == '\0') {
    return;
  }

  len = strnlen(path, sizeof(tmp) - 1);
  if (len == 0 || len >= sizeof(tmp)) {
    return;
  }

  memcpy(tmp, path, len);
  tmp[len] = '\0';

  if (len > 1 && tmp[len - 1] == '/') {
    tmp[len - 1] = '\0';
  }

  for (cursor = tmp + 1; *cursor != '\0'; ++cursor) {
    if (*cursor != '/') {
      continue;
    }
    *cursor = '\0';
    mkdir(tmp, mode);
    *cursor = '/';
  }

  mkdir(tmp, mode);
}

static void ensure_parent_dir(const char *path, mode_t mode) {
  char tmp[PATH_MAX];
  size_t len;
  char *slash;

  if (path == NULL || path[0] == '\0') {
    return;
  }

  len = strnlen(path, sizeof(tmp) - 1);
  if (len == 0 || len >= sizeof(tmp)) {
    return;
  }

  memcpy(tmp, path, len);
  tmp[len] = '\0';

  slash = strrchr(tmp, '/');
  if (slash == NULL || slash == tmp) {
    if (slash == tmp) {
      ensure_dir("/", mode);
    }
    return;
  }

  *slash = '\0';
  ensure_dir(tmp, mode);
}

static void write_all_fd(int fd, const char *buf, size_t len) {
  while (len > 0) {
    ssize_t written = write(fd, buf, len);
    if (written < 0) {
      if (errno == EINTR) {
        continue;
      }
      return;
    }
    buf += (size_t)written;
    len -= (size_t)written;
  }
}

static void append_line(const char *path, const char *msg) {
  int fd;

  if (path == NULL || path[0] == '\0') {
    return;
  }

  ensure_parent_dir(path, 0755);
  fd = open(path, O_CREAT | O_WRONLY | O_APPEND | O_CLOEXEC, 0644);
  if (fd < 0) {
    return;
  }

  write_all_fd(fd, msg, strlen(msg));
  write_all_fd(fd, "\n", 1);
  close(fd);
}

static void write_text_file(const char *path, const char *value, mode_t mode) {
  int fd;

  if (path == NULL || value == NULL) {
    return;
  }

  ensure_parent_dir(path, 0755);
  fd = open(path, O_CREAT | O_WRONLY | O_TRUNC | O_CLOEXEC, mode);
  if (fd < 0) {
    return;
  }

  write_all_fd(fd, value, strlen(value));
  close(fd);
}

static void write_device_line(const char *path, const char *msg) {
  int fd;

  fd = open(path, O_WRONLY | O_CLOEXEC);
  if (fd < 0) {
    return;
  }

  write_all_fd(fd, msg, strlen(msg));
  write_all_fd(fd, "\n", 1);
  close(fd);
}

static void log_line(const char *log_path, const char *prefix, const char *fmt, ...) {
  char detail[768];
  char line[1024];
  va_list ap;

  va_start(ap, fmt);
  vsnprintf(detail, sizeof(detail), fmt, ap);
  va_end(ap);

  snprintf(line, sizeof(line), "[%s] %s", prefix, detail);
  write_device_line("/dev/console", line);
  write_device_line("/dev/kmsg", line);
  append_line(log_path, line);
}

static void log_errno(const char *log_path, const char *prefix, const char *action) {
  log_line(log_path, prefix, "%s failed: %s", action, strerror(errno));
}

static int mount_if_needed(const char *source, const char *target, const char *fstype, unsigned long flags, const char *data) {
  ensure_dir(target, 0755);
  if (mount(source, target, fstype, flags, data) == 0) {
    return 0;
  }
  return errno == EBUSY ? 0 : -1;
}

static void mount_basics(void) {
  mount_if_needed("proc", "/proc", "proc", 0, "");
  mount_if_needed("sysfs", "/sys", "sysfs", 0, "");
  mount_if_needed("devtmpfs", "/dev", "devtmpfs", 0, "");
}

static void mount_cache(void) {
  ensure_dir("/cache/recovery", 0755);
  mount_if_needed(CACHE_DEV, "/cache", "ext4", 0, "");
  ensure_dir("/cache/recovery", 0755);
}

static bool mount_userdata_debug(void) {
  ensure_dir("/mnt/andr0vps-debug", 0755);
  return mount_if_needed(USERDATA_DEV, "/mnt/andr0vps-debug", "ext4", 0, "") == 0;
}

static void write_stage1_marker(const char *argv0) {
  char marker[256];

  ensure_dir("/mnt/andr0vps-debug/var/lib/andr0vps", 0755);
  snprintf(marker, sizeof(marker), "argv0=%s\nstage=stage1-wrapper\n", argv0);
  write_text_file("/mnt/andr0vps-debug/var/lib/andr0vps/first-stage-hook.seen", marker, 0644);
}

static void disable_panics(void) {
  write_text_file("/proc/sys/kernel/panic", "0\n", 0644);
  write_text_file("/proc/sys/kernel/panic_on_oops", "0\n", 0644);
  write_text_file("/proc/sys/kernel/hung_task_panic", "0\n", 0644);
  write_text_file("/proc/sys/kernel/hung_task_timeout_secs", "0\n", 0644);
}

static void move_mount_if_present(const char *src, const char *dst) {
  if (!file_exists(src)) {
    return;
  }
  ensure_dir(dst, 0755);
  mount(src, dst, "", MS_MOVE, "");
}

static void log_cmdline(const char *log_path, const char *prefix) {
  int fd;
  ssize_t nread;
  char buf[1024];

  fd = open("/proc/cmdline", O_RDONLY | O_CLOEXEC);
  if (fd < 0) {
    return;
  }

  nread = read(fd, buf, sizeof(buf) - 1);
  close(fd);
  if (nread <= 0) {
    return;
  }

  buf[nread] = '\0';
  while (nread > 0 && (buf[nread - 1] == '\n' || buf[nread - 1] == '\r')) {
    buf[nread - 1] = '\0';
    --nread;
  }
  log_line(log_path, prefix, "cmdline: %s", buf);
}

static void stage1(const char *argv0) {
  static const char *probe_paths[] = {
      "/usr/bin/init",
      "/usr/bin/busybox",
      "/usr/sbin/init",
      "/lib/systemd/systemd",
  };
  char *const init_argv[] = {"/init.real", NULL};
  size_t i;

  mount_basics();
  mount_cache();

  log_line(STAGE1_LOG, STAGE1_PREFIX, "wrapper init entered argv0=%s", argv0);
  log_cmdline(STAGE1_LOG, STAGE1_PREFIX);
  log_line(STAGE1_LOG, STAGE1_PREFIX, "userdata block device %s", file_exists(USERDATA_DEV) ? "present" : "missing");

  if (mount_userdata_debug()) {
    log_line(STAGE1_LOG, STAGE1_PREFIX, "userdata mounted for debug probe");
    for (i = 0; i < sizeof(probe_paths) / sizeof(probe_paths[0]); ++i) {
      char full_path[PATH_MAX];

      snprintf(full_path, sizeof(full_path), "/mnt/andr0vps-debug%s", probe_paths[i]);
      log_line(STAGE1_LOG, STAGE1_PREFIX, "%s %s", file_exists(full_path) ? "found" : "missing", probe_paths[i]);
    }
    write_stage1_marker(argv0);
    umount("/mnt/andr0vps-debug");
  } else {
    log_line(STAGE1_LOG, STAGE1_PREFIX, "userdata debug mount failed");
  }

  log_line(STAGE1_LOG, STAGE1_PREFIX, "handing control to /init.real");
  execve("/init.real", init_argv, environ);
  log_errno(STAGE1_LOG, STAGE1_PREFIX, "exec /init.real");
  pause_forever();
}

static void stage2(const char *argv0) {
  char *const handoff_argv[] = {"/system/bin/busybox", "switch_root", "/system", "/sbin/init", NULL};

  ensure_dir("/system/dev", 0755);
  ensure_dir("/system/proc", 0755);
  ensure_dir("/system/sys", 0755);
  ensure_dir("/system/run", 0755);
  ensure_dir("/system/var/log", 0755);
  ensure_dir("/system/mnt", 0755);

  mount_basics();
  mount_cache();
  disable_panics();

  log_line(STAGE2_LOG, STAGE2_PREFIX, "linux handoff wrapper invoked argv0=%s", argv0);
  move_mount_if_present("/vendor", "/system/vendor");
  move_mount_if_present("/product", "/system/product");
  move_mount_if_present("/odm", "/system/odm");
  move_mount_if_present("/system_ext", "/system/system_ext");
  move_mount_if_present("/metadata", "/system/metadata");
  move_mount_if_present("/mnt", "/system/mnt");
  move_mount_if_present("/proc", "/system/proc");
  move_mount_if_present("/sys", "/system/sys");
  move_mount_if_present("/dev", "/system/dev");

  log_line(STAGE2_LOG, STAGE2_PREFIX, "switch_root to Debian rootfs on userdata");
  execve("/system/bin/busybox", handoff_argv, environ);
  log_errno(STAGE2_LOG, STAGE2_PREFIX, "exec switch_root");
  pause_forever();
}

int main(int argc, char **argv) {
  const char *argv0 = (argc > 0 && argv[0] != NULL) ? argv[0] : "/init";

  if (strncmp(argv0, "/system/", 8) == 0) {
    stage2(argv0);
    return 0;
  }

  stage1(argv0);
  return 0;
}
