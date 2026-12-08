# Upload an item to a VCF Automation content library, the way the vcfa
# Terraform provider does. Sourced by scripts/rocky-image.sh and
# scripts/salt-installer-iso.sh; not run by itself.
#
#   vcfa_login                                    log in; sets VCFA_ACCESS
#   cl_upload <library> <name> <desc> <TEMPLATE|ISO> <dir>
#   vcfa_logout
#
# vcfa_login uses VCFA_API_TOKEN (an API token, exchanged for an access
# token) if it is set, or else VCFA_USER and VCFA_PASSWORD (a local user of
# the org). Both log in to the org VCFA_ORG at VCFA_URL. Nothing secret is
# printed.
#
# cl_upload creates an empty item and uploads each file VCF Automation asks
# for, from <dir>: for a TEMPLATE the first *.ovf as descriptor.ovf, then
# the disks the OVF names; for an ISO the one *.iso. It leaves a READY item
# alone, and finishes an item an earlier run left half uploaded: VCF
# Automation keeps that item and its upload task, and refuses to delete it
# while the task runs. Delete an item in VCF Automation to replace it.
#
# Needs curl and jq.

VCFA_URL=${VCFA_URL:-https://auto.gpu.set.lab}
VCFA_ORG=${VCFA_ORG:-goad}
VCFA_ACCEPT='application/json;version=40.0'

vcfa_login() {
  if [[ -n "${VCFA_API_TOKEN:-}" ]]; then
    VCFA_ACCESS=$(curl -fsSk -X POST "$VCFA_URL/oauth/tenant/$VCFA_ORG/token" -H 'Accept: application/json' \
      --data-urlencode grant_type=refresh_token --data-urlencode "refresh_token=$VCFA_API_TOKEN" | jq -r .access_token)
  elif [[ -n "${VCFA_USER:-}" && -n "${VCFA_PASSWORD:-}" ]]; then
    VCFA_ACCESS=$(curl -fsSk -o /dev/null -D - -X POST "$VCFA_URL/cloudapi/1.0.0/sessions" \
      -u "$VCFA_USER@$VCFA_ORG:$VCFA_PASSWORD" -H "Accept: $VCFA_ACCEPT" |
      sed -n 's/^x-vmware-vcloud-access-token: *\([^[:space:]]*\).*/\1/ip')
  else
    echo "set VCFA_API_TOKEN, or VCFA_USER and VCFA_PASSWORD" >&2
    return 1
  fi
  [[ -n "$VCFA_ACCESS" && "$VCFA_ACCESS" != null ]] || { echo "VCF Automation login to org $VCFA_ORG failed" >&2; return 1; }
}

vcfa_logout() {
  # Ends a user/password session; an exchanged API token simply expires.
  [[ -n "${VCFA_USER:-}" && -z "${VCFA_API_TOKEN:-}" && -n "${VCFA_ACCESS:-}" ]] || return 0
  curl -fsSk -o /dev/null -X DELETE "$VCFA_URL/cloudapi/1.0.0/sessions/current" \
    -H "Authorization: Bearer $VCFA_ACCESS" -H "Accept: $VCFA_ACCEPT" || true
}

_vcfa_api() { # _vcfa_api <method> <path> [curl args...]
  local method=$1 path=$2; shift 2
  curl -fsSk -X "$method" "$VCFA_URL/cloudapi/vcf/$path" \
    -H "Authorization: Bearer $VCFA_ACCESS" -H "Accept: $VCFA_ACCEPT" "$@"
}

_vcfa_put() { # _vcfa_put <file> <url>: one PUT of the whole file
  local size; size=$(stat -c %s "$1")
  curl -fsSk -X PUT "$2" -H "Authorization: Bearer $VCFA_ACCESS" \
    -H "Content-Range: bytes 0-$((size - 1))/$size" -T "$1" -o /dev/null
}

cl_upload() { # cl_upload <library> <name> <description> <TEMPLATE|ISO> <dir>
  local library_name=$1 name=$2 desc=$3 type=$4 dir=$5
  local library existing item status size=0 iso="" ovf=""

  case "$type" in
    TEMPLATE) ovf=$(find "$dir" -maxdepth 1 -name '*.ovf' | head -1); [[ -n "$ovf" ]] || { echo "no .ovf in $dir" >&2; return 1; } ;;
    ISO) iso=$(find "$dir" -maxdepth 1 -name '*.iso' | head -1); [[ -n "$iso" ]] || { echo "no .iso in $dir" >&2; return 1; }
         size=$(stat -c %s "$iso") ;;
    *) echo "type must be TEMPLATE or ISO" >&2; return 1 ;;
  esac

  library=$(_vcfa_api GET "contentLibraries?filter=name==$library_name" | jq -c '.values[0] // empty | {id, name}')
  [[ -n "$library" ]] || { echo "content library $library_name not found in org $VCFA_ORG" >&2; return 1; }

  # The name filter spans the whole org: keep only this library's item.
  existing=$(_vcfa_api GET "contentLibraryItems?filter=name==$name&pageSize=100" |
    jq -r --arg lib "$(jq -r .id <<<"$library")" \
      '[.values[] | select(.contentLibrary.id == $lib)][0] // empty | "\(.id) \(.status)"')
  if [[ -n "$existing" ]]; then
    read -r item status <<<"$existing"
    case "$status" in
      READY) echo "$name is already READY in $library_name; delete it in VCF Automation to replace it"; return 0 ;;
      NOT_READY) echo "resuming the upload of $item" ;;
      *) echo "item $name is $status; delete it in VCF Automation first" >&2; return 1 ;;
    esac
  else
    item=$(jq -n --arg name "$name" --arg desc "$desc" --arg type "$type" --argjson lib "$library" --argjson size "$size" \
      '{name: $name, description: $desc, itemType: $type, contentLibrary: $lib}
       + (if $type == "ISO" then {fileUploadSizeBytes: $size} else {} end)' |
      _vcfa_api POST contentLibraryItems -H "Content-Type: $VCFA_ACCEPT" --data-binary @- | jq -r .id)
    [[ "$item" == urn:* ]] || { echo "could not create item $name" >&2; return 1; }
    echo "created $item"
  fi

  # A file not yet sized shows expectedSizeBytes -1.
  local uploaded=() pending fname url src
  for _ in $(seq 60); do
    status=$(_vcfa_api GET "contentLibraryItems/$item" | jq -r .status)
    [[ "$status" == READY ]] && break
    [[ "$status" == FAILED ]] && { echo "item $name failed; delete it in VCF Automation" >&2; return 1; }
    pending=$(_vcfa_api GET "contentLibraryItems/$item/files" |
      jq -r '.values[] | select(.transferUrl != null and (.expectedSizeBytes < 0 or (.bytesTransferred // 0) < .expectedSizeBytes)) | "\(.name)\t\(.transferUrl)"')
    while IFS=$'\t' read -r fname url; do
      [[ -n "$fname" ]] || continue
      [[ " ${uploaded[*]} " == *" $fname "* ]] && continue
      case "$fname" in
        *.ovf) src=$ovf ;;
        *.iso) src=$iso ;;
        *) src="$dir/$fname" ;;
      esac
      [[ -f "$src" ]] || { echo "VCF Automation asked for $fname, which is not in $dir" >&2; return 1; }
      echo "uploading $fname"
      _vcfa_put "$src" "$url"
      uploaded+=("$fname")
    done <<<"$pending"
    sleep 10
  done

  [[ "$status" == READY ]] || { echo "item $name is $status after 10 minutes" >&2; return 1; }
  echo "$name is READY in $library_name"
}
