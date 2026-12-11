# Qareeblak Backend API & Real-Time Contract

> Authoritative contract derived from `server/index.js`, `server/routes/*`, `server/middleware/*`, `server/socket/handlers.js`, `src/lib/api.ts`, and `src/lib/admin-api.ts`.

---

## 1. Base URLs & Network Configuration

| Environment | REST Base URL | Socket.io URL |
|---|---|---|
| **Production** | `https://api.qareeblak.com/api` | `https://api.qareeblak.com` |
| **Android Emulator (Local)** | `http://10.0.2.2:5000/api` | `http://10.0.2.2:5000` |
| **Windows / iOS / Web (Local)** | `http://localhost:5000/api` | `http://localhost:5000` |

- **Timeouts:** `30s` connect timeout, `60s` receive/send timeout (`src/lib/api.ts` uses `60000ms` across endpoints including image uploads and checkout).
- **Retries:** Idempotent `GET` requests retry up to 1 additional time (2 attempts total) after `500ms` on timeout.

---

## 2. Authentication, Dual Tokens, Cookies, CSRF & `token_version`

### 2.1 Dual Token Systems
1. **Standard Qareeblak JWT (`qareeblak_token`)** — Customer, Service Provider, Admin
   - **Access Token:** `15m` expiry (`JWT_ACCESS_SECRET`), claims: `{ id, email, type, isGuest, v: token_version }`.
   - **Refresh Token:** `7d` expiry (`JWT_REFRESH_SECRET`), claims: `{ id, email, type: 'refresh', v: token_version }`.
   - Issued by `/auth/login`, `/auth/register`, `/auth/guest-login`, `/auth/google-sync` (via body `token` + `Set-Cookie: accessToken`, `refreshToken`, `csrfToken`).
   - **Mobile Cookie Bridge (CRITICAL):** `POST /api/auth/refresh` reads `req.cookies.refreshToken` (NOT the JSON body). The mobile `Dio` client MUST extract `refreshToken` and `csrfToken` from `Set-Cookie` response headers, persist them in `FlutterSecureStorage`, and send `Cookie: refreshToken=<val>` on `POST /api/auth/refresh`.
2. **Halan Partner JWT (`halan_token`)** — Partner Owner, Supervisor, Courier
   - Issued by `POST /api/halan/auth/login` (`100y` expiry, signed with `JWT_SECRET`), claims: `{ id, role, username }`.
   - Note: `halan_auth.controller.js` returns obfuscated user IDs via `encodeEntityId('user', id)`.

### 2.2 Authorization & CSRF Rules (`server/middleware/security.js` & `auth.js`)
- **Public Auth Endpoints (DO NOT attach `Authorization` header):**
  `POST /auth/login`, `POST /auth/register`, `POST /auth/guest-login`, `POST /auth/google-sync`, `POST /halan/auth/login`.
- **Bearer Auth Bypasses CSRF:**
  `csrfProtection` skips double-submit validation whenever `Authorization: Bearer <token>` is present.
- **Endpoints Requiring CSRF if No Bearer Token:**
  When making state-changing requests (`POST/PUT/PATCH/DELETE`) without a Bearer header (except `excludedPaths` in `server/index.js`), send both `Cookie: csrfToken=<val>` and `x-csrf-token: <val>`.
- **Token Selection Priority (mirrors `getAuthToken` in `src/lib/api.ts`):**
  - Endpoints matching `/halan`, `/admin`, `/providers`, or `/auth/provider`: prefer `qareeblak_token`, fall back to `halan_token`.
  - All other protected endpoints: use `qareeblak_token`.

### 2.3 Revocation, Bans & Rate Limits
- **`token_version` Revocation:** `verifyToken` and `verifySocketToken` compare `decoded.v !== user.token_version`. Password reset increments `token_version`, immediately invalidating all older JWTs (`401`).
- **Banned Users:** `is_banned === true` immediately rejects with `403`.
- **DB Circuit Breaker:** Returns `503 Service Unavailable` when Postgres protection trips.
- **Rate Limiters (`server/middleware/security.js`):**
  - `publicLimiter`: 1500 req / 5 min (IP)
  - `authLimiter`: 20 req / 15 min (IP)
  - `guestLoginLimiter`: 3 req / 1 hour (IP)
  - `checkoutLimiter`: 5 req / 1 min (User/IP)
  - `orderLimiter`: 5 req / 1 min (User/IP)
  - `chatLimiter`: 15 req / 1 min (User/IP, non-GET)

---

## 3. REST Endpoints Reference

### 3.1 Health (`/api/health`)
| Method | Path | Auth | Notes |
|---|---|---|---|
| `GET` | `/api/health` | Public | Returns `{ uptime, message, timestamp, checks: { database, redis, queue, halanUsers } }` (`200` or `503`) |

### 3.2 Authentication & Onboarding (`/api/auth`)
| Method | Path | Auth | Request Body / Params | Response |
|---|---|---|---|---|
| `POST` | `/api/auth/send-register-otp` | Public | `{ email }` | `{ success, message }` |
| `POST` | `/api/auth/register` | Public | `{ name, email, phone, password, otp?, userType? }` (forces `customer`) | `201 { success, message, token, user }` |
| `POST` | `/api/auth/login` | Public | `{ identifier?, email?, password }` | `{ success, message, token, user }` |
| `POST` | `/api/auth/guest-login` | Public | `{}` | `{ success, message, token, user }` (`isGuest: true`) |
| `POST` | `/api/auth/provider-request` | Public | `{ name, email, password, phone, category, location }` | `201 { message, status: 'pending' }` |
| `POST` | `/api/auth/forgot-password` | Public | `{ email }` | `{ success, message }` |
| `POST` | `/api/auth/reset-password` | Public | `{ token, newPassword }` | `{ success, message }` (revokes sessions) |
| `POST` | `/api/auth/google-sync` | Public | `{ name?, email, googleUid?, avatar?, firebaseIdToken?, isDevMock? }` | `{ success, message, user, phoneRequired }` (+ cookies) |
| `POST` | `/api/auth/refresh` | Cookie `refreshToken` or JSON body | `{ refreshToken? }` (cookie or body) | `{ success, token, accessToken, refreshToken }` |
| `POST` | `/api/auth/logout` | Optional | Empty body | Clears auth cookies `{ success, message }` |
| `GET` | `/api/auth/me` | Bearer (`verifyToken`) | — | Obfuscated user object |
| `PUT` | `/api/auth/profile` | Bearer (`verifyToken`) | `{ name?, phone?, avatar?, cover_photo?, coverImage?, category?, location?, oldPassword?, newPassword? }` | `{ success, message, user }` |
| `GET` | `/api/auth/requests` | Admin (`isAdmin`) | — | `ProviderRequest[]` |
| `POST` | `/api/auth/requests/:id/approve` | Admin (`isAdmin`) | — | `{ message }` |
| `POST` | `/api/auth/requests/:id/reject` | Admin (`isAdmin`) | — | `{ message }` |

### 3.3 Providers & Services (`/api/providers`, `/api/services`)
| Method | Path | Auth | Request / Query | Response |
|---|---|---|---|---|
| `GET` | `/api/providers` | Public (cached 300s) | `?lastId=&limit=20` | `Provider[]` or `{ providers, ... }` |
| `GET` | `/api/providers/search` | Public (cached 300s) | `?q=&type=` | `[{ id, name, category, phone }]` |
| `GET` | `/api/providers/:id` | Public (cached 180s) | — | Full `Provider` with `services`, `reviewsList` |
| `GET` | `/api/providers/by-email/:email` | Public | — | `Provider` |
| `POST` | `/api/providers/:id/reviews` | Bearer (`verifyToken`) | `{ userName?, rating (1..5), comment? }` (requires prior order) | `201 { message }` |
| `PUT` | `/api/providers/profile` | Provider / Admin | `{ providerId?, ... }` | `{ success, message }` |
| `PUT` | `/api/providers/status` | Provider / Admin | `{ isOnline: bool }` | `{ success, message, isOnline }` |
| `DELETE` | `/api/providers/:id` | Admin | — | `{ message }` |
| `GET` | `/api/services/provider/:providerId` | Public (cached 180s) | — | `Service[]` with `offer` |
| `POST` | `/api/services` | Provider / Admin | `{ providerId?, name, description?, price, image?, offer? }` | `201 { success, message, id }` |
| `PUT` | `/api/services/:id` | Provider / Admin | Partial service fields | `{ success, message }` |
| `DELETE` | `/api/services/:id` | Provider / Admin | — | `{ success, message }` |

### 3.4 Bookings & Provider-Initiated Orders (`/api/bookings`, `/api/provider-orders`)
| Method | Path | Auth | Request / Query | Response |
|---|---|---|---|---|
| `GET` | `/api/bookings` | Admin | `?lastId=&limit=50` | `{ bookings, pagination: { nextLastId, limit, hasMore } }` |
| `POST` | `/api/bookings/checkout` | Bearer | `{ userId?, items, addressInfo?: { area, details?, phone }, userPrizeId?, promoCode?, useWallet? }` (optional `idempotency-key` header) | `201 { success, parentId, bookingIds, trackingCode, encryptedParentId }` |
| `POST` | `/api/bookings` | Bearer | Legacy `{ providerId, serviceId?, userName, serviceName, providerName, price, details?, items?, bundleId?, appointmentDate?, appointmentType? }` | Created booking response |
| `GET` | `/api/bookings/provider/:providerId` | Bearer (IDOR checked) | `?page=1&limit=20&lastId=` | `{ bookings, pagination }` |
| `GET` | `/api/bookings/user/:userId` | Bearer (IDOR checked) | `?page=1&limit=20&lastId=` | `{ bookings, pagination }` |
| `GET` | `/api/bookings/:id` | Bearer | — | Booking object |
| `PATCH` | `/api/bookings/:id/status` | Bearer | `{ status: 'pending'\|'pending_appointment'\|'confirmed'\|'completed'\|'cancelled'\|'rejected', price? }` | Updated status |
| `PATCH` | `/api/bookings/:id/reschedule` | Bearer | `{ newDate (ISO), updatedBy: 'customer'\|'provider' }` | Updated appointment |
| `PATCH` | `/api/bookings/:id/accept-appointment` | Bearer | `{ acceptedBy?: 'customer'\|'provider' }` | Confirmed appointment |
| `POST` | `/api/bookings/:id/reorder` | Bearer | — | Reordered booking |
| `POST` | `/api/provider-orders` | Provider / Admin | `{ items: [{ name, price, quantity }], customerPhone?, deliveryAddress? }` | `201 { success, id, deliveryOrderId, message }` |
| `PUT` | `/api/provider-orders/:id` | Provider / Admin | `{ items, customerPhone?, deliveryAddress? }` | `{ success, message }` |
| `PATCH` | `/api/provider-orders/:id/status` | Provider / Admin | `{ status: 'preparing' \| 'ready' }` | `{ success, message, status, deliveryStatus }` |

### 3.5 Public Extra Services (`/api/delivery`, `/api/extra-services`)
| Method | Path | Auth | Request Body | Response |
|---|---|---|---|---|
| `POST` | `/api/delivery/orders` (aliases: `/api/delivery`, `/api/extra-services/orders`, `/api/extra-services`) | Public (Rate-limited) | `{ customer_name, customer_phone, delivery_address, pickup_address?, order_type?, source?, delivery_fee?, notes?, items: [{ name_ar, quantity, unit_price, total_price, notes?, extra_service_type: 'utility'\|'ride'\|'parcel', utility_type?: 'electricity'\|'water'\|'gas', amount_specified?, charge_amount? }] }` | `201 { success, id, message }` |

### 3.6 Halan Partner Suite (`/api/halan/*`)
| Method | Path | Auth | Request / Query | Response |
|---|---|---|---|---|
| `POST` | `/api/halan/auth/login` | Public | `{ identifier, password }` | `{ success, data: { user, token } }` |
| `GET` | `/api/halan/auth/me` | Bearer (`verifyToken`) | — | `{ success, data: user }` |
| `POST` | `/api/halan/auth/register` | Bearer (Owner / Admin) | `{ name, username, email?, phone?, password, role: 'supervisor'\|'courier', supervisorId? }` | `201 { success, message, userId }` |
| `GET` | `/api/halan/users` | Partner JWT | `?role=&supervisorId=` | `{ success, data: users[] }` |
| `GET` | `/api/halan/users/sessions` | Partner JWT | — | Daily courier sessions |
| `GET` | `/api/halan/users/:id` | Partner JWT | — | `{ success, data: user }` |
| `POST` | `/api/halan/users/assign` | Partner Owner | `{ userId, supervisorId, action: 'add'\|'remove' }` | `{ success, message }` |
| `PATCH` | `/api/halan/users/:id/availability` | Self / Admin | `{ isAvailable: bool }` | `{ success, message }` |
| `PATCH` | `/api/halan/users/:id/courier-status` | Self / Admin | `{ courierStatus: string }` | `{ success, message, courierStatus }` |
| `PUT` | `/api/halan/users/:id` | Self / Admin | `{ name_ar?, username?, email?, phone?, avatar?, oldPassword?, newPassword?, cash_number?, instapay_account? }` | `{ success, ... }` |
| `POST` | `/api/halan/users/start-session` | Partner JWT | — | Starts daily session |
| `DELETE` | `/api/halan/users/:id` | Partner Owner / Admin | — | Deletes partner member |
| `GET` | `/api/halan/products` | Partner / Admin | — | `{ success, data: products[] }` |
| `POST` | `/api/halan/products` | Owner / Admin | `{ name }` | `{ success, data: product }` |
| `DELETE` | `/api/halan/products/:id` | Owner / Admin | — | `{ success, message }` |

**Halan Delivery Orders (`/api/halan/orders` & `/api/halan/delivery`):**
| Method | Path | Auth | Request / Query | Response |
|---|---|---|---|---|
| `GET` | `/api/halan/orders/track/by-code/:code` | Public | — | `{ success, order }` |
| `POST` | `/api/halan/orders/customer-orders` | Public | `{ phone?, userId? }` | `{ success, orders }` |
| `GET` | `/api/halan/orders/track/:id` | Public | — | `{ success, order }` |
| `POST` | `/api/halan/orders/:id/customer-cancel` | Public | Customer identity payload | `{ success, message }` |
| `POST` | `/api/halan/orders/:id/customer-remove-item` | Public | Item removal payload | `{ success, order }` |
| `POST` | `/api/halan/orders/:id/customer-add-items-bulk` | Public | `{ items, providerId? }` | `{ success, items }` |
| `GET` | `/api/halan/orders` | Partner / Admin | Role-filtered | `{ success, data: Order[] }` |
| `GET` | `/api/halan/orders/courier/history` | Partner / Admin | `?period=today\|week\|month\|custom&customDate=` | `{ success, data: Order[] }` |
| `GET` | `/api/halan/orders/:id` | Partner / Admin | — | `{ success, data: Order }` |
| `POST` | `/api/halan/orders` | Partner / Admin | `{ customerName, customerPhone, pickupAddress?, deliveryAddress, courierId?, autoAssign?, notes?, deliveryFee?, items?, products?, source?, orderType? }` | `201 { success, data }` |
| `PUT` | `/api/halan/orders/:id` | Partner / Admin | Partial delivery order fields | `{ success, data }` |
| `POST` | `/api/halan/orders/:id/auto-assign` | Partner / Admin | — | `{ success, ... }` |
| `POST` | `/api/halan/orders/:id/publish` | Partner / Admin | — | `{ success, ... }` |
| `PATCH` | `/api/halan/orders/:id/assign-courier` | Partner / Admin | `{ courierId \| courier_id, notes? }` | `{ success, ... }` |
| `PATCH` | `/api/halan/orders/:id/courier-pricing` | Partner / Admin | `{ deliveryFee, notes?, items? }` | `{ success, ... }` |
| `PATCH` | `/api/halan/orders/:id/meta` | Owner / Admin | `{ supervisor_id?, source?: 'qareeblak'\|'manual'\|'whatsapp'\|'maintenance' }` | `{ success, ... }` |
| `PATCH` | `/api/halan/orders/:id/status` | Partner / Admin | `{ status, notes?, latitude?, longitude? }` | `{ success, ... }` |
| `DELETE` | `/api/halan/orders/:id` | Partner / Admin | — | `{ success, message }` |

### 3.7 Consultation Chat, Notifications & Wheel
| Method | Path | Auth | Request / Query | Response |
|---|---|---|---|---|
| `POST` | `/api/chat/start` | Bearer | `{ providerId }` | `{ success, consultationId, ... }` |
| `GET` | `/api/chat/dashboard/:providerId` | Bearer (Provider/Admin) | `?status=&limit=20&lastId=` | `{ success, consultations, nextLastId, hasMore }` |
| `GET` | `/api/chat/:consultationId` | Bearer | `?limit=50&lastId=` | `{ success, messages, consultation, nextLastId, hasMore }` |
| `POST` | `/api/chat/:consultationId/messages` | Bearer | `{ message?, imageUrl?, senderType: 'customer'\|'pharmacist', senderName? }` | `{ success, message }` |
| `POST` | `/api/chat/:consultationId/upload` | Bearer | `multipart/form-data` (`image`, `senderType`) | `{ success, message }` |
| `PUT` | `/api/chat/:consultationId/read` | Bearer | — | `{ success, markedCount }` |
| `POST` | `/api/chat/:consultationId/quote` | Bearer | `{ items: [{ name, price }], appointmentDate?, appointmentTime?, appointmentType? }` | `{ success, message }` |
| `POST` | `/api/chat/:consultationId/accept-quote` | Bearer | `{ messageId, addressArea?, addressDetails?, phone? }` | `201 { success, booking, message }` |
| `GET` | `/api/notifications` | Bearer | `?unread=true` | `Notification[]` (max 50) |
| `GET` | `/api/notifications/unread-count` | Bearer | — | `{ count }` |
| `PATCH` | `/api/notifications/:id/read` | Bearer | — | `{ success, message }` |
| `PATCH` | `/api/notifications/read-all` | Bearer | — | `{ success, message }` |
| `POST` | `/api/notifications` | Bearer | `{ userId, message, type, relatedId? }` | `201 { success, data }` |
| `GET` | `/api/wheel/prizes` | Public | — | Active `Prize[]` |
| `POST` | `/api/wheel/spin` | Bearer | `{}` | `{ success, prize }` |
| `GET` | `/api/wheel/my-prizes` | Bearer | — | Unused user `UserPrize[]` |
| `GET` | `/api/wheel/admin/prizes` | Admin | — | All `Prize[]` |
| `POST` | `/api/wheel/admin/prizes` | Admin | Prize payload | `201 Prize` |
| `PUT` | `/api/wheel/admin/prizes/:id` | Admin | Prize payload | `Prize` |
| `DELETE` | `/api/wheel/admin/prizes/:id` | Admin | — | `{ success: true }` |

### 3.8 Super Admin, Push & WhatsApp (`/api/admin`, `/api/push`, `/api/whatsapp`)
| Method | Path | Auth | Request / Notes |
|---|---|---|---|
| `GET` | `/api/admin/stats` | Admin | Dashboard stats |
| `GET` | `/api/admin/providers-performance` | Admin | `?limit=50&lastId=` |
| `GET` | `/api/admin/providers-performance/:id/orders` | Admin | `?limit=50&lastId=` |
| `GET` | `/api/admin/finance/summary` | Admin | Platform financial summary |
| `GET` | `/api/admin/finance/provider/:id` | Admin | Provider finance report |
| `GET` / `POST` | `/api/admin/finance/payouts` | Admin | List or create provider payout |
| `GET` | `/api/admin/orders` | Admin | `?page=&limit=&status=&type=&search=&dateFrom=&dateTo=` |
| `GET` | `/api/admin/orders/:id` | Admin | Order details + booking items |
| `PATCH` | `/api/admin/orders/:id/force-edit` | Admin | `{ price?, delivery_fee?, notes?, items? }` |
| `PATCH` | `/api/admin/orders/:id/reassign` | Admin | `{ courier_id?, provider_id? }` |
| `PATCH` | `/api/admin/orders/:id/force-status` | Admin | `{ status, reason? }` |
| `GET` | `/api/admin/users` | Admin | `?page=&limit=&type=&search=&banned=` |
| `GET` | `/api/admin/users/:id` | Admin | User profile |
| `PATCH` | `/api/admin/users/:id/ban` | Admin | `{ isBanned, reason? }` |
| `PATCH` | `/api/admin/users/:id/edit` | Admin | `{ name?, phone?, email? }` |
| `POST` | `/api/admin/users/:id/reset-password` | Admin | `{ newPassword }` |
| `GET` | `/api/admin/couriers/available` | Admin | Available couriers list |
| `GET` | `/api/admin/audit-logs` | Admin | `?page=&limit=&action=&userId=&dateFrom=` |
| `GET` / `POST` / `DELETE` | `/api/admin/orders/:id`, `/api/admin/catalog/categories` | Admin | Referenced in `src/lib/admin-api.ts` (note: not yet mounted in `server/routes/admin.js`; guard UI gracefully) |
| `GET` / `POST` / `DELETE` | `/api/push/vapid-key`, `/subscribe`, `/unsubscribe`, `/fcm-token`, `/test` | Public / Bearer | Web Push + FCM mobile token lifecycle |
| `GET` / `POST` | `/api/whatsapp/status`, `/send-invoice/:orderId`, `/send-text`, `/send-media`, `/send-audio`, `/send-location`, `/fetch-media`, `/webhook` | Admin / Webhook Secret | WhatsApp Evolution API v2 integration |

---

## 4. Socket.io Real-Time Contract (`server/socket/handlers.js`)

**Handshake Auth (`verifySocketToken`):**
Connect with `auth: { token }` or `Authorization: Bearer <token>`. Invalid/revoked `token_version` or banned accounts are rejected with `Authentication error: ...`.

### 4.1 Client → Server Events
| Event | Payload | Purpose |
|---|---|---|
| `user-join` | `{ userId, userType }` | Join `user-${userId}` room |
| `join-consultation` | `consultationId` | Join `chat-${consultationId}` room |
| `leave-consultation` | `consultationId` | Leave `chat-${consultationId}` room |
| `send_message` | `{ consultationId, message?, imageUrl?, senderId, senderType, senderName }` | Send chat message (auto-masks phone numbers) |
| `send_service_offer` | `{ consultationId, senderId, senderName, serviceName, estimatedPrice, appointmentDate?, notes? }` | Send in-chat service quote |
| `accept_service_offer` | `{ consultationId, messageId, customerId, providerId, serviceName, price }` | Accept service quote & create order |
| `typing` / `stop-typing` | `{ consultationId, userId, userName? }` | Typing indicators |
| `pharmacist-online` / `pharmacist-offline` | `providerId` | Provider presence broadcast |
| `driver-online` | `driverId` | Mark courier online & emit cached location |
| `sendLocation` | `{ orderId?, courierId, latitude, longitude, heading?, speed?, accuracy?, name? }` | Stream GPS location to `order-*`, `driver-*`, `managers` & persist throttled (30s) |
| `driver-logout` | `driverId` | Clear courier location & mark offline |
| `join-driver-tracking` | `driverId` | Subscribe to `driver-${driverId}` updates |
| `join-managers` / `leave-managers` | `—` | Subscribe/unsubscribe to global fleet map (`managers` room) |
| `join-tracking` | `orderId` | Subscribe to `order-${orderId}` updates |

### 4.2 Server → Client Events
| Event | Payload | Consumers |
|---|---|---|
| `new-message` | Saved chat message object | Customer & Provider chat |
| `message_sent` / `message_error` | `{ success, messageId?, warning? }` / `{ error }` | Chat sender ack/error |
| `messages-read` | `{ consultationId, readBy, messageIds }` | Read receipts |
| `new-service-offer` / `service-offer-accepted` | Offer message / `{ messageId, orderId, status, message }` | Consultation quote flow |
| `user-typing` / `user-stop-typing` | `{ userId, userName? }` | Chat typing state |
| `pharmacist-status` | `{ providerId, status }` | Pharmacy availability badge |
| `updateLocation` | `{ driverId, name?, latitude, longitude, heading, speed, accuracy, timestamp }` | Customer tracking & Fleet map |
| `driver-status-changed` / `driver-offline` | `{ driverId, status }` / `{ driverId }` | Fleet map & manager dashboards |
| `driver-courier-status-changed` | `{ driverId, courierStatus }` | Partner dashboards |
| `booking-updated` | `{ id?, bookingId?, halanOrderId?, status, ... }` | Customer, Provider, Partner |
| `new_booking` / `new-booking` | Booking payload | Provider & Partner dashboards |
| `order-updated` / `order_updated` | `{ orderId, status?, updates?, type? }` | Partner & Admin orders |
| `order-status-changed` | `{ orderId, bookingId?, status, statusMessage? }` | Customer tracking & Partner |
| `order-assigned` / `order-published` | `{ orderId, courierId?, supervisorId? }` | Partner & Courier pool |
| `services_updated` | `—` | Storefront & Explore refresh |
| `new-notification` | `{ userId, notification }` | Notification bell |
| `new_extra_service_order` | `{ id, service, customer_name, ... }` | Admin live monitor |
| `user-deleted` | `{ id, role }` | Partner session cleanup |
