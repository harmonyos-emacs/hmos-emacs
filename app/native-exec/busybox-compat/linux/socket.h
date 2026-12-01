/* OHOS musl sysroot header compatibility for busybox.
 *
 * The OHOS <linux/socket.h> defines struct sockaddr_storage, which musl's
 * <sys/socket.h> also defines; including both (busybox's netlink/mdev code
 * does) fails with a redefinition.  Rename the kernel tag while including
 * the real header, so userspace keeps musl's definition.
 */
#ifndef OHOS_BUSYBOX_LINUX_SOCKET_COMPAT_H
#define OHOS_BUSYBOX_LINUX_SOCKET_COMPAT_H

#define sockaddr_storage __ohos_linux_sockaddr_storage
#include_next <linux/socket.h>
#undef sockaddr_storage

#endif
