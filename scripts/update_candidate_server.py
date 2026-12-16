"""Serve the exact signed candidate over CI-only adb reverse.

The metadata uses canonical GitHub URLs and the GitHub release JSON schema.
The application still validates name, version, architecture, digest and signer.
No GitHub credentials or network exceptions are included in distributed APKs.
"""
import hashlib
import http.server
import json
import shutil
import threading

TAG = "v1.2.11"
NAME = f"WaveDrive-{TAG}-x86_64.apk"

def start_server(apk):
    if not apk.is_file() or apk.stat().st_size == 0:
        raise RuntimeError(f"Missing signed candidate: {apk}")
    with apk.open("rb") as source:
        digest = hashlib.file_digest(source, "sha256").hexdigest()
    metadata = json.dumps([{
        "tag_name": TAG, "draft": False, "prerelease": False,
        "assets": [{
            "name": NAME, "state": "uploaded", "size": apk.stat().st_size,
            "digest": "sha256:" + digest,
            "browser_download_url": f"https://github.com/tdavor/WaveDrive/releases/download/{TAG}/{NAME}",
        }],
    }]).encode("utf-8")

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path == "/releases":
                self.server.metadata_requests += 1
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(metadata)))
                self.end_headers()
                self.wfile.write(metadata)
            elif self.path == "/apk":
                self.server.apk_requests += 1
                self.send_response(200)
                self.send_header("Content-Type", "application/vnd.android.package-archive")
                self.send_header("Content-Length", str(apk.stat().st_size))
                self.end_headers()
                with apk.open("rb") as source:
                    shutil.copyfileobj(source, self.wfile)
            else:
                self.send_error(404)

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 18765), Handler)
    server.apk_requests = 0
    server.metadata_requests = 0
    threading.Thread(target=server.serve_forever, daemon=True).start()
    print(f"Serving signed candidate {apk}: {apk.stat().st_size} bytes, sha256={digest}", flush=True)
    return server
