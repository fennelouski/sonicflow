# The feedback service

Where **Send feedback** in the app sends reports. It runs on Supabase's free plan, in a project of its own.

- `schema.sql` has the tables, the private storage bucket, the limits and the clean-up. Each fact in a report has a field of its own, so reports can be sorted and compared.
- `functions/report/index.ts` is the only way in. It checks a report, saves it and hands the app a single-report upload address for each file. It can't read reports back out.
- `App/Feedback` and `Engine/FeedbackReport.swift` make the report; `Core/FeedbackSender.swift` sends it.

The app's source is public, so the address is too, and anyone can post to it. So it takes 10 reports an hour from one connection and 200 a day in all, 12 files a report, 25 MB a file and 60 MB in all, and stops when its storage is nearly full. An app that's turned away offers the report as a zip instead. Connections are counted by a salted hash that's cleared after about two days; the address itself isn't stored.

Reports are readable only by whoever owns the Supabase project. Files open from links made in SQL (`feedback.open_link`) that last 10 minutes. Deleting a row from `feedback.reports` deletes its files at the next clean-up, within six hours.

## Running your own

1. Make a Supabase project, put its address in the last line of `schema.sql`, and run that file in the SQL editor.
2. `supabase functions deploy report --no-verify-jwt`. The function checks reports itself, since the app has no account to sign in with. There are no keys to set.
3. Change `FeedbackSender.service` to `https://<project>.supabase.co/functions/v1/report`.

The clean-up calls the function every six hours, which is also meant to keep a free project from being paused for lack of use. Supabase emails a warning before it pauses one.
