#!/usr/bin/env bash
# Preflight for the CI E2E stack. Prints exactly what is ready and what is not.
# Run:  bash tool/e2e/doctor.sh
# Exit 0 = CI can do everything; 1 = something is missing (the line says what).
set -u
cd "$(dirname "$0")/../.." || exit 1

ok()   { printf '  \033[32mREADY\033[0m    %s\n' "$1"; }
bad()  { printf '  \033[31mMISSING\033[0m  %s\n' "$1"; }
info() { printf '  \033[36mINFO\033[0m     %s\n' "$1"; }

fail=0
say_bad() { bad "$1"; fail=1; }

echo
echo "UniEvent 360 — CI E2E preflight"
echo "==============================="

# 1. Files
echo "Files:"
for f in tool/e2e/lib.mjs tool/e2e/parsers.mjs tool/e2e/probe.mjs tool/e2e/bot.mjs tool/e2e/chrome.mjs \
         tool/e2e/web_options.mjs tool/e2e/parse.test.mjs tool/e2e/doctor.sh \
         tool/rules_test/rules.test.mjs .github/workflows/e2e.yml; do
  [ -f "$f" ] && ok "$f" || say_bad "$f"
done

# 2. Firebase config in the repo (flutterfire output must not be committed)
echo
echo "Firebase config:"
if [ -f lib/firebase_options.dart ] && grep -q "apiKey" lib/firebase_options.dart; then
  ok "lib/firebase_options.dart is present locally (it is git-ignored, so CI gets it from the secret)"
elif [ -f lib/firebase_options.dart ]; then
  info "lib/firebase_options.dart is the placeholder; run 'flutterfire configure' first"
else
  info "lib/firebase_options.dart is absent here (git-ignored: expected)"
fi

# 3. Rules source sanity (deploy preflight)
echo
echo "Rules source:"
RULES_BYTES=$(wc -c < firestore.rules 2>/dev/null || echo 0)
FNS=$(grep -c "^ *function " firestore.rules 2>/dev/null || echo 0)
if [ "$RULES_BYTES" -gt 0 ] && [ "$RULES_BYTES" -lt 256000 ]; then
  ok "firestore.rules: $RULES_BYTES bytes, $FNS functions (under the 256 KB source limit)"
else
  say_bad "firestore.rules: $RULES_BYTES bytes (must be under 256000)"
fi
if grep -q "Ruleset is too complex" AGENT_HANDOFF.md 2>/dev/null; then
  info "the live deploy currently fails with 'Ruleset is too complex' (Firebase-side); see AGENT_HANDOFF"
fi

# 4. Secrets only the repository owner can add
echo
echo "Secrets the workflow needs (Settings → Secrets and variables → Actions):"
printf '  %-30s %s\n' "FIREBASE_SERVICE_ACCOUNT"  "Firebase console → Service accounts → Generate new private key"
printf '  %-30s %s\n' "E2E_BOT_EMAIL"             "the QA bot's login email"
printf '  %-30s %s\n' "E2E_BOT_PASSWORD"          "the QA bot's password (8+ characters)"
printf '  %-30s %s\n' "E2E_FIREBASE_OPTIONS_DART" "copy of your lib/firebase_options.dart"
echo
echo "  The web apiKey / authDomain are read from firebase_options.dart,"
echo "  so they are never stored as separate secrets."
echo "  No repository variables are needed: a job runs when its secret exists."

echo
if [ "$fail" -ne 0 ]; then
  echo "Result: NOT READY (fix the MISSING lines above)."
  exit 1
fi
echo "Result: READY — files are in place. Add the secrets, then run the"
echo "        'E2E · Live project' workflow from the Actions tab."
echo
echo "Validate firebase_options.dart before pasting it as a secret:"
echo "  node tool/e2e/web_options.mjs lib/firebase_options.dart"
