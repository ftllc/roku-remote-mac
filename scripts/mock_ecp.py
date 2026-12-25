#!/usr/bin/env python3
"""A strict stand-in for a Roku's ECP server, for CI. Records every request (and its headers).
Strict like picky Roku firmware:
  - POST without Content-Length → 411; a POST body → 400; chunked → 400
  - an Origin or Referer header → 403 (browser-style request)
  - a Host header that isn't IP:port → 403 (DNS-rebinding protection)
  - /forbidden/* → 403, like a TV with 'Control by mobile apps' turned off
"""
import json, re, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LOG, HEADERS = [], []
DEVICE = b'<?xml version="1.0"?><device-info><model-name>Mock Roku</model-name><friendly-device-name>Mock TV</friendly-device-name><is-tv>true</is-tv></device-info>'
APPS = b'<apps><app id="12" type="appl" version="1">Netflix</app><app id="tvinput.hdmi1" type="tvin" version="1">HDMI 1</app></apps>'

class H(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    def log_message(self, *a): pass
    def reply(self, code, body=b'', ctype='text/xml'):
        self.send_response(code); self.send_header('Content-Type', ctype); self.send_header('Content-Length', str(len(body)))
        self.send_header('Connection', 'close'); self.end_headers(); self.wfile.write(body); self.close_connection = True
    def strict(self):
        h = {k.lower(): v for k, v in self.headers.items()}
        if 'origin' in h or 'referer' in h: return 403, b'origin/referer not allowed'
        if not re.fullmatch(r'\d{1,3}(\.\d{1,3}){3}:\d+', h.get('host', '')): return 403, b'host must be IP:port'
        if 'chunked' in h.get('transfer-encoding', '').lower(): return 400, b'chunked not supported'
        return None
    def do_GET(self):
        if self.path == '/__recorded': return self.reply(200, json.dumps(LOG).encode(), 'application/json')
        if self.path == '/__headers': return self.reply(200, json.dumps(HEADERS).encode(), 'application/json')
        if self.path == '/__reset': LOG.clear(); HEADERS.clear(); return self.reply(200)
        bad = self.strict()
        if bad: return self.reply(bad[0], bad[1], 'text/plain')
        LOG.append(f'GET {self.path}')
        if self.path == '/query/device-info': return self.reply(200, DEVICE)
        if self.path == '/query/apps': return self.reply(200, APPS)
        self.reply(404)
    def do_POST(self):
        h = {k.lower(): v for k, v in self.headers.items()}
        HEADERS.append({'path': self.path, 'headers': h})
        if 'content-length' not in h: return self.reply(411, b'length required', 'text/plain')
        n = int(h['content-length'] or 0)
        if n: self.rfile.read(n); return self.reply(400, b'keypress takes no body', 'text/plain')
        bad = self.strict()
        if bad: return self.reply(bad[0], bad[1], 'text/plain')
        if self.path.startswith('/forbidden/'): return self.reply(403, b'ECP access denied', 'text/plain')
        LOG.append(f'POST {self.path}')
        self.reply(200, b'')

ThreadingHTTPServer(('127.0.0.1', int(sys.argv[1]) if len(sys.argv) > 1 else 18060), H).serve_forever()
