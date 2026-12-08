# RISEN Club — موقع النادي

موقع نادي RISEN للبحث والابتكار في الوسط الرياضي — STAPS تيسمسيلت.
موقع ثابت (HTML/CSS/JS) يُنشر على Vercel، والتسجيلات تُحفظ في Supabase.

## الملفات
- `index.html` — الموقع العام (الأنشطة، الإنجازات، الصور، الفريق، الانضمام).
- `admin.html` — لوحة الإدارة (دخول بالبريد وكلمة السر، للمسيّرين فقط).
- `privacy.html` — سياسة الخصوصية.
- `config.js` — رابط Supabase والمفتاح العام.
- `supabase/schema.sql` — الجداول وقواعد الحماية (RLS) والحد من الإرسال المتكرر.
- `vercel.json` — رؤوس الحماية (HTTPS، CSP، منع التضمين).
- `robots.txt`، `sitemap.xml`، `img/og.jpg` — للظهور في Google ومعاينة الروابط.

## إدارة المحتوى
الأنشطة، الإنجازات، الصور، الفيديو والفريق تُدار من `admin.html` وتُحفظ في Supabase
(الجداول `events`، `achievements`، `gallery`، `videos`، `team`، والصور في مخزن `media`).
الموقع يقرأها مباشرة؛ وإن تعذّر الاتصال يعرض محتوى احتياطياً مكتوباً في `index.html` (`FALLBACK`).
الابتكارات والأسئلة الشائعة ثابتة في `index.html` (`INNOV`، `FAQ`).

## إضافة مسيّر
1. Supabase → Authentication → Users → Add user (بريد + كلمة سر).
2. SQL Editor: `insert into public.admins (email) values ('email@example.com');`
3. Authentication → Sign In / Providers → عطّل "Allow new users to sign up".
