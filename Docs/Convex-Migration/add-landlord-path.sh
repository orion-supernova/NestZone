#!/usr/bin/env bash
# Lets nestzone.walhallaa.com/p/<token> (the read-only landlord page) reach the
# HTTP-actions origin, beside /j/ (invites) and Apple's association file.
# Run once on the server:   sudo bash add-landlord-path.sh
#
# Widens the existing rule's path; adds no new hostname. The old config is kept
# beside it and put back if the tunnel does not come up. Running it twice
# changes nothing.
set -euo pipefail

NAME=nestzone.walhallaa.com
OLD='^/(j/|\.well-known/apple-app-site-association$)'
NEW='^/(j/|p/|\.well-known/apple-app-site-association$)'

CONFIG=${1:-$(grep -lsF "hostname: $NAME" /etc/cloudflared*/*.yml /etc/cloudflared*/*.yaml | head -1 || true)}
[[ -f "$CONFIG" ]] || { echo "No tunnel config naming $NAME. Pass its path as the argument." >&2; exit 1; }
if grep -qF -- "$NEW" "$CONFIG"; then echo "/p/ is already routed in $CONFIG"; exit 0; fi
grep -qF -- "$OLD" "$CONFIG" || { echo "The /j/ rule is not the one this script expects; edit $CONFIG by hand." >&2; exit 1; }

BACKUP="$CONFIG.bak.pre-landlord-path"
cp -p "$CONFIG" "$BACKUP"
python3 - "$CONFIG" "$OLD" "$NEW" <<'PY'
import sys
path, old, new = sys.argv[1:]
text = open(path).read()
open(path, "w").write(text.replace(old, new, 1))
PY
echo "--- change"; diff "$BACKUP" "$CONFIG" || true

command -v cloudflared >/dev/null || { echo "cloudflared not here: config edited only."; exit 0; }
cloudflared --config "$CONFIG" tunnel ingress validate || { cp -p "$BACKUP" "$CONFIG"; echo "Invalid, put back." >&2; exit 1; }

UNIT=$(grep -lsF -- "$CONFIG" /etc/systemd/system/cloudflared*.service | head -1 || true)
UNIT=${UNIT##*/}
[[ -n "$UNIT" ]] || { echo "Config edited. Restart the tunnel service that reads $CONFIG yourself."; exit 0; }

systemctl restart "$UNIT"
sleep 6
if ! systemctl is-active --quiet "$UNIT"; then
  cp -p "$BACKUP" "$CONFIG"; systemctl restart "$UNIT"
  echo "The tunnel did not come up with the new rule. Old config restored." >&2; exit 1
fi
echo "$UNIT restarted."
for url in "https://$NAME/p/x" "https://$NAME/.well-known/apple-app-site-association"; do
  echo "$(curl -s -o /dev/null -w '%{http_code}' --max-time 15 "$url")  $url"
done
echo "Expect 404 with a 'this link doesn't work any more' page for /p/x (the route answers), 200 for the association file."
