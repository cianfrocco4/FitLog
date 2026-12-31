# Privacy Policy for Carbide

**Last updated:** December 29, 2026

Carbide ("the app", formerly Workout Log AI) is a local-first workout tracker with optional Premium subscriptions and Apple Health readiness insights. This policy describes what data the app uses, where it is stored, and what may be sent off your device. No account is required to log. Sign-in is optional. Workouts are stored on your iPhone.

**Not medical advice:** Readiness scores and AI coaching are general fitness tools only, not medical advice.

---

## 1. Data We Collect and Use

### Sign in with Apple (optional)

You may use the app without signing in. If you choose **Sign in with Apple**, Apple may provide an opaque user identifier and, on first sign-in only if you choose, your email and name. Your email and name are stored only on your device and shown in the local account UI. We use the Sign in with Apple user identifier to manage sign-in state on your device and, when you are signed in, as your RevenueCat App User ID. We do **not** receive or store your Apple ID password.

### Workout and Exercise Data

Your workouts, exercises, sets, programs, and session history are stored **on your device**. We do **not** operate a cloud database that stores your workout content. When you use optional AI Coach or program generation, a workout and training snapshot may be sent as described below.

### Body measurements and progress photos

Body metrics and progress photos you add are stored locally on your device. Progress photos are selected with the system photo picker and saved only on your device. They are not uploaded.

### Apple Health (optional)

If you enable Health sync or grant read access for readiness, the app may read sleep analysis, heart rate variability (HRV), resting heart rate, workouts, body mass, heart rate, distance, and energy data through Apple Health according to your permission choices. Readiness scores are computed on-device from this data. Raw Apple Health records stay on your device. When you use optional cloud-fallback AI features, a readiness score and summary text (which can reference HRV or sleep signals) may be sent as described below.

### Subscriptions (optional)

Premium subscriptions are processed by Apple and managed through RevenueCat. We receive subscription status and a RevenueCat App User ID to unlock Premium features. The App User ID is anonymous by default (`$RCAnonymousID`) or, when you are signed in, your opaque Sign in with Apple user identifier. Payment details are handled by Apple, not stored in the app.

### Paywall counts (anonymous)

Once a day, the app may send anonymous daily totals of Premium paywall events to our proxy. These totals are counts for a calendar day, such as how many times the paywall was shown, whether subscription plans loaded, and whether a purchase started, was pending, failed, or was cancelled. They do not include your name, email, Apple ID, RevenueCat App User ID, device identifier, App Attest key, install identifier, receipt, or a time finer than the day. We keep combined totals only. We do not use these counts to identify you.

### Device ID (App Attest)

When you use optional AI features on a device that supports Apple App Attest, the app creates a per-install App Attest key and stores its identifier on your device. The app sends that identifier to our AI proxy so the proxy can confirm the request comes from a genuine Carbide install. The proxy HMAC-hashes the identifier with a server-side salt and uses the hashed value as a pseudonymous **Device ID**.

We use this hashed per-install identifier for session authentication, rate limiting / fair use, and abuse prevention. The App Store privacy label for this data is **Device ID**, **Not Linked to You**, **App Functionality**.

This identifier is **not linked to your identity**. It is not your name, email address, Apple ID, Sign in with Apple user identifier, or RevenueCat App User ID. We do not use it to identify you.

### AI and form guide features (optional)

When you use AI coaching, program generation, or exercise form guides, the app may send exercise names, muscle groups, workout structure, coach chat messages, program notes, and related text to:

- Our secure proxy service hosted on Render (`https://the-workout-log.onrender.com`), which forwards requests to third-party providers
- OpenAI (for AI coaching and program suggestions)
- MuscleWiki (for form guide content and videos)

No email or name is sent with these requests. AI chat requests include an `X-FitLog-RC-User` header with your RevenueCat App User ID: your Sign in with Apple user identifier when signed in, or an anonymous `$RCAnonymousID` if not signed in. Our proxy HMAC-hashes that identifier for per-subscriber fair-use quotas. Attested AI chat requests may also include a session token derived from the hashed Device ID described above. Form guide requests send mapped exercise names without a user header. If you use cloud-fallback readiness features, a readiness score and summary may also be sent. Progress photos, name, email, and Apple Health raw records stay on-device, while AI Coach, cloud-fallback readiness summaries, and workout context are transmitted to our proxy and OpenAI to generate responses. If AI features are unavailable, the app continues to work locally.

---

## 2. Where Your Data Is Stored

- **On your device:** workouts, history, programs, sign-in state, name, email, body metrics, progress photos, Apple Health raw records used by the app, and the App Attest key identifier
- **Apple Health:** only when you enable sync
- **RevenueCat:** subscription status and App User ID
- **AI proxy:** hashed per-install App Attest Device ID used for session authentication, rate limiting / fair use, and abuse prevention. This identifier is not linked to your identity. The proxy may also keep anonymous daily paywall count totals that are not linked to you
- **Third-party AI providers:** exercise/workout text, coach messages, program notes, and cloud-fallback readiness summaries processed transiently when you use optional AI features, subject to those providers' policies

---

## 3. How We Use Your Data

- To **run the app** (logging workouts, rest timers, plans, history) using data stored on your device
- To **optionally sync** with Apple Health when you enable it
- To **optionally provide AI tips and program suggestions** by sending the exercise/workout text, coach messages, program notes, and cloud-fallback readiness summaries described above
- To **authenticate AI proxy sessions and apply fair-use limits** using a hashed per-install App Attest Device ID that is not linked to your identity
- To **manage Premium access** using RevenueCat subscription status and App User ID
- To **understand Premium paywall drop-off** using anonymous daily counts that are not linked to you

We do **not** sell your data. The app does **not** show third-party ads.

**Tracking:** Carbide does **not** track you. We do **not** use your data for cross-app or cross-site tracking, and the app does **not** include third-party advertising SDKs. App Store privacy: Tracking = No.

---

## 4. Notifications

If you allow notifications, we use them to remind you when a rest period ends or when a workout has been inactive. Notification preferences are managed by iOS.

---

## 5. Your Rights and Choices

- Sign out or continue without signing in at any time
- If you signed in with Apple, **Delete Account** from **More → Account**. This permanently removes your account details stored in the app and all workouts, history, programs, Coach chats, readiness, body metrics, and progress photos on this device. It cannot be undone. App Store subscriptions are billed by Apple and are not canceled by deleting the in-app account — manage or cancel in iOS Settings. Workouts previously written to Apple Health remain in Health until you delete them there.
- If you use the app without signing in, erase all app data from **More → Account** (same local data types as above).
- Export a backup from **Data & Integrations**
- Delete the app to remove local data from your device
- Manage or cancel subscriptions in iOS Settings / App Store
- Disable Health sync and avoid optional AI features to keep related data off third-party services

If you are in the European Economic Area or other regions with specific privacy laws, you may have additional rights. Contact us (below) to exercise them.

---

## 6. Children

The app is not directed at children under 13. We do not knowingly collect personal information from children under 13.

---

## 7. Changes to This Policy

We may update this privacy policy from time to time. The "Last updated" date at the top will be revised when we do.

---

## 8. Contact

If you have questions about this privacy policy or your data, contact:

**Anthony Cianfrocco**  
Email: acianfrocco@gmail.com

---

For Apple's Sign in with Apple privacy information, see: [Apple Privacy](https://www.apple.com/legal/privacy/).

Terms of Use: Carbide uses [Apple’s Standard Licensed Application EULA](https://www.apple.com/legal/internet-services/itunes/dev/stdeula/).
