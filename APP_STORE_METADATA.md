# App Store Connect – copy & paste

**`1.0.1` cleared App Review on Dec 18 and is live as Workout Log AI. `1.5` is the current Carbide listing, and `1.6` is the upcoming Carbide release.**

The `1.0.1` and `1.1` What’s New blocks below stay in the file so `scripts/asc-release` still reads them when the marketing version is `1.0.1` or `1.1`. Use the Carbide name, subtitle, keywords, description, and URLs for the Carbide listing, and the `1.6` What’s New for the upcoming **1.6** version.

Character limits are Apple’s. Counts below are Unicode scalar values inside each paste value (spaces and commas included, no trailing newline).

Screenshot storyboard for the Carbide listing: [docs/V1_1_SCREENSHOT_PLAN.md](docs/V1_1_SCREENSHOT_PLAN.md).

---

## v1.3 name, subtitle, keywords

Apple indexes the name, subtitle, and keyword field together. No keyword repeats a word from the title or the subtitle.

| Field | Limit | Characters | Paste value |
| --- | ---: | ---: | --- |
| Name | 30 | 29 | `Carbide: AI Workout & Gym Log` |
| Subtitle | 30 | 25 | `Strength, HRV & readiness` |
| Keywords | 100 | 99 | `tracker,hypertrophy,periodization,lifting,timer,training,recovery,sleep,coach,program,overload,reps` |

Title words, not repeated below: `carbide`, `ai`, `workout`, `gym`, `log`.

Subtitle words, not repeated in keywords: `strength`, `hrv`, `readiness`.

`gym` moved into the title. `tracker` takes that slot. `rest` was dropped so the field stays within 100 characters; `timer` still covers rest-timer searches.

### Name (max **30** characters)

**29 characters:**

```
Carbide: AI Workout & Gym Log
```

### Subtitle (max **30** characters)

**25 characters.** No overlap with the title.

```
Strength, HRV & readiness
```

Indexed words: `strength`, `HRV`, `readiness`.

### Keywords (max **100** characters)

Comma-separated, **no spaces** after commas. No overlap with the title or the subtitle.

**99 characters:**

```
tracker,hypertrophy,periodization,lifting,timer,training,recovery,sleep,coach,program,overload,reps
```

Indexed words: `tracker`, `hypertrophy`, `periodization`, `lifting`, `timer`, `training`, `recovery`, `sleep`, `coach`, `program`, `overload`, `reps`.

---

## Promotional text (optional, max **170** characters)

Updates anytime without a new binary. **164 characters.** For the 1.6 version.

```
New: a simpler Active Workout, 1-tap Coach Apply cards, CSV workout import that remembers your mappings, free AI Analysis Export, and an optional Ease back in ramp.
```

---

## Description (max **4000** characters)

Copy into App Store Connect → **Description** on the **1.6** version. `1.0.1` is live and should keep the listing that shipped.

```
Carbide is the iPhone workout log formerly called Workout Log AI. Log every set, see today's readiness, and add Premium only when you want AI coaching and deeper analytics.

FREE — ALWAYS
• Log workouts with a rest timer and Live Activity
• Plan sessions from templates or build your own
• Today's readiness score from training load, plus sleep, HRV, and resting heart rate if you connect Apple Health
• Home Screen widget with a quick-log shortcut
• Custom exercises and full workout history
• Free CSV workout export
• Equipment and increment double progression
• Muscle-recovery guardrails and one-tap missed-day reschedule
• No account required to log

PREMIUM — OPTIONAL
• AI Coach chat, Guided Coach, and a natural-language program builder
• Readiness trends (7–90 days)
• Advanced analytics
• Day-12 recap during the 14-day free trial
• $5.99/month or $49.99/year, each with a 14-day free trial

READINESS
Connect Apple Health when you want sleep, HRV, and resting heart rate included. Scores are computed on your iPhone. They are general fitness guidance, not medical advice.

LOCAL-FIRST
Carbide is local-first. Workouts are stored on your iPhone. Sign-in is optional, and no account is required to log. If you use optional Premium AI, the app may send workout context, such as exercise names and session structure, to generate a suggestion. You review every suggestion before it changes your plan. Subscriptions are managed by Apple. Restore anytime in Settings.

Whether you are chasing hypertrophy, strength, or consistency, Carbide keeps logging free.

SUBSCRIPTIONS
Premium is an auto-renewable subscription at $5.99/month or $49.99/year, each with a 14-day free trial. Payment is charged to your Apple ID. The subscription renews unless you cancel at least 24 hours before the end of the current period. Manage it in iOS Settings or in More → Subscription.

Privacy Policy: https://cianfrocco4.github.io/FitLog/privacy-policy.html
Terms of Use (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

---

## Pricing (United States)

Live App Store Premium is monthly and annual only. Do not add a one-time unlock product or price to App Store Connect copy, the paywall screenshots, or this description.

| Tier | Product ID | Type | US price |
| --- | --- | --- | --- |
| Premium Monthly | `workoutlogai_premium_monthly` | Auto-renewable, 14-day free trial | **$5.99**/month |
| Premium Annual | `workoutlogai_premium_annual` | Auto-renewable, 14-day free trial | **$49.99**/year |

Product IDs stay the live SKUs. This rebrand does not create a new subscription.

Free tier: logging, today's readiness, full workout history, and CSV workout export. Optional Premium is $5.99/month or $49.99/year with a 14-day free trial.

---

## Issue #63 privacy-claims hold

Do not make App Store privacy-label claims in the name, subtitle, promotional text, description, What’s New, screenshots, or the public landing page until [issue #63](https://github.com/cianfrocco4/FitLog/issues/63) is resolved and the live nutrition label is verified.

Allowed:

- local-first
- workouts stored on your iPhone
- optional sign-in
- no account required to log

Not allowed in this copy:

- “zero data linked”
- “collects nothing”
- “nothing leaves your phone”
- “100% private”
- Any claim about the App Store privacy nutrition label (“Data Not Collected”, “Data Not Linked to You”, “Data Linked to You”)

Optional Premium AI can send workout context to generate a suggestion. The description says so. Do not delete that sentence to make the listing sound more private.

---

## URLs

Canonical App Store URL. Use the permanent slug-free link. The App Store ID `6759616774` does not change when the listing name becomes Carbide. Do not use the `workout-log-ai` slug, and do not invent a `carbide` slug.

```
https://apps.apple.com/app/id6759616774
```

Support URL:

```
https://cianfrocco4.github.io/FitLog/support.html
```

Marketing URL (GitHub Pages, no custom domain):

```
https://cianfrocco4.github.io/FitLog/
```

Privacy Policy URL (App Information):

```
https://cianfrocco4.github.io/FitLog/privacy-policy.html
```

Terms of Use (EULA). This app uses Apple’s Standard Licensed Application EULA. The URL is already in the description block above.

```
https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

Optional first-party Terms page: `https://cianfrocco4.github.io/FitLog/terms-of-use.html`. In-app Terms of Use still opens Apple’s standard EULA.

Support, privacy, and terms pages are on the same GitHub Pages site and are titled Carbide (formerly Workout Log AI). The landing page is `docs/index.html`.

---

## Live — 1.0.1 (build 201)

`1.0.1` cleared App Review on Dec 18 and is live as **Workout Log AI**. Recorded here so the shipped listing stays in the repo. Use the Carbide fields above for **1.6**.

| Field | Paste value on the live 1.0.1 listing |
| --- | --- |
| Name | `Workout Log AI` |
| Subtitle | `Strength, HRV & readiness` |
| Keywords | `hypertrophy,periodization,lifting,timer,gym,training,recovery,sleep,coach,program,overload,rest,reps` |

## What’s new (release notes) – 1.0.1

```
Workout Log AI 1.0.1

• Delete your account from Settings
• More reliable exercise form-guide videos
• Clearer first-run setup and Home tour
• Accessibility and Guided Coach polish
```

---

## What’s new (release notes) – 1.1

Staged draft for marketing version **1.1** only. `scripts/asc-release` selects this block when the marketing version is `1.1`, the `1.0.1` block when the marketing version is `1.0.1`, the `1.3` block when the marketing version is `1.3`, the `1.4` block when the marketing version is `1.4`, the `1.5` block when the marketing version is `1.5`, and the `1.6` block when the marketing version is `1.6`.

```
Carbide 1.1

Workout Log AI is now Carbide.

• Dark machined design and a hexagonal daily readiness gauge
• Personal-record share cards
• Log every set for free, with no account required
• Optional Premium: $5.99/month or $49.99/year, with a 14-day free trial
```

---

## What’s new (release notes) – 1.3

Staged draft for marketing version **1.3** only. `scripts/asc-release` selects this block when the marketing version is `1.3`.

```
Carbide 1.3

A clearer dark-mode interface, smarter training tools, and a more transparent Premium trial.

• Refreshed dark-mode screens across Home, Workout, History, Progress, and Coach
• Double progression that respects your equipment and load increments
• Muscle-recovery guardrails before you stack another hard session
• One-tap reschedule when you miss a planned day
• Guided Coach reliability and flow improvements
• Day-12 trial recap so you can review Premium before the 14-day trial ends
• Free CSV workout export from History and More

Logging, today's readiness, full history, and CSV export stay free. Optional Premium is $5.99/month or $49.99/year, with a 14-day free trial.
```

---

## What’s new (release notes) – 1.4

Staged draft for marketing version **1.4** only. `scripts/asc-release` selects this block when the marketing version is `1.4`.

```
Carbide 1.4

New ways to train around limitations, bring your history with you, and protect your data.

• Persistent Injury & Limitation Profile with safer exercise swaps and training guardrails
• Import workout history from more popular workout app CSVs, with preview and 1-tap undo
• Consistency Lock pauses your streak and holds progression during travel or recovery
• Local JSON snapshots and recovery tools to restore your data
• Privacy and polish improvements

Training guidance in Carbide is general fitness guidance, not medical advice.
```

## What’s new (release notes) – 1.5

Staged draft for marketing version **1.5** only. `scripts/asc-release` selects this block when the marketing version is `1.5`.

```
Carbide 1.5

A calmer Home, faster set logging, and a clearer view of your week.

• Calmer Home screen with a Weekly Rhythm strip for your training week
• Inline set logging with progression cues, right on the set row
• Plan now has two sections, Schedule and Programs & Routines, plus drag-to-reschedule
• Interactive History charts you can scrub to see any point's date and value
• Weekly Coach check-in with suggested adjustments you apply only if you choose
• Interactive first-win onboarding with a Day-1 preview and CSV workout import
• Sunday weekly recap of your sessions, volume, and personal records
• Dark-mode contrast polish

Training guidance in Carbide is general fitness guidance, not medical advice.
```

## What’s new (release notes) – 1.6

Staged draft for marketing version **1.6** only. `scripts/asc-release` selects this block when the marketing version is `1.6`.

```
Carbide 1.6

A simpler Active Workout, one-tap Coach suggestions, and easier ways to bring in and review your training.

• Simpler Active Workout: compact header, Set 1 ready above the fold, sets prefilled from last time
• Ask Coach mid-workout and apply a suggested swap, target, or warm-up in one tap (Premium)
• CSV workout import groups exercises as Matched, Suggested, or Unmatched and remembers your mappings
• Free AI Analysis Export: copy or share a Markdown or JSON summary for your own AI assistant
• Optional Ease back in ramp recommends holding or easing the load for 2 or 3 sessions after a limitation is resolved
• Skip an exercise with a 1-tap reason: Pain / limitation, Equipment busy, Time, or Other
• "Try Premium free" on Home and Plan for eligible free users; Home + menu now holds creation actions only

Training guidance in Carbide is general fitness guidance, not medical advice.
```

---

## App Review notes (paste into ASC)

Paste into App Review Information → Notes for the **1.6** submission. Sign in with Apple is optional. Delete Account and Erase all app data live on **More → Account**, matching the current More layout.

```
Carbide — Review Notes (1.3)

AUTHENTICATION
Sign in with Apple is optional. Tap "Continue without signing in" to use the app locally. No account is required to log.

ACCOUNT DELETION (Guideline 5.1.1(v))
- Sign in with Apple → More → Account → Delete Account.
- Confirm the Delete Account alert. This permanently deletes the in-app account and all local user data, then returns to the sign-in screen.
- Users who skipped sign-in: More → Account → Erase all app data.
- Sign Out does not delete workouts. Delete Account does.
- App Store subscriptions are not canceled by Delete Account; manage them in iOS Settings.
- No demo password. Use Sign in with Apple on the review device, then delete that account.

FREE LOGGING
- Home → start a workout → log sets → finish workout. Logging works offline.
- History shows completed sessions and full workout history.
- History or More → Export Workouts (CSV) shares a free CSV of logged workouts.
- Rest timer with local notifications and Live Activity.
- Today's readiness score on Home; optional Connect Apple Health. General fitness guidance, not medical advice.

GUIDED COACH
- Plan → Program → Guided Coach walks through goals, schedule, equipment, and a program preview.
- Guided Coach and AI Coach chat are Premium. Start the 14-day free trial from the paywall to review them, or use templates without Premium.

PREMIUM / 14-DAY TRIAL PAYWALL
- Auto-renewable: workoutlogai_premium_monthly ($5.99/month) and workoutlogai_premium_annual ($49.99/year), each with a 14-day free trial. Attach both products to this version.
- Paywall: More → Subscription → Upgrade to Premium.
- Trial-eligible accounts see Start 14-day free trial, 14-day free trial — cancel anytime, and a Day-12 reminder before charge.
- Title, length, and price appear on the store view. Restore purchases is visible on that screen.
- Terms of Use (Apple Standard EULA) and Privacy Policy are on the paywall, More → Subscription, and More → Legal & Support.
- Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
- Privacy Policy: https://cianfrocco4.github.io/FitLog/privacy-policy.html
- Comp path: More → Subscription → copy App User ID → RevenueCat promotional entitlement → Restore / Refresh

NO DEMO ACCOUNT REQUIRED.
```

---

## Localizations

Per-locale listing copy for v1.5+. `en-US` stays in the sections above. `scripts/asc-release` reads these `(<locale>)` headings when `ASC_LOCALE` is not `en-US`, and it refuses to fall back to `en-US` when a locale is missing. Support, marketing, and privacy URLs stay the shared values in **URLs**.

### es-MX

Spanish (Mexico). Also indexed on the US storefront. Visible fields are Spanish. Keywords stay mostly English high-intent lifting terms that do not overlap `en-US` Name, Subtitle, or Keywords, plus Spanish terms that are not already in this locale's Name or Subtitle.

### Name (es-MX)

**24 characters:**

```
Carbide: Diario de Pesas
```

### Subtitle (es-MX)

**24 characters.**

```
Rutinas, fuerza y series
```

### Keywords (es-MX)

Comma-separated, **no spaces** after commas. **97 characters:**

```
planner,bodybuilding,powerlifting,routine,barbell,dumbbell,sets,offline,fitness,ejercicio,musculo
```

## Promotional text (es-MX)

**169 characters.**

```
Nuevo: entrenamiento activo más simple, tarjetas de Coach para aplicar con un toque, importación CSV que recuerda tus ejercicios y exportación de análisis con IA gratis.
```

## Description (es-MX)

```
Carbide es el registro de entrenamientos para iPhone antes llamado Workout Log AI. Registra cada serie, consulta tu preparación de hoy y añade Premium solo si quieres coaching con IA y análisis más detallados.

GRATIS — SIEMPRE
• Registra entrenamientos con temporizador de descanso y Live Activity
• Planifica sesiones desde plantillas o crea las tuyas
• Puntuación de preparación de hoy según tu carga de entrenamiento, más sueño, HRV y frecuencia cardíaca en reposo si conectas Apple Health
• Widget de pantalla de inicio con acceso rápido para registrar
• Ejercicios personalizados e historial completo de entrenamientos
• Exportación gratuita de entrenamientos en CSV
• Doble progresión según equipo e incrementos de carga
• Avisos de recuperación muscular y reprogramación de días perdidos con un toque
• No necesitas cuenta para registrar

PREMIUM — OPCIONAL
• Chat con AI Coach, Guided Coach y creador de programas en lenguaje natural
• Tendencias de preparación (7–90 días)
• Análisis avanzados
• Resumen del día 12 durante la prueba gratuita de 14 días
• $5.99/mes o $49.99/año, cada uno con 14 días de prueba gratuita

PREPARACIÓN
Conecta Apple Health si quieres incluir sueño, HRV y frecuencia cardíaca en reposo. Las puntuaciones se calculan en tu iPhone. Son orientación general de fitness, no consejo médico.

LOCAL-FIRST
Carbide es local-first. Tus entrenamientos se guardan en tu iPhone. Iniciar sesión es opcional y no necesitas cuenta para registrar. Si usas la IA Premium opcional, la app puede enviar contexto del entrenamiento, como nombres de ejercicios y estructura de la sesión, para generar una sugerencia. Tú revisas cada sugerencia antes de que cambie tu plan. Apple gestiona las suscripciones. Restáuralas cuando quieras en Ajustes.

Ya sea que busques hipertrofia, fuerza o constancia, registrar en Carbide sigue siendo gratis.

SUSCRIPCIONES
Premium es una suscripción autorrenovable de $5.99/mes o $49.99/año, cada una con 14 días de prueba gratuita. El pago se carga a tu Apple ID. La suscripción se renueva salvo que la canceles al menos 24 horas antes del final del periodo actual. Gestiónala en Ajustes de iOS o en Más → Suscripción.

Política de privacidad: https://cianfrocco4.github.io/FitLog/privacy-policy.html
Términos de uso (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## What’s new (release notes) – 1.4 (es-MX)

```
Carbide 1.4

Nuevas formas de entrenar con limitaciones, llevar tu historial contigo y proteger tus datos.

• Perfil persistente de lesiones y limitaciones con cambios de ejercicios más seguros y pautas de entrenamiento
• Importa tu historial de entrenamientos desde archivos CSV de otras apps populares, con vista previa y deshacer con un toque
• Consistency Lock pausa tu racha y mantiene la progresión durante viajes o recuperación
• Copias JSON locales y herramientas de recuperación para restaurar tus datos
• Mejoras de privacidad y pulido

La orientación de entrenamiento en Carbide es orientación general de fitness, no consejo médico.
```

## What’s new (release notes) – 1.5 (es-MX)

```
Carbide 1.5

Un Inicio más tranquilo, registro de series más rápido y una vista más clara de tu semana.

• Pantalla de Inicio más tranquila con una tira de Ritmo semanal de tu semana de entrenamiento
• Registro de series en línea con indicaciones de progresión, directo en la fila de la serie
• Plan ahora tiene dos secciones, Calendario y Programas y rutinas, y puedes arrastrar un entrenamiento a otro día
• Gráficas interactivas en Historial que puedes recorrer para ver la fecha y el valor de cada punto
• Revisión semanal de Coach con ajustes sugeridos que aplicas solo si tú lo decides
• Configuración inicial interactiva con vista previa de tu entrenamiento del día 1 e importación de entrenamientos en CSV
• Resumen semanal del domingo con tus sesiones, volumen y récords personales
• Mejor contraste en modo oscuro

La orientación de entrenamiento en Carbide es orientación general de fitness, no consejo médico.
```

## What’s new (release notes) – 1.6 (es-MX)

```
Carbide 1.6

Un entrenamiento activo más simple, sugerencias de Coach con un toque y formas más fáciles de traer y revisar tu entrenamiento.

• Entrenamiento activo más simple: encabezado compacto, la serie 1 lista sin desplazarte y series rellenadas de la última vez
• Pregúntale a Coach durante el entrenamiento y aplica con un toque un cambio, objetivo o calentamiento sugerido (Premium)
• La importación de entrenamientos en CSV agrupa los ejercicios como Coincidentes, Sugeridos o Sin coincidencia y recuerda tus asignaciones
• Exportación de análisis con IA gratis: copia o comparte un resumen en Markdown o JSON para tu propio asistente de IA
• La opción Retoma poco a poco recomienda mantener o reducir la carga durante 2 o 3 sesiones después de resolver una limitación
• Omite un ejercicio con un motivo de un toque: Dolor / limitación, Equipo ocupado, Tiempo u Otro
• "Prueba Premium gratis" en Inicio y Plan para usuarios gratuitos elegibles; el menú + de Inicio ahora solo tiene acciones para crear

La orientación de entrenamiento en Carbide es orientación general de fitness, no consejo médico.
```

### en-GB

United Kingdom. Name stays the Carbide `en-US` name. Subtitle and keywords use British spelling and add `barbell`, `programme`, `weights`, `sets`, and `planner`.

### Name (en-GB)

**29 characters:**

```
Carbide: AI Workout & Gym Log
```

### Subtitle (en-GB)

**29 characters.**

```
Strength, barbell & programme
```

### Keywords (en-GB)

Comma-separated, **no spaces** after commas. **100 characters:**

```
tracker,hypertrophy,periodisation,lifting,timer,training,recovery,weights,overload,reps,sets,planner
```

## Promotional text (en-GB)

**164 characters.**

```
New: a simpler Active Workout, 1-tap Coach Apply cards, CSV workout import that remembers your mappings, free AI Analysis Export, and an optional Ease back in ramp.
```

## Description (en-GB)

Identical to `en-US` except "program builder" → "programme builder".

```
Carbide is the iPhone workout log formerly called Workout Log AI. Log every set, see today's readiness, and add Premium only when you want AI coaching and deeper analytics.

FREE — ALWAYS
• Log workouts with a rest timer and Live Activity
• Plan sessions from templates or build your own
• Today's readiness score from training load, plus sleep, HRV, and resting heart rate if you connect Apple Health
• Home Screen widget with a quick-log shortcut
• Custom exercises and full workout history
• Free CSV workout export
• Equipment and increment double progression
• Muscle-recovery guardrails and one-tap missed-day reschedule
• No account required to log

PREMIUM — OPTIONAL
• AI Coach chat, Guided Coach, and a natural-language programme builder
• Readiness trends (7–90 days)
• Advanced analytics
• Day-12 recap during the 14-day free trial
• $5.99/month or $49.99/year, each with a 14-day free trial

READINESS
Connect Apple Health when you want sleep, HRV, and resting heart rate included. Scores are computed on your iPhone. They are general fitness guidance, not medical advice.

LOCAL-FIRST
Carbide is local-first. Workouts are stored on your iPhone. Sign-in is optional, and no account is required to log. If you use optional Premium AI, the app may send workout context, such as exercise names and session structure, to generate a suggestion. You review every suggestion before it changes your plan. Subscriptions are managed by Apple. Restore anytime in Settings.

Whether you are chasing hypertrophy, strength, or consistency, Carbide keeps logging free.

SUBSCRIPTIONS
Premium is an auto-renewable subscription at $5.99/month or $49.99/year, each with a 14-day free trial. Payment is charged to your Apple ID. The subscription renews unless you cancel at least 24 hours before the end of the current period. Manage it in iOS Settings or in More → Subscription.

Privacy Policy: https://cianfrocco4.github.io/FitLog/privacy-policy.html
Terms of Use (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## What’s new (release notes) – 1.4 (en-GB)

```
Carbide 1.4

New ways to train around limitations, bring your history with you, and protect your data.

• Persistent Injury & Limitation Profile with safer exercise swaps and training guardrails
• Import workout history from more popular workout app CSVs, with preview and 1-tap undo
• Consistency Lock pauses your streak and holds progression during travel or recovery
• Local JSON snapshots and recovery tools to restore your data
• Privacy and polish improvements

Training guidance in Carbide is general fitness guidance, not medical advice.
```

## What’s new (release notes) – 1.5 (en-GB)

```
Carbide 1.5

A calmer Home, faster set logging, and a clearer view of your week.

• Calmer Home screen with a Weekly Rhythm strip for your training week
• Inline set logging with progression cues, right on the set row
• Plan now has two sections, Schedule and Programs & Routines, plus drag-to-reschedule
• Interactive History charts you can scrub to see any point's date and value
• Weekly Coach check-in with suggested adjustments you apply only if you choose
• Interactive first-win onboarding with a Day-1 preview and CSV workout import
• Sunday weekly recap of your sessions, volume, and personal records
• Dark-mode contrast polish

Training guidance in Carbide is general fitness guidance, not medical advice.
```

## What’s new (release notes) – 1.6 (en-GB)

```
Carbide 1.6

A simpler Active Workout, one-tap Coach suggestions, and easier ways to bring in and review your training.

• Simpler Active Workout: compact header, Set 1 ready above the fold, sets prefilled from last time
• Ask Coach mid-workout and apply a suggested swap, target, or warm-up in one tap (Premium)
• CSV workout import groups exercises as Matched, Suggested, or Unmatched and remembers your mappings
• Free AI Analysis Export: copy or share a Markdown or JSON summary for your own AI assistant
• Optional Ease back in ramp recommends holding or easing the load for 2 or 3 sessions after a limitation is resolved
• Skip an exercise with a 1-tap reason: Pain / limitation, Equipment busy, Time, or Other
• "Try Premium free" on Home and Plan for eligible free users; Home + menu now holds creation actions only

Training guidance in Carbide is general fitness guidance, not medical advice.
```

### en-CA

Canada. Identical to the proven `en-US` set. Canadian English uses the same spelling.

### Name (en-CA)

**29 characters:**

```
Carbide: AI Workout & Gym Log
```

### Subtitle (en-CA)

**25 characters.**

```
Strength, HRV & readiness
```

### Keywords (en-CA)

Comma-separated, **no spaces** after commas. **99 characters:**

```
tracker,hypertrophy,periodization,lifting,timer,training,recovery,sleep,coach,program,overload,reps
```

## Promotional text (en-CA)

**164 characters.**

```
New: a simpler Active Workout, 1-tap Coach Apply cards, CSV workout import that remembers your mappings, free AI Analysis Export, and an optional Ease back in ramp.
```

## Description (en-CA)

```
Carbide is the iPhone workout log formerly called Workout Log AI. Log every set, see today's readiness, and add Premium only when you want AI coaching and deeper analytics.

FREE — ALWAYS
• Log workouts with a rest timer and Live Activity
• Plan sessions from templates or build your own
• Today's readiness score from training load, plus sleep, HRV, and resting heart rate if you connect Apple Health
• Home Screen widget with a quick-log shortcut
• Custom exercises and full workout history
• Free CSV workout export
• Equipment and increment double progression
• Muscle-recovery guardrails and one-tap missed-day reschedule
• No account required to log

PREMIUM — OPTIONAL
• AI Coach chat, Guided Coach, and a natural-language program builder
• Readiness trends (7–90 days)
• Advanced analytics
• Day-12 recap during the 14-day free trial
• $5.99/month or $49.99/year, each with a 14-day free trial

READINESS
Connect Apple Health when you want sleep, HRV, and resting heart rate included. Scores are computed on your iPhone. They are general fitness guidance, not medical advice.

LOCAL-FIRST
Carbide is local-first. Workouts are stored on your iPhone. Sign-in is optional, and no account is required to log. If you use optional Premium AI, the app may send workout context, such as exercise names and session structure, to generate a suggestion. You review every suggestion before it changes your plan. Subscriptions are managed by Apple. Restore anytime in Settings.

Whether you are chasing hypertrophy, strength, or consistency, Carbide keeps logging free.

SUBSCRIPTIONS
Premium is an auto-renewable subscription at $5.99/month or $49.99/year, each with a 14-day free trial. Payment is charged to your Apple ID. The subscription renews unless you cancel at least 24 hours before the end of the current period. Manage it in iOS Settings or in More → Subscription.

Privacy Policy: https://cianfrocco4.github.io/FitLog/privacy-policy.html
Terms of Use (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## What’s new (release notes) – 1.4 (en-CA)

```
Carbide 1.4

New ways to train around limitations, bring your history with you, and protect your data.

• Persistent Injury & Limitation Profile with safer exercise swaps and training guardrails
• Import workout history from more popular workout app CSVs, with preview and 1-tap undo
• Consistency Lock pauses your streak and holds progression during travel or recovery
• Local JSON snapshots and recovery tools to restore your data
• Privacy and polish improvements

Training guidance in Carbide is general fitness guidance, not medical advice.
```

## What’s new (release notes) – 1.5 (en-CA)

```
Carbide 1.5

A calmer Home, faster set logging, and a clearer view of your week.

• Calmer Home screen with a Weekly Rhythm strip for your training week
• Inline set logging with progression cues, right on the set row
• Plan now has two sections, Schedule and Programs & Routines, plus drag-to-reschedule
• Interactive History charts you can scrub to see any point's date and value
• Weekly Coach check-in with suggested adjustments you apply only if you choose
• Interactive first-win onboarding with a Day-1 preview and CSV workout import
• Sunday weekly recap of your sessions, volume, and personal records
• Dark-mode contrast polish

Training guidance in Carbide is general fitness guidance, not medical advice.
```

## What’s new (release notes) – 1.6 (en-CA)

```
Carbide 1.6

A simpler Active Workout, one-tap Coach suggestions, and easier ways to bring in and review your training.

• Simpler Active Workout: compact header, Set 1 ready above the fold, sets prefilled from last time
• Ask Coach mid-workout and apply a suggested swap, target, or warm-up in one tap (Premium)
• CSV workout import groups exercises as Matched, Suggested, or Unmatched and remembers your mappings
• Free AI Analysis Export: copy or share a Markdown or JSON summary for your own AI assistant
• Optional Ease back in ramp recommends holding or easing the load for 2 or 3 sessions after a limitation is resolved
• Skip an exercise with a 1-tap reason: Pain / limitation, Equipment busy, Time, or Other
• "Try Premium free" on Home and Plan for eligible free users; Home + menu now holds creation actions only

Training guidance in Carbide is general fitness guidance, not medical advice.
```

### en-AU

Australia. Subtitle keeps "program". Keywords add `barbell`, `weights`, `sets`, and `planner`. Description uses "programme builder", matching the approved draft.

### Name (en-AU)

**29 characters:**

```
Carbide: AI Workout & Gym Log
```

### Subtitle (en-AU)

**27 characters.**

```
Strength, barbell & program
```

### Keywords (en-AU)

Comma-separated, **no spaces** after commas. **100 characters:**

```
tracker,hypertrophy,periodization,lifting,timer,training,recovery,weights,overload,reps,sets,planner
```

## Promotional text (en-AU)

**164 characters.**

```
New: a simpler Active Workout, 1-tap Coach Apply cards, CSV workout import that remembers your mappings, free AI Analysis Export, and an optional Ease back in ramp.
```

## Description (en-AU)

Identical to `en-GB` ("programme builder").

```
Carbide is the iPhone workout log formerly called Workout Log AI. Log every set, see today's readiness, and add Premium only when you want AI coaching and deeper analytics.

FREE — ALWAYS
• Log workouts with a rest timer and Live Activity
• Plan sessions from templates or build your own
• Today's readiness score from training load, plus sleep, HRV, and resting heart rate if you connect Apple Health
• Home Screen widget with a quick-log shortcut
• Custom exercises and full workout history
• Free CSV workout export
• Equipment and increment double progression
• Muscle-recovery guardrails and one-tap missed-day reschedule
• No account required to log

PREMIUM — OPTIONAL
• AI Coach chat, Guided Coach, and a natural-language programme builder
• Readiness trends (7–90 days)
• Advanced analytics
• Day-12 recap during the 14-day free trial
• $5.99/month or $49.99/year, each with a 14-day free trial

READINESS
Connect Apple Health when you want sleep, HRV, and resting heart rate included. Scores are computed on your iPhone. They are general fitness guidance, not medical advice.

LOCAL-FIRST
Carbide is local-first. Workouts are stored on your iPhone. Sign-in is optional, and no account is required to log. If you use optional Premium AI, the app may send workout context, such as exercise names and session structure, to generate a suggestion. You review every suggestion before it changes your plan. Subscriptions are managed by Apple. Restore anytime in Settings.

Whether you are chasing hypertrophy, strength, or consistency, Carbide keeps logging free.

SUBSCRIPTIONS
Premium is an auto-renewable subscription at $5.99/month or $49.99/year, each with a 14-day free trial. Payment is charged to your Apple ID. The subscription renews unless you cancel at least 24 hours before the end of the current period. Manage it in iOS Settings or in More → Subscription.

Privacy Policy: https://cianfrocco4.github.io/FitLog/privacy-policy.html
Terms of Use (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

## What’s new (release notes) – 1.4 (en-AU)

```
Carbide 1.4

New ways to train around limitations, bring your history with you, and protect your data.

• Persistent Injury & Limitation Profile with safer exercise swaps and training guardrails
• Import workout history from more popular workout app CSVs, with preview and 1-tap undo
• Consistency Lock pauses your streak and holds progression during travel or recovery
• Local JSON snapshots and recovery tools to restore your data
• Privacy and polish improvements

Training guidance in Carbide is general fitness guidance, not medical advice.
```

## What’s new (release notes) – 1.5 (en-AU)

```
Carbide 1.5

A calmer Home, faster set logging, and a clearer view of your week.

• Calmer Home screen with a Weekly Rhythm strip for your training week
• Inline set logging with progression cues, right on the set row
• Plan now has two sections, Schedule and Programs & Routines, plus drag-to-reschedule
• Interactive History charts you can scrub to see any point's date and value
• Weekly Coach check-in with suggested adjustments you apply only if you choose
• Interactive first-win onboarding with a Day-1 preview and CSV workout import
• Sunday weekly recap of your sessions, volume, and personal records
• Dark-mode contrast polish

Training guidance in Carbide is general fitness guidance, not medical advice.
```

## What’s new (release notes) – 1.6 (en-AU)

```
Carbide 1.6

A simpler Active Workout, one-tap Coach suggestions, and easier ways to bring in and review your training.

• Simpler Active Workout: compact header, Set 1 ready above the fold, sets prefilled from last time
• Ask Coach mid-workout and apply a suggested swap, target, or warm-up in one tap (Premium)
• CSV workout import groups exercises as Matched, Suggested, or Unmatched and remembers your mappings
• Free AI Analysis Export: copy or share a Markdown or JSON summary for your own AI assistant
• Optional Ease back in ramp recommends holding or easing the load for 2 or 3 sessions after a limitation is resolved
• Skip an exercise with a 1-tap reason: Pain / limitation, Equipment busy, Time, or Other
• "Try Premium free" on Home and Plan for eligible free users; Home + menu now holds creation actions only

Training guidance in Carbide is general fitness guidance, not medical advice.
```

