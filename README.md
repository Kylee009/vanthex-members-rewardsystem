# VANTHEX ESPORTS — Player Rewards Portal

A deployable, mobile-friendly reward portal built with Vite + React + Supabase.
The logo is bundled in `public/vanthex-logo.webp` and is served with the website.

## Included
- Email/password sign-up and sign-in
- Player profile: IGN, ROS Origin UID, contact email
- Victory-only point submissions with screenshot upload
- Admin verification / rejection of submissions
- Server-side claim processing and duplicate-claim protection
- Claim tiers and payout method selection
- Admin payment-release tracking
- VIP 1–VIP 10 loyalty level assignment and reward notes
- Row-level security (RLS) policies

## Free online deployment
1. Create a free Supabase project at https://supabase.com.
2. In Supabase SQL Editor, run `supabase/schema.sql`.
3. In Supabase Storage, create a **private** bucket named `proofs`.
   - File size limit recommendation: 5 MB.
   - Allow image MIME types only.
4. Create an admin user by signing up normally, then run this SQL in the SQL Editor:
   `update public.profiles set role = 'admin' where id = 'YOUR_AUTH_USER_UUID';`
   Find the UUID under Authentication → Users. Never expose the service-role key.
5. Create a GitHub repository and upload this project (including the logo).
6. In Vercel or Netlify, import the GitHub repository and add these environment variables:
   - `VITE_SUPABASE_URL` = Project URL
   - `VITE_SUPABASE_ANON_KEY` = Supabase publishable/anon key
7. Deploy. The public URL can be shared with players. Supabase handles the live database, authentication and private screenshot storage.

## Local development
```bash
npm install
cp .env.example .env
# Fill in the two Supabase values in .env
npm run dev
```

## Reward tiers
| Victory points | Diamonds |
|---:|---:|
| 1,000 | 300 |
| 2,000 | 500 |
| 2,500 | 700 |
| 3,000 | 900 |
| 4,000 | 1,000 |
| 4,500 | 1,200 |
| 5,000 | 1,500 |
| 6,000 | 2,000 |
| 7,000 | 2,300 |
| 8,000 | 2,700 |
| 9,000 | 3,100 |
| 10,000 | 3,500 |
| 12,000 | 4,200 |
| 15,000 | 5,000 |

Only victory-game points may be submitted. All screenshots remain pending until an admin verifies them. The app does not automatically trust player-entered values.

## Important security notes
- Do not collect passwords, PINs, OTPs, card details, or online-banking credentials.
- Players select a payout route (e-wallet / bank transfer) and provide only the minimum payout details needed. Admin access is restricted by RLS.
- Supabase free-tier quotas and terms can change. If usage exceeds the free quota, the provider may require an upgrade.
- This project is a deployable source package, not a website already hosted under a public URL. You must connect your own Supabase project and GitHub/Vercel/Netlify account to publish it.
