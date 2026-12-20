// Creates (once) the QA bot account the live probe and Chrome E2E sign in as.
// Admin SDK, so it also writes the profile the app's rules would normally
// force: role 'superAdmin', isActive true, mustChangePassword false.
//
//   node bot.mjs
//
// Reads FIREBASE_SERVICE_ACCOUNT (JSON) and E2E_BOT_EMAIL / E2E_BOT_PASSWORD.
// Existing account: password + profile are repaired, never duplicated.
import { initAdmin } from './lib.mjs';
import { FieldValue } from 'firebase-admin/firestore';

async function main() {
  // The email is enough. A password is optional: the probe can sign this
  // account in with a custom token minted by the same service account, which
  // keeps a password out of GitHub entirely.
  const email = (process.env.E2E_BOT_EMAIL ?? '').trim().toLowerCase() || 'qa.bot@unievent360.dev';
  const password = process.env.E2E_BOT_PASSWORD ?? '';
  if (password && password.length < 8) {
    console.error('E2E_BOT_PASSWORD must be at least 8 characters (or leave it unset).');
    process.exit(1);
  }

  const { db, auth, projectId } = initAdmin();
  console.log(`project: ${projectId}`);
  console.log(`email:   ${email}`);

  let user;
  let created = false;
  try {
    user = await auth.getUserByEmail(email);
    console.log(`existing account: ${user.uid}`);
    await auth.updateUser(user.uid, {
      ...(password ? { password } : {}),
      emailVerified: true,
      disabled: false,
    });
  } catch (e) {
    if (e?.code !== 'auth/user-not-found') throw e;
    user = await auth.createUser({
      email,
      ...(password ? { password } : {}),
      emailVerified: true,
      displayName: 'QA Bot',
    });
    created = true;
    console.log(`created account: ${user.uid}`);
  }

  const ref = db.collection('users').doc(user.uid);
  const snap = await ref.get();
  if (!snap.exists) {
    const now = new Date(Date.now() - 30 * 24 * 3600 * 1000);
    await ref.set({
      uid: user.uid,
      name: 'QA Bot',
      searchName: 'qa bot',
      email,
      phone: '',
      photoUrl: null,
      rollNumber: null,
      isGuest: false,
      role: 'superAdmin',
      isActive: true,
      createdBy: null,
      mustChangePassword: false,
      eventsAttended: 0,
      eventsOrganized: 0,
      certificatesCount: 0,
      interestTags: [],
      showProfile: false,
      notificationPrefs: {},
      createdAt: now,
      updatedAt: new Date(),
    });
    console.log('profile created: role superAdmin, active');
  } else {
    const before = snap.data();
    await ref.update({
      role: 'superAdmin',
      isActive: true,
      mustChangePassword: false,
      email,
    });
    console.log(`profile repaired: role was '${before.role}', active was ${before.isActive}`);
  }

  const final = await ref.get();
  console.log('\nBOT_RESULT_JSON ' + JSON.stringify({
    uid: user.uid,
    email,
    created,
    role: final.get('role'),
    isActive: final.get('isActive'),
    passwordSet: Boolean(password),
  }));
  console.log(`::notice title=QA bot uid::${user.uid}`);
  if (process.env.GITHUB_STEP_SUMMARY) {
    try {
      const { appendFileSync } = await import('node:fs');
      appendFileSync(
        process.env.GITHUB_STEP_SUMMARY,
        `\n**QA bot** \`${user.uid}\` (${email}), role ${final.get('role')}, active ${final.get('isActive')}, password ${password ? 'set' : 'not set'}\n`,
      );
    } catch {
      /* non-fatal */
    }
  }
  process.exit(0);
}

main().catch((e) => {
  console.error('bot.mjs failed:', e?.message ?? e);
  process.exit(1);
});
