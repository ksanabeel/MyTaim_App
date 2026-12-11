# Project memory

## Product intent & audience

- **BookOnMap** — تطبيق سوق/حجز خدمات حيث يمتلك كل مقدّم خدمة صفحة ملف عام.
- الجمهور: عملاء نهائيون يبحثون عن مقدّمي خدمات ويحجزون عبر روابط الملفات الخاصة.
- صفحات الملفات هي سطح SEO الأساسي؛ الهدف فهرسة صفحات المقدمين في Google.
- تسجيل العملاء يشمل التقاط بيانات: الاسم الكامل، اسم المستخدم، الهاتف، مصدر الانضمام، رمز المسوّق.

## Brand personality & voice

- مباشر ومرتكز على المقدّم (عناوين الصفحات بصيغة "Provider Name - Service Type | BookOnMap").

## Visual design & UX direction

- تخطيط يدعم RTL/الاتجاه (`direction` على الحاوية الجذر)؛ العربية هي اللغة الأساسية للواجهة.
- **قيد صارم:** لا تغيير على مكوّنات الواجهة أو التخطيطات أو الألوان؛ عمل SEO خلفي فقط.
- المسارات: `/:storeUsername` → صفحة المقدّم (`ClientMarketplace`)؛ `Login.jsx` للتسجيل/الدخول.
- `react-helmet-async` مثبّت و`HelmetProvider` يغلّف التطبيق.

## Decisions, constraints & rationale

- **Meta tags ديناميكية** في صفحة المقدّم عبر `react-helmet-async`: title, description, OG, Twitter Card, canonical, JSON-LD — مدفوعة ببيانات `storeProfile`.
- **Sitemap ديناميكي:** Supabase Edge Function يولّد `/sitemap.xml` من جدول `profiles`؛ `vercel.json` يوجّهه قبل catch-all الخاص بالـ SPA؛ `robots.txt` يصرّح بموقع الـ sitemap.
- **هيكل قاعدة الإنتاج المعتمد (مرجعية إلزامية لكل التعديلات القادمة — منفصلة عن قاعدة المعاينة):**
  - `public.profiles`: عمود المصدر اسمه الفعلي `marketing_source` (وليس `referral_source`).
  - عمود المسوّق `referred_by` نوعه **`text`** ويخزّن اسم مستخدم المسوّق بحروف صغيرة وبدون `@` (مثل `sami1`) — **ليس UUID**.
  - دالة `handle_new_user` ودالة `get_affiliate_earnings()` حُدّثتا يدوياً في الإنتاج لدعم `referred_by` النصي مع توافق خلفي مع القيم القديمة بصيغة UUID.
  - **قواعد دائمة:** التعامل مع `referred_by` كنص (اسم مستخدم) دائماً؛ عدم تغيير أسماء الأعمدة (`marketing_source`, `referred_by`) في الواجهة الأمامية؛ عند أي تعديل قاعدة بيانات مستقبلي، تسليم SQL يدوي متوافق مع هيكل الإنتاج ليشغّله المستخدم بنفسه — **لا Migrations تلقائية**.
- بطاقة أرباح المسوّق تعتمد على `get_affiliate_earnings()` في الخادم (وليس الحساب في المتصفح) لأن RLS يمنع قراءة حجوزات الآخرين — ينطبق على هيكل الإنتاج.
- **نمط التسجيل:** `signUp` يمرر `full_name, username, phone, marketing_source, referred_by` في `options.data`؛ التطبيع (trim، إزالة `@`، lowercase) لاسم المستخدم ورمز المسوّق؛ الحفظ عبر تريغر `handle_new_user` (SECURITY DEFINER, `search_path = public`) على `auth.users` وليس كتابات قبل التأكيد (تجنّب فشل RLS). تصحيح تحويل المسوّق إلى UUID يخص قاعدة المعاينة فقط؛ نسخة الإنتاج اليدوية تخزّن النص مباشرة وهي المعتمدة.
- عمود `marketing_source` أُضيف للقاعدة مع نسخ القيم القديمة من `referral_source`؛ العمود القديم محفوظ (لم يُحذف) لكن كل الكود يستخدم `marketing_source`.
- Supabase Edge Functions للمسارات الخلفية؛ `config.toml` تحت `supabase/`؛ النشر على Vercel؛ البناء يمر بنجاح.

## Open questions & assumptions

- يُفترض أن تأكيد البريد مفعّل في Supabase Auth؛ RLS على `profiles` يمنع الكتابة قبل التأكيد.
- Vercel هو هدف النشر المفترض.
- قاعدة المعاينة المحلية قد تختلف عن هيكل الإنتاج — أي فرضية عن المخطط يجب التحقق منها وفق المرجعية أعلاه.
- اختبار تسجيل شامل (تدفق المسوّق مع `referred_by`) من المستخدم ما زال معلّقاً.