#!/usr/bin/env python3
"""Prints the update feed for one version. The app reads it from the newest GitHub release."""
import html
import re
import sys
from email.utils import formatdate

version, build, repo, signature, changelog = sys.argv[1:]

section = re.search(rf"^## {re.escape(version)}\b.*?\n(.*?)(?=^## |\Z)", open(changelog, encoding="utf-8").read(), re.M | re.S)
if not section:
    sys.exit(f"CHANGELOG.md has nothing about {version}")

# The changelog only uses short headings and lists.
notes = ""
for block in re.split(r"\n\s*\n", section.group(1).strip()):
    if block.startswith("- "):
        items = (re.sub(r"\s+", " ", item) for item in re.split(r"^- ", block, flags=re.M) if item.strip())
        notes += "<ul>" + "".join(f"<li>{html.escape(item.strip(), quote=False)}</li>" for item in items) + "</ul>"
    else:
        notes += f"<h3>{html.escape(block, quote=False)}</h3>"

print(f"""<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>SVGlance</title>
    <link>{repo}</link>
    <item>
      <title>SVGlance {version}</title>
      <pubDate>{formatdate(usegmt=True)}</pubDate>
      <sparkle:version>{build}</sparkle:version>
      <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>{repo}/releases/tag/v{version}</sparkle:fullReleaseNotesLink>
      <description><![CDATA[{notes}]]></description>
      <enclosure url="{repo}/releases/download/v{version}/SVGlance.dmg" type="application/octet-stream" {signature.strip()} />
    </item>
  </channel>
</rss>""")
