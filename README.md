# Billang

Billang helps dorm roommates manage shared utility bills.

## Run registration and room setup

1. Create or open the team's Supabase development project. Enable email/password authentication and keep email confirmation on.
2. For a fresh Supabase project, run the three SQL files in `supabase/migrations/` in filename order. The shared Billang project already has these schema changes. Apply only pending migrations to an existing project.
3. Copy `config.example.json` to `config.local.json`. Enter the Project URL and **publishable** key from the project's Connect panel. The app never needs a database password or service-role key.
4. Boot Pixel 8 in Android Studio. From the repository root, run:

   ```powershell
   flutter pub get
   flutter run --dart-define-from-file=config.local.json
   ```

   For Android Studio's Run button, add `--dart-define-from-file=config.local.json` to the `main.dart` run configuration's additional run arguments.

5. Register, confirm the email, then return to the app and log in. Create a room, choose a capacity of 2 to 15 people including yourself, and copy its invite code. Log in with a second confirmed account and join with that code. Check that the first account is the collector, the second is a roommate, and unrelated rooms are absent from both accounts.

For team testing, use a confirmed account from Supabase Authentication Users when email delivery is rate-limited. Run the web preview with `flutter run -d edge --dart-define-from-file=config.local.json`.

The display name is saved as Supabase Auth user metadata. A room has exactly one collector, represented by `collector_id`, and create/join are database operations. The room list is scoped by membership. Invite codes are reusable in this version.

The Flutter entry point and session gate live in `lib/main.dart`. Welcome, signup and login live in `lib/features/auth/`. Room setup lives in `lib/features/rooms/`. Database changes live in `supabase/migrations/`.
