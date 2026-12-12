# AttendX static catalog publishing

No live GitHub repository is provisioned by this patch. The catalog template is intentionally empty. The example data under examples/ is fictional. Do not publish it as real student data.

1. Obtain the official timetable for each department/year and verified teaching dates, holidays/suspensions. Extract only regular lectures by default. If needed, represent elective/section variants as distinct catalog entries. Optional tutorials/practicals are manually added with unique codes (e.g. MN321-T).
2. Create a public repository you control. Store each course schedule as a version-1 JSON file matching examples/timetable.sample.json. Use actual course codes, names, weekday 1–7, times HH:mm and holidays inside the teaching period. No personal data or authenticated portal links.
3. Populate catalog.json using examples/catalog.sample.json as the shape: each entry contains branch (department), semester integer, optional section, public HTTPS url. Publish only validated and reviewed files. The catalog should contain the current academic session's applicable timetables. User selects department, then year, then semester/section only if ambiguous. Imported data is cached in SQLite.
4. Run `python tools/validate_catalog.py catalog/catalog.json` before publishing (local validation checks catalog structure; verify actual hosted files separately). Build with `-CatalogUrl 'https://raw.githubusercontent.com/<owner>/<repo>/main/catalog.json'` in install_v1.ps1. Without a configured catalog, the app offers a trusted HTTPS URL or manual import instead of fake results.

Official calendar index: https://iitbhu.ac.in/dean/doaa/calendar . The June 15, 2026 odd-semester calendar lists January 5, 2027 as the next teaching start, and December 18, 2026 as the scheduled opening of the timetable portal. The even-semester PDF could not be directly verified during this build. Verify against the original official document rather than trusting an unofficial mirror.

Attendance policy: strict editable 75% is used. Older institute documents describe different absence-rounding conventions (2024–25 booklet section 5.4 vs older Appendix 6). Verify which applies to the current cohort and subject before introducing relaxation. This app is not an official attendance record.
