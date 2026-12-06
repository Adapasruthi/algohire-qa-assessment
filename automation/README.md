# Automation (bonus)

Playwright (JavaScript). Covers test cases from `test-cases/test-cases.xlsx`:

| Test | Case | Layer |
|---|---|---|
| `admin.spec.js` valid login | TC-15 | UI |
| `admin.spec.js` wrong password | TC-26 | UI |
| `validation.spec.js` empty booking form | TC-06 | UI |
| `booking.spec.js` create then read | TC-30 | API |
| `booking.spec.js` reversed dates rejected | TC-23 | API |

## Run
```bash
npm install
npx playwright install chromium
export ADMIN_USER=...   # Windows PowerShell: $env:ADMIN_USER="..."
export ADMIN_PASS=...
npm test
npm run report
```
Credentials are read from environment variables and never stored in the repo. Optional: `SITE_URL`, `API_URL`.

## Notes
- Locators use ids and roles (`#username`, `#doLogin`, role=button). Confirm them against the live site with `npx playwright codegen https://automationintesting.online` if a test cannot find an element.
- `TC-23` encodes the *expected* rule. If it fails, the API accepted invalid dates, which is reported as a bug.
- The environment is shared and resets, so tests create their own data and do not depend on fixed ids. One retry is allowed for flakiness.
