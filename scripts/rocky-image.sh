#!/usr/bin/env bash
# Put Rocky Linux 9 in the org's content library, for VM Service.
#
#   scripts/rocky-image.sh                build the image and upload it
#   OUT=<file> scripts/rocky-image.sh     also keep the OVA at <file>
#   UPLOAD=false OUT=<file> scripts/rocky-image.sh   build the OVA only
#
# Rocky publishes its cloud image only as qcow2; no RHEL-family distro
# publishes an OVA vSphere can import. This downloads the GenericCloud
# image, checks it against Rocky's CHECKSUM file, converts the disk to a
# streamOptimized VMDK and wraps it in a small OVF with a paravirtual SCSI
# controller and a vmxnet3 NIC, both of which the Rocky 9 kernel has
# drivers for. The VM class sets CPU and memory, so the OVF's are only
# defaults. cloud-init in the image reads VM Service's bootstrap through
# its VMware datasource.
#
# It then uploads the image as the item NAME (rocky-9.8-cloud) to the
# content library goad-images, which terraform/platform-engineer/images.tf
# creates and attaches to every namespace in the org. A VM uses it with
# imageName: rocky-9.8-cloud. The item is not in Terraform state: Terraform
# cannot build the image on the lab runner, which has no qemu-img. The
# upload (scripts/lib/vcfa-content-library.sh) leaves a READY item alone
# and finishes an item an earlier run left half uploaded; delete the item in
# VCF Automation to replace it.
#
# The image is the base for the VMware Salt server (RaaS 8.18.4). Its
# installer pins Rocky 9.8 builds of openssl, expat and Valkey (el9_8) and
# imports Rocky's signing key, so the image is Rocky 9.8 from the vault,
# not the current 9.x: a newer minor release already has newer openssl
# and expat than the installer pins. RaaS also needs python3.14 from 9.8
# AppStream. Move ROCKY_IMAGE when a new Salt release moves its pins.
#
# The upload logs in as the platform engineer, with VCFA_API_TOKEN, or
# else with vcfa_api_token from terraform/platform-engineer/terraform.tfvars.
# Nothing secret is printed.
#
# Pin ROCKY_IMAGE to a dated build, not "latest", so a rebuild gives the
# same image. Needs curl, jq, qemu-img, sha256sum and tar. Works in a
# temporary directory and removes it on exit.
set -euo pipefail

ROCKY_BASE=${ROCKY_BASE:-https://dl.rockylinux.org/vault/rocky/9.8/images/x86_64}
ROCKY_IMAGE=${ROCKY_IMAGE:-Rocky-9-GenericCloud-Base-9.8-20260525.0.x86_64.qcow2}
NAME=${NAME:-rocky-9.8-cloud}
OUT=${OUT:-}
UPLOAD=${UPLOAD:-true}
LIBRARY=${LIBRARY:-goad-images}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/lib/vcfa-content-library.sh
. "$ROOT/scripts/lib/vcfa-content-library.sh"
TFVARS=$ROOT/terraform/platform-engineer/terraform.tfvars

if [[ "$UPLOAD" != true && -z "$OUT" ]]; then
  echo "UPLOAD=false needs OUT=<file>, or nothing is kept" >&2
  exit 1
fi

for tool in curl jq qemu-img sha256sum tar; do
  command -v "$tool" >/dev/null || { echo "missing: $tool" >&2; exit 1; }
done

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

echo "downloading $ROCKY_IMAGE"
curl -fsSL --retry 3 -o "$work/$ROCKY_IMAGE" "$ROCKY_BASE/$ROCKY_IMAGE"
curl -fsSL --retry 3 -o "$work/CHECKSUM" "$ROCKY_BASE/$ROCKY_IMAGE.CHECKSUM"

# Rocky's CHECKSUM is BSD style: SHA256 (<file>) = <hash>
want=$(sed -n "s/^SHA256 ($ROCKY_IMAGE) = \([0-9a-f]*\)$/\1/p" "$work/CHECKSUM")
got=$(sha256sum "$work/$ROCKY_IMAGE" | cut -d' ' -f1)
if [[ -z "$want" || "$want" != "$got" ]]; then
  echo "checksum mismatch for $ROCKY_IMAGE: want '$want', got '$got'" >&2
  exit 1
fi
echo "checksum ok"

disk="$NAME-disk1.vmdk"
echo "converting to $disk"
qemu-img convert -f qcow2 -O vmdk -o subformat=streamOptimized,adapter_type=lsilogic \
  "$work/$ROCKY_IMAGE" "$work/$disk"

# The text output has one "virtual size" line; the JSON repeats the key
# for the child file node.
capacity=$(qemu-img info "$work/$disk" | sed -n 's/^virtual size: .*(\([0-9]*\) bytes)$/\1/p')
[[ "$capacity" =~ ^[0-9]+$ ]] || { echo "could not read the disk's virtual size" >&2; exit 1; }
size=$(stat -c %s "$work/$disk")

cat >"$work/$NAME.ovf" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<Envelope xmlns="http://schemas.dmtf.org/ovf/envelope/1"
          xmlns:ovf="http://schemas.dmtf.org/ovf/envelope/1"
          xmlns:rasd="http://schemas.dmtf.org/wbem/wscim/1/cim-schema/2/CIM_ResourceAllocationSettingData"
          xmlns:vssd="http://schemas.dmtf.org/wbem/wscim/1/cim-schema/2/CIM_VirtualSystemSettingData"
          xmlns:vmw="http://www.vmware.com/schema/ovf">
  <References>
    <File ovf:id="file1" ovf:href="$disk" ovf:size="$size"/>
  </References>
  <DiskSection>
    <Info>Virtual disks</Info>
    <Disk ovf:diskId="vmdisk1" ovf:fileRef="file1" ovf:capacity="$capacity" ovf:capacityAllocationUnits="byte"
          ovf:format="http://www.vmware.com/interfaces/specifications/vmdk.html#streamOptimized"/>
  </DiskSection>
  <NetworkSection>
    <Info>Networks</Info>
    <Network ovf:name="nic0"><Description>Primary network</Description></Network>
  </NetworkSection>
  <VirtualSystem ovf:id="$NAME">
    <Info>Rocky Linux 9 cloud image ($ROCKY_IMAGE)</Info>
    <Name>$NAME</Name>
    <OperatingSystemSection ovf:id="80" vmw:osType="rhel9_64Guest">
      <Info>Guest operating system</Info>
    </OperatingSystemSection>
    <VirtualHardwareSection>
      <Info>Virtual hardware</Info>
      <System>
        <vssd:ElementName>Virtual Hardware Family</vssd:ElementName>
        <vssd:InstanceID>0</vssd:InstanceID>
        <vssd:VirtualSystemIdentifier>$NAME</vssd:VirtualSystemIdentifier>
        <vssd:VirtualSystemType>vmx-19</vssd:VirtualSystemType>
      </System>
      <Item>
        <rasd:AllocationUnits>hertz * 10^6</rasd:AllocationUnits>
        <rasd:ElementName>2 virtual CPUs</rasd:ElementName>
        <rasd:InstanceID>1</rasd:InstanceID>
        <rasd:ResourceType>3</rasd:ResourceType>
        <rasd:VirtualQuantity>2</rasd:VirtualQuantity>
      </Item>
      <Item>
        <rasd:AllocationUnits>byte * 2^20</rasd:AllocationUnits>
        <rasd:ElementName>4096MB of memory</rasd:ElementName>
        <rasd:InstanceID>2</rasd:InstanceID>
        <rasd:ResourceType>4</rasd:ResourceType>
        <rasd:VirtualQuantity>4096</rasd:VirtualQuantity>
      </Item>
      <Item>
        <rasd:ElementName>SCSI controller 0</rasd:ElementName>
        <rasd:InstanceID>3</rasd:InstanceID>
        <rasd:ResourceSubType>VirtualSCSI</rasd:ResourceSubType>
        <rasd:ResourceType>6</rasd:ResourceType>
      </Item>
      <Item>
        <rasd:AddressOnParent>0</rasd:AddressOnParent>
        <rasd:ElementName>Hard disk 1</rasd:ElementName>
        <rasd:HostResource>ovf:/disk/vmdisk1</rasd:HostResource>
        <rasd:InstanceID>4</rasd:InstanceID>
        <rasd:Parent>3</rasd:Parent>
        <rasd:ResourceType>17</rasd:ResourceType>
      </Item>
      <Item>
        <rasd:AddressOnParent>0</rasd:AddressOnParent>
        <rasd:AutomaticAllocation>true</rasd:AutomaticAllocation>
        <rasd:Connection>nic0</rasd:Connection>
        <rasd:ElementName>Network adapter 1</rasd:ElementName>
        <rasd:InstanceID>5</rasd:InstanceID>
        <rasd:ResourceSubType>VmxNet3</rasd:ResourceSubType>
        <rasd:ResourceType>10</rasd:ResourceType>
      </Item>
    </VirtualHardwareSection>
  </VirtualSystem>
</Envelope>
EOF

(
  cd "$work"
  for f in "$NAME.ovf" "$disk"; do
    echo "SHA256($f)= $(sha256sum "$f" | cut -d' ' -f1)"
  done >"$NAME.mf"
)

if [[ -n "$OUT" ]]; then
  # The OVF must come first in an OVA.
  mkdir -p "$(dirname "$OUT")"
  tar --format=ustar -C "$work" -cf "$OUT" "$NAME.ovf" "$NAME.mf" "$disk"
  echo "wrote $OUT ($(du -h "$OUT" | cut -f1))"
fi

[[ "$UPLOAD" == true ]] || exit 0

# --- Upload to the content library (scripts/lib/vcfa-content-library.sh).

if [[ -z "${VCFA_API_TOKEN:-}" && -f "$TFVARS" ]]; then
  VCFA_API_TOKEN=$(sed -n 's/^vcfa_api_token *= *"\(.*\)"/\1/p' "$TFVARS")
fi
[[ -n "${VCFA_API_TOKEN:-}" ]] || { echo "set VCFA_API_TOKEN, the platform engineer's API token" >&2; exit 1; }

vcfa_login
cl_upload "$LIBRARY" "$NAME" "Rocky Linux 9 cloud image, from $ROCKY_IMAGE. Uploaded by scripts/rocky-image.sh." TEMPLATE "$work"
