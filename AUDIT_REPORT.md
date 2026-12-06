# Qareeblak Full-Stack Architectural & Migration Audit Report

**Generated:** 2026-12-06  
**Audit Scope:**
- **Active Flutter App:** `Qareeblak_app/` (151 Dart files, Android/iOS configs, `pubspec.yaml` — `flutter analyze` passes with 0 lint errors)
- **Node.js Backend:** `server/` (`index.js`, all routes, controllers, services, repositories, validations, middlewares, `socket/handlers.js`, `config/multer.js`)
- **Next.js Web Frontend:** `src/app/**`, `src/components/**`, `src/lib/**`
- **Legacy Flutter Prototype (`flutter_app/`):** Confirmed to be an abandoned 2024 customer-only prototype (33 files, hardcoded `localhost:5000`, no Provider/Partner/Admin roles, unconfigured Firebase). All active migration belongs solely in `Qareeblak_app/`.

---

## 1. Migration Gap Matrix (Web/Backend vs. Flutter)

| Feature / Flow | Backend / Web Status | Flutter Status (`Qareeblak_app`) | Exact Gaps & Divergences |
|---|---|---|---|
| **Auth: Email/Phone Login, Register + OTP, Partner Login, Join, Complete Phone, Legal** | Full (`server/routes/auth.js`, `src/app/login/**`, `/join`, `/complete-phone`, `/privacy`, `/terms`) | **Done+** (adds Forgot/Reset Password, Guest Login, Logout on `/complete-phone`) | Missing `NOT_FOUND` quick-switch card on `user_login_screen.dart` vs `src/app/login/user/page.tsx:287-302`. |
| **Auth: Google Sign-In / Firebase Auth** | Web live (`AppProvider.tsx:656-672`); Backend `/auth/google-sync` omits `token` in JSON | **Missing / Stubbed** | `auth_controller.dart:151-179` sends `MOCK_TOKEN` in debug & throws hardcoded error in release. Missing `firebase_core`, `firebase_auth`, `google_sign_in` in `pubspec.yaml`. |
| **Push Notifications (FCM / Local)** | Web uses VAPID Web Push (`push.js`); Backend `fcm.service.js:10-30` is stubbed | **Missing / Stubbed** | `push_notification_service.dart:89-162` only pings `/push/vapid-key` and sends `{token, platform}` to Web Push `/push/subscribe`. No `firebase_messaging` / `flutter_local_notifications`. |
| **Home, Explore, Craftsmen, Housing** | Full (`src/app/page.tsx`, `/explore`, `/craftsmen`, `/housing`) | **Partial** | `explore_screen.dart:288` omits dynamic custom backend categories (`explore/page.tsx:188-204`) and never wires `loadMore()`. Maintenance maps to `"صنايعية"` (`category_utils.dart:255`) vs Web `"صيانة"` (`explore/page.tsx:151`). |
| **Provider Storefront (`/provider/:id`) & Booking Modals** | Full (`src/app/provider/[id]/page.tsx`, category modals) | **Partial (Broken API)** | Missing `?addToOrder=` store-mismatch guard (`provider_details_screen.dart:770-776`). Doctor/Maintenance/Playgrounds modals send `appointmentDate` without `Z` (HTTP 400). `BookingModal` sends `serviceId` as `String` (HTTP 400). `PlaygroundsBookingModal` omits fresh provider fetch, `"محجوز من قبلك"`, and past-hour lock today. |
| **Global Cart, InfoCart, Wheel of Fortune** | Full (`cart-modal.tsx`, `wheel/page.tsx`) | **Partial** | Wheel provider-scoped prizes compare raw int vs AES hash (`wheel_models.dart:55-58`) and check `'none'` instead of `'hard_luck'`/`'no_prize'`. Cart lacks 3s auto-redirect to `/track/:id`. |
| **Order Tracking Hub & Detail (`/track`, `/track/:id`)** | Full (`src/app/track/**`) | **Partial** | `track_detail_screen.dart:1285-1290` lacks courier `tel:` call button, Parent Order Summary card, maintenance customer phone card, and `/success.mp3`. Customer reschedule sends local ISO without `Z` (HTTP 400). Live map never receives GPS updates. |
| **Consultation Chat (Customer & Provider)** | Full (`server/routes/chat.js`, `socket/handlers.js`) | **Partial (Broken Upload/Socket)** | Multipart upload omits `contentType` → rejected by `multer` (`chat_repository.dart:130-136`). Typing, online status, and socket offers fail due to backend/Flutter room & key mismatches. |
| **Service Provider Dashboard (`/provider-dashboard`)** | Full (`src/app/provider-dashboard/page.tsx`) | **Partial (Critical Gaps)** | Missing Halan delivery auto-creation/publish & customer notifications on accept/complete (`provider_dashboard_provider.dart:323-362` vs `page.tsx:1261-1378`). Missing multi-order batch creation, audio alerts, `tel:` buttons in `OrderDetailModal`, Recent Orders table on Overview, and `is_active: false` on `__AVAILABILITY__`. Edit guard too strict; revenue sums pending orders. `PUT/PATCH /provider-orders/:id` crash with 500 on obfuscated IDs. |
| **Halan Owner Dashboard (`/partner/owner`)** | Full (`src/app/partner/owner/**`) | **Partial** | Missing Excel (`.xlsx`) exports (`OwnerTeamTab.tsx:276-467`), Orders tab status/driver/manager filters, server pagination, bulk courier assignment, rich detail modal + `edit_history`, Driver availability toggle, Driver tap-to-details, Manager `tel:`. |
| **Halan Supervisor / Manager (`/partner/manager`, `/manager-details/:id`)** | Full (`src/app/partner/manager/**`) | **Partial** | Missing 10s auto-refresh, Home/Logout buttons on Manager dashboard; missing Excel export, Custom Date picker, and `tel:` link in Manager Details. |
| **Halan Courier / Driver (`/partner/driver`, `/driver-details/:id`, `/stats`, `/settings`)** | Full (`src/app/partner/driver/**`, `/stats`, `/settings`) | **Partial (Broken & Rule Violation)** | Hides all assigned orders (obfuscated vs raw ID mismatch). Accept button 403 (`assign-courier` forbidden for couriers). Violates web rule by showing unassigned open-pool orders (`partner_driver_screen.dart:107-110`). Missing background GPS foreground service / WakeLock / 60s expiry timer, quick external order button, sub-orders breakdown, Excel export on driver details, confirm-password on settings. |
| **Halan Orders CRUD (`/partner/orders/**`) & Fleet Map (`/partner/map`, `/tracking/:id`)** | Full (`src/app/partner/orders/**`, `/map`, `/tracking/[id]`) | **Partial (Broken API)** | `EditPartnerOrderScreen` misses `qareeblak` lock, sends `snake_case`, drops `pickup_address`, omits `ProviderSearchDropdown`/item `note`. `updateCourierPricing` sends `items` on Qareeblak orders (HTTP 403). `CreatePartnerOrderScreen` misses courier self-assign mode & `?driverId=` prefill. `PartnerOrderDetailScreen` misses inline item editor, unassigned items card, courier modifications notice. |
| **Super Admin Suite (`/admin/**`)** | Partially mocked on Web; 5 endpoints broken in Backend SQL | **Done+ (Upgraded)** | Flutter replaces Web mocks on Live, Catalog Products, Zones, Finance, Payouts, Settings/WhatsApp. Minor gaps: `AdminOrderDetailsSheet` missing `extra_service` lock; `AdminOrdersScreen` missing 30s auto-refresh, 5 quick-stats, sort; `AdminWheelScreen` missing `max_uses` & crashes on `hard_luck`/`no_prize`; `AdminAuditLogScreen` missing `delete`/`create`/`login` chips; `AdminSettingsScreen` IP firewall & `AdminCatalogScreen` pricing save are client-only mocks. |
| **Dev/Observability (`/partner/debug-assignments`, Sentry)** | Web has Sentry (`instrumentation.ts`) & debug pages | **Missing** | No Crashlytics/Sentry SDK in Flutter. |

---

## 2. Critical & High-Severity Bugs

### CRITICAL
1. **Backend — PostgreSQL Reserved Keyword `do` Alias Breaks 5 Admin Endpoints:** `server/repositories/admin.repository.js:403,540` (`LEFT JOIN delivery_orders do`, `FROM delivery_orders do`). Breaks `GET /admin/orders/:id`, `PATCH /admin/orders/:id/{force-edit,reassign,force-status}`, `GET /admin/couriers/available`.
2. **Backend — `GET /api/admin/couriers/available` Guaranteed 500 Crash:** `server/repositories/admin.repository.js:548` returns `{ couriers }` object; `server/controllers/admin.controller.js:116-117` calls `couriers.map(...)`.
3. **Backend — `POST /api/admin/finance/payouts` SQL `FOR UPDATE` Aggregate Error + `"undefined"` Provider IDs:** `server/repositories/admin.repository.js:324-329` (`SUM(...) FOR UPDATE`), `:230-234` (missing `provider_id`), `server/controllers/admin.controller.js:148,183-202` (encodes `undefined` and skips `decodeEntityId`).
4. **Backend — Bcrypt Password Hash Leaked on 3 Endpoints:** `server/middleware/auth.js:51` + `server/utils/obfuscate.js:78-85` (`GET /api/auth/me`); `server/services/auth.service.js:358,400` (`PUT /api/auth/profile`); `server/repositories/halan_user.repository.js:64` + `server/controllers/halan_user.controller.js:164-168` (`PUT /api/halan/users/:id`).
5. **Backend — Hardcoded JWT Secret & Missing Authz on `/api/halan/users/*`:** `server/routes/halan-users.js:12-25` (`'halan-secret-key-2026'`, no role/ban/token_version check).
6. **Backend — Unauthenticated Order Enumeration & Accountless Cancel/Item-Tampering Chain:** `server/controllers/delivery.controller.js:99-395` (`POST /halan/orders/customer-orders`, `GET /halan/orders/track/:id` accepting raw ints) + `server/routes/halan-orders.js:20-25` (`customer-cancel`, `customer-remove-item`, `customer-add-items-bulk`).
7. **Backend — Critical IDORs & Socket Privacy Leaks:**
   - `server/routes/provider-orders.js:207-476` (no provider ownership check).
   - `server/controllers/delivery.controller.js:620-641` (couriers can soft-delete orders).
   - `server/routes/notifications.js:152-171,218` (any user can spam notifications; global `io.emit('new-notification')`).
   - `server/socket/handlers.js:81-497` (no role/ownership auth on any socket handler).
   - `server/controllers/booking.controller.js:108-133` (client-trusted `price` on `POST /bookings`).
8. **Backend — BullMQ Outbox Poller & Booking Side-Effects Dead Code:** `server/utils/outbox-poller.js:2` & `server/services/booking.service.js:8` bind `maintenanceQueue = null` at require-time before `queues.js:266-267` initializes it. `outbox-poller.js:25-34` lacks transaction around `FOR UPDATE SKIP LOCKED`.
9. **Backend — Production Stack Trace Leakage & Destructive Unauthenticated Debug Migration:** `server/middleware/errorHandler.js:38-42`; `server/routes/debug-auth.js:103-137` (`DROP TABLE chat_messages, consultations CASCADE`).
10. **Backend — Missing `orders` Table, TDZ Crash, Zod v4 `.errors` Crash & Wrong `createNotification` Signature:**
    - `server/socket/handlers.js:210-214` & `server/controllers/provider.controller.js:48-58` query non-existent `orders`.
    - `server/utils/parent-sync.js:177` reads `currentDeliveryStatus` before `:187` declaration.
    - `server/validations/wheel.validation.js:25` calls `.errors.map(...)` on Zod v4.
    - `server/routes/notifications.js:176` (5 args) called with 6 args at 8 sites (`auth.controller.js:80`, `chat.service.js:82,208`, `delivery.service.js:207,340,619,752`, `wheel.service.js:79` + missing `logger`).
11. **Flutter — Halan Partner Sessions Auto-Logged Out on Non-`/halan` Requests:** `Qareeblak_app/lib/core/network/dio_client.dart:67-79`.
12. **Flutter — Admin Session Verification Always `false`:** `Qareeblak_app/lib/features/admin/data/admin_repository.dart:87-99`; rejects `partner_owner` at `:65,96` & `admin_security_gate_provider.dart:77`.
13. **Flutter — Systemic `socket.off(event)` Global Listener Destruction:** `Qareeblak_app/lib/core/network/socket_service.dart:174-180`.
14. **Flutter — Synchronous Sheet/Row `TextEditingController.dispose()` Crashes:** `customer_consultation_chat_screen.dart:200-285`, `owner_team_tab.dart:39-164`, `quote_builder_sheet.dart:350-355`, `provider_order_modal.dart:215-219`, `admin_order_details_sheet.dart:676-681`, `create_partner_order_screen.dart:349-354`, `edit_partner_order_screen.dart:421-427`.
15. **Flutter — iOS Privacy Keys Missing & Android Missing Background Location/Camera/RTL:** `ios/Runner/Info.plist:1-70`; `android/app/src/main/AndroidManifest.xml:1-47`.
16. **Flutter — Admin Wheel Editor Assertion Crash on `hard_luck`/`no_prize`:** `admin_wheel_screen.dart:339-359`.

### HIGH
17. **Refresh Token & Google Auth Mobile Broken:** `auth.controller.js:59-101,215-239`; `dio_client.dart:90-100,155-176,255`.
18. **Backend Security Hardening Defects:** `halan_auth.controller.js:8,120-124` (`100y` TTL, missing `v`, secret mismatch); `whatsapp.js:274-297` & `index.js:185-202` (CSRF blocks webhook, spoofable IP, mutated HMAC); `xss.js:7-25` (mutates passwords); `admin.controller.js:87-94` & `auth.service.js:389-398` (missing cache/token invalidation); `security.js:19-41` (Redis rate limit falls back to MemoryStore); `delivery.js:88-90` & `halan_product.repository.js:15-29` (DDL per request); `delivery.repository.js:744,835` (`provider_id` omitted); `index.js:233` (`GET`-only `/api/debug/*` block); `auth.service.js:533-536` (`googleSync` allows banned/partner takeover); `obfuscate.js:3` (dev salt in prod).
19. **Flutter Unsafe `BuildContext` Across Modal Pop & Unprotected `ImagePicker`:** `customer_consultation_chat_screen.dart:169`, `provider_consultation_chat_screen.dart:153`, `partner_settings_screen.dart:98-107`, `service_editor_sheet.dart:117-125`, `notifications_sheet.dart:211-217`, `cart_modal.dart:83-104`, `extra_service_modal.dart:86-89`, all 4 booking modals, `admin_shell_scaffold.dart:709-722`.
20. **Flutter Unhandled Async Exceptions & Unsafe Casts:** `dio_client.dart:191-193`, `main.dart:10-12`, `discovery_providers.dart:191-214`, `admin_settings_screen.dart:69-77`, `admin_security_gate_provider.dart:128-131`, `courier_tracking_provider.dart:224`, `track_detail_screen.dart:237-248`, `app_router.dart:295`, `auth_session_provider.dart:243-252`, `auth_repository.dart:222`, `admin_payouts_screen.dart:73`.
21. **Flutter Undisposed Resources & `build()` Side Effects:** 3 `MapController`s (`single_driver_tracking_screen.dart:34`, `drivers_map_widget.dart:33`, `partner_driver_screen.dart:32`); `routerRefreshListenable` (`auth_session_provider.dart:77`); `refreshDio`/`dio` (`dio_client.dart:224-230,291`); `build()` side effects (`provider_dashboard_screen.dart:56-70`, `track_detail_screen.dart:105-135`, `admin_shell_scaffold.dart:100-121`, `profile_screen.dart:60-79`).
22. **Flutter Supervisor Isolation Bypass on Error:** `drivers_map_widget.dart:70-80`.
23. **Flutter Navigation, Role Guards & Deep-Link Bugs:** `notification_model.dart:49-65`; `app_router.dart:90-147`; `push_notification_service.dart:12-17`.

### MEDIUM & LOW
24. Watching entire `authSessionProvider` instead of `.select(...)` (`courier_tracking_provider.dart:157`, `notifications_provider.dart:48`, `partner_owner_provider.dart:93`, `provider_dashboard_provider.dart:129`, `profile_controller.dart:55`) + shared `_disposed` race.
25. Backwards RTL chat bubble tails (`customer_consultation_chat_screen.dart:799-811`, `provider_consultation_chat_screen.dart:439-451`) & hardcoded `left`/`right` in 19+ files.
26. `RenderFlex` overflow risks (`notifications_sheet.dart:78-119`, `pharmacy_provider_layout.dart:437`, `explore_screen.dart:516`, `home_screen.dart:362-367`, playground slot grids) & `ExploreScreen._indexProviders()` per-frame rebuild.
27. Native launcher icons/splash placeholders, Android release signing fallback & missing ProGuard, 3 divergent Bundle IDs, `pubspec.yaml` preview packages & `intl: any`.
28. Hardcoded English strings & raw `$e` user messages; duplicate backend routes (`routes/delivery.js`, `routes/halan-orders.js`) & shadowed repository/service methods (`delivery.service.js:92,212`, `booking.repository.js:229,538`, `delivery.repository.js:690,833`).

---

## 3. API & Socket.io Contract Mismatches Summary

- **HTTP Mismatches:** Modal UTC `.datetime()` (`doctor_booking_modal.dart`, `maintenance_booking_modal.dart`, `playgrounds_booking_modal.dart`, `tracking_repository.dart:121`); `BookingModal` `serviceId` `String` vs `int`; Halan `courierId` filter 500 + raw-vs-hash match hiding Driver orders; Driver `assign-courier` 403; `courier-pricing` sending `items` on Qareeblak orders (403); `provider-orders` raw ID 500; Provider calling `GET /halan/orders/:id` (403); Chat image missing `contentType` rejected by `multer`; `AdminRepository.verifyCurrentAdminSession` top-level `/auth/me`; `admin/orders/:id/reassign` obfuscated string vs int; `WhatsAppStatusModel` nested `status`; `AdminPayoutModel` `payout_method`/`reference_number`; 5 broken paginated endpoints (`providers`, `admin/users`, `admin/audit-logs`, `admin/orders`, `halan/orders`); Push subscribe/unsubscribe payload schema; `GET /halan/auth/me` missing columns.
- **Socket.io Mismatches:** `new-notification` global broadcast & raw-vs-hash `userId` drop; `user-join` hash vs numeric room; `user-deleted`/`new_booking`/`order-updated` ID comparisons; courier GPS missing `orderId` + customer not joining `driver-*`; `socket/handlers.js` emitting to raw `consultationId` instead of `chat-<id>`; `pharmacist-status` payload mismatch; `typing`/`send_service_offer`/`accept_service_offer` payload & missing `orders` table; `driver-logout` missing `decodeEntityId`; dead `admin_room`/`admin` rooms; reconnection capped at 5 attempts without room re-join.

---

## 4. Dead Code, Stubs & Hardcoded Values

- `Qareeblak_app/lib/features/auth/presentation/auth_controller.dart:151-179` & `auth_repository.dart:138-149` (mock Google Sign-In).
- `Qareeblak_app/lib/core/notifications/push_notification_service.dart:89-162` & `server/services/fcm.service.js:10-30` (stubbed Push/FCM).
- `Qareeblak_app/lib/features/admin/presentation/settings/admin_settings_screen.dart:28,341-365` (hardcoded mock IPs + client-only firewall).
- `Qareeblak_app/lib/features/admin/presentation/catalog/admin_catalog_screen.dart:333-343` (fake pricing save toast).
- `Qareeblak_app/lib/features/explore/domain/category_utils.dart:495-623` (8 hardcoded Unsplash mock craftsmen/housing items).
- `server/routes/halan-users.js:12` (`'halan-secret-key-2026'`), `server/utils/obfuscate.js:3` (`'qareeblak-secret-salt'`), `server/routes/whatsapp.js:274` (`'4.251.193.65'`).
- Unused backend modules (`middleware/audit.js`, `middleware/validation.js`, dead `maintenanceQueue` destructuring in `outbox-poller.js` & `booking.service.js`).
- Legacy `flutter_app/` directory.

---

## 5. Action Plan Checklist

### Phase 1A: Backend (`server/`) Critical Security, SQL & Runtime Crash Fixes
- [x] **1A.1** Fix PostgreSQL reserved keyword `do` table alias → `dord` in `server/repositories/admin.repository.js` (`getOrderWithDetails` & `getAvailableCouriers`) and unwrap `{ couriers }` properly in `server/controllers/admin.controller.js`.
- [x] **1A.2** Fix `POST /api/admin/finance/payouts` (`SUM(...) FOR UPDATE` → row-level `FOR UPDATE` + sum in JS), add `p.id AS provider_id` in `getProvidersPerformance`, and decode obfuscated `providerId` in `admin.controller.js`.
- [x] **1A.3** Eliminate bcrypt `password` hash leaks across `middleware/auth.js`, `utils/obfuscate.js`, `services/auth.service.js` (`PUT /auth/profile`), and `controllers/halan_user.controller.js` (`PUT /halan/users/:id`); enforce `token_version` & cache invalidation on `banUser` and password updates; block banned/partner accounts from `googleSync`; enforce `optionalAuth` revocation check and fail-closed production obfuscation salt.
- [x] **1A.4** Replace insecure `authenticatePartner` (`'halan-secret-key-2026'`) in `server/routes/halan-users.js` with shared `verifyToken` + `isPartnerOrAdmin`; align Halan JWT secret (`JWT_ACCESS_SECRET || JWT_SECRET`), finite TTL (`30d`), and `token_version` claim in `halan_auth.controller.js`; enable `'admin'` role checks in `halan_user.controller.js`.
- [x] **1A.5** Close IDOR & tampering flaws: enforce provider ownership in `routes/provider-orders.js`; rate-limit & enforce ownership checks on integer/registered-user tracking & cancel/item mutations in `routes/halan-orders.js` & `controllers/delivery.controller.js`; restrict `DELETE /halan/orders/:id` away from couriers; verify authoritative service prices in `booking.controller.js:createLegacyBooking`; replace non-existent `orders` query with `bookings` in `provider.controller.js:addReview`.
- [x] **1A.6** Fix Socket.io & Notification security/signatures: enforce ownership/role checks and bind `socket.user.id` in `server/socket/handlers.js`; fix `chat-<id>` room prefix & broken `INSERT INTO orders` in `handlers.js`; guard `POST /api/notifications`, target `new-notification` to `user-<id>` room instead of global `io.emit`, and fix all 8 wrong `createNotification` calls + missing `logger` import in `wheel.service.js`.
- [x] **1A.7** Fix critical runtime/worker/validation/webhook/DDL bugs: `parent-sync.js` TDZ crash; lazy `queues.maintenanceQueue` lookup & transaction wrapping in `outbox-poller.js` and `booking.service.js`; hide stack traces in `errorHandler.js`; Zod v4 `.issues` compatibility across `server/validations/*.js`; exempt `/whatsapp/webhook` & `/halan/delivery` from CSRF and block all `/api/debug` methods in prod + guard `GET /debug/run-migration`; fix `xss.js` password corruption & raw-body WhatsApp HMAC verification (remove spoofable IP bypass); make `security.js` rate limiter use Redis dynamically after connect + remove duplicate `globalLimiter`; memoize per-request DDL in `delivery.js` & `halan_product.repository.js`; include `provider_id` in `delivery.repository.js:getLinkedBookings`.

### Phase 1B: Flutter (`Qareeblak_app/`) Critical Crash, Lifecycle & Platform Fixes
- [x] **1B.1** Refactor `SocketService.off` to remove only the specific handler (with optional tag/callback tracking), support reconnection room re-join and infinite/backoff retries.
- [x] **1B.2** Move `TextEditingController`s into dedicated `StatefulWidget`s for sheets (`customer_consultation_chat_screen.dart`, `owner_team_tab.dart`) and defer controller/`FocusNode` disposal safely in the 5 dynamic-row editors.
- [x] **1B.3** Dispose all leaked `MapController`s, `routerRefreshListenable`, and `Dio` instances; eliminate controller/timer/mutation side effects from `build()` (`provider_dashboard_screen.dart`, `track_detail_screen.dart`, `admin_shell_scaffold.dart`, `profile_screen.dart` stale user bug).
- [x] **1B.4** Guard all `ImagePicker` / `readAsBytes`, `Uri.decodeComponent`, unawaited futures, unsafe type casts, and modal pop-then-push `BuildContext` usages; add friendly Arabic error states where `catch (_) {}` swallowed errors.
- [x] **1B.5** Fix `AdminWheelScreen` dropdown crash on `hard_luck`/`no_prize` and `drivers_map_widget.dart` error-fallback supervisor isolation bypass.
- [x] **1B.6** Add mandatory iOS `Info.plist` privacy usage keys, URL schemes & Arabic display name, and add Android `CAMERA`, `ACCESS_BACKGROUND_LOCATION`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `READ_EXTERNAL_STORAGE`, and `android:supportsRtl="true"`.

### Phase 2: Backend ↔ Flutter API & Socket.io Contract Fixes
- [x] **2.1** Fix Auth & Token contract: attach `halan_token` to all protected endpoints in `DioClient`; return JSON `refreshToken` on login/register/guest and support body `refreshToken` on `/auth/refresh`; return JWT `token` + obfuscated `user` on `/auth/google-sync` & `updateProfile`; persist refreshed `halan_token`; stop appending duplicate `csrfToken` cookie headers; fix `AdminRepository.verifyCurrentAdminSession` and `partner_owner` gate.
- [x] **2.2** Fix Booking, Reschedule & Chat Upload contracts: send UTC `.toUtc().toIso8601String()` on Doctor/Maintenance/Playgrounds modals & customer reschedule; send `int` `serviceId` in `BookingModal`; attach explicit `MediaType` on `ChatRepository` image uploads.
- [x] **2.3** Fix Provider & Halan Order API contracts: decode obfuscated IDs in `provider-orders.js`, `GET /halan/orders?courierId=`, `GET /halan/users/sessions?courierId=`, and `whatsapp.js`; allow providers to inspect linked Halan order items cleanly; fix `HalanOrderModel.courierId` & `price`; switch Driver Accept to `PATCH /status`; fix `EditPartnerOrderScreen` `camelCase` payload, `pickup_address` support, `qareeblak` lock, and stop sending `items` to `updateCourierPricing` on Qareeblak orders.
- [x] **2.4** Fix Admin Models & Pagination across all 5 endpoints: fix `AdminPayoutModel` (`payout_method`/`reference_number`), `WhatsAppStatusModel` nested `status`, `PATCH /admin/orders/:id/reassign` obfuscated ID handling, `WheelPrizeModel` provider ID match & `hard_luck`/`no_prize`, and server pagination (`providers`, `admin/users`, `admin/audit-logs`, `admin/orders`, `halan/orders`).
- [x] **2.5** Unify Socket.io contracts: align `new-notification` room & ID matching, `user-join`/`user-deleted`/`new_booking`/`order-updated` ID normalization, courier `orderId` GPS emission + customer `driver-*` tracking room, `pharmacist-status`, `typing`, `send_service_offer`/`accept_service_offer`, and `driver-logout` ID decoding.

### Phase 3: Missing Features & Business Parity Migration
- [x] **3.1** Integrate real Firebase Google Sign-In (`firebase_core`, `firebase_auth`, `google_sign_in`) and remove mock debug auth fallback.
- [x] **3.2** Implement real OS Push Notifications (`firebase_messaging`, `flutter_local_notifications`, backend `/api/push/fcm-token` + active `FCMService`).
- [x] **3.3** Complete Service Provider parity: auto-create/publish Halan delivery orders & notify customers on accept/complete; support multi-order batch creation; allow editing `pending`/`confirmed` orders; align revenue calculation + add Recent Orders table; pass `is_active: false` on `__AVAILABILITY__`; add `tel:` call buttons in `OrderDetailModal`.
- [x] **3.4** Complete Halan Partner parity: enforce web rule hiding unassigned open-pool orders from `PartnerDriverScreen` + add quick external order CTA, sub-orders breakdown & background GPS/WakeLock/60s timer; add Owner Orders filters/pagination/bulk assign/edit-history modal, Driver availability toggle & drill-down; add Excel (`.xlsx`) exports; add `CreatePartnerOrderScreen` courier self-assign & prefill; add inline item editing & unassigned items on `PartnerOrderDetailScreen`.
- [x] **3.5** Complete Customer, Router & Admin parity: add `?addToOrder=` store-mismatch guard, Explore dynamic categories + `loadMore()`, Track Detail `tel:` call button & parent summary, role-aware notification deep-links & validated push routes, complete router role guards, `AdminOrderDetailsSheet` `extra_service` lock, `AdminWheelScreen` `max_uses`, and wire or remove fake Admin IP firewall / Pricing mock controls.

### Phase 4: UI/RTL Polish, Performance & Release Hardening
- [x] **4.1** Replace all hardcoded LTR `BorderRadius.only`, `EdgeInsets.only(left:/right:)`, `Positioned(left:/right:)`, and non-directional alignments with `Directional` equivalents (including backwards chat bubble tails).
- [x] **4.2** Resolve `RenderFlex` overflows (`notifications_sheet`, `pharmacy_provider_layout`, `explore_screen`, `home_screen`, playground grids) and memoize `ExploreScreen._indexProviders()`.
- [x] **4.3** Scope `authSessionProvider` watchers via `.select(...)` across providers and eliminate shared `_disposed` async races.
- [x] **4.4** Translate remaining English UI strings, replace raw `$e` errors, gate/remove Unsplash mock data, generate native Android/iOS launcher icons & splash screens from `assets/images/logo.png`, unify Bundle IDs, enable R8/ProGuard & strict release signing, and integrate Sentry/Crashlytics.
