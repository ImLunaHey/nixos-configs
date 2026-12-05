# Arguments: service user, staging directory, then existing library directories.
set -euo pipefail
service_user=$1
staging=$2
shift 2

# Refuse to populate an unmounted pool's paths on the system disk.
for directory in "$staging" "$@"; do
  parent=$directory
  while [ ! -e "$parent" ]; do parent=$(dirname "$parent"); done
  test "$(findmnt -n -o FSTYPE -T "$parent")" = zfs
  dataset=$(findmnt -n -o SOURCE -T "$parent")
  if [ "$(zfs get -H -o value acltype "$dataset")" = off ]; then
    zfs set acltype=posix "$dataset"
  fi
done

install -d -m 0755 -o "$service_user" "$staging"
for directory in "$@"; do
  mkdir -p "$directory"
  # Do not follow links into unrelated storage or change existing ownership.
  # Defaults also grant access to later additions made through SMB/NFS.
  find "$directory" -xdev -type d -exec \
    setfacl -m "u:$service_user:rwx,d:u:$service_user:rwx" -- {} +
  find "$directory" -xdev -type f -exec \
    setfacl -m "u:$service_user:rw-" -- {} +
done
