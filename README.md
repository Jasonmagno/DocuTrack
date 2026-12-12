# DocuTrack
Document Compliance, Deficiency, and Resubmission Monitoring System

## Run the system

Requirements:
- Windows PowerShell 5.1 or newer
- Port 8080 available

From the DocuTrack directory, run:

```powershell
.\run.ps1
```

Then open `http://127.0.0.1:8080`.

The compiled COBOL API backend handles client, transaction, document, deficiency, and resubmission records in COBOL-compatible line-sequential data files:
- `data/clients.dat`
- `data/transactions.dat`
- `data/documents.dat`
- `data/deficiencies.dat`
- `data/resubmissions.dat`
- `data/attachments.dat`

PowerShell provides the HTTP bridge and serves the web frontend. The attachment binary/filesystem feature is still managed by the HTTP layer. Uploaded files are stored in `uploads/` and are downloadable through the document checklist. The maximum attachment size is 10 MB.

The frontend supports client, transaction, document, deficiency, and resubmission workflows. Dashboard and report totals update from stored records.

## Local login

- Administrator: `Jason Cobol` / `admin123`
- Staff: `staff` / `staff123`
- Viewer: `viewer` / `viewer123`

These credentials apply only to the local PowerShell server. The hosted app uses email/password accounts created in Supabase.

## GitHub Pages public demo

With Supabase settings left blank, GitHub Pages opens a public, read-only demo using fictional sample records. It has no login, saves no edits, and should not contain real client or compliance information.

## Optional live data with Supabase

GitHub Pages hosts the frontend; Supabase can provide hosted login, database, and private attachment storage. The free plan has quotas and availability limits, may pause inactive projects, and can change. All signed-in users share the same DocuTrack workspace.

1. Create a Supabase project and run `supabase/migrations/20261212120000_initial_schema.sql` in its SQL Editor.
2. In Authentication settings, disable public sign-ups and set the site URL and redirect URL to `https://jasonmagno.github.io/DocuTrack/`.
3. Create users from the Supabase Dashboard under Authentication. New users start as viewers. To grant staff or administrator access, run this in the SQL Editor, replacing the email and role:

   ```sql
   update public.profiles
   set role = 'admin'
   where email = 'you@example.com';
   ```

4. Copy the project URL and **anon/publishable key** from Project Settings → API into `frontend/supabase-config.js`. This key is public by design; never put a `service_role` or secret key in frontend code.
5. Push the changes to `main`. The Pages workflow will publish the configured app at the link above. Use the user's email and password to sign in; a configured Supabase project replaces the public demo mode.

Keep row-level security enabled. The SQL migration restricts record changes and file uploads to staff/admin users and keeps attachment files private. Supabase credentials are not included in this repository; the project must be created and configured before the Pages link can use cloud login.

## Test

```powershell
.\test.ps1
```
