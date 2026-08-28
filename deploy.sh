#!/usr/bin/env bash
#
# Upload the site to sftp://www.cs.toronto.edu/public_html
#
# Usage:
#   ./deploy.sh                 # upload every git-tracked site file
#   ./deploy.sh index.html ...  # upload only the named files
#
# Overridable with environment variables:
#   DEPLOY_USER (default: guerzhoy)
#   DEPLOY_HOST (default: www.cs.toronto.edu)
#   DEPLOY_DIR  (default: public_html)

set -euo pipefail

DEPLOY_USER="${DEPLOY_USER:-guerzhoy}"
DEPLOY_HOST="${DEPLOY_HOST:-www.cs.toronto.edu}"
DEPLOY_DIR="${DEPLOY_DIR:-public_html}"

cd "$(dirname "$0")"

# Which files to upload
if [ "$#" -gt 0 ]; then
    files=("$@")
else
    mapfile -t files < <(git ls-files | grep -vE '^(README\.md|\.gitignore|deploy\.sh)$')
fi

if [ "${#files[@]}" -eq 0 ]; then
    echo "Nothing to upload." >&2
    exit 1
fi

for f in "${files[@]}"; do
    [ -f "$f" ] || { echo "No such file: $f" >&2; exit 1; }
done

# Remote directories that need to exist (deepest last)
mapfile -t dirs < <(printf '%s\n' "${files[@]}" | xargs -r -n1 dirname | grep -v '^\.$' | sort -u)

batch="$(mktemp)"
trap 'rm -f "$batch"' EXIT
{
    echo "cd $DEPLOY_DIR"
    for d in "${dirs[@]}"; do
        echo "-mkdir $d"          # leading '-' => ignore "already exists"
    done
    for f in "${files[@]}"; do
        echo "put -p \"$f\" \"$f\""
    done
} > "$batch"

echo "Uploading ${#files[@]} file(s) to sftp://$DEPLOY_HOST/$DEPLOY_DIR as $DEPLOY_USER:"
printf '  %s\n' "${files[@]}"
echo

if command -v sshpass >/dev/null 2>&1; then
    read -r -s -p "Password for $DEPLOY_USER@$DEPLOY_HOST: " SSHPASS
    echo
    export SSHPASS
    sshpass -e sftp -o BatchMode=no -o PreferredAuthentications=password,keyboard-interactive \
        -b "$batch" "$DEPLOY_USER@$DEPLOY_HOST"
    unset SSHPASS
else
    # No sshpass: let sftp itself do the password prompt.
    sftp -o BatchMode=no -b "$batch" "$DEPLOY_USER@$DEPLOY_HOST"
fi

echo "Done."
