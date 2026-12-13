// Reads the *web* entry out of a flutterfire-generated `lib/firebase_options.dart`
// and writes a web-only replacement for the Chrome E2E build.
//
// The generated file has one `static const FirebaseOptions <name> = FirebaseOptions(...)`
// block per platform, in no guaranteed order. Matching "the first apiKey" would
// happily return Android's or iOS's appId (different Firebase app, same project),
// so each block is parsed on its own and the web one is picked by name — with
// appId (`1:<number>:web:<hex>`) and authDomain as cross-checks.
import { readFileSync, writeFileSync } from 'node:fs';

const src = 'lib/firebase_options.dart';
const out = '.e2e-build/firebase_options.dart';

/** Every `static const FirebaseOptions <name> = FirebaseOptions( ... );` block. */
function blocks(text) {
  const found = [];
  const re = /static\s+const\s+(?:FirebaseOptions\s+)?(\w+)\s*=\s*FirebaseOptions\s*\(/g;
  let m;
  while ((m = re.exec(text)) !== null) {
    // Walk to the matching close paren so nested parens inside strings are safe.
    let i = re.lastIndex;
    let depth = 1;
    let quote = null;
    for (; i < text.length && depth > 0; i += 1) {
      const ch = text[i];
      if (quote) {
        if (ch === '\\') i += 1;
        else if (ch === quote) quote = null;
      } else if (ch === "'" || ch === '"') {
        quote = ch;
      } else if (ch === '(') depth += 1;
      else if (ch === ')') depth -= 1;
    }
    found.push({ name: m[1], body: text.slice(re.lastIndex, i - 1) });
    re.lastIndex = i;
  }
  return found;
}

/** `apiKey: 'x'` → x, tolerating single/double quotes and line breaks. */
function field(body, key) {
  const m = body.match(new RegExp(`${key}\\s*:\\s*(['"])((?:\\\\.|(?!\\1).)*)\\1`, 's'));
  return m ? m[2].replace(/\\(['"])/g, '$1') : null;
}

export function parseOptionsFile(text) {
  const all = blocks(text);
  if (!all.length) throw new Error('no FirebaseOptions(...) blocks found — is this a flutterfire file?');

  const parsed = all
    .filter((b) => !b.body.trim().startsWith('//') || true) // keep every block; comments live above it
    .map((b) => ({
      name: b.name,
      apiKey: field(b.body, 'apiKey'),
      appId: field(b.body, 'appId'),
      messagingSenderId: field(b.body, 'messagingSenderId'),
      projectId: field(b.body, 'projectId'),
      authDomain: field(b.body, 'authDomain'),
      storageBucket: field(b.body, 'storageBucket'),
    }));

  // Prefer the block literally named `web`; fall back to the one whose appId
  // says `:web:`. Never fall back to "the first block".
  const web =
    parsed.find((p) => p.name === 'web') ?? parsed.find((p) => (p.appId ?? '').includes(':web:'));
  if (!web) {
    throw new Error(`no web entry found (blocks: ${parsed.map((p) => p.name).join(', ')})`);
  }
  if (web.authDomain && !web.authDomain.includes('.firebaseapp.com') && !web.authDomain.includes('.')) {
    throw new Error(`web authDomain looks wrong: ${web.authDomain}`);
  }
  for (const k of ['apiKey', 'appId', 'messagingSenderId', 'projectId']) {
    if (!web[k]) throw new Error(`web entry is missing ${k}`);
  }
  if (!web.appId.includes(':web:')) {
    throw new Error(`web appId does not look like a web appId: ${web.appId}`);
  }
  if (web.projectId !== 'unievent360-ahmer') {
    throw new Error(`web projectId is ${web.projectId}, expected unievent360-ahmer`);
  }
  return { web, all: parsed };
}

export function readWebConfig(file = src) {
  return parseOptionsFile(readFileSync(file, 'utf8')).web;
}

/** Writes a web-only firebase_options.dart for the Chrome build in CI. */
export function writeWebOptions(cfg, outFile = out) {
  const { apiKey, appId, messagingSenderId, projectId, authDomain, storageBucket } = cfg;
  const body = `// GENERATED for the CI Chrome E2E — do not commit.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => web;

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: '${apiKey}',
    appId: '${appId}',
    messagingSenderId: '${messagingSenderId}',
    projectId: '${projectId}',
    authDomain: '${authDomain}',
    storageBucket: '${storageBucket ?? ''}',
  );
}
`;
  writeFileSync(outFile, body);
  return outFile;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const file = process.argv[2];
  if (!file) {
    console.error('usage: node web_options.mjs <path to firebase_options.dart>');
    process.exit(1);
  }
  const { web, all } = parseOptionsFile(readFileSync(file, 'utf8'));
  console.log('entries found:', all.map((p) => p.name).join(', '));
  console.log('picked web:', JSON.stringify(web, null, 2));
}
