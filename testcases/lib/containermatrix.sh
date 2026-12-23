#!/usr/bin/bash
# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# #############################################
# @Desc : matrix container 用例：4 类存储驱动 × 5 个场景。
#
# 每类驱动用独立的 --root/--runroot（/tmp 下），不污染宿主默认 storage。
# 镜像只用 container.sh 的 ctr_make_tar（本机二进制拼 rootfs）import，不拉外站。
# 驱动已可构造但运行不可用（btrfs 驱动拒绝、fuse-overlayfs 缺包等）判红：
# CM_EVIDENCE 里带 podman info / dnf 查询原文。只有本环境构造不出后端
# （无 loop 设备 / mkfs、mount 失败）才走 255 + skip_reason。
# #############################################

CM_ARGS=()
CM_DRIVER=""
CM_NN=""
CM_ROOT=""
CM_RUNROOT=""
CM_IMAGE=""
CM_TAR=""
CM_VERDICT="fail"
CM_DRIVER_RC=0
CM_DRIVER_INFO=""
CM_DEFAULT_INFO=""
CM_EVIDENCE=""
CM_CONTAINERS=()
CM_PIDS=()
CM_BTRFS_LOOP=0
CM_BTRFS_IMG=""
CM_BTRFS_MNT=""
CM_MKFS_BTRFS=""
CM_FUSE_EVIDENCE=""

function cm_podman() {
    podman "${CM_ARGS[@]}" "$@"
}

# 已装 btrfs-progs 但构造失败（mkfs/mount 报错）：255，证据带失败命令原文。
function cm_btrfs_skip() {
    local evidence=$1
    # pre_test 退出 255 时框架可能不再跑 post_test：先把半成品拆掉再退出。
    if [ -n "${CM_BTRFS_MNT}" ] && mountpoint -q "${CM_BTRFS_MNT}" 2>/dev/null; then
        umount -l "${CM_BTRFS_MNT}" >/dev/null 2>&1
    fi
    if [ -n "${CM_BTRFS_MNT}" ] && ! mountpoint -q "${CM_BTRFS_MNT}" 2>/dev/null; then
        rm -rf "${CM_BTRFS_MNT}"
    fi
    [ -n "${CM_BTRFS_IMG}" ] && rm -f "${CM_BTRFS_IMG}"
    LOG_ERROR "btrfs construction failed: ${evidence}"
    printf 'skip_reason=btrfs-unconstructible %s\n' "${evidence}"
    exit 255
}

# 本环境没有 loop 设备：modprobe loop 之后仍无 /dev/loop*，才走 255。
function cm_btrfs_loop_skip() {
    local evidence=$1
    LOG_ERROR "no loop device: ${evidence}"
    printf 'skip_reason=no-loop-device %s\n' "${evidence}"
    exit 255
}

# tool -> package：mkfs.btrfs/btrfs 来自 btrfs-progs。包在仓但装失败、或包不在仓，
# 都是发行版/仓库缺陷，判红；装完仍缺才带 dnf 原文 red。
function cm_btrfs_ensure_mkfs() {
    local nn=$1 mkfs install_rc list_rc
    local install_log="/tmp/ftcm${nn}.btrfs.install"
    local list_log="/tmp/ftcm${nn}.btrfs.available"
    mkfs=$(command -v mkfs.btrfs 2>/dev/null)
    if [ -z "${mkfs}" ] && [ -x /usr/sbin/mkfs.btrfs ]; then
        mkfs=/usr/sbin/mkfs.btrfs
    fi
    if [ -n "${mkfs}" ]; then
        CM_MKFS_BTRFS=${mkfs}
        return 0
    fi

    DNF_INSTALL btrfs-progs >"${install_log}" 2>&1
    install_rc=$?
    mkfs=$(command -v mkfs.btrfs 2>/dev/null)
    if [ -z "${mkfs}" ] && [ -x /usr/sbin/mkfs.btrfs ]; then
        mkfs=/usr/sbin/mkfs.btrfs
    fi
    if [ -n "${mkfs}" ]; then
        CM_MKFS_BTRFS=${mkfs}
        LOG_INFO "cm_btrfs_ensure_mkfs: installed btrfs-progs (DNF_INSTALL rc=${install_rc})"
        return 0
    fi

    if command -v dnf >/dev/null 2>&1; then
        dnf list --available btrfs-progs >"${list_log}" 2>&1
        list_rc=$?
    else
        printf 'dnf not found in PATH\n' >"${list_log}"
        list_rc=127
    fi
    local install_tail list_raw
    install_tail=$(tail -n 5 "${install_log}" | tr '\n' '|')
    list_raw=$(tr '\n' '|' <"${list_log}")
    if [ "${list_rc}" -eq 0 ] && grep -q '^btrfs-progs' "${list_log}"; then
        LOG_ERROR "pkg=btrfs-progs tool=mkfs.btrfs is in enabled repos but DNF_INSTALL failed: install_rc=${install_rc} install_tail='${install_tail}' dnf_list='${list_raw}'"
    else
        LOG_ERROR "pkg=btrfs-progs tool=mkfs.btrfs is not in enabled repos (packaging gap): install_rc=${install_rc} list_rc=${list_rc} install_tail='${install_tail}' dnf_list='${list_raw}'"
    fi
    exit 1
}

# btrfs 一律用 loop 自建（不依赖已有 btrfs 挂载点）：truncate -> mkfs.btrfs -> mount -o loop。
# 包已装但构造失败（无 loop / 无权限 / mkfs/mount 报错）才 255，证据带失败命令原文。
function cm_btrfs_root() {
    local nn=$1 fs modprobe_rc loop_devices loop_used
    local log="/tmp/ftcm${nn}.btrfs.build"
    local modprobe_log="/tmp/ftcm${nn}.modprobe"
    cm_btrfs_ensure_mkfs "${nn}"

    modprobe loop >"${modprobe_log}" 2>&1
    modprobe_rc=$?
    loop_devices=$(ls /dev/loop* 2>&1)
    loop_used=$(losetup -a 2>&1)
    if printf '%s' "${loop_devices}" | grep -q 'No such file'; then
        cm_btrfs_loop_skip "modprobe_rc=${modprobe_rc} modprobe='$(tr '\n' '|' <"${modprobe_log}")' ls_loop='$(printf '%s' "${loop_devices}" | tr '\n' '|')' losetup='$(printf '%s' "${loop_used}" | tr '\n' '|')'"
    fi

    : >"${log}"
    CM_BTRFS_IMG="/tmp/ftcm${nn}.img"
    CM_BTRFS_MNT="/tmp/ftcm${nn}.btrfs"
    # 上一次异常中断可能留下挂载点或镜像：先拆掉再重建，否则 mount 会 EBUSY。
    if mountpoint -q "${CM_BTRFS_MNT}" 2>/dev/null; then
        umount -l "${CM_BTRFS_MNT}" >/dev/null 2>&1
    fi
    rm -rf "${CM_BTRFS_MNT}" "${CM_BTRFS_IMG}"
    truncate -s 512M "${CM_BTRFS_IMG}" >>"${log}" 2>&1 ||
        cm_btrfs_skip "truncate -s 512M ${CM_BTRFS_IMG} failed: $(tail -n 3 "${log}" | tr '\n' '|')"
    "${CM_MKFS_BTRFS}" -f "${CM_BTRFS_IMG}" >>"${log}" 2>&1 ||
        cm_btrfs_skip "${CM_MKFS_BTRFS} -f ${CM_BTRFS_IMG} failed: $(tail -n 3 "${log}" | tr '\n' '|')"
    mkdir -p "${CM_BTRFS_MNT}" >>"${log}" 2>&1 ||
        cm_btrfs_skip "mkdir -p ${CM_BTRFS_MNT} failed: $(tail -n 3 "${log}" | tr '\n' '|')"
    mount -o loop "${CM_BTRFS_IMG}" "${CM_BTRFS_MNT}" >>"${log}" 2>&1 ||
        cm_btrfs_skip "mount -o loop ${CM_BTRFS_IMG} ${CM_BTRFS_MNT} failed: $(tail -n 3 "${log}" | tr '\n' '|')"
    fs=$(findmnt -n -o FSTYPE --target "${CM_BTRFS_MNT}" 2>&1)
    if [ "${fs}" != btrfs ]; then
        cm_btrfs_skip "mounted ${CM_BTRFS_MNT} but fstype='${fs}' is not btrfs: $(tail -n 3 "${log}" | tr '\n' '|')"
    fi
    CM_BTRFS_LOOP=1
    CM_ROOT="${CM_BTRFS_MNT}/root"
    CM_RUNROOT="${CM_BTRFS_MNT}/runroot"
    mkdir -p "${CM_ROOT}" "${CM_RUNROOT}" || cm_btrfs_skip "mkdir -p ${CM_ROOT} on loop btrfs failed"
    LOG_INFO "cm_btrfs_root: loop ${CM_BTRFS_IMG} mounted on ${CM_BTRFS_MNT}"
    return 0
}

function cm_prepare() {
    local nn=$1 driver=$2 info_rc
    CM_NN=${nn}
    CM_DRIVER=${driver}
    CM_ROOT="/tmp/ftcm${nn}/root"
    CM_RUNROOT="/tmp/ftcm${nn}/runroot"
    CM_IMAGE="localhost/ftcm${nn}:latest"
    require_root
    if ! command -v podman >/dev/null 2>&1; then
        DNF_INSTALL podman >/tmp/ftcm${nn}.install.log 2>&1 || {
            LOG_ERROR "Precondition failed: podman is not installable: $(tail -n 3 /tmp/ftcm${nn}.install.log | tr '\n' '|')"
            exit 1
        }
    fi
    if ! command -v tar >/dev/null 2>&1; then
        DNF_INSTALL tar >/tmp/ftcm${nn}.install.log 2>&1 || {
            LOG_ERROR "Precondition failed: tar is not installable: $(tail -n 3 /tmp/ftcm${nn}.install.log | tr '\n' '|')"
            exit 1
        }
    fi
    rm -rf "/tmp/ftcm${nn}"
    mkdir -p "${CM_ROOT}" "${CM_RUNROOT}" || exit 1
    case "${driver}" in
    overlayfs) CM_ARGS=(--storage-driver overlay --root "${CM_ROOT}" --runroot "${CM_RUNROOT}") ;;
    vfs) CM_ARGS=(--storage-driver vfs --root "${CM_ROOT}" --runroot "${CM_RUNROOT}") ;;
    btrfs)
        # btrfs-progs 在 primary 仓库里；没有现成 btrfs 挂载点就自建 loop 后端。
        # 构造成功但驱动不可用判红；构造失败（无 loop / 无权限 / mkfs 报错）才 255。
        cm_btrfs_root "${nn}"
        CM_ARGS=(--storage-driver btrfs --root "${CM_ROOT}" --runroot "${CM_RUNROOT}")
        ;;
    fuse_overlayfs)
        if ! command -v fuse-overlayfs >/dev/null 2>&1; then
            DNF_INSTALL fuse-overlayfs >/tmp/ftcm${nn}.fuse.install 2>&1
            local fuse_install_rc=$?
            if command -v dnf >/dev/null 2>&1; then
                dnf list --available 'fuse-overlayfs*' >/tmp/ftcm${nn}.fuse.avail 2>&1
            else
                printf 'dnf not found in PATH\n' >/tmp/ftcm${nn}.fuse.avail
            fi
            local fuse_avail_rc=$?
            CM_FUSE_EVIDENCE="install_rc=${fuse_install_rc} install_tail='$(tail -n 3 /tmp/ftcm${nn}.fuse.install | tr '\n' '|')' avail_rc=${fuse_avail_rc} avail='$(tr '\n' '|' </tmp/ftcm${nn}.fuse.avail | tail -c 300)'"
        else
            CM_FUSE_EVIDENCE="fuse-overlayfs present at $(command -v fuse-overlayfs)"
        fi
        CM_ARGS=(--storage-driver overlay --root "${CM_ROOT}" --runroot "${CM_RUNROOT}"
            --storage-opt mount_program=/usr/bin/fuse-overlayfs)
        ;;
    *)
        LOG_ERROR "cm_prepare: unknown driver '${driver}'"
        exit 1
        ;;
    esac
    podman info >/tmp/ftcm${nn}.info 2>&1
    info_rc=$?
    cm_podman info >/tmp/ftcm${nn}.driver.info 2>&1
    CM_DRIVER_RC=$?
    CM_DEFAULT_INFO=$(grep -E 'GraphDriverName|GraphRoot|driver-type|error' /tmp/ftcm${nn}.info | head -n 6 | tr '\n' '|')
    if [ "${driver}" = fuse_overlayfs ] && [ ! -x /usr/bin/fuse-overlayfs ]; then
        CM_DRIVER_RC=1
    fi
    CM_DRIVER_INFO="$(tail -n 12 /tmp/ftcm${nn}.driver.info | tr '\n' '|') default=$(grep -E 'GraphDriverName|GraphRoot' /tmp/ftcm${nn}.info | tr '\n' '|')"
    if [ "${driver}" = fuse_overlayfs ] && [ ! -x /usr/bin/fuse-overlayfs ]; then
        CM_DRIVER_INFO="fuse-overlayfs missing: ${CM_FUSE_EVIDENCE}; ${CM_DRIVER_INFO}"
    fi
    LOG_INFO "cm_prepare: driver=${driver} default_info_rc=${info_rc} driver_info_rc=${CM_DRIVER_RC} args='${CM_ARGS[*]}' info='${CM_DRIVER_INFO}'"
    if [ "${CM_DRIVER_RC}" -ne 0 ]; then
        return 0
    fi
    ctr_make_tar || {
        LOG_ERROR "cm_prepare: cannot build local rootfs tar"
        exit 1
    }
    CM_TAR=${CTR_TAR}
    cm_podman import --change 'CMD ["/bin/true"]' "${CM_TAR}" "${CM_IMAGE}" \
        >/tmp/ftcm${nn}.import 2>&1 || {
        CM_DRIVER_RC=$?
        CM_DRIVER_INFO="import failed: $(tr '\n' '|' </tmp/ftcm${nn}.import)"
    }
    return 0
}

function cm_cleanup() {
    local item pid index
    index=${#CM_CONTAINERS[@]}
    while [ "${index}" -gt 0 ]; do
        index=$((index - 1))
        item=${CM_CONTAINERS[${index}]}
        if [ "${#CM_ARGS[@]}" -gt 0 ]; then
            cm_podman rm -f -t 0 "${item}" >/dev/null 2>&1
        fi
    done
    CM_CONTAINERS=()
    for pid in "${CM_PIDS[@]}"; do
        kill "${pid}" >/dev/null 2>&1
        wait "${pid}" 2>/dev/null
    done
    CM_PIDS=()
    if [ "${#CM_ARGS[@]}" -gt 0 ] && [ -n "${CM_IMAGE}" ]; then
        cm_podman rmi -f "${CM_IMAGE}" >/dev/null 2>&1
        cm_podman system prune -a -f >/dev/null 2>&1
    fi
    ctr_cleanup
    rm -rf "/tmp/ftcm${CM_NN}" "${CM_ROOT}" "${CM_RUNROOT}"
    if [ -n "${CM_BTRFS_MNT}" ]; then
        if mountpoint -q "${CM_BTRFS_MNT}" 2>/dev/null; then
            umount "${CM_BTRFS_MNT}" >/dev/null 2>&1 ||
                umount -l "${CM_BTRFS_MNT}" >/dev/null 2>&1 ||
                LOG_ERROR "cm_cleanup: umount ${CM_BTRFS_MNT} failed: $(findmnt -n -o FSTYPE --target "${CM_BTRFS_MNT}" 2>&1)"
        fi
        if ! mountpoint -q "${CM_BTRFS_MNT}" 2>/dev/null; then
            rmdir "${CM_BTRFS_MNT}" >/dev/null 2>&1
            rm -rf "${CM_BTRFS_MNT}"
        fi
    fi
    if [ -n "${CM_BTRFS_IMG}" ]; then
        rm -f "${CM_BTRFS_IMG}"
    fi
    rm -f /tmp/ftcm${CM_NN}.info /tmp/ftcm${CM_NN}.driver.info /tmp/ftcm${CM_NN}.import \
        /tmp/ftcm${CM_NN}.install.log /tmp/ftcm${CM_NN}.fuse.install \
        /tmp/ftcm${CM_NN}.fuse.avail /tmp/ftcm${CM_NN}.btrfs.build \
        /tmp/ftcm${CM_NN}.btrfs.install /tmp/ftcm${CM_NN}.btrfs.available \
        /tmp/ftcm${CM_NN}.modprobe
    return 0
}

# cm_case <scenario>：结论写 CM_VERDICT / CM_EVIDENCE，证据含驱动原始输出与 rc。
function cm_case() {
    local scenario=$1 rc1 rc2 size_rw names count before after_write after_rm du_rc
    CM_VERDICT=fail
    CM_EVIDENCE="driver=${CM_DRIVER} driver_rc=${CM_DRIVER_RC} driver_info='${CM_DRIVER_INFO}' args='${CM_ARGS[*]}'"
    if [ "${CM_DRIVER_RC}" -ne 0 ]; then
        CM_EVIDENCE="${CM_EVIDENCE} driver-unavailable: $(tail -n 6 /tmp/ftcm${CM_NN}.driver.info 2>/dev/null | tr '\n' '|')"
        return 0
    fi
    if [ -z "${CM_TAR}" ] || [ ! -f "${CM_TAR}" ]; then
        CM_EVIDENCE="${CM_EVIDENCE} image-tar-missing tar='${CM_TAR}'"
        return 0
    fi

    case "${scenario}" in
    image_present)
        names=$(cm_podman images --format '{{.Repository}}:{{.Tag}}' 2>&1 | grep -cF -- "${CM_IMAGE}" || true)
        size_rw=$(cm_podman image inspect --format '{{.Id}}' "${CM_IMAGE}" 2>&1 | sed 's/^sha256://')
        cm_podman run --rm "${CM_IMAGE}" /bin/true >/tmp/ftcm${CM_NN}.run 2>&1
        rc1=$?
        CM_EVIDENCE="${CM_EVIDENCE} images_matched=${names} image_id='${size_rw}' run_rc=${rc1} run='$(tr '\n' '|' </tmp/ftcm${CM_NN}.run)'"
        if [ "${names}" -ge 1 ] && printf '%s' "${size_rw}" | grep -qE '^[0-9a-f]{12,}$' && [ "${rc1}" -eq 0 ]; then
            CM_VERDICT=ok
        fi
        ;;
    run_exit_code)
        cm_podman run --rm "${CM_IMAGE}" /bin/true >/tmp/ftcm${CM_NN}.true 2>&1
        rc1=$?
        cm_podman run --rm "${CM_IMAGE}" /bin/false >/tmp/ftcm${CM_NN}.false 2>&1
        rc2=$?
        CM_EVIDENCE="${CM_EVIDENCE} true_rc=${rc1} true_out='$(tr '\n' '|' </tmp/ftcm${CM_NN}.true)' false_rc=${rc2} false_out='$(tr '\n' '|' </tmp/ftcm${CM_NN}.false)'"
        [ "${rc1}" -eq 0 ] && [ "${rc2}" -eq 1 ] && CM_VERDICT=ok
        ;;
    writable_layer)
        before=$(du -sb "${CM_ROOT}" 2>/dev/null | awk '{print $1}')
        cm_podman run --name "ftcm${CM_NN}c1" "${CM_IMAGE}" /bin/dd if=/dev/zero of=/tmp/fill bs=1M count=2 \
            >/tmp/ftcm${CM_NN}.fill 2>&1
        rc1=$?
        CM_CONTAINERS+=("ftcm${CM_NN}c1")
        size_rw=$(cm_podman container inspect --format '{{.SizeRw}}' "ftcm${CM_NN}c1" 2>&1)
        after_write=$(du -sb "${CM_ROOT}" 2>/dev/null | awk '{print $1}')
        cm_podman run --rm --read-only "${CM_IMAGE}" /bin/dd if=/dev/zero of=/tmp/frozen bs=1M count=1 \
            >/tmp/ftcm${CM_NN}.ro 2>&1
        rc2=$?
        CM_EVIDENCE="${CM_EVIDENCE} write_rc=${rc1} SizeRw='${size_rw}' du_before=${before} du_after=${after_write} readonly_rc=${rc2} fill='$(tr '\n' '|' </tmp/ftcm${CM_NN}.fill | tail -c 200)' ro='$(tr '\n' '|' </tmp/ftcm${CM_NN}.ro | tail -c 200)'"
        if [ "${rc1}" -eq 0 ] && [ "${size_rw:-0}" -ge 1048576 ] && [ "${rc2}" -ne 0 ]; then
            CM_VERDICT=ok
        fi
        ;;
    delete_reclaim)
        before=$(du -sb "${CM_ROOT}" 2>/dev/null | awk '{print $1}')
        cm_podman run --name "ftcm${CM_NN}c2" "${CM_IMAGE}" /bin/dd if=/dev/zero of=/tmp/fill bs=1M count=8 \
            >/tmp/ftcm${CM_NN}.fill 2>&1
        rc1=$?
        CM_CONTAINERS+=("ftcm${CM_NN}c2")
        after_write=$(du -sb "${CM_ROOT}" 2>/dev/null | awk '{print $1}')
        cm_podman rm -f "ftcm${CM_NN}c2" >/tmp/ftcm${CM_NN}.rm 2>&1
        rc2=$?
        after_rm=$(du -sb "${CM_ROOT}" 2>/dev/null | awk '{print $1}')
        CM_EVIDENCE="${CM_EVIDENCE} create_rc=${rc1} du_before=${before} du_after_write=${after_write} rm_rc=${rc2} du_after_rm=${after_rm} exists=$(cm_podman container exists "ftcm${CM_NN}c2" >/dev/null 2>&1 && printf yes || printf no)"
        if [ "${rc1}" -eq 0 ] && [ "${rc2}" -eq 0 ] && [ -n "${after_write}" ] &&
            [ -n "${after_rm}" ] && [ "${after_write}" -gt "${before}" ] &&
            [ "${after_rm}" -lt "${after_write}" ]; then
            CM_VERDICT=ok
        fi
        ;;
    concurrent_start)
        local index name
        for index in 1 2 3 4; do
            name="ftcm${CM_NN}p${index}"
            cm_podman run -d --name "${name}" "${CM_IMAGE}" /bin/sleep 60 \
                >/tmp/ftcm${CM_NN}.start${index} 2>&1
            rc1=$?
            [ "${rc1}" -eq 0 ] && CM_CONTAINERS+=("${name}")
        done
        sleep 1
        names=$(cm_podman ps --format '{{.Names}}' 2>/dev/null | grep -c "ftcm${CM_NN}p" || true)
        count=0
        for index in 1 2 3 4; do
            if cm_podman inspect --format '{{.State.Running}}' "ftcm${CM_NN}p${index}" 2>/dev/null | grep -qx true; then
                count=$((count + 1))
            fi
        done
        CM_EVIDENCE="${CM_EVIDENCE} listed=${names} running=${count} starts='$(cat /tmp/ftcm${CM_NN}.start* 2>/dev/null | tr '\n' '|' | tail -c 200)'"
        [ "${names}" -eq 4 ] && [ "${count}" -eq 4 ] && CM_VERDICT=ok
        ;;
    *)
        CM_EVIDENCE="${CM_EVIDENCE} unknown scenario='${scenario}'"
        ;;
    esac
    return 0
}
