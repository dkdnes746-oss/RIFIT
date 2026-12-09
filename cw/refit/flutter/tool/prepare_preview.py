"""Give a GitHub Pages preview build an immutable JavaScript entry point."""

import argparse
from hashlib import sha256
from pathlib import Path
import re


BOOTSTRAP_TAG = re.compile(r'src="flutter_bootstrap(?:\.[0-9a-f]{12})?\.js"')
CONCEPT_LINK = re.compile(r"\.\./(?:\?r=[0-9a-f]{12})?#/([a-z-]+)")
MAIN_PATH = '"mainJsPath":"main.dart.js"'


def prepare_preview(directory: Path) -> str:
    entry = directory / "index.html"
    entry_html = entry.read_text(encoding="utf-8")
    bootstrap = (directory / "flutter_bootstrap.js").read_text(encoding="utf-8")
    main = (directory / "main.dart.js").read_bytes()

    entry_template, tags = BOOTSTRAP_TAG.subn('src="flutter_bootstrap.js"', entry_html)
    if tags != 1 or bootstrap.count(MAIN_PATH) != 1:
        raise ValueError("Expected a Flutter Web build with one JavaScript entry point.")

    concepts = {}
    for page in sorted(directory.glob("*/index.html")):
        html = page.read_text(encoding="utf-8")
        if CONCEPT_LINK.search(html):
            concepts[page] = html

    release_hash = sha256()
    for data in [main, bootstrap.encode(), entry_template.encode()]:
        release_hash.update(sha256(data).digest())
    # Guide videos, captions, and posters share the preview's cache version.
    for media in sorted((directory / "guides").glob("*")):
        if media.is_file():
            release_hash.update(sha256(media.name.encode()).digest())
            release_hash.update(sha256(media.read_bytes()).digest())
    release = release_hash.hexdigest()[:12]

    main_name = f"main.{release}.dart.js"
    bootstrap_name = f"flutter_bootstrap.{release}.js"
    (directory / main_name).write_bytes(main)
    (directory / bootstrap_name).write_text(
        bootstrap.replace(MAIN_PATH, f'"mainJsPath":"{main_name}"'),
        encoding="utf-8",
    )
    entry.write_text(
        BOOTSTRAP_TAG.sub(f'src="{bootstrap_name}"', entry_template),
        encoding="utf-8",
    )
    # The query changes the document URL. A hash change alone can leave an
    # earlier version of the Flutter app running in an open browser tab.
    for page, html in concepts.items():
        page.write_text(
            CONCEPT_LINK.sub(rf"../?r={release}#/\1", html),
            encoding="utf-8",
        )
    return release


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    print(prepare_preview(parser.parse_args().directory))
