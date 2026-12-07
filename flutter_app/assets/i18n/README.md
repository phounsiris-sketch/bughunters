# i18n assets

- `en.json`, `la.json`: extracted from the web app (`js/i18n.js` on origin/main) by `tool/extract_i18n.py`. 2,055 keys each, same key names as the web. Do not edit by hand: run the script again when the web strings change.
- `fl_en.json`, `fl_la.json`: strings that exist only in the Flutter app. Keys start with `fl_`. Hand written, merged over the extracted files.

**The Lao text has never been reviewed by a native speaker.** The owner reviews it later; that review never blocks a build. A Lao key that is missing falls back to English (and is logged in debug builds).

Placeholders use `{n}` and `{name}` like the web; fill them with `t('repeatTimes', {'n': 3})`.
