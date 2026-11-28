# Online accounts and globally unique character names

The game uses Supabase Auth for email/password accounts and a database function to claim names. The unique database index is case-insensitive, so `Raven`, `raven`, and `RAVEN` cannot be claimed by separate accounts.

## Connect the game

1. Create a Supabase project.
2. In its SQL Editor, run `supabase/schema.sql`.
3. Copy the project URL and its **publishable** key (the older dashboard calls it the `anon` key) into `account_backend.cfg`.
4. Run the game again. New players can create an account and claim a character name; returning players sign in.

The publishable key is intended for game clients. The `profiles` table has row-level security, and the name claim runs through an authenticated database function with a unique index. Never put a `service_role` or secret key in the game.

If email confirmation is enabled for the Supabase project, the player verifies the email first, then signs in before choosing the character name.

The online service currently stores the account and globally claimed character name. Level progress, inventory, and party data remain saved locally on the device in this build; cross-device save syncing is a later step.
