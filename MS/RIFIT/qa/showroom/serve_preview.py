"""Serve the MS QA Flutter build and the approved QA media on loopback only."""

from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


ROOT = Path(__file__).resolve().parent
BLUE = ROOT.parents[2] / 'blue' / 'public'
BUILD = ROOT.parents[1] / 'flutter_app' / 'build' / 'showroom-qa'


class Preview(SimpleHTTPRequestHandler):
    extensions_map = {**SimpleHTTPRequestHandler.extensions_map, '.vtt': 'text/vtt; charset=utf-8'}

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(BLUE), **kwargs)

    def translate_path(self, url):
        path = Path(super().translate_path(url)).relative_to(BLUE)
        if path.parts[:1] == ('showroom-qa',):
            if path.name in {'sources.json', 'intro.mp4', 'poster.jpg', 'captions.vtt'}:
                return str(ROOT.joinpath(*path.parts[1:]))
            return str(ROOT / '.missing')
        if path.parts[:1] == ('workspace',):
            return str(BUILD.joinpath(*path.parts[1:]))
        return str(BLUE / path)

    def end_headers(self):
        self.send_header('Cache-Control', 'no-cache')
        super().end_headers()


if __name__ == '__main__':
    ThreadingHTTPServer(('127.0.0.1', 58902), Preview).serve_forever()
