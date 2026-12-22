"""Render the landing page into OUTPUT: English at the root, other languages in subdirectories."""

import json
import shutil
import sys
from pathlib import Path
from string import Template

LANGUAGES = {"en": "English", "de": "Deutsch"}
DEFAULT = "en"

# Sends a first visit to the root to the browser's preferred language; a click in the language menu overrides it.
REDIRECT = """<script>
  try {
    var wanted = (navigator.languages || [navigator.language])[0].slice(0, 2);
    var others = %s;
    if (!localStorage.getItem("lang") && others.indexOf(wanted) >= 0) location.replace(wanted + "/");
  } catch (e) {}
</script>
""" % json.dumps([lang for lang in LANGUAGES if lang != DEFAULT])

source = Path(__file__).parent
output = Path(sys.argv[1])
page = Template((source / "page.html").read_text())
english = json.loads((source / "strings/en.json").read_text())

for lang in LANGUAGES:
    strings = json.loads((source / f"strings/{lang}.json").read_text())
    missing = english.keys() - strings.keys()
    if missing:
        sys.exit(f"strings/{lang}.json lacks {sorted(missing)}")

    root = "./" if lang == DEFAULT else "../"
    links = []
    for other, name in LANGUAGES.items():
        if other == lang:
            links.append(f'<span lang="{other}" aria-current="page">{name}</span>')
        else:
            href = root if other == DEFAULT else f"{root}{other}/"
            links.append(f'<a href="{href}" hreflang="{other}" lang="{other}">{name}</a>')

    directory = output if lang == DEFAULT else output / lang
    directory.mkdir(parents=True, exist_ok=True)
    html = page.substitute(strings, lang=lang, root=root, here="./", languages=" ".join(links),
                         redirect=REDIRECT if lang == DEFAULT else "")
    (directory / "index.html").write_text(html)

shutil.copy(source / "style.css", output / "style.css")
if (source / "media").is_dir():
    shutil.copytree(source / "media", output / "media", dirs_exist_ok=True)
