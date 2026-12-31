# Laju

Widgets and a workout tracker for a Polar band without a screen, such as the Loop.

- **Widgets**: steps, calories, sleep, start buttons, push or rest, heart, last 7 days, and one with everything. Data comes from Polar AccessLink, so it is as new as the last sync to Polar Flow.
- **Diary**: every day with steps, activity, heart rate, sleep, recovery and workouts. Polar gives four weeks of nights, the phone keeps them from then on.
- **Training**: a month at a glance, training load, records.
- **Workouts**: run and ride with live pace, map and splits; gym with running calories, sets and rest. Live heart rate needs a Bluetooth strap.
- **Calories** during a workout are an estimate, from the heart rate when there is a strap. The band's figure takes over after the sync if it recorded the same workout.

Build on a Mac with `scripts/build.sh`, or with the `laju` workflow in `codemagic.yaml`. Install `Laju.ipa` with Sideloadly.
