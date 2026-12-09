"""Build a single-file HTML preview from the web application's source assets."""

from base64 import b64encode
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PUBLIC = ROOT / "public"


def text(name):
    return (PUBLIC / name).read_text(encoding="utf-8")


def build():
    page = text("index.html")
    mark = b64encode((PUBLIC / "mark.svg").read_bytes()).decode("ascii")
    page = page.replace("/mark.svg", f"data:image/svg+xml;base64,{mark}")
    style = text("styles.css")
    page = page.replace('<link rel="stylesheet" href="/styles.css">', f"<style>\n{style}</style>")

    for name in ("pilot.js", "app.js"):
        page = page.replace(f'  <script defer src="/{name}"></script>\n', "")

    catalog = text("catalog.json").replace("<", "\\u003c")
    bundles = [text(name) for name in ("pilot.js", "app.js")]
    if any("</script" in bundle.lower() for bundle in bundles):
        raise ValueError("Inline scripts must escape closing script tags.")
    inline = f'<script type="application/json" id="embedded-catalog">{catalog}</script>\n'
    inline += "\n".join(f"<script>\n{bundle}</script>" for bundle in bundles)
    page = page.replace("</body>", f"{inline}\n</body>")
    output = ROOT / "rifit-demo.html"
    output.write_text(page, encoding="utf-8")
    print(output)


if __name__ == "__main__":
    build()
