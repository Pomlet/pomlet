"""Render the landing page into OUTPUT: English at the root, other languages in subdirectories."""

import html
import json
import shutil
import sys
from pathlib import Path
from string import Template

DEFAULT = "en"

source = Path(__file__).parent
output = Path(sys.argv[1])
page = Template((source / "page.html").read_text())

# Every strings/<code>.json is a language; its language_name is how the menu lists it.
strings = {path.stem: json.loads(path.read_text()) for path in sorted((source / "strings").glob("*.json"))}
for lang, values in strings.items():
    missing = strings[DEFAULT].keys() - values.keys()
    if missing:
        sys.exit(f"strings/{lang}.json lacks {sorted(missing)}")

# Sends a first visit to the root to the browser's preferred language, by full tag and then by its primary
# subtag; a choice in the language menu overrides it.
REDIRECT = """<script>
  try {
    var available = %s;
    if (!localStorage.getItem("lang")) {
      var wanted = (navigator.languages || [navigator.language]).map(function (tag) { return tag.toLowerCase(); });
      var match = wanted.filter(function (tag) { return available.indexOf(tag) >= 0; })[0]
        || wanted.map(function (tag) { return tag.split("-")[0]; }).filter(function (tag) { return available.indexOf(tag) >= 0; })[0];
      if (match && match !== %s) location.replace(match + "/");
    }
  } catch (e) {}
</script>
""" % (json.dumps([lang.lower() for lang in strings]), json.dumps(DEFAULT))


def path(lang):
    return "" if lang == DEFAULT else f"{lang}/"


for lang, values in strings.items():
    root = "./" if lang == DEFAULT else "../"
    alternates = "\n".join(f'<link rel="alternate" hreflang="{other}" href="{root}{path(other)}">' for other in strings)
    items = []
    for other in sorted(strings, key=lambda code: strings[code]["language_name"].casefold()):
        name = html.escape(strings[other]["language_name"])
        if other == lang:
            items.append(f'<li><a href="./" lang="{other}" aria-current="page">{name}</a></li>')
        else:
            items.append(f'<li><a href="{root}{path(other)}" hreflang="{other}" lang="{other}">{name}</a></li>')

    directory = output / path(lang)
    directory.mkdir(parents=True, exist_ok=True)
    page_html = page.substitute(values, lang=lang, root=root, here="./", alternates=alternates,
                                language_items="\n        ".join(items), redirect=REDIRECT if lang == DEFAULT else "")
    (directory / "index.html").write_text(page_html)

shutil.copy(source / "style.css", output / "style.css")
shutil.copy(source / "snow.js", output / "snow.js")
shutil.copy(source / "vendor/matter-js/matter.min.js", output / "matter.min.js")
if (source / "media").is_dir():
    shutil.copytree(source / "media", output / "media", dirs_exist_ok=True)
