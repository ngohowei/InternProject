# FUKA PACKAGING SOLUTIONS SDN.BHD. — Field Dispatch, Work Log & Billing Hub

A full-stack web app for managing on-site field engineering work, from the customer's request to the paid invoice.

- **Customers** raise service tickets, track progress, view invoices and rate the service.
- **Engineers** see their assigned jobs, update the status, and log hours, diagnosis, parts and photos.
- **Admins** assign engineers, review reports, manage the parts catalog and accounts, and send invoices.

---

## Tech stack

| Layer | Technology |
| ----- | ---------- |
| Language | JavaScript (ES modules), JSX, HTML, CSS |
| Frontend | React 18, Vite 5, plain CSS, [lucide-react](https://lucide.dev) icons, desktop and mobile layouts |
| Backend | Node.js 18+, Express 4 REST API |
| Database | MongoDB through Mongoose 8 (Docker container recommended) |
| Auth | JWT bearer tokens (12-hour expiry), bcrypt password hashing, role checks on every route |
| Security | Helmet headers, rate limiting on sign-in, CORS allow-list, request size limits |
| Optional | Twilio (SMS reset codes), Nodemailer (email reset codes), Cloudflare quick tunnel (public link) |

---

## Features

- **Role-based portals:** one login page that sends each user to the Admin, Engineer or Customer portal.
- **Dispatch workflow:** Pending → Assigned → En Route → In Progress → Completed → Billed → Paid.
- **Field work log:** hours, diagnosis, parts used (picked from the catalog), job photos and work-log notes.
- **Automatic billing:** call-out fee + labour (hours × rate) + parts, plus 8% tax. Invoices can be sent and marked paid.
- **Parts catalog:** search, filter, sort and page large catalogs, with CSV bulk import and a preview before saving.
- **Customer ratings:** 1–5 stars with a review after a job is completed.
- **Password reset:** a verification code by SMS or email. Without SMS or email set up, the code is shown on screen in development.
- **CSV export:** admins can export all dispatches.
- **Demo mode:** 1-click sign-in buttons and an admin **Reset Demo** button, for presentations only.

---

## Project layout

```
.
├── index.html                    # Page shell (title)
├── vite.config.js                # Dev server (port 3000) + /api proxy to the backend
├── start-wifi.bat / .ps1         # Windows one-click start: build, start, tunnel link + QR code
├── start-demo.bat                # Same as start-wifi, with demo mode ON
├── src/                          # Frontend (React)
│   ├── main.jsx / App.jsx        # App shell, role router, error boundary
│   ├── context/AppContext.jsx    # Global state, token handling, all API calls
│   ├── components/
│   │   ├── LoginPage.jsx         # Login, 1-click demo logins, password reset
│   │   ├── RoleHeader.jsx        # Top bar: role, logout, change password, reset demo
│   │   ├── CustomerPortal.jsx    # Raise tickets, track progress, invoices, ratings
│   │   ├── EngineerPortal.jsx    # Active jobs, history, field work-log form
│   │   ├── AdminPortal.jsx       # Assign engineers, review reports, billing, accounts
│   │   ├── PartsCatalog.jsx      # Parts catalog management
│   │   ├── InvoiceModal.jsx      # Printable invoice
│   │   ├── RequestPhotos.jsx     # Job photos
│   │   └── mobile/               # Mobile layout
│   └── data/initialData.js       # Seed data (accounts, engineers, requests)
└── server/                       # Backend (Express API)
    ├── server.js                 # App setup: helmet, CORS, rate limits, routes, serves dist/
    ├── config/                   # Database connection, demo mode, security settings
    ├── middleware/               # JWT auth, role checks, rate limits
    ├── models/                   # Mongoose schemas: Account, Engineer, Request, Part, Photo, Counter
    ├── routes/                   # auth, accounts, requests, engineers, parts, admin
    └── seed.js                   # Seeds / resets the database
```

---

## Database

MongoDB, database `welpack_fieldeng`. Collections:

| Collection | Stores |
| ---------- | ------ |
| `accounts` | Users: name, email, phone, bcrypt-hashed password, role (`admin` / `staff` / `customer`) |
| `engineers` | Engineers: specialty, hourly rate, status, active jobs |
| `requests` | Service tickets, each with its work report, parts used, remarks, billing and rating |
| `parts` | Parts catalog: code, name, category, unit price |
| `photos` | Job photos (JPEG / PNG / WebP) stored in the database |
| `counters` | Running numbers for ticket and invoice IDs |

The recommended setup is a dedicated Docker container:

```bash
docker run -d --name welpack-fieldeng-mongo -p 27018:27017 \
  -v welpack_fieldeng_data:/data/db --restart unless-stopped mongo:7
```

For a quick look without a database, set `USE_MEMORY_DB=true`. That uses a throwaway in-memory database, and nothing is saved.

---

## Quick start on Windows (one click)

You need: **Node.js 18+**, **Docker Desktop**, and optionally **cloudflared** for a public link.

1. Double-click **`start-wifi.bat`**, or **`start-demo.bat`** for a demo with 1-click logins.
2. The script will:
   - start Docker Desktop and the `welpack-fieldeng-mongo` container (it creates the container the first time),
   - create `server/.env` on the first run (random `JWT_SECRET`, demo mode off),
   - stop any older copy of the site that is still running,
   - install packages and build the website,
   - open a **Cloudflare tunnel** and show the public link and a **QR code** (saved to `current-link.txt`),
   - start the server on port 5000.
3. **Keep the window open.** Closing it stops the website and the link.

The tunnel link changes on every start. Without cloudflared, the script shows the same-WiFi address (`http://<laptop-ip>:5000`) instead. If Docker is not available, it falls back to test mode (data is not saved).

---

## Manual setup (any OS)

### 1. Install dependencies

```bash
npm run setup        # installs root + server/ dependencies
```

### 2. Configure the backend

```bash
cp server/.env.example server/.env
```

Then edit `server/.env`:


| Variable         | Required | Notes                                                                 |
| ---------------- | -------- | -------------------------------------------------------------------- |
| `MONGODB_URI`    | yes\*    | e.g. `mongodb://localhost:27018/welpack_fieldeng` (Docker container above)|
| `JWT_SECRET`     | yes      | any long random string — `node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"` |
| `USE_MEMORY_DB`  | no       | `true` to run without MongoDB (throwaway data)                       |
| `DEMO_MODE`      | no       | `true` = show the 1-click sign-in buttons and the admin **Reset Demo** button. **Set `false` before sharing the site or going live.** Unset: on in development, off in production |
| `TRUST_PROXY`    | no       | behind a reverse proxy, how many proxies to trust (e.g. `1`) so sign-in limits use the visitor's real address |
| `CLIENT_ORIGIN`  | no       | comma-separated allowed origins; blank = allow all (dev)            |
| `TWILIO_*`       | no       | real SMS OTP delivery                                               |
| `SMTP_*`         | no       | real email OTP delivery                                             |

\* not required if `USE_MEMORY_DB=true`.

> If you use the Docker `mongo` image and it runs as a replica set, append
> `?directConnection=true` to `MONGODB_URI` when connecting from the host.

### 3. Run in development

```bash
npm run dev
```

Starts the API (port 5000) and the Vite dev server (port 3000) together, and opens **http://localhost:3000**.
The frontend proxies `/api` to the backend, so no CORS setup is needed.

### 4. Run the finished site

```bash
npm run build        # builds the website into dist/
npm start            # API + website together on http://localhost:5000
```

To share it, run a free Cloudflare quick tunnel to port **5000**. Never share the Vite dev server on port 3000.

```bash
cloudflared tunnel --url http://localhost:5000
```

---

## npm scripts

| Command              | Description                                                      |
| -------------------- | ---------------------------------------------------------------- |
| `npm run setup`      | Install root + server dependencies                               |
| `npm run dev`        | Start API + frontend together (development)                      |
| `npm run dev:web`    | Vite dev server only (port 3000)                                 |
| `npm run dev:server` | Express API only (port 5000)                                     |
| `npm run build`      | Production build to `dist/`                                      |
| `npm start`          | Run API + the built website on port 5000 (after `npm run build`) |
| `npm run seed`       | Seed the database (does nothing if it already has data)          |

---

## Demo accounts

In demo mode (`DEMO_MODE=true`), the login page shows **1-click role shortcuts**. Otherwise, sign in manually:

| Role     | Email                  | Password   |
| -------- | ---------------------- | ---------- |
| Admin    | `admin@welpack.com`    | `admin123` |
| Engineer | `alex@welpack.com`     | `staff123` |
| Customer | `dmiller@acmesemi.com` | `cust123`  |

Other seeded engineers (`carlos@`, `priya@`, `marcus@welpack.com`) and customers (`elena@biopharm.io`,
`markus@logixhub.com`) use the same passwords. These are public demo credentials: change them before real use.

---

## Before going live

- [ ] Set `DEMO_MODE=false` (or start with `start-wifi.bat`, not `start-demo.bat`).
- [ ] Change every sample password. The server warns at startup about accounts that still use one.
- [ ] Replace the placeholder support email and address on the invoice (`src/components/InvoiceModal.jsx`) with the company's real details.
- [ ] Behind a real host or reverse proxy, set `NODE_ENV=production` and `TRUST_PROXY=1`.
- [ ] Set up SMTP and/or Twilio if password-reset codes should be sent by email or SMS.
- [ ] Keep `server/.env` private. It is in `.gitignore` and must never be committed.

---

## API overview

Base URL: `/api`. All routes except `/auth/login`, `/auth/send-otp`, `/auth/verify-otp`,
`/auth/change-password`, `/health` and `/config` require an `Authorization: Bearer <token>` header.

| Method & path                        | Auth       | Purpose                                   |
| ------------------------------------ | ---------- | ----------------------------------------- |
| `GET  /health`                       | none       | Health / DB status                        |
| `POST /auth/login`                   | none       | Password login → `{ token, account }`     |
| `GET  /auth/me`                       | any        | Restore session from a token              |
| `POST /auth/send-otp`                | none       | Send password-reset code                  |
| `POST /auth/verify-otp`              | none       | Verify a code or current password         |
| `POST /auth/change-password`         | none\*     | Set a new password (\*needs code/current) |
| `GET  /accounts`                     | admin      | List accounts (no password fields)        |
| `POST /accounts/customer`            | admin      | Create a customer account                 |
| `POST /accounts/engineer`            | admin      | Create an engineer + login account        |
| `GET  /engineers`                    | any        | List engineers                            |
| `PATCH /engineers/:id/toggle-active` | admin      | Enable / disable an engineer              |
| `GET  /requests`                     | any        | List dispatches (scoped to your role)     |
| `POST /requests`                     | customer   | Create a dispatch ticket                  |
| `PATCH /requests/:id/assign`         | admin      | Assign an engineer                        |
| `PATCH /requests/:id/status`         | engineer   | Update job status (own jobs only)         |
| `PATCH /requests/:id/report`         | engineer   | Save field report (own jobs only)         |
| `POST /requests/:id/remark`          | any        | Add a work-log note (participants only)   |
| `POST /requests/:id/rating`          | customer   | Rate a completed job (1–5)                |
| `PATCH /requests/:id/billing`        | admin      | Send invoice / mark paid                  |
| `GET  /parts`                        | admin, engineer | Search / filter / sort / page the catalog (see below) |
| `POST /parts`                        | admin      | Add a catalog item (code, name, price)    |
| `POST /parts/import`                 | admin      | Add / update many items from a CSV (dry-run preview supported) |
| `PATCH /parts/:id`                   | admin      | Edit code / name / price, hide or show    |
| `DELETE /parts/:id`                  | admin      | Delete a catalog item                     |
| `POST /admin/reset-demo`             | admin      | Wipe and re-seed all data (demo mode only, body `{ "confirm": "RESET" }`) |
| `GET  /config`                       | none       | `{ demoMode, demoLogins }` - which demo-only features to show |

**Large catalogs:** the catalog is never loaded all at once. `GET /parts` does the work in the database and
accepts `q` (name or code), `category`, `status` (admin: `active`/`hidden`), `sort` (`code`, `name`, `category`,
`unitPrice`, `status`), `dir`, `page` and `limit` (max 100). The admin screen has search, category/status filters,
sortable columns and paging; engineers get a type-ahead search that returns the best matches. Admins can bulk-load
items with **Import CSV** (columns: `code, name, unitPrice`, optional `category`; up to 2000 rows per file, with a
preview before anything is saved; an existing code is updated, not duplicated). Categories: Electrical, HVAC,
Automation, Mechanical, Software, General.

**Parts catalog:** admins maintain items (code, name, unit price). When an engineer logs work they
search the catalog by name or code and enter only a quantity; the server fills in the name and price
from the catalog, so prices can't be typed in. Each report line stores a snapshot of the code, name and
price at the time it was added, so later catalog edits never change work already logged or invoiced.

**Sign-in protection:** only *failed* attempts count, tracked per account and network address (8 wrong
passwords per account / 40 per network / 8 wrong codes per account in 15 minutes; 5 verification-code
requests per account). Successful sign-ins and page refreshes are never limited, and a blocked person
sees how long to wait.

---

## Notes

- The frontend talks to `/api` (`VITE_API_BASE`, default `/api`). To point at a backend on
  another host, set `VITE_API_BASE` or the dev proxy target `VITE_API_TARGET`.
- `GET /requests` is scoped server-side: customers see only their own tickets, engineers
  see only tickets assigned to them, admins see everything.
- All data shown in the app comes from MongoDB. `src/data/initialData.js` is seed data
  only — anything created through the UI is persisted.
