#!/usr/bin/env bash
# Adds nestzone.walhallaa.com (the short invite links) to the NestZone tunnel.
# Run once on the server:   sudo bash add-invite-host.sh
#
# Only /j/<token> and Apple's association file go to the HTTP-actions origin;
# everything else on the name stays a 404. The tunnel restarts, so NestZone and
# CoupleZone are away for a few seconds. The old config is kept beside it and
# put back if the tunnel does not come up. Running it twice changes nothing.
set -euo pipefail

NAME=nestzone.walhallaa.com
API=nestzone-convex-api.walhallaa.com
# A pattern that matches no file makes grep fail, which `set -e` would turn into
# a silent exit: the search is allowed to come up short and is checked below.
CONFIG=${1:-$(grep -lsF "hostname: $API" /etc/cloudflared*/*.yml /etc/cloudflared*/*.yaml | head -1 || true)}
[[ -f "$CONFIG" ]] || { echo "No tunnel config naming $API. Pass its path as the argument." >&2; exit 1; }
if grep -qF "hostname: $NAME" "$CONFIG"; then echo "$NAME is already in $CONFIG"; exit 0; fi

BACKUP="$CONFIG.bak.pre-invite-host"
cp -p "$CONFIG" "$BACKUP"

python3 - "$CONFIG" "$NAME" "$API" <<'PY'
import re, sys
path, name, api = sys.argv[1:]
lines = open(path).read().split("\n")
starts = [i for i, l in enumerate(lines) if re.match(r"\s*-\s", l)]
def block(i):
    end = next((j for j in starts if j > i), len(lines))
    return lines[i:end]
ours = [i for i in starts if re.search(r"hostname:\s*%s\s*$" % re.escape(api), lines[i])]
if not ours:
    sys.exit("no ingress rule for " + api)
# The origin that already serves /.well-known/ is the HTTP-actions one.
site = None
for i in ours:
    text = "\n".join(block(i))
    if "well-known" in text:
        site = re.search(r"service:\s*(\S+)", text).group(1)
if not site:
    sys.exit("no /.well-known/ rule for " + api + "; not guessing the port")
pad = re.match(r"(\s*)-", lines[ours[0]]).group(1)
rule = [
    pad + "- hostname: " + name,
    pad + r"  path: ^/(j/|\.well-known/apple-app-site-association$)",
    pad + "  service: " + site,
]
lines[ours[0]:ours[0]] = rule
open(path, "w").write("\n".join(lines))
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
for url in "https://$API/version" "https://$NAME/.well-known/apple-app-site-association" "https://$NAME/"; do
  echo "$(curl -s -o /dev/null -w '%{http_code}' --max-time 15 "$url")  $url"
done
