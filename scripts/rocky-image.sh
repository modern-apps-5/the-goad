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
# cloud admin's content library infra-images, which
# terraform/cloud-admin/org-config/infra-images.tf creates and attaches to
# every namespace in the org. It is not in the platform engineer's
# goad-images: the cloud admin's roots run first on a fresh deploy, before
# goad-images exists. Keep the name in one library only: both attach to
# every namespace, so a name in both makes imageName ambiguous. A VM uses it with
# imageName: rocky-9.8-cloud. The item is not in Terraform state: Terraform
# cannot build the image on the lab runner, which has no qemu-img. The
# upload (scripts/lib/vcfa-content-library.sh) leaves a READY item alone
# and finishes an item an earlier run left half uploaded; delete the item in
# VCF Automation to replace it.
#
# Rocky's GenericCloud image is made for KVM: it has qemu-guest-agent but
# not open-vm-tools. VM Service needs open-vm-tools in the guest: cloud-init
# reads the VM's bootstrap (network and user data) through vmware-rpctool,
# and VM Operator reads the guest's IP from VMware Tools. So the script
# installs open-vm-tools into the image before converting it, with
# virt-customize in a Rocky 9 container. The appliance gets no network
# (passt does not start in a container), so the container downloads the
# packages from the same Rocky 9.8 vault into a local repository, and the
# guest's dnf installs from that. It empties /etc/machine-id afterwards, so
# each VM makes its own.
#
# The image is the base for the VMware Salt server (RaaS 8.18.4). Its
# installer pins Rocky 9.8 builds of openssl, expat and Valkey (el9_8) and
# imports Rocky's signing key, so the image is Rocky 9.8 from the vault,
# not the current 9.x: a newer minor release already has newer openssl
# and expat than the installer pins. RaaS also needs python3.14 from 9.8
# AppStream. Move ROCKY_IMAGE when a new Salt release moves its pins.
#
# The upload logs in as the org's local user cloud-admin, with
# cloud_admin_password from terraform/cloud-admin/org-config/terraform.tfvars,
# or with VCFA_USER and VCFA_PASSWORD. Nothing secret is printed.
#
# Pin ROCKY_IMAGE to a dated build, not "latest", so a rebuild gives the
# same image. Needs curl, jq, qemu-img, sha256sum, tar, and Docker with
# /dev/kvm (the customize step runs about four minutes). Works in a
# temporary directory and removes it on exit.
set -euo pipefail

ROCKY_BASE=${ROCKY_BASE:-https://dl.rockylinux.org/vault/rocky/9.8/images/x86_64}
ROCKY_IMAGE=${ROCKY_IMAGE:-Rocky-9-GenericCloud-Base-9.8-20260525.0.x86_64.qcow2}
NAME=${NAME:-rocky-9.8-cloud}
OUT=${OUT:-}
UPLOAD=${UPLOAD:-true}
LIBRARY=${LIBRARY:-infra-images}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/lib/vcfa-content-library.sh
. "$ROOT/scripts/lib/vcfa-content-library.sh"
TFVARS=$ROOT/terraform/cloud-admin/org-config/terraform.tfvars

if [[ "$UPLOAD" != true && -z "$OUT" ]]; then
  echo "UPLOAD=false needs OUT=<file>, or nothing is kept" >&2
  exit 1
fi

for tool in curl jq qemu-img sha256sum tar docker; do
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

# --- Add open-vm-tools (see the top of this file).

[[ -e /dev/kvm ]] || { echo "missing /dev/kvm, which virt-customize needs" >&2; exit 1; }
vault=${ROCKY_BASE%/images/x86_64}
cat >"$work/customize.sh" <<EOF
set -euo pipefail
dnf -q -y install guestfs-tools kernel-core createrepo_c dnf-plugins-core >/dev/null
key=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9
dnf -q --disablerepo='*' --releasever=9 --installroot=/tmp/root \\
  --repofrompath=base,$vault/BaseOS/x86_64/os --repofrompath=app,$vault/AppStream/x86_64/os \\
  --setopt=base.gpgcheck=1 --setopt=app.gpgcheck=1 --setopt=base.gpgkey=\$key --setopt=app.gpgkey=\$key \\
  download --resolve --alldeps --destdir /tmp/vmtools-repo open-vm-tools
createrepo_c -q /tmp/vmtools-repo
virt-customize -a /work/$ROCKY_IMAGE --no-network --copy-in /tmp/vmtools-repo:/var/tmp \\
  --run-command "dnf -y --disablerepo='*' --repofrompath=vmtools,file:///var/tmp/vmtools-repo --setopt=vmtools.gpgcheck=1 --setopt=vmtools.gpgkey=\$key install open-vm-tools" \\
  --run-command 'rm -rf /var/tmp/vmtools-repo && systemctl enable vmtoolsd' \\
  --truncate /etc/machine-id --selinux-relabel
EOF
echo "adding open-vm-tools"
docker run --rm --device /dev/kvm -e LIBGUESTFS_BACKEND=direct -v "$work:/work" \
  rockylinux:9 bash /work/customize.sh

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

# The cloud admin's library: log in as the cloud admin, never with an API
# token that may be in the environment for another persona.
unset VCFA_API_TOKEN
if [[ -z "${VCFA_USER:-}" ]]; then
  VCFA_USER=cloud-admin
  VCFA_PASSWORD=$(sed -n 's/^cloud_admin_password *= *"\(.*\)"/\1/p' "$TFVARS" 2>/dev/null || true)
fi
vcfa_login
cl_upload "$LIBRARY" "$NAME" "Rocky Linux 9 cloud image, from $ROCKY_IMAGE. Uploaded by scripts/rocky-image.sh." TEMPLATE "$work"
