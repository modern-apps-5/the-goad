#!/usr/bin/env bash
# Seed the VMware Salt installer into the cloud admin's content library, as
# an ISO the Salt server VM mounts at first boot.
#
#   scripts/salt-installer-iso.sh <VMware_Salt_RaaS-<version>.el9_Installer.tar.gz>
#
# Run once per Salt release. The installer is licensed and comes from the
# Broadcom Support Portal, so it cannot be in git, and the lab runner cannot
# download it. Terraform never touches the file: terraform/cloud-admin/salt
# names the ISO item, and cloud-init on the VM mounts the CD-ROM, copies
# sse-installer/ and runs setup_single_node.sh.
#
# The ISO holds the tarball's sse-installer/ directory as is, and the item
# is named salt-installer-<version>, from the tarball's name, in the
# library infra-images (terraform/cloud-admin/org-config/infra-images.tf).
# A new release is a new item; point the Salt root at it, then delete the
# old one in VCF Automation.
#
# Logs in as the org's local user cloud-admin, with cloud_admin_password
# from terraform/cloud-admin/org-config/terraform.tfvars, or with
# VCFA_USER and VCFA_PASSWORD. Nothing secret is printed.
#
# Needs curl, jq, tar, and xorriso, genisoimage or Docker (which runs
# xorriso in an Alpine container).
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/lib/vcfa-content-library.sh
. "$ROOT/scripts/lib/vcfa-content-library.sh"

TARBALL=${1:?usage: $0 <VMware_Salt_RaaS-<version>.el9_Installer.tar.gz>}
LIBRARY=${LIBRARY:-infra-images}
TFVARS=$ROOT/terraform/cloud-admin/org-config/terraform.tfvars

version=$(basename "$TARBALL" | sed -n 's/^VMware_Salt_RaaS-\([0-9.]*\)-.*$/\1/p')
[[ -n "$version" ]] || { echo "cannot read the version from $(basename "$TARBALL")" >&2; exit 1; }
NAME=${NAME:-salt-installer-$version}

for tool in curl jq tar; do
  command -v "$tool" >/dev/null || { echo "missing: $tool" >&2; exit 1; }
done

work=$(mktemp -d)
trap 'vcfa_logout; rm -rf "$work"' EXIT

mkdir "$work/src" "$work/out"
tar -xzf "$TARBALL" -C "$work/src"
[[ -x "$work/src/sse-installer/setup_single_node.sh" ]] ||
  { echo "$(basename "$TARBALL") has no sse-installer/setup_single_node.sh" >&2; exit 1; }

# Rock Ridge keeps file modes, so setup_single_node.sh stays executable.
echo "building $NAME.iso"
if command -v xorriso >/dev/null; then
  xorriso -as mkisofs -R -J -V SSE_INSTALLER -o "$work/out/$NAME.iso" "$work/src" >/dev/null 2>&1
elif command -v genisoimage >/dev/null; then
  genisoimage -quiet -R -J -V SSE_INSTALLER -o "$work/out/$NAME.iso" "$work/src"
elif command -v docker >/dev/null; then
  docker run --rm -v "$work/src:/src:ro" -v "$work/out:/out" alpine:3.22 \
    sh -c "apk add -q --no-cache xorriso && xorriso -as mkisofs -R -J -V SSE_INSTALLER -o /out/$NAME.iso /src >/dev/null 2>&1 && chown $(id -u):$(id -g) /out/$NAME.iso"
else
  echo "missing: xorriso, genisoimage or docker" >&2
  exit 1
fi
echo "built $NAME.iso ($(du -h "$work/out/$NAME.iso" | cut -f1))"

# The cloud admin's library: log in as the cloud admin, never with an API
# token that may be in the environment for another persona.
unset VCFA_API_TOKEN
if [[ -z "${VCFA_USER:-}" ]]; then
  VCFA_USER=cloud-admin
  VCFA_PASSWORD=$(sed -n 's/^cloud_admin_password *= *"\(.*\)"/\1/p' "$TFVARS" 2>/dev/null || true)
fi
vcfa_login
cl_upload "$LIBRARY" "$NAME" "VMware Salt $version installer (sse-installer/), from $(basename "$TARBALL"). Seeded by scripts/salt-installer-iso.sh." ISO "$work/out"
