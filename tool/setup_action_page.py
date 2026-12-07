#!/usr/bin/env python3
"""One-time setup for our own email action page (verify / reset password).

Why: Firebase sends links like  ...?mode=verifyEmail&oobCode=...&apiKey=&lang=en
with an EMPTY apiKey for some new projects, so Firebase's default page fails
("The selected page mode is invalid"). We host our own page instead
(free Firebase Hosting on the Spark plan) and point the email links to it.

What this script does:
  1. Puts the project's public web API key into hosting/auth/action.html
  2. Adds a "hosting" block to firebase.json (if missing)
  3. Sets the Auth email "action URL" to https://<project>.web.app/auth/action
     using the Firebase CLI login that is already on this Mac. If Firebase
     has locked it, only a warning is shown: the app's link settings
     forward to the page anyway, and "Paste it here" in the app always works.

Run from the project root:  /usr/bin/python3 tool/setup_action_page.py
Then deploy:                 firebase deploy --only hosting
"""

import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HTML = os.path.join(ROOT, "hosting", "auth", "action.html")
FIREBASE_JSON = os.path.join(ROOT, "firebase.json")
FIREBASERC = os.path.join(ROOT, ".firebaserc")
OPTIONS = os.path.join(ROOT, "lib", "firebase_options.dart")
CONFIGSTORE = os.path.expanduser("~/.config/configstore/firebase-tools.json")


def fail(msg):
    print("\n❌ " + msg)
    sys.exit(1)


def project_id():
    try:
        with open(FIREBASERC) as f:
            return json.load(f)["projects"]["default"]
    except Exception:
        fail(".firebaserc not found or has no default project. Run this from the project root.")


def web_api_key():
    with open(OPTIONS) as f:
        src = f.read()
    # Prefer the WEB config (browser keys work from a web page).
    m = re.search(r"FirebaseOptions\s+web\s*=\s*FirebaseOptions\((.*?)\);", src, re.S)
    block = m.group(1) if m else ""
    # flutterfire writes single quotes today, but accept both so a future
    # formatting change in the generator cannot break this script.
    k = re.search(r"apiKey:\s*['\"]([^'\"]+)['\"]", block) or re.search(
        r"apiKey:\s*['\"]([^'\"]+)['\"]", src
    )
    if not k:
        fail("No web apiKey found in lib/firebase_options.dart (web app missing). Send me this message.")
    return k.group(1)


def fill_html(key):
    with open(HTML) as f:
        html = f.read()
    if "__API_KEY__" in html:
        html = html.replace("__API_KEY__", key)
        with open(HTML, "w") as f:
            f.write(html)
        print("✅ 1/3  API key added to hosting/auth/action.html")
    elif key in html:
        print("✅ 1/3  API key already in hosting/auth/action.html")
    else:
        fail("hosting/auth/action.html has no __API_KEY__ placeholder. Paste the file again.")


def add_hosting():
    with open(FIREBASE_JSON) as f:
        cfg = json.load(f)
    if "hosting" in cfg:
        print("ℹ️  2/3  firebase.json already has a hosting block (left unchanged): "
              + json.dumps(cfg["hosting"]))
        return
    cfg["hosting"] = {
        "public": "hosting",
        "cleanUrls": True,
        "ignore": ["firebase.json", "**/.*", "**/node_modules/**"],
        "headers": [{
            "source": "/auth/**",
            "headers": [
                {"key": "Cache-Control", "value": "no-store"},
                {"key": "Referrer-Policy", "value": "strict-origin"},
                {"key": "X-Frame-Options", "value": "DENY"},
            ],
        }],
    }
    with open(FIREBASE_JSON, "w") as f:
        json.dump(cfg, f, indent=2)
        f.write("\n")
    print("✅ 2/3  hosting block added to firebase.json")


def access_token():
    # Any CLI call refreshes the saved login token if it has expired.
    try:
        subprocess.run(["firebase", "projects:list", "--json"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    except FileNotFoundError:
        fail("firebase CLI not found in PATH.")
    try:
        with open(CONFIGSTORE) as f:
            tok = json.load(f)["tokens"]["access_token"]
    except Exception:
        fail("Firebase CLI login not found. Run: firebase login --reauth   then run this script again.")
    return tok


def request(method, url, token, body=None, quota=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Authorization", "Bearer " + token)
    req.add_header("Content-Type", "application/json")
    if quota:
        req.add_header("X-Goog-User-Project", quota)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, json.loads(r.read().decode() or "{}")
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read().decode() or "{}")


def set_action_url(pid, token):
    url_cfg = "https://identitytoolkit.googleapis.com/admin/v2/projects/%s/config" % pid
    action = "https://%s.web.app/auth/action" % pid
    body = {"notification": {"sendEmail": {"callbackUri": action}}}
    patch = url_cfg + "?updateMask=notification.sendEmail.callbackUri"

    status, res = request("PATCH", patch, token, body)
    if status == 403 or status == 400:
        # Some accounts need the project set as the quota project.
        status, res = request("PATCH", patch, token, body, quota=pid)
    if status != 200:
        if "EMAIL_TEMPLATE_UPDATE_NOT_ALLOWED" in json.dumps(res):
            print("⚠️  3/3  Firebase has locked the action URL (EMAIL_TEMPLATE_UPDATE_NOT_ALLOWED).\n"
                  "        Fine: the app sends links that forward to the page above,\n"
                  "        and \"Paste it here\" in the app always works.")
            return
        fail("Could not set the action URL (HTTP %s):\n%s" % (status, json.dumps(res, indent=2)))
    now = res.get("notification", {}).get("sendEmail", {}).get("callbackUri")
    print("✅ 3/3  Email action URL is now: " + str(now))


def main():
    pid = project_id()
    print("Project: " + pid)
    fill_html(web_api_key())
    add_hosting()
    set_action_url(pid, access_token())
    print("\nNext:  firebase deploy --only hosting")
    print("Page:  https://%s.web.app/auth/action" % pid)


if __name__ == "__main__":
    main()
