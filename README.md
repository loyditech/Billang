# Billang

## Electricity insights

The room and saved meter readings still use Supabase. In the app, open a room,
then **Kuryente → Estimate → Electricity insights → Analyze readings**. The app
sends up to two compatible saved periods (dates and meter values only) to the
`billang-data-science` API. The optional Meralco benchmark projects the latest
period at 30 days using the most recent published rate in the API snapshot.
It is not the room's rate or a basis for splitting bills. Reset/rollover periods
are kept in the room history but cannot be analyzed by this API.

Run `python -m uvicorn src.main:app --host 127.0.0.1 --port 8000` from the
backend checkout after installing its dependencies. Confirm `/api/v1/health`
reports `ready`. Set `BILLANG_DS_API_URL` to the service base URL without the
`/api/v1/ds` suffix, alongside the app's existing Supabase configuration:

```sh
flutter run --dart-define=SUPABASE_URL=YOUR_SUPABASE_URL \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY \
  --dart-define=BILLANG_DS_API_URL=https://YOUR_ANALYTICS_HOST
```

Release builds require HTTPS. For local development the HTTP client accepts
loopback addresses (including `10.0.2.2` for an Android emulator); use HTTPS if
the device's network policy blocks local HTTP. Flutter Web requires the API or
its reverse proxy to allow the app's origin if served cross-origin. If no URL
is configured, meter entry and local history remain available.

Run the Flutter suite with `flutter test`. To exercise the actual API with the
upstream fixture's sample readings, start the backend locally and run:

```sh
flutter test test/kuryente_api_test.dart \
  --dart-define=BILLANG_DS_SMOKE_URL=http://127.0.0.1:8000
```

## Tipid-Kuryente savings planner

Open a room and go to **Kuryente → Savings planner**. Enter a daily kWh
reduction target, the electricity rate, and appliance usage limits. The planner
suggests daily adjustments and estimates 30-day savings. It does not change
room bills or require saved meter readings. **Try sample plan** uses synthetic
data; room readings and live budget targets are not imported.

Run `joelaguzar/billang-ai-search` separately from the Electricity Insights API.
From its checkout, start the service with Python 3.12 and its pinned packages:

```sh
uv run --no-project --python 3.12 --with-requirements requirements.txt python -m uvicorn src.main:app --host 127.0.0.1 --port 8013
```

Check `/api/v1/health` and add `BILLANG_AI_API_URL` (the base URL without
`/api/v1/ai`) to your existing Flutter configuration. For a local Android
emulator, run `adb reverse tcp:8013 tcp:8013` and use `http://localhost:8013`.
For release builds, use HTTPS. Do not replace `BILLANG_DS_API_URL`; that is a
separate service. To exercise the live planner contract:

```sh
flutter test test/tipid_api_test.dart --dart-define=BILLANG_AI_SMOKE_URL=http://127.0.0.1:8013
```
