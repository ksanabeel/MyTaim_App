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
- **هيكل قاعدة الإنتاج (MYTAIM) المعتمد — مرجعية إلزامية لكل تعديل، منفصلة عن قاعدة المعاينة:**
  - `public.profiles`: عمود المصدر اسمه الفعلي `marketing_source` (وليس `referral_source`)؛ العمود القديم محفوظ لكن الكود كله يستخدم الجديد.
  - عمود المسوّق `referred_by` نوعه **`text`** يخزّن username بحروف صغيرة وبدون `@` — **ليس UUID** (مع توافق خلفي للقيم القديمة بصيغة UUID).
  - `handle_new_user` و`get_affiliate_earnings()` حُدّثتا يدوياً في الإنتاج لدعم `referred_by` النصي.
  - **قواعد دائمة:** التعامل مع `referred_by` كنص (username) دائماً؛ عدم تغيير أسماء الأعمدة في الواجهة الأمامية؛ أي تعديل قاعدة بيانات مستقبلي يُسلَّم كـ SQL يدوي يشغّله المستخدم بنفسه — **لا Migrations تلقائية**.
- **نمط RPC لأي عملية تتجاوز RLS (قرار جديد):** التحديثات الجماعية من المدير تُنفَّذ عبر دوال RPC بنمط `SECURITY DEFINER` (`SET search_path = public`) تتحقق أولاً من `role IN ('admin','مدير','financial_manager')` للمتصل — لأن RLS يمنع حتى المدير من قراءة/تحديث حجوزات الآخرين من المتصفح، مما سبق أن تسبّب في رسائل نجاح زائفة بقائمة فارغة.
  - مثال منفّذ: `mark_affiliate_bookings_paid(p_username text)` في الإنتاج — تُحدّث `is_affiliate_paid = true` لكل حجوزات العملاء/المزوّدين التابعين المكتملة والمسددة عمولتها، ترجع عدد الصفوف المحدّثة، مع `REVOKE ... FROM PUBLIC, anon` و`GRANT EXECUTE TO authenticated`. الدالة القديمة `mark_affiliate_paid` تُركت دون حذف.
- بطاقة أرباح المسوّق تعتمد على `get_affiliate_earnings()` في الخادم (وليس حساب المتصفح) لسبب RLS نفسه؛ تشمل حجوزات العملاء التابعين **والمزوّدين** التابعين (منطق مطابق يجب الحفاظ عليه في أي دالة سداد).
- **نمط التسجيل:** `signUp` يمرر `full_name, username, phone, marketing_source, referred_by` في `options.data`؛ التطبيع (trim، إزالة `@`، lowercase)؛ الحفظ عبر تريغر `handle_new_user` على `auth.users` وليس كتابات قبل التأكيد.
- رسالة النجاح في الواجهة تُعرض فقط إذا أعادت الدالة عدداً > 0 (مع عرض العدد)، ثم إعادة جلب البيانات فوراً؛ عند صفر صفوف تظهر رسالة تنبيه بدل النجاح الزائف.
- Supabase Edge Functions للمسارات الخلفية؛ `config.toml` تحت `supabase/`؛ النشر على Vercel؛ البناء يمر بنجاح.

## Open questions & assumptions

- يُفترض أن تأكيد البريد مفعّل في Supabase Auth؛ RLS على `profiles` يمنع الكتابة قبل التأكيد.
- Vercel هو هدف النشر المفترض.
- قاعدة المعاينة المحلية قد تختلف عن الإنتاج — أي فرضية عن المخطط تُتحقق وفق مرجعية الإنتاج أعلاه.
- لم يُؤكَّد بعد من المستخدم أن تدفق السداد المُصلَّح (RPC) يعمل فعلياً في الإنتاج بعد تشغيل الـ SQL يدوياً.