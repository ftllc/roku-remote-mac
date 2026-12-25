#!/usr/bin/env python3
"""A tiny stand-in for a Roku's ECP server, for CI. Records every request; /forbidden/* answers 403 like a TV with
'Control by mobile apps' turned off."""
import json, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LOG = []
DEVICE = b'<?xml version="1.0"?><device-info><model-name>Mock Roku</model-name><friendly-device-name>Mock TV</friendly-device-name><is-tv>true</is-tv></device-info>'
APPS = b'<apps><app id="12" type="appl" version="1">Netflix</app><app id="tvinput.hdmi1" type="tvin" version="1">HDMI 1</app></apps>'

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def reply(self, code, body=b'', ctype='text/xml'):
        self.send_response(code); self.send_header('Content-Type', ctype); self.send_header('Content-Length', str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_GET(self):
        if self.path == '/__recorded': return self.reply(200, json.dumps(LOG).encode(), 'application/json')
        if self.path == '/__reset': LOG.clear(); return self.reply(200)
        LOG.append(f'GET {self.path}')
        if self.path == '/query/device-info': return self.reply(200, DEVICE)
        if self.path == '/query/apps': return self.reply(200, APPS)
        self.reply(404)
    def do_POST(self):
        n = int(self.headers.get('Content-Length') or 0)
        if n: self.rfile.read(n)
        if self.path.startswith('/forbidden/'): return self.reply(403)
        LOG.append(f'POST {self.path}')
        self.reply(200)

ThreadingHTTPServer(('127.0.0.1', int(sys.argv[1]) if len(sys.argv) > 1 else 18060), H).serve_forever()
