# Project memory

## Product intent & audience

- **BookOnMap** — a marketplace/booking app where individual service providers have public profile pages.
- Audience: end-customers searching for providers and booking services via provider-specific URLs.
- Provider profile pages are the primary SEO surface; goal is Google indexing of individual provider pages.
- Auth flows include customer sign-up with metadata capture (full name, username, phone, referral source, referrer code).

## Brand personality & voice

- Inferred from naming/metadata: straightforward, provider-centric ("Provider Name - Service Type | BookOnMap").

## Visual design & UX direction

- App supports RTL/direction-aware layout (`direction` set on root container); Arabic is the primary user-facing language.
- **Hard constraint:** UI components, layouts, and colors must not be changed; SEO work is background-only.
- Routing: `/:storeUsername` → provider profile page (`ClientMarketplace`); `Login.jsx` handles sign-up/sign-in.
- `react-helmet-async` installed; `HelmetProvider` wraps the app.

## Decisions, constraints & rationale

- **Dynamic meta tags** on provider profile via `react-helmet-async`: title, description, OG, Twitter Card, canonical, JSON-LD — driven by `storeProfile` data.
- **Dynamic sitemap:** Supabase Edge Function generates `/sitemap.xml` from the `profiles` table; Vercel `vercel.json` proxies it before the SPA catch-all; `robots.txt` declares sitemap location.
- **Auth/profile sync pattern (decided):**
  - `signUp` passes `full_name, username, phone, referral_source, referred_by` in `options.data`; username and referrer code are normalized (trim, strip `@`, lowercase).
  - No direct insert/update on `profiles` before email confirmation (avoids RLS failures). Saving happens via a `handle_new_user` trigger on `auth.users`.
  - Trigger is `SECURITY DEFINER` with `search_path = public`; reads `NEW.raw_user_meta_data` and writes matching columns `full_name, username, phone, referral_source, referred_by` with `ON CONFLICT (id) DO UPDATE` + `COALESCE` to preserve existing data.
  - `referred_by` accepts either a UUID or a referrer username; username values are resolved to user IDs by the trigger.
- Supabase Edge Functions for serverless routes; `config.toml` under `supabase/`. Deployment assumed on Vercel. Build verified passing.

## Open questions & assumptions

- Assumes `profiles` columns match those used by the "حسابي" (My Account) page: `full_name, username, phone, referral_source, referred_by`.
- Assumes email confirmation is enabled in Supabase Auth; RLS on `profiles` blocks pre-confirmation writes.
- Assumes Vercel is the deployment target.
- Trigger applied via SQL migration; end-to-end sign-up test by the user still pending.