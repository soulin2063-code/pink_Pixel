# توثيق منصة U.events (R6) ومقارنتها بدفتر الشروط (CDC V2.0)

> **توثيق تقني ووظيفي شامل** يشرح المنصة، الفاعلين (**Actors**)، معمارية الكود (**Code Architecture**)، التقنيات المختارة وأسبابها (**Tech Stack & Rationale**)، مقارنة دقيقة مع متطلبات دفتر الشروط [`CDC_Hackathon_R6_Manifestations_scientifiques_V2.0.pdf`](../CDC_Hackathon_R6_Manifestations_scientifiques_V2.0.pdf)، بالإضافة إلى مخططات **Use Case** و**Activity Diagrams**.

---

## 1. نظرة عامة على المنصة (Platform Overview)

منصة **U.events** (المعروفة تقنياً بوحدة **R6 — Manifestations scientifiques**) هي منصة جامعية رقمية لتسيير التظاهرات العلمية من الفكرة إلى إصدار الشهادات النهائية، سواء نظّمها **مخبر بحث**، **قسم**، **كلية**، أو **رئاسة الجامعة**.

### المشاكل التي تحلها المنصة (Problematics Solved)
1. **رقمنة مسار الموافقة الإدارية والمالية (Validation Workflow)** مع سجل تدقيق غير قابل للتعديل (**Immutable Audit Log**).
2. **توحيد البوابة العامة (Public Portal)** لكل تظاهرة معتمدة (`v_public_events` + `web-public/event.html`) دون الحاجة لإنشاء موقع منفصل لكل حدث.
3. **إدارة التحكيم العلمي بنظام التعمية المزدوجة (Double-Blind Peer Review)** عبر عزل هويات المؤلفين والمحكمين على مستوى قاعدة البيانات والخادم.
4. **أتمتة التسجيل والدفع الإلكتروني المحاكى (Mock SATIM / CIB)** بآلية **Idempotency** وتوقيع **HMAC-SHA256**، وإنتاج **الإيصالات والشارات والشهادات (PDF + QR Code)** مع التحقق الفوري عند الدخول (**ATS Check-in**).

---

## 2. المستخدمون الفاعلون والأدوار (Actors & RBAC)

يعتمد النظام نموذج تحكم بالصلاحيات مبني على الأدوار (**RBAC — Role-Based Access Control**) مدمج مع قاعدة جوهرية من دفتر الشروط:
- **أدوار المنظمة العامة** (`N1` رئيس قسم، `N4` مدير مخبر، `N2` عميد كلية، `N3` رئاسة الجامعة، `A3/ATS` أعوان الاستقبال، `ADMIN`) تُخزَّن في `private.person_roles` وتُربط بالهيكل المؤسسي (`institution_id`) عبر شجرة المؤسسات (`private.institution_ancestors`).
- **أدوار التظاهرة الخاصة** (**Organisateur**, **Chair**, **Reviewer**, **Author**, **Participant**) هي أدوار **محددة لكل تظاهرة على حدة (`Per-Event`)**؛ أي يمكن لنفس الأستاذ أن يكون مؤلفاً (`Author`) في مؤتمر ومقيّماً (`Reviewer`) في مؤتمر آخر.
- **منع التحقق الذاتي (`Self-Validation Guard`)**: تمنع قاعدة البيانات المنشئ من المصادقة على تظاهرته الخاصة (`cannot_validate_own_event`).

| الفاعل (Actor) | الرمز في النظام | الدور الفعلي في المنصة الحالية |
| :--- | :---: | :--- |
| **الزائر / الجمهور العام** | `Anon` | تصفح البوابة العامة (`/public`)، البحث والفلترة، معاينة التظاهرات المعتمدة (`event.html`)، التحقق من الشهادات عبر QR (`/verify` و`verify.html`). |
| **المنظّم (مدير مخبر / رئيس قسم / أستاذ)** | `N4` / `N1` / `A2` | اقتراح تظاهرة وحفظها كمسودة أو إرسالها (`/events/new`)، فحص توفر القاعات (`available_rooms`)، تشكيل اللجنة العلمية (`/events/:id/committee`)، فتح/إغلاق الدعوة للمقالات (`/events/:id/call`)، فتح التسجيل وإغلاق الحدث وإصدار الشهادات (`/events/:id/control`). |
| **المدقّق على مستوى الكلية (العميد)** | `N2` | الاطلاع على ملفات التظاهرات التابعة لمؤسسته وفروعها (`/validations`)، مراجعة الجدول الزمني (`Timeline`)، والموافقة أو الإرجاع مع تعليل إلزامي (10 أحرف على الأقل). |
| **المدقّق المركزي (رئاسة الجامعة)** | `N3` | المصادقة النهائية (`approved`) التي تنشر التظاهرة في البوابة العامة مع تخصيص الميزانية المعتمدة والرمز الميزانياتي (`budget_code`). |
| **رئيس اللجنة العلمية** | `Chair` | متابعة حالة المقالات وتقدم التحكيم، تأكيد التعمية (`confirm_anonymized`)، إرسال تذكيرات، التعيين اليدوي عند الحاجة، اتخاذ القرار النهائي (قبول / مراجعة طفيفة / رفض) حتى عند تباين التقييمات، ونشر التقرير المعمّى (`/chair`). |
| **المحكّم (داخلي أو خارجي)** | `Reviewer` | قبول دعوة الانضمام (`/invite`)، تحميل ملف PDF المعمّى برابط مؤقت (60 ثانية)، وتعبئة شبكة التنقيط الموزونة مع ملاحظات للمؤلفين وملاحظات سرية للجنة (`/reviews`). |
| **المؤلف (داخلي أو خارجي)** | `Author` | إرسال مقال مع رفع نسختين PDF (أصلية ومعمّاة) (`/submissions/new`)، متابعة حالة المقال، وقراءة تقرير التحكيم المعمّى بعد نشره (`/submissions`). |
| **المشارك** | `Participant` | التسجيل في التظاهرة حسب الفئة (`Présentateur`, `Auditeur`, `Étudiant`) عبر `register.html`، الدفع عبر بوابة SATIM المحاكاة (`pay.html`)، واستخراج الإيصال وشارة الدخول وشهادة الحضور بصيغة PDF (`/registration`). |
| **عون الاستقبال / المراقبة** | `ATS` / `A3` | مسح رمز الاستجابة السريعة (`QR Code`) للشارة عبر الكاميرا أو الإدخال اليدوي لتسجيل الحضور الفوري يوم التظاهرة (`/checkin`). |

> **ملاحظة مقارنة بـ CDC**: الأدوار `Bénévole (A1)`، أدوار لجنة التنظيم الفرعية (`Trésorier`, `Logistique`, `Communication`)، و`Conférencier invité` معرّفة في دفتر الشروط ولكنها غير مفصولة بعد كشاشات مستقلة في النسخة الحالية.

---

## 3. مقارنة الموقع الحالي بمتطلبات دفتر الشروط (CDC Compliance Matrix)

توضح الجداول التالية ما تم تنفيذه فعلياً في الكود (`Implémenté`)، وما تم تنفيذه جزئياً (`Partiel`)، وما هو غير مُنفّذ أو إضافي (`Manquant / Bonus`).

### أ) مقارنة الوحدات السبع (M1 – M7)

| الوحدة (Module) | المتطلبات في CDC V2.0 | الحالة في المشروع | التفاصيل المرجعية في الكود |
| :--- | :--- | :---: | :--- |
| **M1 — الإنشاء، التحقق والبوابة العامة** | `EV-01` إلى `EV-08` (+ `EV-09/10` Bonus) | **⚠️ جزئي / متقدم جداً** | • **منفّذ**: قائمة أنواع ثابتة (`event_types` محدّثة في `0016`)، مسودة وإرسال (`upsert_event_draft`, `submit_event`)، حاسبة توفر القاعات (`available_rooms`)، التحقق `N2` ثم `N3` مع `Timeline` وإرجاع مبرر، دعوة اللجنة العلمية داخلياً وخارجياً (`/invite`)، البوابة العامة بدون تسجيل دخول (`PublicPortalScreen` + `web-public/event.html`) مع عرض الصور الحقيقية من `assets` والبحث غير الحساس للتشكيل والفلترة حسب النوع والتخصص والسنة والفترة، + شارة **Recherche IA (Bientôt)**. <br>• **جزئي/ناقص**: `validate_event` لا يوقف المسار المحلي عند `N2` تلقائياً بل يمر بـ `N2` ثم `N3`؛ لا يوجد فحص تعارض مواعيد العطل الجامعية (`RG-03`) أو تحذير تداخل التظاهرات (`RG-15`) أو فصل أدوار لجنة التنظيم (`EV-06`) أو منع الإرسال الصارم حسب `RG-14` في SQL (يُعرض تنبيه فقط في الواجهة). |
| **M2 — الدعوة للمقالات والتحكيم** | `CO-01` إلى `CO-08` (+ `CO-09/10` Bonus) | **✅ شبه مكتمل** | • **منفّذ**: فتح/إغلاق الدعوة، رفض الإرسال بعد الموعد (`CO-01`)، رفع PDF في Storage خاص، ترقيم تلقائي (`{slug}-001`)، سقف 3 مقالات (`CO-02`)، التعيين التلقائي المتوازن لـ 2 محكمين مع منع تضارب المصالح (`private.has_conflict`) (`CO-03`)، عزل تام للهويات على الخادم + روابط موقعة 60 ثانية (`signed-file-url`) (`CO-05`)، نموذج تنقيط موزون (`CO-06`)، لوحة رئيس اللجنة مع كشف التباين والقرار والتذكير (`CO-07`)، وتقرير تقييم معمّى للمؤلف (`CO-08`). <br>• **جزئي**: الإبلاغ التلقائي عن تضارب مصالح من طرف المحكّم بعد التعيين والاستبدال الفوري (`CO-04`) غير مفعّل في واجهة المحكّم الحالية. |
| **M3 — البرنامج العلمي** | `PR-01` إلى `PR-04` (+ `PR-05` Bonus) | **❌ مفقود (جداول القاعات موجودة)** | تم إنشاء جدولي `rooms` و`room_bookings` ودالة `available_rooms` لمنع تداخل القاعات في قاعدة البيانات، لكن شاشات بناء الجلسات (`sessions`) وربط المتدخلين المدعوين (`PR-02`) والسحب التلقائي للمقالات غير المدفوعة (`PR-03 / RG-08`) غير مبنية بعد. |
| **M4 — التسجيل والدفع والنقطة (Check-in)** | `IN-01` إلى `IN-04` (+ `IN-05/06` Bonus) | **✅ مكتمل (للمحور الأساسي)** | التسجيل العام (`create-registration`)، تسعير الخادم حسب الفئة، بوابة SATIM المحاكاة (`mock-gateway` + `pay.html`) بحالات `success / failure / no_response` وwebhook موقّع بـ `HMAC-SHA256` ومحصّن ضد التكرار (`payment-webhook`)، إعادة المحاولة دون تكرار (`retry_payment_by_token`)، إيصال وشارة QR (`DocumentPdfService`)، ومسح الشارة بالهاتف/الويب (`CheckinScreen` + `check_in`). <br>• **جزئي**: لم تُفصَل روابط الحضور عن بُعد لحسابها تلقائياً كنقطة حضور (`RG-16`) ولا يزال تسعير الحضوري/عن بعد موحداً لكل فئة. |
| **M5 — نظام الإشعارات** | `N-01`, `N-02` (+ `N-03` Bonus) | **⚠️ جزئي** | مركز إشعارات داخل التطبيق (`NotificationsScreen`) مع حالة القراءة وعدد غير المقروء، وجدول `private.notifications` يحفظ `outbox_status` ورسائل البريد المحاكاة في شاشة `DemoMailboxScreen`؛ لكن لا يوجد ربط فعلي بخادم SMTP خارجي (مثل MailHog) ولا بث فوري عبر WebSocket (`N-03`). |
| **M6 — الإصدارات والوثائق (Éditions)** | `D-01` إلى `D-04` (+ `D-05` Bonus) | **⚠️ جزئي** | • **منفّذ (`D-03`)**: توليد PDF احترافي للإيصالات (A4)، الشارات (A6 + QR)، وشهادات الحضور (A4 أفقي + QR) مع صفحة تحقق عامة (`/verify` و`verify.html`) تمنع إصدار الشهادة للغائبين. <br>• **غير منفّذ**: PDF للبرنامج (`D-01`)، كتاب الملخصات (`D-02`)، وتصدير قائمة المشاركين بصيغة CSV/PDF وورقة الحضور (`D-04`). |
| **M7 — لوحات القيادة (Dashboards)** | `TB-01` إلى `TB-03` | **⚠️ جزئي** | توجد شاشات متابعة للفعاليات والتحكيم والحضور (`MyEventsScreen`, `ChairDashboardScreen`, `EventControlScreen`, `ValidationInboxScreen`)، لكن لا توجد شاشات إحصائية مجمّعة مخصّصة لـ **العميد N2** (ملخص أقسام الكلية) و**رئاسة الجامعة N3** (مقارنة الكليات الـ 8). |

### ب) المتطلبات غير الوظيفية (Non-Functional Requirements)

| المتطلب | المعيار في CDC | الوضع الفعلي في المشروع |
| :--- | :--- | :--- |
| **السرية والبيانات الحساسة** | عزل التعمية المزدوجة على الخادم + روابط مؤقتة | **✅ مطبق بصرامة**: جدول `submissions` خالٍ من الهويات، المؤلفون والملفات في `private` schema، والوصول للـ PDF عبر Edge Function `signed-file-url` لمدة 60 ثانية فقط. |
| **الأمان والصلاحيات** | مصادقة، تحقق خادمي، عدم تخزين بيانات البطاقة | **✅ مطبق**: JWT عبر Supabase Auth، دوال `SECURITY DEFINER`، سياسات RLS، توقيع `HMAC-SHA256` في الـ webhook، ولا يوجد أي تخزين لبيانات البطاقات. |
| **الموثوقية (QR Code)** | التحقق العام من الشهادات والشارات | **✅ مطبق**: `verify_document(p_code)` يرفض الشارات ويكتفي بالشهادات مع إخفاء الاسم (`mask_name`). |
| **التجاوب (Responsive)** | صالح ابتداءً من `360px` | **✅ مطبق**: `ResponsiveBuilder`, `AppScaffold` (شريط سفلي للهاتف، سكة للأجهزة اللوحية، قائمة جانبية للحاسوب)، `ResponsiveTable`. |
| **اللغات (Multilingual)** | الفرنسية إلزامية، الإنجليزية للصفحة العامة، العربية Bonus | **✅/⚠️**: الفرنسية في كامل التطبيق، الإنجليزية مفعّلة في `web-public/event.html` وحقول `title_en`، والعربية لم تُضف لواجهة التطبيق بعد. |
| **المرونة عند فشل الدفع** | بقاء التسجيل `pending_payment` وإمكانية إعادة المحاولة | **✅ مطبق**: فهرس فريد `one_open_attempt` ودالة `retry_payment_by_token`. |

---

## 4. معمارية الكود (Code Architecture)

تتبع المنصة معمارية **Client–BaaS (Backend-as-a-Service)** آمنة تعتمد مبدأ **Database-First Security** بحيث لا يملك العميل أي صلاحية تعديل مباشر على الجداول الحساسة، وإنما يتعامل عبر **Views** مقيدة، **RPCs (`SECURITY DEFINER`)**، و**Edge Functions**.

```text
Manifestations_scientifiques/
├── app/                              # تطبيق Flutter الرئيسي (Web + Android)
│   ├── assets/                       # الأصول المدمجة (شعارات، صور الفعاليات، خطوط)
│   └── lib/
│       ├── main.dart                 # تهيئة Supabase واللغة والثيم
│       ├── core/                     # النواة المشتركة:
│       │   ├── auth_provider.dart    # إدارة الجلسة والأدوار (Riverpod) والقوائم
│       │   ├── router.dart           # التوجيه (GoRouter) وحماية المسارات
│       │   ├── theme.dart / tokens   # نظام التصميم (Light/Dark + DesignTokens)
│       │   └── strings_fr.dart       # النصوص المركزية بالفرنسية
│       ├── data/                     # طبقة البيانات:
│       │   ├── models/               # نماذج Dart (EventItem, Submission, Registration...)
│       │   └── repositories/         # مستودعات التخاطب مع Supabase RPCs & Functions
│       ├── features/                 # الوحدات الوظيفية (Feature-First):
│       │   ├── public_portal/        # البوابة العامة + البحث والفلترة + الأرشيف
│       │   ├── auth/ & home/         # تسجيل الدخول (وحسابات الديمو) واللوحة الرئيسية
│       │   ├── events/               # إنشاء/تعديل التظاهرة وقائمة فعاليات المنظم
│       │   ├── validation/           # صندوق التحقق (N2/N3) وملف التظاهرة والـ Timeline
│       │   ├── committee/            # تشكيل اللجنة وقبول الدعوات
│       │   ├── call/ & submissions/  # ضبط الدعوة وإرسال المقالات (PDF)
│       │   ├── review/ & chair/      # تحكيم المحكمين ولوحة قرار رئيس اللجنة
│       │   ├── registration/         # التسيير الميداني، ملف المشارك وتوليد PDF
│       │   ├── checkin/              # مسح QR Code وتسجيل الحضور (ATS)
│       │   ├── verification/         # التحقق العام من الشهادات داخل التطبيق
│       │   └── notifications/ & demo/# الإشعارات وصندوق البريد التجريبي
│       └── shared/                   # مكونات واجهة قابلة لإعادة الاستخدام (AppScaffold, ResponsiveTable...)
├── web-public/                       # صفحات ويب خفيفة عامة سريعة التحميل (HTML/CSS/JS)
│   ├── event.html                    # صفحة تفاصيل التظاهرة (FR/EN)
│   ├── register.html                 # استمارة التسجيل العام + الموافقة (قانون 18-07)
│   ├── pay.html                      # محاكي الدفع بالبطاقة البنكية CIB
│   ├── verify.html                   # التحقق العام من الشهادات
│   └── media/                        # صور الفعاليات الثابتة للويب العام
├── supabase/                         # البنية الخلفية والأمان (PostgreSQL + Deno)
│   ├── migrations/ (0001..0015)      # الجداول، RLS، الـ Triggers، والـ RPCs
│   ├── manual/ (0016..0017)          # التخصصات، القاعات، والبيانات النموذجية الواقعية
│   ├── functions/                    # Edge Functions (Deno/TypeScript):
│   │   ├── create-registration/      # إنشاء التسجيل وحساب السعر من الخادم (Rate-limited)
│   │   ├── mock-gateway/             # محاكاة SATIM وإرسال Webhook موقّع
│   │   ├── payment-webhook/          # التحقق من HMAC-SHA256 ومعالجة الدفع مرة واحدة
│   │   └── signed-file-url/          # إصدار رابط مؤقت (60 ثانية) لملفات PDF الخاصة
│   └── tests/database/               # اختبارات pgTAP للتحقق من العزل والقواعد
└── docs/                             # التوثيق (openapi.yaml, er-diagram.md, وهذا الملف)
```

### المبادئ المعمارية المعتمدة (Architectural Patterns)
1. **Feature-First + Repository Pattern**: فصل واجهة المستخدم (`features/*`) عن طبقة جلب البيانات (`data/repositories/*`) ونماذجها (`data/models/*`).
2. **State Management بـ Riverpod**: اعتماد `FutureProvider` و`StateProvider` لإدارة حالة المصادقة، الفلاتر، والتحديث التلقائي (`ref.invalidate`).
3. **Database Schema Isolation (`public` vs `private`)**: الجداول الحساسة (`persons`, `person_roles`, `submission_authors`, `submission_files`, `reviews`, `registrations`, `payment_attempts`, `generated_documents`, `audit_log`) موجودة داخل مخطط `private` غير مكشوف عبر PostgREST نهائياً.
4. **State Machine Enforcement**: انتقال حالات التظاهرة (`draft -> submitted -> n2_approved -> approved`) محمي بـ Trigger في قاعدة البيانات (`trg_enforce_event_transition`).

---

## 5. التقنيات المستخدمة ولماذا اخترناها (Tech Stack & Justification)

اقترح دفتر الشروط تقنيات مرجعية (React/Next.js + Spring Boot/Node + MinIO + Keycloak) مع السماح بأي بنية أخف بشرط توثيق API (`OpenAPI`) وضمان الأمان والأداء. تم اختيار البنية التالية:

| التقنية | الدور في المشروع | لماذا اخترناها؟ (Rationale) |
| :--- | :--- | :--- |
| **Flutter (Web + Android)** + **Dart** | التطبيق الرئيسي للواجهة والإدارة ومسح الـ QR | قاعدة كود واحدة (**Single Codebase**) تنتج تطبيق ويب وتطبيق أندرويد أصلي (`APK`) لعون الاستقبال (`ATS`) مع كاميرا مدمجة وتصميم متجاوب (`360px` إلى `1366px+`) بسرعة تطوير مناسبة لهاكاثون 48 ساعة. |
| **Flutter Riverpod & GoRouter** | إدارة الحالة والتوجيه | فصل نظيف بين الحالة والواجهة، دعم التحديث التفاعلي (`invalidate`)، وحماية المسارات (`redirect` حسب حالة الجلسة) في مكان واحد. |
| **Supabase (PostgreSQL + Auth + Storage)** | الخلفية وقاعدة البيانات والمصادقة والتخزين | يجمع بين **PostgreSQL** القوي (مع **RLS**، `pgTAP`، و`Exclusion Constraints` لمنع تعارض القاعات)، ونظام مصادقة **JWT** جاهز، وتخزين ملفات خاص بدلاً من إعداد Keycloak + Spring Boot + MinIO منفصلة. |
| **PostgreSQL RPC (`SECURITY DEFINER`)** | منطق الأعمال الصارم في الخادم | يضمن تنفيذ قواعد `Double-Blind` ومنع تضارب المصالح وحساب الأسعار في قاعدة البيانات مباشرة دون ثغرات تسرب من العميل. |
| **Supabase Edge Functions (Deno / TS)** | عمليات حساسة خارج SQL (`HMAC`, URLs الموقّعة) | تشغيل سريع بدون خادم (**Serverless**) للتعامل مع مفاتيح `SERVICE_ROLE_KEY` و`GATEWAY_HMAC_SECRET` بأمان تام على الخادم. |
| **HTML / CSS / Vanilla JS (`web-public/`)** | الصفحات العامة السريعة (`event.html`, `register.html`, `pay.html`, `verify.html`) | تلبية متطلب الأداء (`First Paint < 1.5s`) عند فتح صفحة التظاهرة أو الدفع أو التحقق عبر QR على الهاتف دون انتظار تحميل حزمة Flutter Web كاملة. |
| **حزم `pdf` + `printing` + `mobile_scanner`** | توليد الوثائق ومسح الشارات | توليد الإيصالات والشارات والشهادات مع QR Code محلياً بصيغة PDF موحدة، ومسح الشارات بكاميرا الهاتف في شاشة `ATS`. |
| **Vercel** | استضافة حزمة الويب الثابتة (`dist/`) | نشر سريع وفوري لكل من تطبيق Flutter Web و`web-public/` مع إعدادات التخزين المؤقت (`Cache-Control` في `vercel.json`). |

---

## 6. المخططات الأساسية (Diagrams)

### أ) مخطط حالات الاستخدام (Use Case Diagram)

```mermaid
flowchart LR
  Visitor(["الزائر / الجمهور (Anon)"])
  Organizer(["المنظم (N4 / N1 / A2)"])
  Dean(["العميد (N2)"])
  Rectorate(["رئاسة الجامعة (N3)"])
  Chair(["رئيس اللجنة العلمية (Chair)"])
  Reviewer(["المحكم (داخلي / خارجي)"])
  Author(["المؤلف (Author)"])
  Participant(["المشارك (Participant)"])
  ATS(["عون الاستقبال (ATS / A3)"])

  subgraph Platform["منصة U.events — حالات الاستخدام الرئيسية"]
    UC1["تصفح البوابة العامة والبحث والفلترة"]
    UC2["التحقق العام من الشهادة عبر QR"]
    UC3["إنشاء وإرسال مقترح تظاهرة + فحص القاعات"]
    UC4["تشكيل اللجنة العلمية وإرسال الدعوات"]
    UC5["فتح/إغلاق الدعوة للمقالات والتسجيل"]
    UC6["التدقيق والموافقة أو الإرجاع المبرر (N2 / N3)"]
    UC7["إرسال مقال + رفع PDF أصلي ومعمّى"]
    UC8["التعيين التلقائي للمحكمين (Double-Blind + COI)"]
    UC9["تقييم المقال المعمّى بنموذج موزون"]
    UC10["حسم قرار المقال ونشر التقرير المعمّى"]
    UC11["التسجيل والدفع المحاكى CIB (Idempotent)"]
    UC12["تحميل الإيصال والشارة والشهادة (PDF + QR)"]
    UC13["مسح الشارة وتسجيل الحضور يوم الحدث"]
    UC14["إغلاق الحدث وإصدار الشهادات للحاضرين"]
  end

  Visitor --> UC1
  Visitor --> UC2
  Organizer --> UC3
  Organizer --> UC4
  Organizer --> UC5
  Organizer --> UC14
  Dean --> UC6
  Rectorate --> UC6
  Author --> UC7
  Author --> UC11
  Author --> UC12
  Chair --> UC5
  Chair --> UC8
  Chair --> UC10
  Reviewer --> UC9
  Participant --> UC1
  Participant --> UC11
  Participant --> UC12
  ATS --> UC13
```

---

### ب) مخطط النشاط 1: دورة إنشاء واعتماد التظاهرة (W1 — Event Proposal & Validation)

```mermaid
flowchart TD
  Start(["بداية: المنظم يفتح /events/new"]) --> Draft["تعبئة النوع، الهيكل، التواريخ، القاعة والميزانية"]
  Draft --> RoomCheck{"فحص توفر القاعات؟\n(available_rooms)"}
  RoomCheck -- "عرض النتيجة" --> SaveOrSubmit{"حفظ كمسودة أم إرسال؟"}
  SaveOrSubmit -- "حفظ مسودة" --> SavedDraft["status = draft (upsert_event_draft)"]
  SavedDraft --> Draft
  SaveOrSubmit -- "إرسال للاعتماد (submit_event)" --> Submitted["status = submitted + إشعار N2"]
  Submitted --> N2Decision{"قرار العميد N2\n(validate_event)"}
  N2Decision -- "إرجاع مع تعليل >= 10 أحرف" --> Returned["status = returned + إشعار المنظم"]
  Returned --> Draft
  N2Decision -- "موافقة N2" --> N2Approved["status = n2_approved + إشعار N3"]
  N2Approved --> N3Decision{"قرار رئاسة الجامعة N3\n+ الميزانية و budget_code"}
  N3Decision -- "إرجاع مع تعليل" --> Returned
  N3Decision -- "اعتماد نهائي N3" --> Approved["status = approved\nالظهور في v_public_events والبوابة"]
  Approved --> End(["نهاية: التظاهرة منشورة وجاهزة للتشغيل"])
```

---

### ج) مخطط النشاط 2: دورة إرسال وتحكيم المقال بالتحكيم الأعمى (W2 — Double-Blind Review)

```mermaid
flowchart TD
  Start(["بداية: دعوة المقالات مفتوحة"]) --> Submit["المؤلف يرفع PDF أصلي + PDF معمّى ويرسل (submit_paper)"]
  Submit --> CheckLimit{"التحقق: قبل الموعد\nوعدد المقالات <= 3؟"}
  CheckLimit -- "لا" --> RejectSub["رفض الإرسال برسالة خطأ"]
  CheckLimit -- "نعم" --> SavedSub["توليد رقم المقال {slug}-001 وحفظ الهوية في private"]
  SavedSub --> CloseCall["رئيس اللجنة أو المنظم يغلق الدعوة (close_call)"]
  CloseCall --> AnonCheck{"ملف معمّى موثّق\nوالانتماءات معروفة؟"}
  AnonCheck -- "لا" --> ManualQueue["status = needs_manual_assignment\n(تعيين يدوي من رئيس اللجنة)"]
  AnonCheck -- "نعم" --> AutoAssign["تعيين تلقائي لـ 2 محكمين مع فحص COI (has_conflict)"]
  ManualQueue --> ReviewPhase
  AutoAssign --> ReviewPhase["status = under_review"]
  ReviewPhase --> Eval["المحكّم يحمّل PDF المعمّى (signed-file-url 60s)\nويُقيّم دون رؤية المؤلفين"]
  Eval --> ChairView["رئيس اللجنة يراجع العلامات والتباينات (/chair)"]
  ChairView --> ChairDecide{"قرار رئيس اللجنة\n(accept / minor_revision / reject)"}
  ChairDecide --> Release["نشر التقرير المعمّى للمؤلف (report_released_at)"]
  Release --> End(["نهاية: المؤلف يطّلع على القرار والتقييم دون أسماء المحكمين"])
```

---

### د) مخطط النشاط 3: دورة التسجيل، الدفع المحاكى، المسح والشهادة (W4 — Registration, Payment & Check-in)

```mermaid
flowchart TD
  Start(["بداية: المشارك يفتح register.html"]) --> Fill["اختيار الفئة، إدخال البيانات والموافقة (قانون 18-07)"]
  Fill --> CreateReg["Edge Function: create-registration\nحساب السعر من الخادم + token + attempt"]
  CreateReg --> PayPage["فتح بوابة SATIM المحاكاة (pay.html / mock-gateway)"]
  PayPage --> GatewayOutcome{"نتيجة الدفع المحاكاة"}
  GatewayOutcome -- "فشل أو عدم استجابة" --> Pending["بقاء التسجيل pending_payment"]
  Pending --> Retry["إعادة المحاولة عبر retry_payment_by_token\nدون تكرار التسجيل"]
  Retry --> PayPage
  GatewayOutcome -- "نجاح" --> Webhook["payment-webhook يتحقق من HMAC-SHA256\nويعالج الحدث Idempotently"]
  Webhook --> Paid["status = paid + إصدار الإيصال وشارة QR"]
  Paid --> DayJ["يوم التظاهرة: عون ATS يمسح الشارة (check_in)"]
  DayJ --> ScanCheck{"تحقق الخادم:\nشارة صالحة + مدفوعة + نفس الحدث؟"}
  ScanCheck -- "لا" --> Refused["عرض سبب الرفض (غير مدفوعة / غير صالحة / مكررة)"]
  ScanCheck -- "نعم" --> CheckedIn["تسجيل checked_in_at بنجاح"]
  CheckedIn --> CloseEvent["المنظم يغلق التظاهرة (end_event) ثم يصدر الشهادات (issue_attestations)"]
  CloseEvent --> Verify["التحقق العام من الشهادة عبر /verify أو verify.html (اسم مقنّع)"]
  Verify --> End(["نهاية الدورة"])
```
