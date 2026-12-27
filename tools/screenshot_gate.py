#!/usr/bin/env python3
"""Require an embedded image when a pull request or a linked issue asks for one."""

import html
import json
import os
import re
import sys
from html.parser import HTMLParser
from urllib.error import HTTPError
from urllib.parse import unquote, urlsplit
from urllib.request import Request, urlopen

LABEL = "needs-screenshot"
ISSUE_REFERENCE = re.compile(r"\b(?:closes?|fix(?:es)?|resolves?|part of)\s+#([1-9][0-9]*)\b", re.I)
INERT_MARKDOWN = re.compile(
    r"<!--.*?(?:-->|\Z)|^ {0,3}(`{3,}|~{3,})[^\n]*\n.*?(?:^ {0,3}\1[`~]*[ \t]*$|\Z)"
    r"|(`+)(?!`).*?(?<!`)\2(?!`)",
    re.M | re.S,
)
MARKDOWN_IMAGE = re.compile(
    r'''(?<!\\)!\[(?:\\.|[^\]\\\n])*\]\(\s*(?:<([^>\s]+)>|([^\s<>()]+))'''
    r'''(?:[ \t]+(?:"[^"\n]*"|'[^'\n]*'|\([^()\n]*\)))?\s*\)'''
)
IMAGE_EXTENSION = re.compile(r"\.(?:png|jpe?g|gif|webp|avif|svg|bmp|ico)$", re.I)
ATTACHMENT = re.compile(r"/(?:user-attachments/assets|assets/[0-9]+)/[^/]+/?")


def is_image_url(src):
    try:
        url = urlsplit(html.unescape(src).strip())
    except ValueError:
        return False
    if url.scheme not in {"http", "https"} or not url.hostname:
        return False
    path = unquote(url.path)
    return bool(
        IMAGE_EXTENSION.search(path)
        or (url.hostname == "github.com" and ATTACHMENT.fullmatch(path))
    )


class EmbeddedImageParser(HTMLParser):
    has_image = False

    def handle_starttag(self, tag, attrs):
        if tag == "img" and not self.has_image:
            self.has_image = any(name == "src" and value and is_image_url(value) for name, value in attrs)


def missing_screenshot(pull_request, read_issue):
    body = INERT_MARKDOWN.sub(" ", pull_request.get("body") or "")
    if any(is_image_url(match[1] or match[2]) for match in MARKDOWN_IMAGE.finditer(body)):
        return False
    parser = EmbeddedImageParser()
    parser.feed(body)
    if parser.has_image:
        return False
    if any(label["name"] == LABEL for label in pull_request["labels"]):
        return True
    numbers = {int(number) for number in ISSUE_REFERENCE.findall(body)}
    for number in sorted(numbers):
        issue = read_issue(number)
        if issue and "pull_request" not in issue and any(label["name"] == LABEL for label in issue["labels"]):
            return True
    return False


def main():
    with open(os.environ["GITHUB_EVENT_PATH"], encoding="utf-8") as source:
        event = json.load(source)

    def read_issue(number):
        repository = event["repository"]["full_name"]
        request = Request(
            f"{os.environ['GITHUB_API_URL']}/repos/{repository}/issues/{number}",
            headers={
                "Accept": "application/vnd.github+json",
                "Authorization": f"Bearer {os.environ['GH_TOKEN']}",
            },
        )
        try:
            with urlopen(request, timeout=15) as response:
                return json.load(response)
        except HTTPError as error:
            if error.code == 404:
                return None
            raise

    if missing_screenshot(event["pull_request"], read_issue):
        print(
            "::error::This PR or a linked issue has the needs-screenshot label. "
            "Edit the PR description and paste or drag in a screenshot so it appears as an embedded image."
        )
        return 1
    print("Screenshot evidence check passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
