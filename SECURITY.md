# Security policy

UpPrism handles information about young children and their families, so
we take security reports seriously.

## Reporting a vulnerability

Please **do not open a public issue** for a security problem.

Report it privately through GitHub: go to the repository's **Security**
tab and choose **Report a vulnerability**. Include:

- what you found and where (file, screen or endpoint);
- steps to reproduce it;
- what an attacker could do with it.

We aim to acknowledge reports within 3 working days and to keep you
updated until it is fixed. Please give us reasonable time to fix the
issue before disclosing it publicly.

## Scope

- The UpPrism Flutter app in this repository
- The backend in `backend/` and the Supabase schema and policies in
  `supabase/` and `database/`

## Handling secrets

- Never commit `.env` files, API keys or Supabase service-role keys.
  Real `.env*` files are git-ignored; use the `.example` files as
  templates.
- Only the Supabase **anon** key may ship in the app. Every table must
  have row-level security enabled.
- If a secret is committed by mistake, rotate it immediately — removing
  it from git history is not enough.
