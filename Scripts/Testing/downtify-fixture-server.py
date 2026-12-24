#!/usr/bin/env python3
"""Disposable Downtify API fixture; never downloads audio or contacts real servers."""
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import uuid
COOKIE = "umbrel_fixture=" + uuid.uuid4().hex
from urllib.parse import urlparse

TRACK = {"song_id": "fixture-track", "name": "Midnight City", "artist": "M83", "url": "https://open.spotify.com/track/fixture", "source": "spotify", "youtube_id": "fixture-video"}
class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass
    def send(self, value, status=200):
        data = json.dumps(value).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        self.wfile.write(data)
    def do_GET(self):
        path = urlparse(self.path).path
        if path == '/':
            self.send_response(302)
            self.send_header('Location','/app-auth/')
            self.end_headers()
        elif path == '/app-auth/':
            page = b"<html><body><button onclick=\"document.cookie='umbrel_fixture=approved; path=/';document.body.innerHTML='Signed in';\">Approve fixture session</button></body></html>"
            self.send_response(200)
            self.send_header('Content-Type','text/html')
            self.end_headers()
            self.wfile.write(page.replace(b"umbrel_fixture=approved", COOKIE.encode()))
        elif path == '/api/songs/search': self.send([TRACK])
        elif path == '/api/url/resolve': self.send({'kind':'playlist','name':'Night Drive','subtitle':'M83 · 2 songs','tracks':[TRACK,dict(TRACK,song_id='fixture-two',name='Reunion')]})
        elif path == '/__fixture': self.send({'fixture':'downtify'})
        else: self.send({},404)
    def do_POST(self):
        body=json.loads(self.rfile.read(int(self.headers.get('Content-Length',0))))
        if self.path == '/api/auth/token':
            if COOKIE not in self.headers.get('Cookie',''):
                self.send_response(302)
                self.send_header('Location','/app-auth/')
                self.end_headers()
            else: self.send({'token':'fixture-token'})
        elif self.path == '/api/download/batch':
            assert self.headers.get('Authorization') == 'Bearer fixture-token'
            assert body['songs'][0]['youtube_id'] == 'fixture-video'
            self.send({'job_ids':[t['song_id'] for t in body['songs']],'count':len(body['songs'])})
        else: self.send({},404)
HTTPServer(('127.0.0.1',18993),Handler).serve_forever()
