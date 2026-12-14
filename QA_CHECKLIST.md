# UniEvent 360 — QA Checklist

Yeh list aap ke Mac par chalani hai. Har step ke saamne tick lagayein.
Problem mile to bas likh dein: **step number + kya hua + screenshot**.

Example:
```
S-4 ❌ Booking hui magar ticket QR khali aaya. screenshot attached.
O-7 ✅
```

---

## Setup (ek dafa)

| # | Kya karein |
|---|---|
| 0.1 | `flutter pub get` |
| 0.2 | `flutter run -d chrome` (web) aur `flutter run -d ios` (simulator) |
| 0.3 | Accounts ready rakhein: Super Admin, IT Admin, IT Organizer, CS Admin, Uni Organizer, Test Volunteer |

**Accounts (Section 13, AGENT_HANDOFF):**

| Role | Email |
|---|---|
| Super Admin | ahmerabid776@gmail.com |
| IT Admin | ahmerabid776+itadmin@gmail.com |
| IT Organizer | s23binft1m01019@iub.edu.pk |
| CS Admin | ahmerabid776+csadmin@gmail.com |
| Uni Organizer | ahmerabid776+uniorg@gmail.com |
| Volunteer | ahmerabid776+vol1@gmail.com |

---

## Part 1 — Student (`ahmerabid776+` koi bhi student account)

- **S-1** Register karein IUB email se → email verify → complete profile.
  *Hona chahiye:* profile bane, home khule, koi error na ho.
- **S-2** Explore kholein → search + filters (category, department, date).
  *Hona chahiye:* results badlein, count badge sahi ho, koi overflow na ho.
- **S-3** Free event book karein.
  *Hona chahiye:* booking confirm, ticket bane, My Tickets mein dikhe.
- **S-4** Ticket kholein → QR dikhe → Save/Share kaam kare.
  *Hona chahiye:* QR scanable lage, download chale.
- **S-5** Paid event (sandbox) book karein.
  *Hona chahiye:* payment screen, success par ticket.
- **S-6** Event save (bookmark) karein → Saved se kholein → remove karein.
  *Hona chahiye:* double delete na ho, card foran hate.
- **S-7** Doosri department ka restricted event kholen.
  *Hona chahiye:* "Not for you" + lock icon, Book Now na dikhe.
- **S-8** Event par Q&A karein + rating/feedback dein.
  *Hona chahiye:* dono save hon aur wapas dikhein.
- **S-9** Seats full event par waitlist join karein.
  *Hona chahiye:* waitlist confirm, position dikhe.
- **S-10** Profile edit → avatar crop → change password → help/chat.
  *Hona chahiye:* sab save ho, chat message jaye.

---

## Part 2 — Volunteer

- **V-1** Scanner kholen → event ka QR scan karein.
  *Hona chahiye:* ticket verify, duplicate scan par warning.
- **V-2** Attendance list kholein → manual mark karein.
  *Hona chahiye:* status update ho, count badhe.
- **V-3** Duty/shift dekhein → history kholein.
  *Hona chahiye:* correct data, koi blank screen na ho.

---

## Part 3 — Organizer

- **O-1** Event banayein (free) → submit for approval.
  *Hona chahiye:* "pending" status.
- **O-2** Doosra event banayein (paid, seats + price).
  *Hona chahiye:* validation sahi, negative seats na jayein.
- **O-3** Drafts kholein → edit karein → resubmit karein.
  *Hona chahiye:* data preserve ho.
- **O-4** Approved event edit karein.
  *Hona chahiye:* seats/price lock hon (approved ke baad).
- **O-5** Bookings kholein → payment verify karein (receipt ke saath).
  *Hona chahiye:* verify/reject dono chalein.
- **O-6** Walk-in ticket issue karein → "Issue another" dobara.
  *Hona chahiye:* form clear ho, purana data na rahe.
- **O-7** Volunteers add karein + gates assign karein.
  *Hona chahiye:* list update ho.
- **O-8** Reports export karein (CSV).
  *Hona chahiye:* file download ho, columns sahi hon.
- **O-9** Postpone/cancel request bhejein reason ke saath.
  *Hona chahiye:* super admin ke paas change request jaye.
- **O-10** Payout account add karein.
  *Hona chahiye:* save ho, mask ho.

---

## Part 4 — Department Admin

- **A-1** Approvals kholein → apne department ka event approve karein, doosra reject karein.
  *Hona chahiye:* status change, notification jaye.
- **A-2** Doosre department ka event na dikhe.
  *Hona chahiye:* approvals list mein sirf apna scope.
- **A-3** Users kholein → organizer/volunteer banayein.
  *Hona chahiye:* role assign, roll-number email rule lage.
- **A-4** Venues kholein → naya venue add karein (map picker).
  *Hona chahiye:* location save, map load.
- **A-5** Analytics kholein.
  *Hona chahiye:* charts render, koi khaali panel na ho.

---

## Part 5 — Super Admin

- **X-1** Overview kholein.
  *Hona chahiye:* health hero + 4 metrics, Workflow pipeline (4 stages tappable), neeche Firebase strip.
- **X-2** Har metric par tap karein → sahi page khule.
- **X-3** Refresh button dabayein.
  *Hona chahiye:* numbers update, layout jump na kare.
- **X-4** Users → kisi ka role badlein → block/unblock.
- **X-5** Approvals → department/faculty scope set karein.
- **X-6** Audit log kholein → filter lagayein.
- **X-7** Settings → system support → ticket reply karein.
- **X-8** System Analytics.
  *Hona chahiye:* agar koi query fail ho to **banner query ka naam bataye** — woh naam mujhe bhej dein.

---

## Part 6 — Layout / Responsive

- **L-1** Chrome par har role ka home kholein (wide).
  *Hona chahiye:* 2 column, koi overflow na ho.
- **L-2** Browser window chhoti karein (mobile width).
  *Hona chahiye:* 1 column, bottom nav, text kata na ho.
- **L-3** iPhone par keyboard kholein (form bharte waqt).
  *Hona chahiye:* field keyboard ke neeche na chhupe, overflow kaam na kare.
- **L-4** Dark mode on karein.
  *Hona chahiye:* sab text readable, koi safed patch na ho.
- **L-5** Text size bara karein (accessibility).
  *Hona chahiye:* layout tootay na.

---

## Part 7 — Edge cases

- **E-1** Internet band karein → koi page kholein → wapas on karein.
  *Hona chahiye:* error message, retry button kaam kare.
- **E-2** Do devices se same account par login karein.
  *Hona chahiye:* dono chalte rahein.
- **E-3** Account delete flow (test account par) check karein.
  *Hona chahiye:* confirmation, phir logout.
- **E-4** Notifications on/off karein.
  *Hona chahiye:* setting save ho.

---

## Sab se zyada zaroori (agar waqt kam ho)

Sirf yeh 10 karein: **S-3, S-4, S-7, O-1, O-5, A-1, X-1, X-8, L-2, L-4**

---

## Report kaise dein

Ek message mein bas yeh likh dein:

```
Setup ✅
S-3 ✅
S-4 ❌ <kya hua>
X-1 ✅ magar Firebase strip neeche bahut door hai
L-2 ❌ login screen par overflow
```

Main har ❌ par foran fix karke push kar dunga.
