#!/usr/bin/env python3
"""Uploads dist/FlowState-<version>.dmg to a GitHub release on the public mirror.

    python3 -I scripts/publish-github.py 1.1.1 --dry-run   check, and send nothing
    python3 -I scripts/publish-github.py 1.1.1             upload as a draft

The tag v<version> must exist here and on the mirror. The notes are that version's
section of CHANGELOG.md. The release is a draft: nothing is public until you press
"Publish release" on GitHub.

The token is read from the macOS Keychain. Store a fine-grained token for the mirror
repository only, with "Contents: Read and write" (the command asks for the token):

    security add-generic-password -a github -s flowstate-github -w
"""

import hashlib
import json
import pathlib
import re
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPOSITORY = "goodloops-mirror/FlowState-mirror"
API = f"https://api.github.com/repos/{REPOSITORY}"
UPLOADS = f"https://uploads.github.com/repos/{REPOSITORY}/"
KEYCHAIN_SERVICE = "flowstate-github"


class NoRedirect(urllib.request.HTTPRedirectHandler):
    """A redirect would take the token along to wherever it points."""

    def redirect_request(self, *args, **kwargs):
        return None


def send(token, method, url, body=None, content_type="application/json"):
    if not url.startswith((API, UPLOADS)):
        sys.exit(f"Not an address of the mirror, so nothing is sent there: {url}")
    request = urllib.request.Request(url, data=body, method=method, headers={
        "Accept": "application/vnd.github+json",
        "Authorization": f"Bearer {token}",
        "Content-Type": content_type,
        "User-Agent": "flowstate-release",
        "X-GitHub-Api-Version": "2022-11-28",
    })
    try:
        with urllib.request.build_opener(NoRedirect).open(request, timeout=600) as answer:
            return json.load(answer)
    except urllib.error.HTTPError as error:
        sys.exit(f"{method} {url}: GitHub answered {error.code} {error.reason}. "
                 "Check the token, and delete any incomplete draft before retrying.")


def git(*arguments):
    return subprocess.run(["git", *arguments], cwd=ROOT, capture_output=True,
                          text=True, check=True).stdout


def notes_for(version):
    changelog = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    found = re.search(rf"^## \[{re.escape(version)}\][^\n]*\n(.*?)(?=^## \[|\Z)",
                      changelog, re.MULTILINE | re.DOTALL)
    if not found:
        sys.exit(f"CHANGELOG.md has no section for {version}.")
    return found.group(1).strip()


def main():
    arguments = [a for a in sys.argv[1:] if a != "--dry-run"]
    if len(arguments) != 1:
        sys.exit(__doc__)
    version = arguments[0]
    tag = f"v{version}"
    dmg = ROOT / "dist" / f"FlowState-{version}.dmg"
    if not dmg.is_file():
        sys.exit(f"{dmg} is missing. Run scripts/release.sh.")

    commit = git("rev-parse", f"{tag}^{{commit}}").strip()
    remote = git("ls-remote", f"https://github.com/{REPOSITORY}.git", f"refs/tags/{tag}*")
    if commit not in remote:
        sys.exit(f"The mirror does not have {tag} at {commit[:10]} yet.")

    checksum = hashlib.sha256(dmg.read_bytes()).hexdigest()
    notes = (f"Requires macOS 14 or later. Open the DMG and drag FlowState to "
             f"Applications.\n\n{notes_for(version)}\n\nSHA-256: `{checksum}`")
    print(f"{tag} ({commit[:10]}), {dmg.name}, {dmg.stat().st_size:,} bytes\n\n{notes}\n")
    if "--dry-run" in sys.argv:
        print("Dry run: the token was not read and nothing was sent.")
        return

    found = subprocess.run(
        ["security", "find-generic-password", "-a", "github", "-s", KEYCHAIN_SERVICE, "-w"],
        capture_output=True, text=True)
    token = found.stdout.strip()
    if found.returncode != 0 or not token:
        sys.exit(f"No token in the Keychain (item {KEYCHAIN_SERVICE}).")

    if any(r["tag_name"] == tag for r in send(token, "GET", f"{API}/releases?per_page=100")):
        sys.exit(f"A release or draft for {tag} exists already.")
    release = send(token, "POST", f"{API}/releases", json.dumps({
        "tag_name": tag, "name": f"FlowState {version}", "body": notes, "draft": True,
    }).encode())
    address = release["upload_url"].split("{")[0]
    asset = send(token, "POST", f"{address}?{urllib.parse.urlencode({'name': dmg.name})}",
                 dmg.read_bytes(), "application/octet-stream")
    if asset["size"] != dmg.stat().st_size:
        sys.exit(f"The DMG did not arrive whole. Delete the draft: {release['html_url']}")
    print(f"Draft created: {release['html_url']}")


if __name__ == "__main__":
    main()
