# Qareeblak Flutter Migration Plan (`Qareeblak_app`)

> Living migration checklist mapping every page, modal, role dashboard, provider context, and real-time workflow from `src/app/` and `src/components/` into the standalone Feature-First Clean Architecture Flutter app (`Qareeblak_app`).
>
> - **Localization:** Arabic (`ar_EG`, `RTL`)
> - **Typography:** `Cairo` (`google_fonts`)
> - **Brand Identity:** Indigo `#4F46E5` (Light) / `#6366F1` (Dark), Partner Orange `#F97316`, Highlight Yellow `#FFCC18` / `#FED330`, Slate surfaces (`#F8FAFC` Light / `#020617` Dark)
> - **Maps:** `flutter_map` + `latlong2` + `geolocator` (OpenStreetMap parity with Leaflet)

---

## Phase 1: Discovery, Architecture & Core Foundation (Completed)

- [x] Audit web design tokens (`tailwind.config.ts`, `src/app/layout.tsx`, `src/app/globals.css`, `src/styles/globals.css`, `src/styles/light-mode-colors.ts`, `src/components/ui/*`).
- [x] Audit all frontend routes (`src/app/**`), API clients (`src/lib/api.ts`, `src/lib/admin-api.ts`), backend REST routes (`server/routes/*`), Socket.io handlers (`server/socket/handlers.js`), and security middleware (`server/middleware/security.js`, `server/middleware/auth.js`).
- [x] Initialize standalone `Qareeblak_app` Flutter project with Feature-First Clean Architecture (`lib/core/` + `lib/features/<feature>/{data,domain,presentation}/`).
- [x] Author `MIGRATION_PLAN.md` and `API_CONTRACT.md` inside `Qareeblak_app/`.
- [x] Implement `lib/core/` foundation:
  - [x] `env_config.dart` (API/Socket base URLs, OSM tile config, New Assiut map center & bounds)
  - [x] `app_colors.dart` & `app_spacing.dart` (exact Light/Dark/Semantic tokens and radii)
  - [x] `app_theme.dart` & `theme_provider.dart` (Light & Dark Material 3 themes with `Cairo` RTL typography + `ThemeExtension`)
  - [x] `secure_storage_service.dart`, `user_role.dart`, `auth_session_provider.dart` (dual `qareeblak_token` / `halan_token` session model & reactive router refresh)
  - [x] `api_endpoints.dart`, `api_exceptions.dart`, `dio_client.dart` (Bearer auth, cookie `refreshToken` capture/replay, CSRF header handling, deduplicated `POST /auth/refresh` on `401`, Arabic error mapping)
  - [x] `socket_service.dart` (Socket.io client with JWT handshake & room join/emit helpers)
  - [x] `app_routes.dart` & `app_router.dart` (`GoRouter` with `StatefulShellRoute.indexedStack` customer shell and role-based route guards for Guest, Customer, Provider, Partner Owner/Supervisor/Courier, Admin)
  - [x] Shared UI Kit (`app_buttons.dart`, `app_inputs.dart`, `app_shimmer.dart`, `app_states.dart`, `app_toast.dart`, `customer_bottom_nav.dart`)
- [x] Verify `flutter pub get` and `flutter analyze` pass with zero errors/warnings.

---

## Phase 2: Authentication, Session Lifecycle, Onboarding & Profile (Completed)

- [x] **Role Portal Selection Screen** (`src/app/login/page.tsx` → `/login`)
  - [x] Animated gradient background + two role cards: "أنا عميل" (Customer → `/login/user`) and "أنا مقدم خدمة / شريك" (Partner/Provider → `/login/partner`).
  - [x] Auto-redirect if already authenticated based on `UserRole`.
- [x] **Customer Auth Screen** (`src/app/login/user/page.tsx` → `/login/user`)
  - [x] Login tab (`email`/`identifier` + `password` via `POST /auth/login`).
  - [x] Register tab with live strong-password checklist (min 8 chars, uppercase, lowercase, number, special symbol), full name (min 2 words), and 10–15 digit phone validation.
  - [x] 6-digit Email OTP verification step (`POST /auth/send-register-otp` → `POST /auth/register`).
  - [x] Guest Login flow (`POST /auth/guest-login`).
  - [x] Google Sign-In flow + backend sync (`POST /auth/google-sync` with `firebaseIdToken`, handling `phoneRequired`).
  - [x] Forgot Password & Reset Password modal/flow (`POST /auth/forgot-password` → `POST /auth/reset-password`).
- [x] **Partner & Provider Unified Login Screen** (`src/app/login/partner/page.tsx` → `/login/partner`)
  - [x] Dual-auth sequence matching web: attempt `POST /halan/auth/login` first; on failure fall back to `POST /auth/login`.
  - [x] Block customer accounts from partner portal with clear Arabic error; redirect Owner → `/partner/owner`, Supervisor → `/partner/manager`, Courier → `/partner/driver`, Provider → `/provider-dashboard`.
- [x] **Mandatory Phone Completion Guard Screen** (`src/app/complete-phone/page.tsx` → `/complete-phone`)
  - [x] Enforce 10–15 digit phone entry for Google-synced customers missing `phone` (`PUT /auth/profile`).
  - [x] Resume intended post-phone route after saving.
- [x] **Join as Service Provider Screen** (`src/app/join/page.tsx` → `/join`)
  - [x] Business registration form (name, phone, category dropdown + custom "أخرى" input, location, description, email, strong password).
  - [x] Submit via `POST /auth/provider-request` and display pending-approval confirmation card.
- [x] **User & Provider Profile Screen** (`src/app/profile/page.tsx` → `/profile`)
  - [x] View/edit name, phone, avatar image (`image_picker` + compression/resize).
  - [x] Provider-only fields: category, location, cover image (`PUT /auth/profile` syncing to `providers`).
  - [x] Password change section (`oldPassword`, `newPassword`).
  - [x] Account actions: Theme toggle, quick links to orders/wheel, logout (`POST /auth/logout` + clear `FlutterSecureStorage`).
- [x] **Static Legal Screens & Auth Guard Modal**
  - [x] Privacy Policy (`src/app/privacy/page.tsx` → `/privacy`).
  - [x] Terms of Use (`src/app/terms/page.tsx` → `/terms`).
  - [x] Reusable Auth Guard Modal (`src/components/features/auth-guard-modal.tsx`) prompting guests/unauthenticated users to sign in.

---

## Phase 3: Customer Discovery, Verticals, Cart, Booking Modals, Tracking & Wheel

- [x] **Customer Home Screen** (`src/components/home/HomeClient.tsx`, `src/app/page.tsx` → `/`)
  - [x] Active `addToOrderId` sticky banner for appending items to an existing delivery order.
  - [x] Hero section with "المنصة الأكبر في أسيوط الجديدة" live indicator badge, search bar, and popular search chips (`سكن طلاب`, `سباك`, `كهربائي`, `صيدلية`, `مشويات`, `ونش انقاذ`).
  - [x] 9-category quick grid (`مطاعم وكافيهات`, `سكن الطلاب والعقارات`, `صنايعية ومهنيين`, `سوبر ماركت`, `صيانة وسباكة`, `صيدليات`, `دكتور وممرض`, `ملاعب`, `خدمات سيارات`).
  - [x] Featured providers carousel/list & CTA banner to `/join`.
- [x] **Extra Services Quick-Request Section & Modal** (`src/components/home/ExtraServicesSection.tsx`, `src/components/services/ExtraServiceModal.tsx`)
  - [x] 3 quick-action cards: شحن كروت (كهرباء / مياه / غاز), توصيلة مشوار (أفراد), توصيل طرد / غرض.
  - [x] Modal with utility type selector, preset/custom charge amount or "without preset amount", address, phone, notes → `POST /api/delivery/orders`.
  - [x] Pending extra-service intent preservation across login redirect.
- [x] **Explore & Smart Search Screen** (`src/app/explore/page.tsx`, `src/components/features/service-card.tsx`, `src/components/optimized/ProviderCard.tsx` → `/explore`)
  - [x] Arabic text normalization (`أإآ→ا`, `ة→ه`, `ى→ي`) and automatic category inference from query keywords (`CATEGORY_KEYWORDS`).
  - [x] Horizontal scrollable category chips (10 items including `all` and `extra`), quick tags, debounced search input, grid/list layout toggle, online/offline status badge.
  - [x] Inline rendering of Extra Services section, Craftsmen vertical, and Housing vertical when those categories are selected.
- [x] **Craftsmen Directory Vertical** (`src/app/craftsmen/page.tsx` → `/craftsmen`)
  - [x] 8 craft sub-filters (`الجميع`, `سباكة`, `كهرباء`, `نجارة`, `نقاشة ودهانات`, `تكييف وتبريد`, `أجهزة منزلية`, `ميكانيكا وسيارات`).
  - [x] Craftsman cards with online indicator, price range, direct Consultation Chat and Maintenance Booking actions.
- [x] **Student Housing & Real Estate Vertical** (`src/app/housing/page.tsx` → `/housing`)
  - [x] 5 housing filters (`كل السكن والعقارات`, `سكن طلاب بنين`, `سكن طالبات بنات`, `شقق مفروشة`, `سماسرة ومكاتب عقار`).
  - [x] Property/broker cards with verified badge, Wi-Fi/beds tags, monthly rent, and broker Consultation Chat trigger.
- [x] **Provider Details & Storefront Screen** (`src/app/provider/[id]/page.tsx`, `src/components/providers/PharmacyProviderLayout.tsx` → `/provider/:id`)
  - [x] Cover image, category, rating/review count, location, phone, online status.
  - [x] Services/Menu tab with discount percentage & bundle (`X + Y هدية`) offer badges, add-to-cart or add-to-existing-order (`addToOrderId`) buttons, plus periodic refresh & `services_updated` Socket listener.
  - [x] Specialized Pharmacy Layout (`PharmacyProviderLayout.tsx`) with direct prescription upload & pharmacist chat trigger.
  - [x] Reviews tab (`reviewsList`) + verified-order Review Submission form (`POST /providers/:id/reviews`).
- [x] **Category-Specific Booking Modals & Inline Widgets**
  - [x] General/Restaurant/Grocery `BookingModal` (`src/components/features/booking-modal.tsx`).
  - [x] `MaintenanceBookingModal` (`src/components/features/maintenance-booking-modal.tsx`): parses `__AVAILABILITY__` slots, area/address/phone/date/time/notes.
  - [x] `DoctorBookingModal` (`src/components/features/doctor-booking-modal.tsx`).
  - [x] `PlaygroundsBookingModal` & `PlaygroundInlineBooking` (`src/components/features/playgrounds-booking-modal.tsx`, `playground-inline-booking.tsx`).
- [x] **Global Cart & InfoCart Modal/Sheet** (`src/components/features/cart-modal.tsx`, `src/components/providers/CartProvider.tsx`)
  - [x] Persistent local cart (`SharedPreferences` / `Hive`) grouped/calculated across providers with discount & bundle free-item calculation.
  - [x] Wheel of Fortune prize selector (`GET /wheel/my-prizes`) filtering applicable global or provider-specific prizes and calculating live discount.
  - [x] 2-step checkout (`POST /bookings/checkout` with `area`, `details`, `phone`, `userPrizeId`, optional `idempotencyKey`) returning `trackingCode` / `encryptedParentId`.
  - [x] InfoCart mode for appending items to an active delivery order (`POST /halan/orders/:id/customer-add-items-bulk`).
- [x] **Order Tracking Hub & Live Tracking Detail** (`src/app/track/page.tsx` → `/track`, `src/app/track/[id]/page.tsx` → `/track/:id`)
  - [x] Search by tracking code (`GET /halan/orders/track/by-code/:code`) + authenticated/phone customer orders list (`POST /halan/orders/customer-orders`).
  - [x] Live Order Detail: normalized 5-stage progress stepper (`pending` → `confirmed` → `ready_for_pickup` → `in_transit` → `delivered`), parent/sub-order breakdown, courier Cash & InstaPay info with one-tap copy.
  - [x] Customer actions: remove item (`POST /halan/orders/:id/customer-remove-item`), navigate to add items (`/?addToOrderId=...`), cancel order (`POST /halan/orders/:id/customer-cancel`), maintenance/appointment reschedule & accept (`PATCH /bookings/:id/reschedule`, `PATCH /bookings/:id/accept-appointment`).
  - [x] Live `flutter_map` courier marker subscribed to `join-tracking` & `updateLocation` + delivery celebration `confetti`.
- [x] **Wheel of Fortune Screen** (`src/app/wheel/page.tsx` → `/wheel`)
  - [x] Custom-painted animated spinning wheel (`GET /wheel/prizes`), spin action (`POST /wheel/spin`), celebration `confetti`, and "جوائزي" active prizes drawer/list (`GET /wheel/my-prizes`).

---

## Phase 4: Real-Time Consultation Chat, Notifications & Provider Dashboard

- [x] **Customer Consultation & Pharmacy Chat** (`src/components/features/PharmacyChat.tsx`)
  - [x] Start or resume consultation (`POST /chat/start`), load paginated messages (`GET /chat/:consultationId`), join `join-consultation` room.
  - [x] Send text & image messages (`POST /chat/:consultationId/messages`, `POST /chat/:consultationId/upload` via `image_picker`), typing indicators (`typing`, `stop-typing`), disintermediation phone-masking warning toast.
  - [x] View & accept pharmacist/provider price quotes (`POST /chat/:consultationId/accept-quote` & Socket `accept_service_offer`), full-screen image zoom.
- [x] **Provider Consultation Chat & Quote Builder** (`src/components/provider/ConsultationChat.tsx`)
  - [x] Multi-item quote builder + Car Service date/time/service quote builder (`POST /chat/:consultationId/quote` & Socket `send_service_offer`).
  - [x] Mark messages as read (`PUT /chat/:consultationId/read` + `messages-read` read receipts).
- [x] **Real-Time Notification Center** (`src/components/features/notification-bell.tsx`)
  - [x] Unread count badge (`GET /notifications/unread-count`), notification sheet (`GET /notifications`), mark single (`PATCH /notifications/:id/read`) & mark all read (`PATCH /notifications/read-all`).
  - [x] Live `new-notification` Socket listener + deep-link navigation by `type` (`chat_alert`, `appointment_update`, `status_update`).
- [x] **Service Provider Dashboard** (`src/app/provider-dashboard/page.tsx` → `/provider-dashboard`)
  - [x] Header online/hidden availability switch (`PUT /providers/status`).
  - [x] `Overview` tab: KPIs (orders, revenue, rating), quick actions.
  - [x] `Orders` tab: server-side paginated bookings (`GET /bookings/provider/:providerId?page=&limit=`), optimistic status actions (`PATCH /bookings/:id/status`), live `HalanItemsList`, `OrderDetailModal` (`src/components/providers/OrderDetailModal.tsx`), Provider-Initiated Order create/edit modal (`POST /provider-orders`, `PUT /provider-orders/:id`) & preparing/ready toggle (`PATCH /provider-orders/:id/status`), `PriceEstimationModal` (`src/components/providers/MaintenanceModals.tsx`).
  - [x] `Services` tab: Add/Edit/Delete service (`POST /services`, `PUT /services/:id`, `DELETE /services/:id`) with image picker and discount/bundle offer configurator.
  - [x] `Reviews` tab: customer ratings & comments feed.
  - [x] `Conversations` tab: consultations inbox (`GET /chat/dashboard/:providerId`), `pharmacist-online` / `pharmacist-offline` presence, launch `ConsultationChat`.
  - [x] Category-Adaptive `Appointments` tab:
    - [x] `DoctorAppointmentsTab` (`src/components/features/doctor-appointments-tab.tsx`).
    - [x] `PlaygroundAppointmentsTab` (`src/components/features/playground-appointments-tab.tsx`).
    - [x] `MaintenanceAppointmentsTab` (`src/components/features/maintenance-appointments-tab.tsx`) including `__AVAILABILITY__` slot editor and reschedule negotiation.

---

## Phase 5: Halan Partner Logistics Suite (Owner, Supervisor & Courier)

- [x] **Partner Role Router & Live Courier Tracking Provider** (`src/app/partner/page.tsx`, `partner/dashboard/page.tsx`, `src/components/partner/tracking-guard.tsx`, `src/components/providers/CourierTrackingProvider.tsx`)
  - [x] Role redirector (`owner` → `/partner/owner`, `supervisor`/`manager` → `/partner/manager`, `courier`/`driver` → `/partner/driver`).
  - [x] Mandatory 24-hour GPS location activation guard for couriers using `geolocator`, streaming `driver-online` & `sendLocation` over Socket.io within New Assiut bounds (`[27.223, 31.256]`–`[27.315, 31.359]`).
- [x] **Partner Owner Dashboard** (`src/app/partner/owner/page.tsx` + `src/app/partner/owner/tabs/*` → `/partner/owner`)
  - [x] Period selector (`اليوم`, `هذا الأسبوع`, `هذا الشهر`, `تحديد يوم`).
  - [x] `OwnerOverviewTab`: total sales, delivery fees, Qareeblak revenue, supervisor breakdown cards.
  - [x] `OwnerOrdersTab`: all Halan delivery orders with supervisor/source metadata editor (`PATCH /halan/orders/:id/meta`).
  - [x] `OwnerTeamTab`: register supervisor/courier (`POST /halan/auth/register`), assign/unassign courier to supervisor (`POST /halan/users/assign`), delete user (`DELETE /halan/users/:id`), daily sessions view (`GET /halan/users/sessions`, `POST /halan/users/start-session`).
  - [x] `OwnerProductsTab`: Halan shared products catalog (`GET/POST/DELETE /halan/products`).
  - [x] `OwnerMapModal` & `OwnerSettingsDrawer`.
- [x] **Partner Supervisor / Manager Dashboard** (`src/app/partner/manager/page.tsx` → `/partner/manager`) & **Manager Details** (`src/app/partner/manager-details/[id]/page.tsx` → `/partner/manager-details/:id`)
  - [x] Assigned couriers roster (`GET /halan/users?role=courier&supervisorId=...`), period KPIs, active orders overview, drill-down stats per manager.
- [x] **Partner Courier / Driver Dashboard** (`src/app/partner/driver/page.tsx` → `/partner/driver`), **Driver Details** (`src/app/partner/driver-details/[id]/page.tsx`), & **Performance Stats** (`src/app/partner/stats/page.tsx` → `/partner/stats`)
  - [x] List view vs `flutter_map` view toggle, courier status chip (`PATCH /halan/users/:id/courier-status` & `PATCH /halan/users/:id/availability`), inline delivery fee & notes update (`PATCH /halan/orders/:id/courier-pricing`).
  - [x] Real-time order assignment/publish listener (`order-assigned`, `order-published`, `order-updated`), order status progression (`PATCH /halan/orders/:id/status`).
  - [x] Historical earnings & delivery history (`GET /halan/orders/courier/history?period=&customDate=`).
- [x] **Partner Orders Operations Suite**
  - [x] Orders List (`src/app/partner/orders/page.tsx` → `/partner/orders`): 9 status/source filter tabs, long-press multi-select bulk courier assignment, soft delete (`DELETE /halan/orders/:id`).
  - [x] Create Order (`src/app/partner/orders/create/page.tsx` → `/partner/orders/create`): `ProviderSearchDropdown` (`GET /providers/search`), `halan/products` autocomplete, split-mode support, auto-assign or manual courier selection (`POST /halan/orders`).
  - [x] Order Detail (`src/app/partner/orders/[id]/page.tsx` → `/partner/orders/:id`): sub-orders breakdown, customer call/WhatsApp shortcuts, auto-assign (`POST /halan/orders/:id/auto-assign`), publish (`POST /halan/orders/:id/publish`), manual assign (`PATCH /halan/orders/:id/assign-courier`), courier edits/modifications.
  - [x] Edit Order (`src/app/partner/orders/edit/[id]/page.tsx` → `/partner/orders/edit/:id`): edit items, delivery fee, courier, source, notes (`PUT /halan/orders/:id`).
- [x] **Partner Live Fleet Map, Driver Tracking & Settings**
  - [x] Fleet Map (`src/app/partner/map/page.tsx`, `src/components/partner/drivers-map.tsx` → `/partner/map`): `flutter_map` OSM tiles + Socket `join-managers` + live driver markers & status indicators.
  - [x] Single Driver Tracking (`src/app/partner/tracking/[id]/page.tsx` → `/partner/tracking/:id`): `join-driver-tracking` + follow-mode camera toggle + driver KPIs.
  - [x] Partner Settings (`src/app/partner/settings/page.tsx` → `/partner/settings`): edit `name_ar`, `username`, `phone`, `cash_number`, `instapay_account`, `avatar`, password (`PUT /halan/users/:id`), theme toggle, logout.

---

## Phase 6: Super Admin ("God Mode") Operations, Hardening & Release

- [x] **Admin Security Gate & Responsive Shell** (`src/app/admin/layout.tsx`, `src/components/admin/AdminSidebar.tsx`)
  - [x] Server-verified admin login gate with 3-attempt lockout cooldown, responsive RTL drawer sidebar, global search bar.
- [x] **Admin Overview & Provider Join Requests** (`src/app/admin/page.tsx`, `src/app/admin/requests/page.tsx` → `/admin`, `/admin/requests`)
  - [x] Platform KPIs (`GET /admin/stats`), pending provider requests (`GET /auth/requests`), approve/reject actions (`POST /auth/requests/:id/approve`, `POST /auth/requests/:id/reject`), delete provider (`DELETE /providers/:id`).
- [x] **Admin Live Operations Monitor** (`src/app/admin/live/page.tsx` → `/admin/live`)
  - [x] Real-time order, courier, and booking event stream.
- [x] **Admin Orders Operations Center** (`src/app/admin/orders/page.tsx`, `orders/delivery/page.tsx`, `orders/maintenance/page.tsx`, `OrdersManager.tsx`, `OrderDetailsModal.tsx` → `/admin/orders`)
  - [x] Cursor/page paginated filterable orders (`GET /admin/orders`), order detail (`GET /admin/orders/:id`).
  - [x] God-Mode interventions: force-edit price/items/delivery_fee (`PATCH /admin/orders/:id/force-edit`), reassign courier/provider (`PATCH /admin/orders/:id/reassign` + `GET /admin/couriers/available`), force status override with reason (`PATCH /admin/orders/:id/force-status`), delete order.
- [x] **Admin CRM & User Management** (`src/app/admin/users/page.tsx`, `users/customers`, `users/providers`, `users/couriers`, `users/admins`, `UserManager.tsx` → `/admin/users`)
  - [x] Paginated user search by type/ban status (`GET /admin/users`, `GET /admin/users/:id`).
  - [x] Ban/unban (`PATCH /admin/users/:id/ban`), edit user (`PATCH /admin/users/:id/edit`), force password reset (`POST /admin/users/:id/reset-password`).
- [x] **Admin Finance & Payouts** (`src/app/admin/finance/page.tsx`, `finance/payouts/page.tsx` → `/admin/finance`, `/admin/finance/payouts`)
  - [x] Finance summary (`GET /admin/finance/summary`), provider finance report (`GET /admin/finance/provider/:id`), providers performance (`GET /admin/providers-performance`, `GET /admin/providers-performance/:id/orders`), payouts list & creation (`GET/POST /admin/finance/payouts`).
- [x] **Admin Catalog, Wheel, Zones, Complaints, Audit Log & Settings**
  - [x] Catalog & Categories (`admin/catalog`, `catalog/categories`, `catalog/products`, `catalog/pricing`).
  - [x] Wheel Manager (`src/app/admin/wheel/page.tsx` → `GET/POST/PUT/DELETE /wheel/admin/prizes`).
  - [x] Geographic Zones (`src/app/admin/zones/page.tsx`), Complaints (`src/app/admin/complaints/page.tsx`), Audit Log (`src/app/admin/audit-log/page.tsx` → `GET /admin/audit-logs`), Settings & WhatsApp Integration (`src/app/admin/settings/page.tsx` → `GET /whatsapp/status`, `POST /whatsapp/send-invoice/:orderId`).
- [x] **Production Hardening & QA**
  - [x] Native Push Notifications (FCM / local notifications) + deep linking.
  - [x] Offline network banner & resilient retry UX.
  - [x] Full widget & integration test suite, Android/iOS launcher icons, splash screen, and release signing setup.
