# Bounded artifact filesystem for the WagerBabe A02c isolated runner.
#
# isolated_run.py admits a run only when its task root
# (/home/cjm/projects/wargames/wagerbabe-rust-port/runtime) is its own
# filesystem of at most 3 GiB with room for the run's projection. This module
# provides that filesystem as a 3 GiB ext4 image on the encrypted /home btrfs,
# loop-mounted at the task root. It adds no boot activation, timer, listener or
# sudo rule:
#
# - `wb-a02c-runtime-image create` (as cjm, no sudo) creates the one backing
#   image. It never touches an existing image and never reformats anything.
# - `sudo systemctl start wb-a02c-runtime-mount.service` verifies the image and
#   the mount point, then mounts. Nothing else starts it: it is wanted by no
#   target, and a rebuild neither starts, restarts nor stops it.
# - `sudo systemctl stop wb-a02c-runtime-mount.service` unmounts only this
#   image, without lazy or forced unmount, so a busy filesystem stays mounted.
#
# The image is never deleted automatically. Run receipts live inside it.
{ pkgs, ... }:

let
  owner = "cjm";
  group = "users";
  root = "/home/cjm/projects/wargames/wagerbabe-rust-port";
  where = "${root}/runtime";
  backingDir = "${root}/runtime-backing";
  image = "${backingDir}/a02c-runtime-3GiB.ext4";
  sizeBytes = "3221225472";
  # Pinned at proposal time so the mount refuses any other ext4 image.
  uuid = "2719c920-e7b1-401a-aa6f-d8f7ca747c1f";
  label = "wb-a02c-rt3";

  constants = ''
    readonly owner=${owner} root=${root} where=${where} image=${image}
    readonly size=${sizeBytes} uuid=${uuid} label=${label}
    fail() {
      printf '%s: %s\n' "$(basename "$0")" "$*" >&2
      exit 1
    }
    check_root() {
      [ "$(realpath -e -- "$root")" = "$root" ] || fail "$root is missing or resolves elsewhere"
      [ "$(stat -c %U -- "$root")" = "$owner" ] || fail "$root is not owned by $owner"
    }
  '';

  # Unprivileged: create (once) and inspect the backing image.
  imageTool = pkgs.writeShellApplication {
    name = "wb-a02c-runtime-image";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnused
      pkgs.util-linux
      pkgs.e2fsprogs
    ];
    text = ''
      ${constants}
      readonly backing_dir=${backingDir}
      field() {
        dumpe2fs -h "$1" 2>/dev/null | sed -n "s/^$2:[[:space:]]*//p"
      }

      create() {
        [ "$(id -un)" = "$owner" ] || fail "run as $owner without sudo"
        check_root
        if [ -e "$image" ] || [ -L "$image" ]; then
          fail "$image already exists; refusing to touch it"
        fi
        if [ -e "$backing_dir" ] || [ -L "$backing_dir" ]; then
          { [ -d "$backing_dir" ] && [ ! -L "$backing_dir" ]; } || fail "$backing_dir is not a plain directory"
          [ "$(stat -c '%U %a' -- "$backing_dir")" = "$owner 700" ] || fail "$backing_dir must be owned by $owner with mode 700"
        else
          mkdir -m 0700 -- "$backing_dir"
        fi
        partial=$(mktemp -p "$backing_dir" .a02c-runtime.partial.XXXXXX)
        printf 'working file (left in place if anything fails): %s\n' "$partial"
        # btrfs: no copy-on-write or compression for the image. Must be set while empty.
        chattr +C -- "$partial"
        case "$(lsattr -- "$partial" | cut -d' ' -f1)" in
          *C*) ;;
          *) fail "could not disable copy-on-write on $partial" ;;
        esac
        fallocate -l "$size" -- "$partial"
        [ "$(stat -c %s -- "$partial")" = "$size" ] || fail "$partial is not $size bytes"
        # -m 0: no root reserve. -J size=16 and no resize inode: less metadata, so
        # the 3 GiB image leaves room for the run's projection. nodiscard keeps
        # the preallocated extents.
        mke2fs -q -t ext4 -b 4096 -I 256 -i 16384 -m 0 -J size=16 -O ^resize_inode \
          -L "$label" -U "$uuid" \
          -E "root_owner=$(id -u):$(id -g),lazy_itable_init=0,lazy_journal_init=0,nodiscard" \
          "$partial" </dev/null
        [ "$(field "$partial" 'Filesystem UUID')" = "$uuid" ] || fail "UUID did not read back"
        [ "$(field "$partial" 'Filesystem volume name')" = "$label" ] || fail "label did not read back"
        [ "$(field "$partial" 'Block count')" = 786432 ] || fail "block count did not read back"
        [ "$(field "$partial" 'Reserved block count')" = 0 ] || fail "reserved block count is not 0"
        [ "$(field "$partial" 'Inode count')" = 196608 ] || fail "inode count did not read back"
        # Publish without overwriting: a hard link fails if the name exists.
        ln -T -- "$partial" "$image"
        rm -- "$partial"
        status
      }

      status() {
        if [ -f "$image" ] && [ ! -L "$image" ]; then
          stat -c 'image %n owner=%U:%G mode=%a bytes=%s links=%h' -- "$image"
          for name in 'Filesystem UUID' 'Filesystem volume name' 'Block count' 'Reserved block count' 'Free blocks' 'Inode count' 'Free inodes' 'Journal size'; do
            printf '%s: %s\n' "$name" "$(field "$image" "$name")"
          done
        else
          printf 'image %s: absent or not a regular file\n' "$image"
        fi
        if findmnt --mountpoint "$where" >/dev/null; then
          findmnt --mountpoint "$where" -o TARGET,SOURCE,FSTYPE,OPTIONS
          df -B1 --output=size,used,avail -- "$where"
          df --output=itotal,iused,iavail -- "$where"
        else
          printf 'nothing is mounted at %s\n' "$where"
        fi
      }

      [ "$#" -eq 1 ] || fail "usage: wb-a02c-runtime-image create|status"
      case "$1" in
        create) create ;;
        status) status ;;
        *) fail "usage: wb-a02c-runtime-image create|status" ;;
      esac
    '';
  };

  # Privileged, run only by wb-a02c-runtime-mount.service.
  mountTool = pkgs.writeShellApplication {
    name = "wb-a02c-runtime-mount";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.util-linux
    ];
    text = ''
      ${constants}
      readonly group=${group}
      # Backing file of whatever is mounted at $where; empty when nothing is.
      mounted_backing() {
        src=$(findmnt -n -o SOURCE --mountpoint "$where" || true)
        [ -n "$src" ] || return 0
        losetup -n -O BACK-FILE -- "$src" 2>/dev/null || printf '%s\n' "$src"
      }

      verify_mounted() {
        [ "$(mounted_backing)" = "$image" ] || return 1
        [ "$(findmnt -n -o FSTYPE --mountpoint "$where")" = ext4 ] || return 1
        [ "$(stat -c '%U %G %a' -- "$where")" = "$owner $group 755" ] || return 1
        [ "$(stat -c %d -- "$where")" != "$(stat -c %d -- "$root")" ] || return 1
        total=$(($(stat -f -c %b -- "$where") * $(stat -f -c %S -- "$where")))
        [ "$total" -le "$size" ] || return 1
        printf 'mounted %s at %s: %s bytes, %s bytes available\n' "$image" "$where" "$total" \
          "$(($(stat -f -c %a -- "$where") * $(stat -f -c %S -- "$where")))"
      }

      start() {
        check_root
        { [ -f "$image" ] && [ ! -L "$image" ]; } || fail "$image is missing or not a regular file"
        [ "$(realpath -e -- "$image")" = "$image" ] || fail "$image resolves elsewhere"
        [ "$(stat -c '%U %s %h' -- "$image")" = "$owner $size 1" ] || fail "$image is not the $size byte image owned by $owner"
        [ "$(blkid -p -o value -s TYPE -- "$image")" = ext4 ] || fail "$image is not ext4"
        [ "$(blkid -p -o value -s UUID -- "$image")" = "$uuid" ] || fail "$image is not the expected filesystem (UUID)"
        [ "$(blkid -p -o value -s LABEL -- "$image")" = "$label" ] || fail "$image is not the expected filesystem (label)"
        [ -z "$(losetup -j "$image")" ] || fail "$image is already attached to a loop device"
        if findmnt --mountpoint "$where" >/dev/null; then
          fail "something is already mounted at $where"
        fi
        if [ -e "$where" ] || [ -L "$where" ]; then
          { [ -d "$where" ] && [ ! -L "$where" ]; } || fail "$where is not a plain directory"
          [ "$(realpath -e -- "$where")" = "$where" ] || fail "$where resolves elsewhere"
          [ -z "$(ls -A -- "$where")" ] || fail "$where is not empty; refusing to hide its contents"
        else
          # Root-owned while unmounted, so nothing can write to /home through it.
          mkdir -m 0755 -- "$where"
        fi
        mount -t ext4 -o loop,nosuid,nodev,noatime,errors=remount-ro -- "$image" "$where"
        if ! verify_mounted; then
          umount -- "$where"
          fail "mounted filesystem did not verify; unmounted it"
        fi
      }

      stop() {
        backing=$(mounted_backing)
        if [ -z "$backing" ]; then
          printf 'nothing is mounted at %s\n' "$where"
          return 0
        fi
        [ "$backing" = "$image" ] || fail "$where holds another mount ($backing); left mounted"
        # No lazy or forced unmount: a busy filesystem stays mounted and stop fails.
        umount -- "$where"
      }

      [ "$(id -u)" = 0 ] || fail "run through wb-a02c-runtime-mount.service"
      [ "$#" -eq 1 ] || fail "usage: wb-a02c-runtime-mount start|stop"
      case "$1" in
        start) start ;;
        stop) stop ;;
        *) fail "usage: wb-a02c-runtime-mount start|stop" ;;
      esac
    '';
  };
in
{
  environment.systemPackages = [ imageTool ];

  # No wantedBy: started only by hand. Runs in the host mount namespace, so it
  # takes no sandboxing option that would give it a private one.
  systemd.services.wb-a02c-runtime-mount = {
    description = "WagerBabe A02c bounded artifact filesystem";
    restartIfChanged = false;
    unitConfig = {
      X-OnlyManualStart = true;
      X-StopOnRemoval = false;
      RequiresMountsFor = root;
    };
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${mountTool}/bin/wb-a02c-runtime-mount start";
      ExecStop = "${mountTool}/bin/wb-a02c-runtime-mount stop";
      TimeoutStartSec = "2min";
      TimeoutStopSec = "1min";
    };
  };
}
