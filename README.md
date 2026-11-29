# CSC 124 Tools

Helper scripts for CSC 124 (Principles of Computer Science) at Toccoa Falls College.

## Submitting an assignment

In your class Coder workspace, open the Terminal in your assignment folder and type:

```bash
submit
```

Answer the questions it asks (a one-time GitHub browser sign-in the first time, and the assignment name). It creates your private GitHub repository, uploads your code, gives your instructor access, and prints the link to submit in Canvas. Run it again any time you change your code — the link stays the same.

If `submit` says "command not found" (older workspace), restart your workspace from the Coder dashboard, or run the full version:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/TGoetzUTF/csc124-tools/main/submit.sh)
```

## Class sessions (for instructors)

`submit.sh` picks which GitHub organization to create repositories in from [`sessions.json`](sessions.json). Each entry is one class session, with its org and the dates (`YYYY-MM-DD`, both days included) it is open:

```json
{
  "sessions": [
    { "org": "CSC124-OL1B-FA26", "start": "2026-10-19", "end": "2026-12-18" }
  ]
}
```

The submitter uses the session whose dates include today. For a new term, add an entry and push it to `main`; `submit.sh` does not need to change. If no session covers today, students see a message telling them to contact their instructor.
