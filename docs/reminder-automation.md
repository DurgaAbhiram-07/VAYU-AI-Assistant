# Reminder automation v1
V.A.Y.U. keeps existing note storage and adds an opt-in cloud run ledger per new reminder. Android uses a local one-shot notification so it can alert even if the Flutter app is not open, without a Firebase credential. This is not server-to-device FCM push.

## Setup
1. Apply `supabase/migrations/20261222_reminder_automation.sql` after the cloud memory sync migration in a staging Supabase project.
2. Enable Supabase Cron and run the following SQL as the project database owner, or create an equivalent database-function job in Dashboard > Integrations > Cron. Do not run against production until staging is verified.
   ```sql
   create extension if not exists pg_cron with schema pg_catalog;
   select cron.schedule('vayu-reminders-v1', '* * * * *', 'select public.process_due_vayu_reminders();');
   ```
   Inspect `cron.job_run_details` for failures. Pause using `select cron.unschedule('vayu-reminders-v1');`. Run ledger timestamps indicate cloud processing, not notification delivery.
3. Rebuild Android and allow notifications when prompted. New reminders register only after cloud note sync succeeds. Reminders with permission denied remain saved and the app reports unavailable notifications; no historical notes are automatically activated. The bell button on future active notes can explicitly retry enrollment and notification permission.
4. Try “remind me in two minutes to review notes”, close the app normally, verify the generic private notification, then reopen Settings > Notes & Reminders to see due/cloud status. Check complete/delete before due, offline, permission denied, sign-out, and reboot.

Device delivery is approximate (Android battery/Doze can delay alarms); force-stop can suppress alarms. Notifications are generic to protect lock-screen privacy. Cancel/complete on the same device cancels its alarm; cloud cancellation requires a successful note update/delete. Cross-device changes require sync and FCM for immediate delivery. Web/iOS currently have the cloud run status only. Future tasks: daily recurrences, server push with Firebase Messaging (explicit device token enrollment, server credentials, outbox retries), email watch through authorized connectors, and automation settings.
