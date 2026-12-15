// UniEvent 360 — Firestore security rules tests (FINAL).
// Free + local: Firestore emulator, no real project data is touched.
// Run from this folder:  npm install  &&  npm test
import { readFileSync } from 'node:fs';
import {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} from '@firebase/rules-unit-testing';
import {
  doc, getDoc, getDocs, setDoc, updateDoc, deleteDoc, writeBatch, collection,
  query, where, increment, serverTimestamp, Timestamp, setLogLevel,
} from 'firebase/firestore';

setLogLevel('silent');

const env = await initializeTestEnvironment({
  projectId: 'demo-unievent',
  firestore: {
    rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8'),
  },
});

const now = Date.now();
const at = (ms) => Timestamp.fromMillis(now + ms);
const H = 3600 * 1000;
const D = 24 * H;
const today = new Date(now + 5 * H).toISOString().slice(0, 10).replaceAll('-', '');

const user = (uid, role, extra = {}) => ({
  uid, name: `User ${uid}`, searchName: `user ${uid}`, email: `${uid}@mail.com`,
  phone: '+923001234567', role, isActive: true, isGuest: false,
  eventsAttended: 0, certificatesCount: 0, createdAt: at(-30 * D), ...extra,
});
const event = (status, extra = {}) => ({
  title: 'Tech Talk', status, organizerId: 'or', approverId: 'ad',
  startAt: at(10 * D), endAt: at(10 * D + 3 * H), counters: {},
  statusHistory: [{ status, at: at(-D) }], createdAt: at(-2 * D), ...extra,
});
const settings = (by, extra = {}) => ({
  paymentMode: 'sandbox', registrationOpen: true, maintenanceMode: false,
  criticalAlerts: true, maxEventCapacityDefault: 500, maxTicketsPerUserPerEvent: 4,
  waitlistOfferMinutes: 15, feedbackWindowDays: 7, reservationHoldMinutes: 10,
  refundOptOutHours: 24, updatedAt: serverTimestamp(), updatedBy: by, ...extra,
});
const audit = (uid, role, extra = {}) => ({
  actorId: uid, actorName: uid, actorRole: role, action: 'roleChanged',
  targetType: 'user', targetId: 'st', targetName: 'User st', targetNameLower: 'user st',
  oldValue: 'student', newValue: 'organizer', meta: {}, createdAt: serverTimestamp(),
  ...extra,
});

await env.withSecurityRulesDisabled(async (c) => {
  const db = c.firestore();
  const users = [
    user('sa', 'superAdmin'),
    user('ad', 'admin', { scopeLevel: 'department', scopeCode: 'IT' }),
    user('ad2', 'admin', { scopeLevel: 'department', scopeCode: 'CS' }),
    user('or', 'organizer', { managerId: 'ad', managerName: 'User ad', scopeLevel: 'department', scopeCode: 'IT' }),
    user('or2', 'organizer'),
    user('st', 'student'), user('st2', 'student'), user('st3', 'student'),
    user('v1', 'volunteer'), user('v2', 'volunteer'),
  ];
  for (const u of users) await setDoc(doc(db, 'users', u.uid), u);
  await setDoc(doc(db, 'system/bootstrap'), { uid: 'sa' });
  await setDoc(doc(db, 'settings/app'), { ...settings('sa'), updatedAt: at(-D) });
  await setDoc(doc(db, 'settings/public'), { registrationOpen: true, maintenanceMode: false });
  await setDoc(doc(db, 'events/ev_pending'), event('pending'));
  await setDoc(doc(db, 'events/ev_pub'), event('approved'));
  await setDoc(doc(db, 'events/ev_live'), event('approved', { startAt: at(-H), endAt: at(3 * H) }));
  await setDoc(doc(db, 'volunteerAssignments/ev_live_v1'), {
    eventId: 'ev_live', volunteerId: 'v1', volunteerName: 'User v1', organizerId: 'or',
    gate: 'Gate A', isActive: true, scanCount: 0,
  });
  const booking = (userId, status) => ({
    eventId: 'ev_pub', userId, organizerId: 'or', status, tierId: 'general',
    quantity: 1, total: 500, reservedUntil: at(10 * 60 * 1000), createdAt: at(-60000),
  });
  await setDoc(doc(db, 'bookings/ev_pub_st'), booking('st', 'reserved'));
  await setDoc(doc(db, 'bookings/ev_pub_st2'), booking('st2', 'pending'));
  await setDoc(doc(db, 'stats/global'), { totalBookings: 10, revenueLive: 1000, updatedAt: at(-D) });
  await setDoc(doc(db, `stats/daily_${today}`), { date: today, bookings: 3 });
  await setDoc(doc(db, 'auditLogs/l1'), { ...audit('ad', 'admin'), createdAt: at(-D) });
  await setDoc(doc(db, 'notifications/n1'), {
    userId: 'st', title: 'Hi', body: 'Body', type: 'system', category: 'system',
    route: null, data: {}, isRead: false, createdAt: at(-H), createdBy: 'sa',
  });
  await setDoc(doc(db, 'supportChats/st'), { userId: 'st', status: 'open' });
  await setDoc(doc(db, 'payoutAccounts/or'), {
    organizerName: 'User or', jazzcash: { number: '03001234567', title: 'User or' },
    easypaisa: null, bank: null, updatedAt: at(-D),
  });
});

const as = (uid, token) => env.authenticatedContext(uid, token).firestore();
const guest = env.unauthenticatedContext().firestore();
let pass = 0;
let fail = 0;
async function t(name, fn) {
  try {
    await fn();
    pass++;
    console.log('  ok  ', name);
  } catch (e) {
    fail++;
    console.log('  FAIL', name, '→', e.message);
  }
}
const ok = (name, fn) => t(name, () => assertSucceeds(fn()));
const no = (name, fn) => t(name, () => assertFails(fn()));

console.log('\nUsers & roles');
await no('guest cannot read a profile', () => getDoc(doc(guest, 'users/st')));
await ok('student reads own profile', () => getDoc(doc(as('st'), 'users/st')));
await no("student cannot read another student's profile", () => getDoc(doc(as('st'), 'users/st2')));
await ok('student edits own name', () =>
  updateDoc(doc(as('st'), 'users/st'), { name: 'Ali Raza', updatedAt: serverTimestamp() }));
await no('student cannot make himself admin', () => updateDoc(doc(as('st'), 'users/st'), { role: 'admin' }));
await no('student cannot change isActive', () => updateDoc(doc(as('st'), 'users/st'), { isActive: false }));
await no('student cannot give himself an approval scope', () =>
  updateDoc(doc(as('st'), 'users/st'), { scopeLevel: 'faculty', scopeCode: 'FCIT' }));
await no('self sign-up as admin denied', () => {
  const email = 's23binft1m09999@iub.edu.pk';
  return setDoc(doc(as('nu', { email, email_verified: true }), 'users/nu'), {
    ...user('nu', 'admin', { email }), createdAt: serverTimestamp(), rollNumber: 'S23BINFT1M09999',
  });
});
const studentSignup = (uid, email, emailVerified) => {
  const db = as(uid, { email, email_verified: emailVerified });
  const roll = email.split('@')[0].toUpperCase();
  const batch = writeBatch(db);
  batch.set(doc(db, `users/${uid}`), {
    ...user(uid, 'student', { email, rollNumber: roll }),
    createdAt: serverTimestamp(),
  });
  batch.set(doc(db, `rollNumbers/${roll}`), {
    uid, createdAt: serverTimestamp(),
  });
  return batch.commit();
};
await no('unverified email cannot create a profile or claim its roll number', () =>
  studentSignup('nu2', 's23binft1m09998@iub.edu.pk', false));
await ok('verified email can create its profile and roll lock atomically', () =>
  studentSignup('nu3', 's23binft1m09997@iub.edu.pk', true));
await no('organizer cannot change roles', () =>
  updateDoc(doc(as('or'), 'users/st'), { role: 'organizer', updatedAt: serverTimestamp() }));
await ok('department admin makes a student an organizer in own scope', () =>
  updateDoc(doc(as('ad'), 'users/st3'), {
    role: 'organizer', managerId: 'ad', managerName: 'User ad', scopeLevel: 'department',
    scopeCode: 'IT', organizerSince: serverTimestamp(), updatedAt: serverTimestamp(),
  }));
await no('admin cannot deactivate the Super Admin', () =>
  updateDoc(doc(as('ad'), 'users/sa'), { isActive: false, updatedAt: serverTimestamp() }));
await no('admin cannot create a Super Admin', () =>
  updateDoc(doc(as('ad'), 'users/st'), { role: 'superAdmin', updatedAt: serverTimestamp() }));
await no('Super Admin account cannot be deleted', () => deleteDoc(doc(as('sa'), 'users/sa')));
await no('Super Admin bootstrap cannot be claimed again', () =>
  updateDoc(doc(as('st', { email_verified: true }), 'users/st'), {
    role: 'superAdmin', updatedAt: serverTimestamp(),
  }));

console.log('\nEvents & approvals');
await no('student cannot create an event', () =>
  setDoc(doc(as('st'), 'events/x'), event('draft', { organizerId: 'st', createdAt: serverTimestamp() })));
await no('student cannot read a pending event', () => getDoc(doc(as('st'), 'events/ev_pending')));
await ok('student reads a published event', () => getDoc(doc(as('st'), 'events/ev_pub')));
const approve = () => ({
  status: 'approved', publishedAt: serverTimestamp(), rejectionReason: null, adminFeedback: null,
  statusHistory: [{ status: 'pending', at: at(-D) }, { status: 'approved', at: at(0) }],
  updatedAt: serverTimestamp(),
});
await no('organizer cannot approve his own event', () => updateDoc(doc(as('or'), 'events/ev_pending'), approve()));
await no('admin of another department cannot approve', () =>
  updateDoc(doc(as('ad2'), 'events/ev_pending'), approve()));
await ok("organizer's own admin approves the event", () =>
  updateDoc(doc(as('ad'), 'events/ev_pending'), approve()));

console.log('\nBookings & payments');
await no('student cannot create a confirmed booking', () =>
  setDoc(doc(as('st3'), 'bookings/ev_pub_st3'), {
    eventId: 'ev_pub', userId: 'st3', organizerId: 'or', status: 'confirmed', tierId: 'general',
    quantity: 1, total: 0, createdAt: serverTimestamp(),
  }));
await no('price tampering on a reserved booking denied', () =>
  updateDoc(doc(as('st'), 'bookings/ev_pub_st'), { total: 1 }));
await no('student cannot verify his own live payment', () =>
  updateDoc(doc(as('st2'), 'bookings/ev_pub_st2'), {
    status: 'confirmed', verifiedBy: 'st2', confirmedAt: serverTimestamp(), updatedAt: serverTimestamp(),
  }));
await no("student cannot read another student's booking", () => getDoc(doc(as('st'), 'bookings/ev_pub_st2')));
await no("another organizer cannot read the booking", () => getDoc(doc(as('or2'), 'bookings/ev_pub_st')));
await ok("event's organizer reads the booking", () => getDoc(doc(as('or'), 'bookings/ev_pub_st')));

console.log('\nTickets & scanning');
await no('student cannot forge a ticket', () =>
  setDoc(doc(as('st'), 'tickets/t1'), {
    bookingId: 'ev_pub_st', eventId: 'ev_pub', userId: 'st', organizerId: 'or', status: 'active',
  }));
const scan = (uid) => ({
  eventId: 'ev_live', organizerId: 'or', ticketCode: 'UE-FAKE1', volunteerId: uid,
  volunteerName: `User ${uid}`, gate: 'Gate A', result: 'fake', at: serverTimestamp(),
});
await no('volunteer cannot scan for an event he is not assigned to', () =>
  setDoc(doc(as('v2'), 'scans/s2'), scan('v2')));
await ok('assigned volunteer logs a scan', () => setDoc(doc(as('v1'), 'scans/s1'), scan('v1')));
await no('nobody edits a scan', () => updateDoc(doc(as('v1'), 'scans/s1'), { result: 'valid' }));

console.log('\nAudit logs');
await ok('admin writes his own audit entry', () => setDoc(doc(as('ad'), 'auditLogs/a1'), audit('ad', 'admin')));
await no('student cannot write an audit log', () => setDoc(doc(as('st'), 'auditLogs/a2'), audit('st', 'student')));
await no('fake actor role denied', () => setDoc(doc(as('ad'), 'auditLogs/a3'), audit('ad', 'superAdmin')));
await no('Super Admin cannot edit a log', () => updateDoc(doc(as('sa'), 'auditLogs/l1'), { reason: 'x' }));
await no('Super Admin cannot delete a log', () => deleteDoc(doc(as('sa'), 'auditLogs/l1')));
await no('organizer cannot read audit logs', () => getDocs(collection(as('or'), 'auditLogs')));

console.log('\nSystem settings');
await no('student cannot change settings', () => setDoc(doc(as('st'), 'settings/app'), settings('st')));
await no('out-of-range limit denied', () =>
  setDoc(doc(as('ad'), 'settings/app'), settings('ad', { maxTicketsPerUserPerEvent: 50 })));
await ok('admin saves settings (app + public in one batch)', () => {
  const db = as('ad');
  const b = writeBatch(db);
  b.set(doc(db, 'settings/app'), settings('ad', { maintenanceMode: true }));
  b.set(doc(db, 'settings/public'), { registrationOpen: true, maintenanceMode: true });
  return b.commit();
});
await ok('settings back to normal', () => {
  const db = as('sa');
  const b = writeBatch(db);
  b.set(doc(db, 'settings/app'), settings('sa'));
  b.set(doc(db, 'settings/public'), { registrationOpen: true, maintenanceMode: false });
  return b.commit();
});

console.log('\nStats counters');
await ok('counters go up (booking)', () =>
  setDoc(doc(as('st'), 'stats/global'), { totalBookings: increment(1), updatedAt: serverTimestamp() }, { merge: true }));
await ok('daily counter goes up', () =>
  setDoc(doc(as('st'), `stats/daily_${today}`), { date: today, bookings: increment(1) }, { merge: true }));
await no('counters cannot go down', () =>
  setDoc(doc(as('st'), 'stats/global'), { revenueLive: increment(-500), updatedAt: serverTimestamp() }, { merge: true }));
await no('unknown counter key denied', () =>
  setDoc(doc(as('st'), 'stats/global'), { hacked: 1, updatedAt: serverTimestamp() }, { merge: true }));
await no('daily doc with a wrong date denied', () =>
  setDoc(doc(as('st'), `stats/daily_${today}`), { date: '20000101', bookings: increment(1) }, { merge: true }));
const month = { month: today.slice(0, 6), revenueLive: 0, revenueSandbox: 0, revenueCash: 0,
  refunds: 0, bookings: 0, newUsers: 0, scans: 0, updatedAt: serverTimestamp() };
await no('student cannot write a monthly rollup', () =>
  setDoc(doc(as('st'), `stats/monthly_${today.slice(0, 6)}`), month));
await ok('admin writes a monthly rollup', () =>
  setDoc(doc(as('ad'), `stats/monthly_${today.slice(0, 6)}`), month));
await no('student cannot read stats', () => getDoc(doc(as('st'), 'stats/global')));

console.log('\nNotifications, payouts, support, venues');
await no("cannot read someone else's notification", () => getDoc(doc(as('st2'), 'notifications/n1')));
await ok('marks own notification read', () => updateDoc(doc(as('st'), 'notifications/n1'), { isRead: true }));
await no("cannot mark someone else's notification", () =>
  updateDoc(doc(as('st2'), 'notifications/n1'), { isRead: false }));
const payout = (extra = {}) => ({
  organizerName: 'User or',
  jazzcash: { number: '03001234567', title: 'User or' },
  easypaisa: null,
  bank: null,
  updatedAt: serverTimestamp(),
  ...extra,
});
await ok('active student can read the organizer payout account', () =>
  getDoc(doc(as('st'), 'payoutAccounts/or')));
await ok('organizer can save valid payout details on own document', () =>
  setDoc(doc(as('or'), 'payoutAccounts/or'), payout({
    bank: { bankName: 'HBL', title: 'User or', iban: 'PK36HABB0000001123456702' },
  })));
await no('student cannot change an organizer payout account', () =>
  setDoc(doc(as('st'), 'payoutAccounts/or'), payout({
    jazzcash: { number: '03009999999', title: 'Hacker' },
  })));
await no('another admin cannot change the organizer payout account', () =>
  setDoc(doc(as('ad'), 'payoutAccounts/or'), payout()));
await no('malformed wallet number denied', () =>
  setDoc(doc(as('or'), 'payoutAccounts/or'), payout({
    jazzcash: { number: '03ABC', title: 'User or' },
  })));
await no('malformed IBAN denied', () =>
  setDoc(doc(as('or'), 'payoutAccounts/or'), payout({
    bank: { bankName: 'HBL', title: 'User or', iban: 'PK36HABB123' },
  })));
await no('payout fields cannot be omitted', () =>
  setDoc(doc(as('or'), 'payoutAccounts/or'), {
    organizerName: 'User or', updatedAt: serverTimestamp(),
  }));
await no('payout schema rejects extra fields', () =>
  setDoc(doc(as('or'), 'payoutAccounts/or'), payout({ injected: true })));
await no('payout update time must be server time', () =>
  setDoc(doc(as('or'), 'payoutAccounts/or'), payout({ updatedAt: at(-D) })));
await no('organizer cannot delete payout details', () =>
  deleteDoc(doc(as('or'), 'payoutAccounts/or')));

const schedulePath = `venueSchedules/v1_${today}`;
const scheduleData = () => ({
  venueId: 'v1', dayKey: today, slots: [], updatedAt: serverTimestamp(),
});
await no('organizer cannot create a venue schedule lock', () =>
  setDoc(doc(as('or'), schedulePath), scheduleData()));
await ok('admin can create a venue schedule', () =>
  setDoc(doc(as('ad'), schedulePath), scheduleData()));
await no('venue schedule id must match its venue and day', () =>
  setDoc(doc(as('ad'), 'venueSchedules/wrong'), scheduleData()));
await no('organizer cannot overwrite an admin schedule', () =>
  updateDoc(doc(as('or'), schedulePath), { slots: [], updatedAt: serverTimestamp() }));
await no('admins cannot delete venue schedule history', () =>
  deleteDoc(doc(as('ad'), schedulePath)));

await no("student cannot read another user's support chat", () => getDoc(doc(as('st2'), 'supportChats/st')));
await no('organizer cannot create a venue', () =>
  setDoc(doc(as('or'), 'venues/v1'), { name: 'Hall', createdBy: 'or', createdAt: serverTimestamp() }));
await no('unknown collection denied (default deny)', () => setDoc(doc(as('sa'), 'secrets/x'), { a: 1 }));

console.log('\nAudience level, venue, refund policy (#13 #1 #2)');
const zero = { bookings: 0, waitlist: 0, ratingSum: 0, ratingCount: 0, scanned: 0, bookmarks: 0 };
const submit = (id, extra = {}) => setDoc(doc(as('or'), `events/${id}`), {
  title: 'Tech Talk Big', description: '', category: 'workshop', level: 'department',
  departmentCode: 'IT', facultyCode: 'FOC', organizerId: 'or', organizerName: 'User or',
  approverId: 'ad', venueId: '', venueName: 'Old Hall', venueAddress: '', venueLat: 0, venueLng: 0,
  startAt: at(5 * D), endAt: at(5 * D + 2 * H), coverUrl: 'https://img/c.jpg', galleryUrls: [],
  speakers: [], interestTags: [], tiers: { general: { name: 'General', price: 0, seats: 50 } },
  totalCapacity: 50, status: 'pending', statusHistory: [], refundCutoffHours: 24, refundNote: '',
  publishedAt: null, completedAt: null, pendingChange: null, counters: zero,
  createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...extra,
});
await ok('organizer submits for his own department (typed venue, no pin)', () => submit('lv1'));
await ok('organizer picks his faculty', () =>
  submit('lv2', { level: 'faculty', departmentCode: null, facultyCode: 'FOC' }));
await ok('organizer picks the whole university', () =>
  submit('lv3', { level: 'university', departmentCode: null, facultyCode: null }));
await no('another faculty denied', () =>
  submit('lv4', { level: 'faculty', departmentCode: null, facultyCode: 'FOS' }));
await no('another department denied', () => submit('lv5', { departmentCode: 'CS' }));
await no('approver must be his own admin', () =>
  submit('lv6', { level: 'university', departmentCode: null, facultyCode: null, approverId: 'sa' }));
await ok('refund cutoff 2 days + note', () =>
  submit('lv7', { refundAllowed: true, refundCutoffHours: 48, refundNote: 'Bring your ID card.' }));
await no('refund cutoff above 7 days denied', () => submit('lv8', { refundCutoffHours: 500 }));

console.log('\nRole ownership (#10)');
await env.withSecurityRulesDisabled(async (c) => {
  const db = c.firestore();
  await setDoc(doc(db, 'users/om'), user('om', 'organizer', {
    createdBy: 'ad', managerId: 'ad', managerName: 'User ad', scopeLevel: 'department', scopeCode: 'IT',
  }));
  await setDoc(doc(db, 'events/ev_pub/stats/live'), { scanned: 0, revenueLive: 900 });
});
const off = { isActive: false, statusReason: 'Left the society', updatedAt: serverTimestamp() };
await no('another admin cannot deactivate an owned organizer', () =>
  updateDoc(doc(as('ad2'), 'users/om'), off));
await no('even the Super Admin cannot change it', () => updateDoc(doc(as('sa'), 'users/om'), off));
await ok('the creating admin deactivates it', () => updateDoc(doc(as('ad'), 'users/om'), off));

console.log('\nPrivate data (#11)');
await ok("organizer's own admin reads the booking", () => getDoc(doc(as('ad'), 'bookings/ev_pub_st')));
await no('another admin cannot read the booking', () => getDoc(doc(as('ad2'), 'bookings/ev_pub_st')));
await no('Super Admin cannot read bookings of other admins\' organizers', () =>
  getDoc(doc(as('sa'), 'bookings/ev_pub_st')));
await ok('own admin lists the organizer\'s bookings', () =>
  getDocs(query(collection(as('ad'), 'bookings'), where('organizerId', '==', 'or'))));
await no('another admin cannot list them', () =>
  getDocs(query(collection(as('ad2'), 'bookings'), where('organizerId', '==', 'or'))));
await ok('own admin reads the revenue counters', () => getDoc(doc(as('ad'), 'events/ev_pub/stats/live')));
await no('another admin cannot read the revenue counters', () =>
  getDoc(doc(as('ad2'), 'events/ev_pub/stats/live')));

console.log('\nStaff accounts: student roll emails (QA #4)');
const staff = (uid, role, email, extra = {}) => ({
  ...user(uid, role, { email, createdBy: 'ad', mustChangePassword: true, createdAt: serverTimestamp() }),
  ...(role === 'organizer'
    ? { managerId: 'ad', managerName: 'User ad', scopeLevel: 'department', scopeCode: 'IT' }
    : {}),
  ...extra,
});
const createStaff = (actor, uid, data, lock = null) => {
  const db = as(actor);
  const b = writeBatch(db);
  b.set(doc(db, `users/${uid}`), data);
  if (lock) b.set(doc(db, `rollNumbers/${lock}`), { uid, createdAt: serverTimestamp() });
  return b.commit();
};
await ok('admin makes a student organizer (roll email + lock)', () =>
  createStaff('ad', 'n1', staff('n1', 'organizer', 's23binft1m01017@iub.edu.pk',
    { rollNumber: 'S23BINFT1M01017' }), 'S23BINFT1M01017'));
await no('the same roll cannot be locked again', () =>
  createStaff('ad', 'n2', staff('n2', 'organizer', 's23binft1m01017@iub.edu.pk',
    { rollNumber: 'S23BINFT1M01017' }), 'S23BINFT1M01017'));
await no('roll email without the lock denied', () =>
  createStaff('ad', 'n3', staff('n3', 'organizer', 's23binft1m01018@iub.edu.pk',
    { rollNumber: 'S23BINFT1M01018' })));
await no('roll number must come from the email', () =>
  createStaff('ad', 'n4', staff('n4', 'organizer', 's23binft1m01019@iub.edu.pk',
    { rollNumber: 'S23BINFT1M01020' }), 'S23BINFT1M01020'));
await no("admin's organizer on a Gmail denied", () =>
  createStaff('ad', 'n5', staff('n5', 'organizer', 'org.it@gmail.com')));
await ok("Super Admin's volunteer on a Gmail", () =>
  createStaff('sa', 'n6', staff('n6', 'volunteer', 'vol.sa@gmail.com', { createdBy: 'sa' })));
await no('student email cannot be an admin', () =>
  createStaff('sa', 'n7', staff('n7', 'admin', 's23binft1m01021@iub.edu.pk',
    { createdBy: 'sa', rollNumber: 'S23BINFT1M01021' }), 'S23BINFT1M01021'));
await no("admin cannot lock a roll for an existing account", () =>
  setDoc(doc(as('ad'), 'rollNumbers/S23BINFT1M01022'), { uid: 'st' }));

console.log(`\n${pass} passed, ${fail} failed`);
await env.cleanup();
process.exit(fail ? 1 : 0);
