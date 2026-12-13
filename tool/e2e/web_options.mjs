import { readFileSync, writeFileSync } from 'node:fs';

const src = 'lib/firebase_options.dart';
const out = '.e2e-build/firebase_options.dart';

/** Reads the apiKey / authDomain a `flutterfire configure` file already has. */
export function readWebConfig(file = src) {
  const text = readFileSync(file, 'utf8');
  // The web entry in firebase_options.dart is the only one with authDomain.
  const m = text.match(
    /apiKey:\s*'([^']+)'[\s\S]{0,400}?authDomain:\s*'([^']+)'[\s\S]{0,400}?projectId:\s*'([^']+)'[\s\S]{0,400}?storageBucket:\s*'([^']*)'[\s\S]{0,400}?messagingSenderId:\s*'([^']*)'[\s\S]{0,400}?appId:\s*'([^']+)'/,
  );
  if (!m) throw new Error(`could not find the web config in ${file}`);
  const [, apiKey, authDomain, projectId, storageBucket, messagingSenderId, appId] = m;
  return { apiKey, authDomain, projectId, storageBucket, messagingSenderId, appId };
}

/** Writes a web-only firebase_options.dart for the Chrome build in CI. */
export function writeWebOptions({ apiKey, authDomain, projectId, storageBucket, messagingSenderId, appId }, outFile = out) {
  const body = `// GENERATED for CI Chrome E2E — do not commit.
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
  const cfg = readWebConfig(process.argv[2] ?? src);
  console.log(JSON.stringify(cfg, null, 2));
}
