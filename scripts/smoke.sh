#!/usr/bin/env bash
# Usage: ./scripts/smoke.sh BASE_URL   (run from the kit root so evidence-pack/ is found)
DIR="$(cd "$(dirname "$0")" && pwd)"; source "$DIR/smoke_lib.sh"; EP="$DIR/../evidence-pack"
J='Content-Type: application/json'
check "health" 200 "$BASE/health"
check "version" 200 "$BASE/version"; contains "version has git_sha" git_sha
check "create claim" 201 -X POST -H "$J" -d '{"policyNo":"POL-99887766","claimantName":"Anita Sharma","phone":"+91-9876543210","incidentDate":"2026-11-02","description":"Rear bumper dent"}' "$BASE/claims"
contains "policy masked in response" '\*\*\*\*7766'
CID=$(grep -o '"claimId":"[^"]*"' /tmp/smoke_body | cut -d'"' -f4)
check "future incident date" 422 -X POST -H "$J" -d '{"policyNo":"POL-12345678","incidentDate":"2099-01-01","description":"x"}' "$BASE/claims"
check "upload jpg" 201 -F "file=@$EP/dent-front.jpg" "$BASE/claims/$CID/evidence"
check "upload pdf" 201 -F "file=@$EP/repair-estimate.pdf" "$BASE/claims/$CID/evidence"
{ printf "\xff\xd8\xff\xe0" > /tmp/too-large.jpg; head -c 6291456 /dev/zero >> /tmp/too-large.jpg; }
check "oversized file" 413 -F "file=@/tmp/too-large.jpg" "$BASE/claims/$CID/evidence"
check "disguised exe" 415 -F "file=@$EP/invoice.jpg" "$BASE/claims/$CID/evidence"
check "download link" 200 "$BASE/claims/$CID/evidence/1"; contains "link has url" '"url"'
check "reject without reason" 422 -X PATCH -H "$J" -d '{"decision":"REJECTED"}' "$BASE/claims/$CID/decision"
finish
