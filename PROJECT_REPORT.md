# التقرير الشامل والكامل لمشروع قريبلك (Qareeblak & Halan)

> **تاريخ إعداد التقرير:** 2026-12-05  
> **المسار المحلي:** `c:\Users\asus\Desktop\Project\Qareeblak`  
> **المستودع البعيد:** `https://github.com/AmjedKhaled165/Qareeblak.git` (الفرع الرئيسي `main` عند الكوميت `7eaa87b`)

---

## 1. النظرة العامة والمعمارية (Architectural Overview)

مشروع **قريبلك (Qareeblak & Halan)** هو منصة متكاملة للخدمات المحلية والتوصيل الفوري (تركز بشكل خاص على خدمات أسيوط الجديدة: مطاعم، صيدليات، صيانة، حرفيين، ملاعب، سكن، إلخ) مع نظام إدارة وتوصيل مخصص (**حالا / Halan**).

يتكون النظام من أربعة مكونات رئيسية مترابطة:
1. **تطبيق الويب الأمامي (`src/`)**: مبني بـ **Next.js 15 (App Router)** + **React 19** + **TypeScript** + **Tailwind CSS v4**، ويضم واجهة العملاء، ولوحة تحكم الأدمن، وبوابة الشركاء والمندوبين، ولوحة مقدمي الخدمات.
2. **الخادم الخلفي (`server/`)**: مبني بـ **Node.js** + **Express** + **Socket.io** + **PostgreSQL** + **Redis** + **BullMQ**، مسؤول عن واجهات REST API، والمصادقة، وتتبع المواقع اللحظي، والمحادثات الفورية، والصفوف الخلفية، والمراقبة والأمان.
3. **تطبيق الموبايل (`flutter_app/`)**: تطبيق **Flutter** (بـ Dart وRiverpod/Provider وFirebase وGoogle Maps وSocket.io) يخدم العملاء على الهواتف الذكية والويب وويندوز، بالإضافة إلى وجود `halan/` كـ Git Submodule لتطبيق المندوبين (React Native / Expo وفقاً لـ `README.md` و`.gitmodules`).
4. **خدمات التكامل والأتمتة**: تكامل مع **Evolution API** لإرسال فواتير وإشعارات واتساب تلقائياً عند إتمام الطلبات، وتكامل مع **Firebase (FCM & Auth)** و**Web Push** للإشعارات، و**AWS S3 / Azure Blob / Cloudinary** لتخزين الملفات والنسخ الاحتياطي.

---

## 2. هيكلة المجلدات والملفات بالكامل (Repository Structure)

### أ. ملفات الجذر (`Root`)
| الملف / المجلد | الوظيفة |
| :--- | :--- |
| `package.json` & `package-lock.json` | تعريف مشروع الواجهة الأمامية (Next.js) واعتمادياته وأوامر التشغيل والبناء. |
| `next.config.ts` | إعدادات Next.js: إعادة توجيه `/api/*` للخادم الخلفي (`rewrites`)، إعدادات الصور، تحسين الحزم، رؤوس الأمان (CSP, HSTS, X-Frame-Options)، ودمج Sentry (`withSentryConfig`). |
| `tsconfig.json` | إعدادات TypeScript (`strict: true`، مسار الاختصار `@/*` إلى `./src/*`، استبعاد `node_modules`, `halan`, `server`). |
| `tailwind.config.ts` & `postcss.config.mjs` | إعدادات Tailwind CSS (الوضع الليلي `darkMode: "class"`، خط `Cairo`) ومعالج PostCSS. |
| `eslint.config.mjs` | قواعد ESLint (`next/core-web-vitals`, `next/typescript`) مع استثناء مجلدات البناء والتشخيص. |
| `Dockerfile` & `.dockerignore` | بناء صورة Docker متعددة المراحل (3 مراحل: `deps`, `builder`, `runner`) للواجهة الأمامية بوضع `standalone` على Node 22 Alpine. |
| `docker-compose.yml` | تشغيل البيئة الإنتاجية كاملة بـ 3 حاويات: `api` (منفذ 5000)، `db` (PostgreSQL 15 Alpine على منفذ 5432 محلياً)، و`redis` (Redis 7 Alpine على منفذ 6379 محلياً). |
| `schema.sql` | السكربت الموحد الكامل لإنشاء قاعدة بيانات PostgreSQL (الجداول، الـ Enums، العلاقات، والـ Indexes). |
| `README.md` | التوثيق التقني للمشروع وخطوات التشغيل البدئية. |
| `nginx/qareeblak.conf` | إعدادات Nginx للإنتاج: تحويل HTTP إلى HTTPS، شهادات SSL/TLS، حماية WAF، تحديد المعدل (Rate Limiting)، وتمرير `/api/` و`/socket.io/`. |
| `.gitmodules` | تعريف الـ Git Submodule الخاص بمجلد `halan`. |
| `.gitignore` & `.vscode/settings.json` | استبعاد الملفات الحساسة والمؤقتة في Git وإعدادات محرر VS Code. |
| `sentry.server.config.ts` & `sentry.edge.config.ts` | إعدادات تتبع الأخطاء لـ Sentry في بيئة الخادم وEdge في Next.js. |
| `preview.html`, `build_output.txt`, `👉_START_HERE.txt` | ملفات مساعدة/معاينة ومخرجات بناء سابقة وملف إرشادي للبداية. |
| `add_courier_status.js`, `add_sessions_table.js`, `check.js`, `check_couriers.js`, `check_db.js`, `check_hatem.js`, `fix_orders.js`, `migrate.js`, `patch_modal.js`, `scratch*.js`, `test*.js`, `fix_csp.ps1`, `next-steps.sh` | سكربتات صيانة وفحص واختبار وتصحيح سريعة في الجذر (لفحص الجداول، اختبار الـ API والـ DB والواتساب، تصحيح CSP في PowerShell، وملخص خطوات Evolution API). |
| `public/` | الملفات الثابتة المتاحة مباشرة: أيقونات التطبيق والشعارات (`Qareeblak_Logo_rbg.*`, `icon-*.png`, `favicon.svg`, `apple-touch-icon.png`)، ملف `manifest.json` لتطبيق الويب التقدمي (PWA)، `sw.js` (Service Worker)، و`.well-known/assetlinks.json` للربط مع تطبيق أندرويد. |
| `Qareeblak_Logo/` | ملفات الشعار الأصلية بصيغ `.jpg`, `.png`, `.ico`. |
| `scripts/` | سكربتات مساعدة على مستوى المشروع: `backup-db.sh` (نسخ احتياطي يومي لـ PostgreSQL ورفعه إلى AWS S3)، `check_chat_tables.js`، `debug_login.ps1`، و`test-smtp.js`. |
| `.github/workflows/` | 5 ملفات CI/CD للأتمتة عبر GitHub Actions (سيتم شرحها بالتفصيل في القسم 9). |

---

## 3. شرح جميع المكتبات والاعتماديات (Dependencies & Libraries)

### أ. مكتبات الواجهة الأمامية (`package.json`)

#### 1) الاعتماديات الأساسية (`dependencies`)
| المكتبة | الإصدار | الوظيفة في المشروع |
| :--- | :--- | :--- |
| `next` | `^15.5.12` | إطار العمل الأساسي للواجهة الأمامية (App Router، SSR، Rewrites، Middleware). |
| `react` & `react-dom` | `19.2.1` | مكتبة بناء واجهات المستخدم التفاعلية. |
| `@radix-ui/react-dialog` | `^1.1.15` | نوافذ منبثقة (Modals/Dialogs) متوافقة مع معايير الوصول (Accessibility). |
| `@radix-ui/react-slot` | `^1.2.4` | أداة لدمج الخصائص وتمريرها للمكونات الفرعية (تُستخدم مع أزرار ومكونات `ui/`). |
| `lucide-react` | `^0.561.0` | مكتبة الأيقونات المستخدمة في جميع أنحاء الواجهة. |
| `framer-motion` | `^12.23.26` | حركات وانتقالات تفاعلية متقدمة للمكونات والصفحات. |
| `gsap` | `^3.14.2` | مكتبة تحريك عالية الأداء (تُستخدم في تأثيرات العرض والتمرير). |
| `lenis` | `^1.3.20` | توفير تمرير سلس (Smooth Scroll) في الصفحة (`SmoothScroll.tsx`). |
| `three`, `@react-three/fiber`, `@react-three/drei` | `^0.183.2`, `^9.5.0`, `^10.7.7` | عرض رسومات ومشاهد ثلاثية الأبعاد (3D) في الواجهة الرئيسية (`Hero3DCanvas.tsx`). |
| `@lottiefiles/dotlottie-web` | `^0.45.0` | تشغيل رسوم Lottie المتحركة الخفيفة (`LottieAnimation.tsx`). |
| `canvas-confetti` | `^1.9.4` | تأثير قصاصات الاحتفال (يُستخدم في عجلة الحظ وإتمام الطلبات). |
| `vanilla-tilt` | `^1.8.1` | تأثير إمالة ثلاثية الأبعاد للبطاقات عند تمرير المؤشر. |
| `leaflet` & `react-leaflet` & `@types/leaflet` | `^1.9.4`, `^5.0.0`, `^1.9.21` | عرض الخرائط التفاعلية وتتبع المندوبين ومواقع الشركاء (`drivers-map.tsx`). |
| `socket.io-client` | `^4.8.3` | الاتصال الفوري ثنائي الاتجاه مع الخادم (المحادثات، تتبع المواقع، تحديث الطلبات). |
| `zustand` | `^5.0.11` | إدارة الحالة العامة (Global State Management) بخفة وسهولة. |
| `firebase` | `^11.3.1` | مصادقة Google وخدمات Firebase وإشعارات المتصفح (FCM). |
| `next-themes` | `^0.4.6` | دعم التبديل بين الوضع الليلي والنهاري (`ThemeProvider.tsx`). |
| `sonner` | `^2.0.7` | عرض إشعارات التنبيه المنبثقة (Toast Notifications). |
| `date-fns` | `^4.1.0` | تنسيق ومعالجة التواريخ والأوقات. |
| `react-day-picker` | `^9.13.2` | مكون اختيار التواريخ في الحجوزات (`calendar.tsx`). |
| `class-variance-authority`, `clsx`, `tailwind-merge` | `^0.7.1`, `^2.1.1`, `^3.4.0` | دمج وتنسيق أصناف Tailwind CSS وبناء متغيرات المكونات (`utils.ts`). |
| `xlsx` | `^0.18.5` | تصدير واستيراد البيانات بصيغة Excel (في لوحات الإدارة والتقارير). |
| `pg` | `^8.22.0` | عميل PostgreSQL (يُستخدم في مسار الترحيل `src/app/api/run-migration/route.ts`). |
| `@sentry/nextjs` | `^10.46.0` | مراقبة الأخطاء والأداء في الواجهة الأمامية والخلفية لـ Next.js. |

#### 2) اعتماديات التطوير (`devDependencies`)
| المكتبة | الإصدار | الوظيفة |
| :--- | :--- | :--- |
| `typescript` | `^5` | دعم الكتابة بالأنواع الثابتة (Type Safety). |
| `tailwindcss` & `@tailwindcss/postcss` & `autoprefixer` | `^4`, `^4`, `^10.4.27` | إطار تنسيق CSS ومعالجة التوافقية بين المتصفحات. |
| `eslint` & `eslint-config-next` | `^9`, `^15.5.12` | فحص جودة الكود واكتشاف الأخطاء الشائعة. |
| `dotenv` | `^17.2.4` | قراءة متغيرات البيئة من ملفات `.env`. |
| `@types/node`, `@types/react`, `@types/react-dom`, `@types/pg`, `@types/three`, `@types/canvas-confetti` | — | تعريفات الأنواع (TypeScript Types) للمكتبات. |

---

### ب. مكتبات الخادم الخلفي (`server/package.json`)

#### 1) الاعتماديات الأساسية (`dependencies`)
| المكتبة | الإصدار | الوظيفة في الخادم |
| :--- | :--- | :--- |
| `express` | `^4.18.2` | إطار عمل الويب لبناء مسارات REST API والـ Middleware. |
| `socket.io` & `socket.io-client` | `^4.8.3` | خادم WebSocket للاتصال اللحظي (تتبع المندوبين، الدردشة، تحديثات الحالة). |
| `@socket.io/redis-adapter` | `^8.3.0` | مزامنة أحداث Socket.io عبر عدة نسخ (Multi-node scaling) باستخدام Redis. |
| `pg` | `^8.18.0` | الاتصال المباشر بقاعدة بيانات PostgreSQL عبر Pool عالي الأداء (`server/db.js`). |
| `prisma` & `@prisma/client` | `^6.16.2` | أداة ORM وإدارة المخطط (`server/prisma/schema.prisma`). |
| `ioredis` & `redis` | `^5.9.2`, `^5.10.0` | الاتصال بخادم Redis للتخزين المؤقت (Caching)، الأقفال الموزعة، وRate Limiting. |
| `bullmq` | `^5.67.3` | إدارة طوابير المهام الخلفية (Background Jobs) مثل إرسال الإشعارات ومهام الصيانة. |
| `jsonwebtoken` | `^9.0.2` | إنشاء والتحقق من رموز المصادقة JWT (Access & Refresh Tokens). |
| `bcryptjs` | `^2.4.3` | تشفير كلمات المرور والتحقق منها بأمان. |
| `helmet` | `^8.1.0` | إضافة رؤوس أمان HTTP (مثل CSP وHSTS وX-Content-Type-Options). |
| `cors` | `^2.8.5` | التحكم في سياسة مشاركة الموارد عبر النطاقات المسموحة. |
| `express-rate-limit` & `rate-limit-redis` | `^8.2.1`, `^4.3.1` | حماية نقاط النهاية من هجمات الإغراق والقوة الغاشمة (Brute Force) عبر Redis. |
| `xss` & `xss-clean` | `^1.0.15`, `^0.1.4` | تنقية مدخلات المستخدم من أكواد XSS الخبيثة. |
| `zod` & `express-validator` | `^4.3.6`, `^7.3.1` | التحقق من صحة المدخلات (Request Validation) في ملفات `server/validations/`. |
| `cookie-parser` | `^1.4.7` | تحليل ملفات تعريف الارتباط (Cookies) لرموز التحديث وCSRF. |
| `compression` | `^1.8.1` | ضغط استجابات HTTP لتقليل استهلاك النطاق وتسريع الاستجابة. |
| `multer` & `multer-s3` | `^2.0.2`, `^3.0.1` | استقبال وتحميل الملفات والصور محلياً أو مباشرة إلى S3. |
| `sharp` | `^0.34.5` | معالجة وضغط الصور وتحسينها على الخادم. |
| `@aws-sdk/client-s3` | `^3.1000.0` | رفع وإدارة الملفات على Amazon S3. |
| `@azure/storage-blob` | `^12.31.0` | التكامل مع Azure Blob Storage للتخزين السحابي. |
| `cloudinary` | `^2.9.0` | رفع وإدارة الصور عبر خدمة Cloudinary. |
| `firebase-admin` | `^13.7.0` | التحقق من توكنات Firebase وإرسال إشعارات الدفع (FCM). |
| `web-push` | `^3.6.7` | إرسال إشعارات الويب المباشرة (Web Push API) عبر VAPID. |
| `nodemailer` | `^9.0.1` | إرسال رسائل البريد الإلكتروني (رموز التحقق OTP، استعادة كلمة المرور). |
| `hashids` | `^2.3.0` | تحويل المعرفات الرقمية إلى رموز قصيرة آمنة للتتبع والأكواد. |
| `opossum` | `^5.0.1` | تنفيذ نمط Circuit Breaker لحماية الخدمات الخارجية من الانهيار المتتالي. |
| `node-abort-controller` | `>=3.1.1` | دعم إلغاء الطلبات غير المتزامنة عند انتهاء المهلة. |
| `dotenv` | `^16.5.0` | تحميل متغيرات البيئة من `server/.env`. |
| `pino`, `pino-http`, `pino-pretty` | `^10.3.1`, `^11.0.0`, `^13.1.3` | نظام تسجيل أحداث (Logging) عالي السرعة بصيغة JSON وتنسيق طلبات HTTP. |
| `winston` & `winston-daily-rotate-file` | `^3.19.0`, `^5.0.0` | تسجيل وتدوير ملفات السجلات اليومية. |
| `morgan` | `^1.10.1` | مسجل طلبات HTTP خفيف. |
| `prom-client` | `^15.1.3` | تصدير مقاييس الأداء لـ Prometheus عبر مسار `/metrics`. |
| `@sentry/node` | `^10.39.0` | التقاط وتتبع أخطاء الخادم الخلفي في Sentry. |
| `newrelic` | `^13.17.0` | مراقبة أداء التطبيق APM (معطل حالياً في `index.js` لتجنب مشاكل Azure App Service). |
| `@opentelemetry/*` (`api`, `sdk-node`, `auto-instrumentations-node`, `exporter-trace-otlp-http`, `exporter-metrics-otlp-http`, `resources`, `semantic-conventions`) | — | التتبع الموزع (Distributed Tracing) وإرسال التتبعات إلى Jaeger/Tempo عند تفعيل `OTEL_ENABLED=true`. |

#### 2) اعتماديات التطوير (`devDependencies`)
- `nodemon` (`^3.0.2`): إعادة تشغيل الخادم تلقائياً عند تعديل الملفات أثناء التطوير.

---

### ج. مكتبات تطبيق الموبايل (`flutter_app/pubspec.yaml`)
| الفئة | المكتبات | الوظيفة |
| :--- | :--- | :--- |
| **الواجهة والتصميم** | `cupertino_icons`, `google_fonts`, `flutter_animate`, `shimmer`, `smooth_page_indicator`, `flutter_svg`, `lottie`, `rive`, `flutter_fortune_wheel` | خطوط جوجل، أنيميشن Lottie/Rive، تأثيرات التحميل Shimmer، وعجلة الحظ. |
| **إدارة الحالة** | `provider`, `riverpod`, `flutter_riverpod`, `riverpod_generator` | إدارة حالة التطبيق والمصادقة والخدمات. |
| **الشبكة والـ API** | `dio`, `http`, `socket_io_client` | طلبات HTTP والاتصال الفوري بـ Socket.io. |
| **التخزين المحلي** | `shared_preferences`, `flutter_secure_storage`, `hive`, `hive_flutter` | حفظ الجلسة بأمان وبيانات التخزين المحلي السريع. |
| **المصادقة والإشعارات** | `firebase_core`, `firebase_auth`, `google_sign_in`, `firebase_messaging`, `flutter_local_notifications` | تسجيل الدخول بجوجل/Firebase واستقبال الإشعارات المحلية والسحابية. |
| **الخرائط والموقع** | `geolocator`, `google_maps_flutter`, `permission_handler` | تحديد الموقع الجغرافي وعرض خرائط جوجل وطلب الأذونات. |
| **أدوات أخرى** | `intl`, `timeago`, `cached_network_image`, `image_picker` | تنسيق التواريخ، تخزين الصور مؤقتاً، واختيار الصور. |
| **التطوير والاختبار** | `flutter_test`, `flutter_lints`, `build_runner`, `hive_generator`, `json_serializable`, `json_annotation` | توليد كود النماذج وفحص الكود والاختبارات. |

---

## 4. شرح جميع الأوامر والسكربتات (Commands & Scripts)

### أ. أوامر الواجهة الأمامية (`package.json`)
- `npm run dev`: يشغل `node --max-old-space-size=8192 ./node_modules/next/dist/bin/next dev --turbo` — تشغيل خادم التطوير السريع (Turbopack) مع تخصيص 8GB RAM لمنع نفاد الذاكرة أثناء البناء.
- `npm run build`: يشغل `node --max-old-space-size=8192 ./node_modules/next/dist/bin/next build` — بناء نسخة الإنتاج المحسنة.
- `npm start`: يشغل `next start` — تشغيل نسخة الإنتاج المبنية.
- `npm run lint`: يشغل `eslint` — فحص جودة الكود في المشروع.

### ب. أوامر الخادم الخلفي (`server/package.json`)
- `npm start`: يشغل `node --max-old-space-size=4096 --expose-gc index.js` — تشغيل الخادم في الإنتاج مع ذاكرة V8 بحد 4GB وتفعيل `global.gc()` ليتمكن `GuardianWatchdog` من تحرير الذاكرة عند الطوارئ.
- `npm run start:short`: يشغل `node scripts/start-short.js` — تشغيل مختصر/تجريبي.
- `npm run dev`: يشغل `nodemon index.js` — تشغيل الخادم مع إعادة التحميل التلقائي.
- `npm run prisma:validate`: يشغل `prisma validate --schema ./prisma/schema.prisma` — التحقق من صحة مخطط Prisma.
- `npm run prisma:push`: يشغل `prisma db push --schema ./prisma/schema.prisma --accept-data-loss` — مزامنة مخطط Prisma مع قاعدة البيانات مباشرة.

### ج. أوامر التشغيل بالحاويات وPM2
- `docker compose up -d --build`: بناء وتشغيل حاويات الـ API وPostgreSQL وRedis المعرفة في `docker-compose.yml`.
- `pm2-runtime ecosystem.config.js --env production`: الأمر المستخدم داخل `server/Dockerfile` لتشغيل الخادم عبر PM2 في وضع `fork` بحد أقصى للذاكرة `2G` و`--max-old-space-size=1536 --expose-gc`.

### د. السكربتات المساعدة والترحيل (`scripts/` و `server/scripts/` و `server/migrations/`)
- `scripts/backup-db.sh`: يأخذ نسخة احتياطية مضغوطة من PostgreSQL عبر `pg_dump --format=custom --compress=9` ويرفعها إلى AWS S3 (`STANDARD_IA`) ويحذف النسخ الأقدم من 30 يوماً.
- `scripts/test-smtp.js`: اختبار إعدادات البريد الإلكتروني (SMTP).
- `scripts/debug_login.ps1`: سكربت PowerShell لتصحيح أخطاء تسجيل الدخول.
- `fix_csp.ps1`: سكربت PowerShell لتعديل إعدادات Content-Security-Policy.
- `next-steps.sh`: يعرض أوامر تشغيل Evolution API للواتساب (`docker run -p 8080:8080 evolution-api` أو `npx evolution-api`) وأمر اختباره `node test-whatsapp-connection.js`.
- `server/migrations/`: يضم ملفات الترحيل المرقمة (`001_add_booking_columns.sql`, `001_security_features.sql`, `002_add_courier_supervisors.sql`, `002_performance_indexes.js`, `003_negotiation.sql`, `004_add_is_online.sql`, `005_add_payment_methods.sql`, `999_seed_accounts.js`) وملفات `startup.js` و`finance_and_fraud.js` و`wheel_schema.sql` و`add_push_subscriptions.sql` و`archive/`.
- `server/scripts/`: مقسمة إلى `admin/` (إنشاء أدمن، بذور المستخدمين، إعادة ضبط فريق حالا)، `data/` (تحديث كلمات المرور، تعيين المندوبين، تعديل الأسعار)، `diagnostics/` (فحص الأعمدة، المسارات، المواقع، الطلبات)، بالإضافة إلى `stress_test.js`.
- `server/tests/`: يضم اختبارات Jest (`booking.service.test.js`, `setup.js`) وملفات `tests/manual/` لاختبار نقاط النهاية يدوياً، وتقارير التغطية في `server/coverage/`.

---

## 5. قاعدة البيانات والمخطط (Database Schema)

يعتمد المشروع على **PostgreSQL**، وتُدار الجداول عبر `schema.sql` (22 جدولاً) والترحيلات البرمجية في `server/migrations/`، بالإضافة إلى `server/prisma/schema.prisma`:

### أ. الجداول الرئيسية في `schema.sql`
1. **المستخدمون والشركاء**:
   - `users`: جدول المستخدمين الموحد (عملاء، مقدمو خدمات، ملاك، مشرفون، مناديب `partner_owner`, `partner_supervisor`, `partner_courier`) مع أعمدة التتبع (`latitude`, `longitude`, `is_available`, `is_online`) و`token_version` لإبطال جميع التوكنات.
   - `halan_users`: نظام مستخدمي حالا المنفصل بـ `uuid` و`user_role` (`owner`, `supervisor`, `courier`).
   - `courier_supervisors`: ربط المندوبين بالمشرفين.
   - `requests`: طلبات انضمام مقدمي الخدمات الجدد.
2. **مقدمو الخدمات والمنتجات**:
   - `providers`: ملفات مقدمي الخدمات (التصنيف، الموقع، التقييم، حالة الموافقة).
   - `services`: الخدمات والمنتجات التي يقدمها كل مزود.
   - `halan_products`: كتالوج منتجات حالا للإكمال التلقائي.
3. **الطلبات والحجوزات**:
   - `parent_orders`: الطلب الأب الذي يجمع عدة حجوزات في طلب واحد.
   - `bookings`: حجوزات الخدمات المرتبطة بـ `parent_orders` و`users` و`providers`.
   - `delivery_orders`: طلبات التوصيل العادية/الإضافية (تحتوي `items` بصيغة `JSONB`).
   - `halan_orders` و`halan_order_items` و`halan_order_history` و`order_history`: دورة حياة طلبات التوصيل وتاريخ تغيّر الحالات.
   - `halan_courier_locations`: سجل إحداثيات تتبع المندوبين.
4. **التواصل والدعم والأمان**:
   - `consultations` و`chat_messages`: غرف الاستشارات والدردشة (مثل شات الصيدليات) ورسائلها.
   - `notifications`: الإشعارات المخزنة للمستخدمين.
   - `reviews`: التقييمات والمراجعات.
   - `complaints`: الشكاوى المرتبطة بالطلبات.
   - `idempotency_keys`: لمنع تكرار تنفيذ الطلبات الحساسة (الدفع/إنشاء الطلبات).
   - `audit_actions`: سجل تدقيق إجراءات المشرفين والإدارة.

### ب. مخطط Prisma (`server/prisma/schema.prisma`)
يعرف النماذج: `User` (بأدوار `USER`, `PROVIDER`, `ADMIN`)، `ProviderProfile`، `Service`، `Booking` (بحالات `PENDING`, `CONFIRMED`, `COMPLETED`, `REJECTED`, `CANCELLED`)، `Review`، `Complaint`، `AuditLog`، `SecurityLog`، و`BlockedClient`.

---

## 6. الواجهة الخلفية (`server/`) بالتفصيل

### أ. نقطة الدخول وإعدادات التشغيل
- `server/index.js`: يحمل `dotenv`، يبدأ `tracing.js`، يشغل `GuardianWatchdog`، يتصل بـ Redis ويفعّل عمال BullMQ، ينشئ تطبيق Express وSocket.io (مع `@socket.io/redis-adapter`)، يطبق حماية CSRF على `/api` (مع استثناء نقاط الدخول العامة مثل `/auth/login`, `/delivery/orders`, `/health`)، يربط جميع المسارات الـ 17، يوفر `/metrics` لـ Prometheus، ويطبق **Graceful Shutdown** ومهل الطلبات لمنع Slowloris.
- `server/db.js`: يدير Pool اتصالات PostgreSQL، يضبط SSL تلقائياً لقواعد البيانات السحابية (Neon, Supabase, Azure, Aiven, AWS RDS)، يقيس مدة كل استعلام لـ Prometheus، ويقوم بـ Keep-alive ping كل 60 ثانية.

### ب. المسارات والمتحكمات والخدمات والمستودعات
تم تنظيم الكود بنمط معماري متعدد الطبقات (**Routes → Validations → Controllers → Services → Repositories**):
- **المسارات (`server/routes/`)**: `auth.js`, `providers.js`, `services.js`, `bookings.js`, `halan-auth.js`, `halan-users.js`, `halan-orders.js`, `halan-products.js`, `delivery.js`, `provider-orders.js`, `chat.js`, `notifications.js`, `admin.js`, `wheel.js`, `whatsapp.js`, `push.js`, `health.js`, `debug-auth.js` (يعمل في التطوير فقط).
- **المتحكمات (`server/controllers/`)**: `admin`, `auth`, `booking`, `chat`, `delivery`, `halan_auth`, `halan_product`, `halan_user`, `provider`, `service_item`, `wheel`.
- **الخدمات (`server/services/`)**: `admin`, `auth`, `booking`, `chat`, `delivery`, `fcm`, `fraud`, `loyalty`, `provider`, `web-push`, `wheel`.
- **المستودعات (`server/repositories/`)**: `BaseRepository.js` بالإضافة إلى مستودعات `admin`, `booking`, `chat`, `delivery`, `halan_product`, `halan_user`, `provider`, `service_item`.
- **التحقق (`server/validations/`)**: 9 ملفات للتحقق من صحة البيانات قبل وصولها للمتحكمات.

### ج. طبقات الحماية والوسائط (`server/middleware/`)
- `config.js`: إعداد CORS، `pino-http` مع `X-Request-ID`، ضغط `compression`، `cookie-parser`، حد حجم الجسم `10mb`، مهلة الطلب `25s`، وتجميع مقاييس Prometheus.
- `security.js`: 6 محددات معدل (Rate Limiters) عبر Redis (`publicLimiter`, `authLimiter`, `checkoutLimiter`, `chatLimiter`, `orderLimiter`, `guestLoginLimiter`) مع احتياطي MemoryStore عند تعطل Redis، وإعدادات `helmet` CSP، وحماية `csrfProtection`.
- `auth.js`: التحقق من JWT للطلبات وWebSocket (`verifySocketToken`) والتحقق من الأدوار و`token_version`.
- `xss.js`, `validation.js`, `upload.js`, `audit.js`, `errorHandler.js`.

### د. الأدوات المتقدمة (`server/utils/`) وWebSockets (`server/socket/handlers.js`)
- `socket/handlers.js`: يدير غرف المحادثة (`join-consultation`, `send_message`) مع حماية `chat-security.js` لإخفاء أرقام الهواتف ومنع التعامل خارج المنصة (Disintermediation)، وتحديث وتخزين مواقع المندوبين في Redis (`driver_locations`, `driver_statuses`) وتنظيف المواقع القديمة.
- **الموثوقية والمراقبة**: `watchdog.js` (مراقبة الذاكرة والـ DB Pool)، `circuit-breaker.js`، `resilience.js`، `resilient-lock.js` و`lock.js`، `outbox-poller.js`، `reconciliation.js`، `parent-sync.js`، `metrics.js`، `monitoring.js`، `logger.js`.
- **أدوات أخرى**: `driver-assignment.js` (توزيع المندوبين)، `generate-tracking-code.js`، `mailer.js`، `firebase.js`، `queues.js` & `queue.js`، `redis.js` & `redis-cache.js`، `obfuscate.js`، `vault.js`، `appError.js`، `catchAsync.js`.

---

## 7. الواجهة الأمامية (`src/`) بالتفصيل

### أ. الإعدادات الأساسية والوسائط
- `src/middleware.ts`: يفرض ترميز `Content-Type: text/html; charset=utf-8` لضمان سلامة عرض النصوص العربية، ويضيف رؤوس أمان مشددة (`X-Frame-Options: DENY`, `Cache-Control: no-store`, إلخ) على جميع مسارات `/admin`.
- `src/app/layout.tsx`: يضبط اللغة العربية واتجاه `dir="rtl"`، خط `Cairo`، وسائط PWA وMetadata للـ SEO، وسلسلة المزودين (`ToastProvider`, `CartProvider`, `ThemeProvider`, `AppProvider`, `ConfirmProvider`, `SmoothScroll`, `ErrorBoundary`)، ويسجل `sw.js`.
- `src/instrumentation.ts` & `src/instrumentation-client.ts`: تهيئة Sentry على جانب العميل والخادم.

### ب. الصفحات (`src/app/`)
- **صفحات المستخدمين والخدمات**: `/` (`page.tsx`), `/explore`, `/craftsmen`, `/housing`, `/provider/[id]`, `/track`, `/track/[id]`, `/wheel`, `/profile`, `/join`, `/complete-phone`, `/login`, `/login/user`, `/login/partner`, `/privacy`, `/terms`.
- **لوحة الإدارة (`/admin/*`)**: نظرة عامة، الطلبات (`/orders`, `/orders/delivery`, `/orders/maintenance`)، المستخدمين (`/users`, `/admins`, `/couriers`, `/customers`, `/providers`)، الكتالوج (`/catalog`, `/categories`, `/pricing`, `/products`)، المالية والمدفوعات (`/finance`, `/payouts`)، الشكاوى، الطلبات المباشرة (`/live`)، طلبات الانضمام (`/requests`)، العجلة، المناطق (`/zones`)، سجل التدقيق (`/audit-log`)، والإعدادات.
- **بوابة الشركاء والمندوبين (`/partner/*`)**: لوحات التحكم (`/dashboard`, `/owner` مع تبويباتها الخمسة، `/manager`, `/driver`)، الخريطة الحية (`/map`, `/map/page_OPTIMIZED.tsx`)، إدارة الطلبات (`/orders`, `/create`, `/edit/[id]`, `/[id]`)، التتبع (`/tracking/[id]`)، الإحصائيات (`/stats`)، والإعدادات.
- **لوحة مقدمي الخدمات**: `/provider-dashboard`.
- **مسار API داخلي**: `/api/run-migration` لتنفيذ الترحيل.

### ج. المكونات والخدمات (`src/components/`, `src/lib/`, `src/hooks/`)
- `src/lib/api.ts` & `src/lib/admin-api.ts`: طبقة الاتصال بالخادم الخلفي عبر البروكسي نفس النطاق (`/api/*`) مع مهلة `60s` وإدارة توكنات العملاء والشركاء والأدمن تلقائياً.
- `src/lib/firebase.ts`, `src/lib/push-notifications.ts`, `src/lib/category-utils.ts`, `src/lib/mock-api.ts`, `src/lib/performance-hooks.ts`, `src/lib/utils.ts`.
- `src/components/`: مقسمة إلى مكونات `ui/` الأساسية، `animations/` (Three.js, GSAP, Lenis, Framer Motion)، `features/` (حجوزات الأطباء والصيانة والملاعب، السلة، شات الصيدلية، جرس الإشعارات)، `admin/`، `partner/`، `provider/`، `providers/`، `home/`، `layout/`، `optimized/`، و`shared/`.

---

## 8. تطبيق الموبايل (`flutter_app/`)

تطبيق Flutter متكامل يحتوي على:
- `lib/main.dart`: نقطة البداية مع `ProviderScope` (Riverpod)، شاشة البداية (`SplashScreenRoot`)، والتنقل الرئيسي عبر 5 تبويبات (`HomeScreen`, `ExploreScreen`, `OrdersScreen`, `ChatScreen`, `ProfileScreen`).
- `lib/config/`: `api_config.dart`, `app_theme.dart`.
- `lib/providers/`: `api_provider.dart`, `auth_provider.dart`, `service_provider.dart`.
- `lib/services/`: `api_config.dart`, `api_service.dart`, `auth_service.dart`, `socket_service.dart`.
- `lib/screens/`: شاشات تسجيل الدخول، الرئيسية، الاستكشاف، تفاصيل الخدمة، الحجز، تتبع الطلب، الطلبات، الدردشة، عجلة الحظ، والملف الشخصي.
- `lib/widgets/` & `lib/models/` & `lib/utils/`: بطاقات الخدمات والتصنيفات، شريط البحث، هيكل التحميل (`skeleton_loader.dart`)، ومرتب الخدمات (`service_sorter.dart`).
- دعم منصات `web/` و`windows/` مع ملفات البناء (`CMakeLists.txt`).

---

## 9. البنية التحتية والـ CI/CD والأمان (`DevOps & Security`)

### أ. مسارات GitHub Actions (`.github/workflows/`)
1. `deploy-frontend.yml`: عند الدفع إلى `main`، يبني صورة Docker للواجهة الأمامية (مع تمرير متغيرات Firebase العامة)، يرفعها إلى `ghcr.io/<owner>/qareeblak-frontend`، ثم يستدعي Webhook للنشر عبر **Coolify**.
2. `deploy-backend.yml`: عند الدفع إلى `main`، يبني صورة Docker للخادم الخلفي (`./server`)، يرفعها إلى `ghcr.io/<owner>/qareeblak-backend`، ثم يستدعي Webhook للنشر عبر **Coolify**.
3. `main_qareeblak.yml`: مسار بديل/إضافي لبناء `./server` ونشره إلى **Azure Web App (`Qareeblak`)**.
4. `keep_alive.yml`: مهمة مجدولة (`cron: '0 * * * *'`) ترسل `redis-cli PING` كل ساعة لخدمة **Aiven Redis** لمنع خمولها.
5. `ci-cd.yml` *(مؤرشف - يعمل يدوياً فقط عبر `workflow_dispatch`)*: يشغّل ESLint و`npm audit`، واختبارات Jest مع حاويات Postgres 16 وRedis 7، ثم يبني ويرفع Docker وينشر عبر SSH.

### ب. ملخص طبقات الأمان والمراقبة
- **الشبكة والوكيل العكسي (`nginx/qareeblak.conf`)**: TLS 1.2/1.3، HSTS، حجب أدوات الفحص الضارة (مثل `sqlmap`, `nikto`, `nmap`)، تحديد حجم الطلب `10m`، ومنع الوصول لملفات `.env` و`.sql`.
- **التطبيق**: Helmet CSP، التحقق المزدوج CSRF، تنقية XSS، Rate Limiting موزع عبر Redis، حماية المحادثات من تسريب أرقام الهواتف، مفاتيح Idempotency، وسجل تدقيق `audit_actions`.
- **المراقبة**: Sentry (Frontend + Backend)، OpenTelemetry (`tracing.js`)، مقاييس Prometheus (`/metrics`)، وسجلات Pino/Winston، بالإضافة إلى نظام التعافي الذاتي `GuardianWatchdog`.
