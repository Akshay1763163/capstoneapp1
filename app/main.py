"""SecureLife claims service (Capstone 04). Learners do not modify this file.

Storage selection (first match wins):
  EVIDENCE_BUCKET (+ KMS_KEY_ID)          -> Amazon S3, every upload sent with SSE-KMS
  EVIDENCE_ACCOUNT + EVIDENCE_CONTAINER    -> Azure Blob Storage via managed identity
  otherwise                                -> local disk (development only)
"""
import hashlib
import os
import re
import threading
import time
import uuid
from datetime import date

from fastapi import File, Request, UploadFile
from fastapi.responses import FileResponse, JSONResponse

from platform_lib import Storage, StorageError, create_app, log

MAX_BYTES = 5 * 1024 * 1024
TTL = int(os.getenv("LINK_TTL_SECONDS", "300"))
MAGIC = {b"\xff\xd8\xff": ("image/jpeg", "jpg"), b"\x89PNG\r\n\x1a\n": ("image/png", "png"), b"%PDF-": ("application/pdf", "pdf")}
POLICY_RE = re.compile(r"^POL-\d{8}$")

if os.getenv("EVIDENCE_BUCKET"):
    STORE = Storage(f"s3://{os.environ['EVIDENCE_BUCKET']}/evidence", os.getenv("KMS_KEY_ID"))
elif os.getenv("EVIDENCE_ACCOUNT"):
    STORE = Storage(f"blob://{os.environ['EVIDENCE_ACCOUNT']}/{os.getenv('EVIDENCE_CONTAINER', 'evidence')}/evidence")
else:
    STORE = Storage("file:///tmp/securelife-evidence")

CLAIMS: dict[str, dict] = {}
LOCK = threading.Lock()


def mask(policy_no: str) -> str:
    return "****" + policy_no[-4:] if policy_no else ""


app = create_app("securelife-claims")


@app.post("/claims")
async def create_claim(request: Request):
    body = await request.json()
    errs = {}
    if not POLICY_RE.match(str(body.get("policyNo", ""))):
        errs["policyNo"] = "format POL-nnnnnnnn"
    try:
        inc = date.fromisoformat(str(body.get("incidentDate")))
        if inc > date.today():
            errs["incidentDate"] = "cannot be in the future"
    except ValueError:
        errs["incidentDate"] = "YYYY-MM-DD"
    if not body.get("description"):
        errs["description"] = "required"
    if errs:
        return JSONResponse({"code": "VALIDATION_FAILED", "fields": errs}, status_code=422)
    with LOCK:
        cid = f"CLM-{len(CLAIMS) + 1:05d}"
        CLAIMS[cid] = {"claimId": cid, "policyNo": body["policyNo"], "claimantName": body.get("claimantName", ""),
                       "phone": body.get("phone", ""), "incidentDate": body["incidentDate"],
                       "description": body["description"][:2000], "status": "SUBMITTED", "evidence": []}
    # PII never logged: policy number masked, name/phone dropped
    request.state.log_extra = {"claim_id": cid, "policy": mask(body["policyNo"])}
    c = CLAIMS[cid]
    return JSONResponse({"claimId": cid, "status": c["status"], "policyNo": mask(c["policyNo"])}, status_code=201)


@app.post("/claims/{cid}/evidence")
async def upload(cid: str, request: Request, file: UploadFile = File(...)):
    c = CLAIMS.get(cid)
    request.state.log_extra = {"claim_id": cid}
    if not c:
        return JSONResponse({"code": "NOT_FOUND"}, status_code=404)
    if len(c["evidence"]) >= 3:
        return JSONResponse({"code": "EVIDENCE_LIMIT", "detail": "max 3 files"}, status_code=409)
    data = await file.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        return JSONResponse({"code": "FILE_TOO_LARGE", "max_bytes": MAX_BYTES}, status_code=413)
    kind = next((v for k, v in MAGIC.items() if data.startswith(k)), None)
    if not kind:
        return JSONResponse({"code": "UNSUPPORTED_TYPE", "allowed": ["jpg", "png", "pdf"]}, status_code=415)
    seq = len(c["evidence"]) + 1
    key = f"{cid}/{seq}-{uuid.uuid4().hex[:8]}.{kind[1]}"
    try:
        STORE.put(key, data, kind[0])
    except StorageError as ex:
        log("ERROR", event="KEY_OR_STORAGE_UNAVAILABLE", claim_id=cid, detail=str(ex))
        return JSONResponse({"code": "KEY_UNAVAILABLE", "detail": "storage or encryption key unavailable"}, status_code=503)
    c["evidence"].append({"seq": seq, "objectKey": key, "sha256": hashlib.sha256(data).hexdigest(),
                          "contentType": kind[0], "sizeBytes": len(data)})
    request.state.log_extra = {"claim_id": cid, "evidence_seq": seq, "size_bytes": len(data)}
    return JSONResponse({"claimId": cid, "seq": seq, "sha256": c["evidence"][-1]["sha256"]}, status_code=201)


@app.get("/claims/{cid}/evidence/{seq}")
def evidence_link(cid: str, seq: int, request: Request):
    c = CLAIMS.get(cid)
    if not c or not (1 <= seq <= len(c["evidence"])):
        return JSONResponse({"code": "NOT_FOUND"}, status_code=404)
    try:
        url = STORE.link(c["evidence"][seq - 1]["objectKey"], TTL)
    except StorageError as ex:
        log("ERROR", event="LINK_FAILED", claim_id=cid, detail=str(ex))
        return JSONResponse({"code": "KEY_UNAVAILABLE"}, status_code=503)
    request.state.log_extra = {"claim_id": cid, "evidence_seq": seq}
    return {"url": url, "expiresInSeconds": TTL}


@app.patch("/claims/{cid}/decision")
async def decide(cid: str, request: Request):
    c = CLAIMS.get(cid)
    if not c:
        return JSONResponse({"code": "NOT_FOUND"}, status_code=404)
    body = await request.json()
    if body.get("decision") not in ("APPROVED", "REJECTED"):
        return JSONResponse({"code": "VALIDATION_FAILED", "fields": {"decision": "APPROVED or REJECTED"}}, status_code=422)
    if body["decision"] == "REJECTED" and not body.get("reason"):
        return JSONResponse({"code": "VALIDATION_FAILED", "fields": {"reason": "required when rejecting"}}, status_code=422)
    c["status"], c["decisionReason"] = body["decision"], body.get("reason", "")
    return {"claimId": cid, "status": c["status"]}


@app.get("/local-files/{path:path}")
def local_file(path: str, expires: int):
    """Development-only download route that mimics an expiring link when using local storage."""
    if STORE.scheme != "file":
        return JSONResponse({"code": "NOT_FOUND"}, status_code=404)
    if time.time() > expires:
        return JSONResponse({"code": "LINK_EXPIRED"}, status_code=403)
    p = os.path.realpath(os.path.join(STORE.root, path))
    if not p.startswith(os.path.realpath(STORE.root)) or not os.path.exists(p):
        return JSONResponse({"code": "NOT_FOUND"}, status_code=404)
    return FileResponse(p)
