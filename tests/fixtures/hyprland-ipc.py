#!/usr/bin/env python3
"""A stand-in for Hyprland's two IPC sockets, for a shell under test.

usage: hyprland-ipc.py <socket directory> <state.json> <request log>

Requests are answered from state.json, which holds one key per `j/<name>`
request and is read again each time. A line on stdin goes to every event
listener as it is. Dispatches are logged and change nothing.
"""
import json
from pathlib import Path
import socketserver
import sys
import threading

directory, state, log = map(Path, sys.argv[1:4])
listeners = []


class Requests(socketserver.StreamRequestHandler):
    def handle(self):
        request = self.request.recv(65536).decode()
        with log.open('a') as output:
            output.write(request + '\n')
        flags, _, name = request.rpartition('/')
        rows = json.loads(state.read_text())
        self.wfile.write(json.dumps(rows[name]).encode() if 'j' in flags and name in rows else b'ok')


class Events(socketserver.StreamRequestHandler):
    def handle(self):
        listeners.append(self.wfile)
        self.rfile.read()
        listeners.remove(self.wfile)


for name, handler in (('.socket.sock', Requests), ('.socket2.sock', Events)):
    server = socketserver.ThreadingUnixStreamServer(str(directory / name), handler)
    server.daemon_threads = True
    threading.Thread(target=server.serve_forever, daemon=True).start()
for line in sys.stdin:
    for listener in list(listeners):
        listener.write(line.encode())
