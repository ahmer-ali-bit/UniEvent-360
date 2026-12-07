#!/usr/bin/env python3
"""UniEvent 360 — one-time Super Admin setup (Firebase FREE Spark plan).

Spark has no Cloud Functions / Admin server, so this small script talks to
Firebase's public REST API AS YOU (a normal email + password account).

Recommended: use a NON-student email for the Super Admin (e.g. your Gmail).
Your IUB email stays a normal Student account for testing the student app.

What it does (asks before every step):
  1. Signs in — or creates the account if it is new (+ sends the
     verification email).
  2. Checks that the email is verified (can resend the email).
  3. In ONE atomic commit:
       • no profile yet → creates users/{uid} with role "superAdmin"
       • profile exists → changes its role to "superAdmin"
     + creates the lock doc system/bootstrap = { uid, email, claimedAt }.
Firestore rules allow this only ONCE, only for a verified email.

Run from the project root:   /usr/bin/python3 tool/make_super_admin.py
Only Python's standard library is used (nothing to install).
"""

import getpass
import json
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

OPTIONS_FILE = Path("lib/firebase_options.dart")
AUTH = "https://identitytoolkit.googleapis.com/v1/accounts"


def read_firebase_config():
    """Reads the public WEB apiKey + projectId from firebase_options.dart."""
    if not OPTIONS_FILE.exists():
        sys.exit("✗ lib/firebase_options.dart not found. Run me from the project root.")
    text = OPTIONS_FILE.read_text(encoding="utf-8")
    web = re.search(r"FirebaseOptions\s+web\s*=\s*FirebaseOptions\((.*?)\);", text, re.S)
    block = web.group(1) if web else text
    key = re.search(r"apiKey:\s*['\"]([^'\"]+)['\"]", block) or re.search(
        r"apiKey:\s*['\"]([^'\"]+)['\"]", text
    )
    project = re.search(r"projectId:\s*'([^']+)'", text)
    if not key or not project:
        sys.exit("✗ Could not read apiKey / projectId from firebase_options.dart.")
    return key.group(1), project.group(1)


def call(url, body=None, token=None, method="POST"):
    """Small JSON HTTP helper. Returns (status, parsed_json)."""
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Content-Type", "application/json")
    if token:
        req.add_header("Authorization", "Bearer " + token)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        try:
            return e.code, json.loads(e.read() or b"{}")
        except ValueError:
            return e.code, {}
    except urllib.error.URLError as e:
        sys.exit("✗ Network error: {}. Check your internet and try again.".format(e.reason))


def err_msg(res):
    return res.get("error", {}).get("message", "UNKNOWN")


def yes(question):
    return input(question + " (y/n): ").strip().lower() in ("y", "yes")


def send_verification(api_key, token, email):
    status, res = call(
        AUTH + ":sendOobCode?key=" + api_key,
        {"requestType": "VERIFY_EMAIL", "idToken": token},
    )
    if status != 200:
        sys.exit("✗ Could not send the verification email: " + err_msg(res))
    print("\n✓ Verification email sent to " + email + ".")
    print("  1) Open the email and COPY the link (right-click → Copy link).")
    print("  2) Fix + open it with the one-line command from the chat.")
    print("  3) Then run this script again.\n")


def create_account(api_key, email, password):
    if len(password) < 8:
        sys.exit("✗ Use a password with at least 8 characters.")
    if getpass.getpass("Confirm password (hidden): ") != password:
        sys.exit("✗ Passwords do not match.")
    status, res = call(
        AUTH + ":signUp?key=" + api_key,
        {"email": email, "password": password, "returnSecureToken": True},
    )
    if status != 200:
        if err_msg(res) == "EMAIL_EXISTS":
            sys.exit("✗ This email already has an account — the password was wrong.")
        sys.exit("✗ Could not create the account: " + err_msg(res))
    print("\n✓ Account created for " + email + ".")
    send_verification(api_key, res["idToken"], email)
    sys.exit(0)


def ask_name():
    while True:
        name = re.sub(r"\s+", " ", input("Your full name (shown in the app): ")).strip()
        if 3 <= len(name) <= 50:
            return name
        print("  Name must be 3–50 characters.")


def main():
    api_key, project = read_firebase_config()
    print("UniEvent 360 · Super Admin setup · project: " + project + "\n")
    print("Tip: use a NON-student email (e.g. your Gmail) for the Super Admin.")
    print("Your IUB email stays a normal student account.\n")
    email = input("Email: ").strip().lower()
    password = getpass.getpass("Password (hidden): ")

    # 1) Sign in (or create the account).
    status, res = call(
        AUTH + ":signInWithPassword?key=" + api_key,
        {"email": email, "password": password, "returnSecureToken": True},
    )
    if status != 200:
        msg = err_msg(res)
        if msg in ("INVALID_LOGIN_CREDENTIALS", "EMAIL_NOT_FOUND", "INVALID_PASSWORD"):
            if yes("\nSign-in failed. Is this a NEW account you want to create now?"):
                create_account(api_key, email, password)
            sys.exit("✗ Wrong email or password.")
        sys.exit("✗ Sign-in failed: " + msg)
    token, uid = res["idToken"], res["localId"]

    # 2) Email must be verified (rules check it too).
    _, info = call(AUTH + ":lookup?key=" + api_key, {"idToken": token})
    if not info.get("users", [{}])[0].get("emailVerified"):
        print("\n✗ This email is not verified yet.")
        if yes("Send the verification email again?"):
            send_verification(api_key, token, email)
        sys.exit(1)

    # 3) Does a profile already exist?
    base = "projects/" + project + "/databases/(default)/documents"
    status, _ = call(
        "https://firestore.googleapis.com/v1/" + base + "/users/" + uid,
        token=token,
        method="GET",
    )
    has_profile = status == 200

    if has_profile:
        user_write = {
            "update": {
                "name": base + "/users/" + uid,
                "fields": {"role": {"stringValue": "superAdmin"}},
            },
            "updateMask": {"fieldPaths": ["role"]},
            "updateTransforms": [
                {"fieldPath": "updatedAt", "setToServerValue": "REQUEST_TIME"}
            ],
            "currentDocument": {"exists": True},
        }
    else:
        print("\nNo profile yet — creating a Super Admin profile.")
        name = ask_name()
        user_write = {
            "update": {
                "name": base + "/users/" + uid,
                "fields": {
                    "uid": {"stringValue": uid},
                    "name": {"stringValue": name},
                    "searchName": {"stringValue": name.lower()},
                    "email": {"stringValue": email},
                    "phone": {"stringValue": ""},
                    "photoUrl": {"nullValue": None},
                    "rollNumber": {"nullValue": None},
                    "isGuest": {"booleanValue": False},
                    "departmentCode": {"nullValue": None},
                    "departmentName": {"nullValue": None},
                    "facultyCode": {"nullValue": None},
                    "facultyName": {"nullValue": None},
                    "role": {"stringValue": "superAdmin"},
                    "isActive": {"booleanValue": True},
                    "interestTags": {"arrayValue": {}},
                    "notificationPrefs": {
                        "mapValue": {
                            "fields": {
                                "eventReminders": {"booleanValue": True},
                                "bookingUpdates": {"booleanValue": True},
                                "promotional": {"booleanValue": False},
                                "leaveNow": {"booleanValue": True},
                            }
                        }
                    },
                    "showProfile": {"booleanValue": True},
                    "eventsAttended": {"integerValue": "0"},
                    "certificatesCount": {"integerValue": "0"},
                },
            },
            "updateTransforms": [
                {"fieldPath": "createdAt", "setToServerValue": "REQUEST_TIME"},
                {"fieldPath": "updatedAt", "setToServerValue": "REQUEST_TIME"},
            ],
            "currentDocument": {"exists": False},
        }

    lock_write = {
        "update": {
            "name": base + "/system/bootstrap",
            "fields": {
                "uid": {"stringValue": uid},
                "email": {"stringValue": email},
            },
        },
        "updateTransforms": [
            {"fieldPath": "claimedAt", "setToServerValue": "REQUEST_TIME"}
        ],
        "currentDocument": {"exists": False},
    }

    status, res = call(
        "https://firestore.googleapis.com/v1/" + base + ":commit",
        {"writes": [user_write, lock_write]},
        token=token,
    )
    if status == 200:
        print("\n✓ Done! " + email + " is now the Super Admin.")
        print("  Log in with it in the app → you land on the Super Admin overview.")
        return
    err = res.get("error", {})
    if err.get("status") in ("PERMISSION_DENIED", "ALREADY_EXISTS", "FAILED_PRECONDITION", "NOT_FOUND"):
        sys.exit(
            "✗ Not allowed. Either a Super Admin was already set up (system/bootstrap\n"
            "  exists), or the new firestore.rules are not deployed yet."
        )
    sys.exit("✗ Firestore error {}: {}".format(status, err.get("message", res)))


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit("\nCancelled.")
