"""CI-only CONNECT tunnel: host DNS, original end-to-end TLS, no MITM."""
import select
import socket
import socketserver
import threading

HOSTS = {"api.github.com", "github.com", "release-assets.githubusercontent.com", "objects.githubusercontent.com"}

class Tunnel(socketserver.StreamRequestHandler):
    def handle(self):
        self.connection.settimeout(20)
        line = self.rfile.readline(4096).decode("ascii", "replace").strip()
        parts = line.split()
        if len(parts) != 3 or parts[0] != "CONNECT":
            self.connection.sendall(b"HTTP/1.1 405 Method Not Allowed\r\n\r\n")
            return
        host, sep, port = parts[1].rpartition(":")
        if not sep or host not in HOSTS or port != "443":
            self.connection.sendall(b"HTTP/1.1 403 Forbidden\r\n\r\n")
            return
        for _ in range(100):
            line = self.rfile.readline(8192)
            if line in (b"\r\n", b"\n"):
                break
            if not line:
                return
        else:
            return
        try:
            upstream = socket.create_connection((host, 443), timeout=20)
        except OSError as error:
            print("CONNECT failed:", host, error, flush=True)
            self.connection.sendall(b"HTTP/1.1 502 Bad Gateway\r\n\r\n")
            return
        with upstream:
            print("CONNECT", host, flush=True)
            self.connection.sendall(b"HTTP/1.1 200 Connection Established\r\n\r\n")
            self.connection.settimeout(30)
            upstream.settimeout(30)
            peers = {self.connection: upstream, upstream: self.connection}
            try:
                while True:
                    readable, _, _ = select.select(list(peers), [], [], 90)
                    if not readable:
                        return
                    for source in readable:
                        data = source.recv(65536)
                        if not data:
                            return
                        peers[source].sendall(data)
            except OSError:
                return

class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True

def start_proxy():
    server = Server(("127.0.0.1", 18765), Tunnel)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server
