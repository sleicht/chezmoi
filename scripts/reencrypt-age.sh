#!/usr/bin/env bash
# Re-encrypt every tracked chezmoi age file to the post-quantum recipient in
# .chezmoi.yaml.tmpl. Plaintext is only ever piped, never written to disk.
#
# Usage: scripts/reencrypt-age.sh [OLD_IDENTITY] [NEW_IDENTITY]
set -euo pipefail

old_id=${1:-$HOME/.config/age/key-personal_bak.txt}
new_id=${2:-$HOME/.config/age/key-personal.txt}
cd "$(dirname "$0")/.."

recipient=$(sed -n 's/^  recipient: "\(age1pq1[a-z0-9]*\)"$/\1/p' .chezmoi.yaml.tmpl)
[[ -n $recipient ]] || { echo "no age1pq1 recipient in .chezmoi.yaml.tmpl" >&2; exit 1; }
[[ $(age-keygen -y "$new_id") == "$recipient" ]] ||
  { echo "$new_id does not match the recipient in .chezmoi.yaml.tmpl" >&2; exit 1; }

git ls-files -z ':(glob)**/encrypted_*' | while IFS= read -r -d '' f; do
  if [[ $(age-inspect --json "$f" | jq -r .postquantum) == yes ]]; then
    echo "skip  $f (already post-quantum)"
    continue
  fi
  age -d -i "$old_id" "$f" | age -a -r "$recipient" -o "$f.tmp"
  # Round-trip check before replacing the original.
  if [[ $(age -d -i "$old_id" "$f" | shasum -a 256) != $(age -d -i "$new_id" "$f.tmp" | shasum -a 256) ]]; then
    rm -f "$f.tmp"
    echo "round-trip mismatch: $f" >&2
    exit 1
  fi
  mv "$f.tmp" "$f"
  echo "done  $f"
done
