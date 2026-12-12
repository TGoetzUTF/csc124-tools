# CSC 124 Tools

Helper scripts for CSC 124 (Principles of Computer Science) at the University of Toccoa Falls.

## Submitting an assignment

In your class Coder workspace, open the Terminal in your assignment folder and type:

```bash
submit
```

Answer the questions it asks (a one-time GitHub browser sign-in the first time, and a short note about what you got working). It checks that your code compiles, creates your private GitHub repository, uploads your code, and prints the link to submit in Courses. Run it again any time you change your code — the link stays the same.

**Can't find the class invitation email?** You don't need it. `submit` shows you a direct link (`https://github.com/orgs/<class>/invitation`) to accept it. If you haven't been invited yet, `submit` saves your work to your own GitHub account and gives your instructor access; once you've joined the class, the next `submit` moves it into the class automatically and your link keeps working.

**Autosave.** After your first submit, your assignment folder is saved as a snapshot every couple of minutes while you work. Snapshots stay in your workspace and are uploaded with your next submit.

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

## Instructor: keeping the class org in sync

`instructor/sync-class.sh` (run on your own computer, after `gh auth refresh -s admin:org`):

- accepts repo-access requests from students who submitted before joining the org, and invites them to the org **by GitHub username** (no school email needed);
- optionally invites every username in a roster file: `bash instructor/sync-class.sh CSC124-OL1A-SP27 roster.txt`;
- re-sends invitations that expired (GitHub expires them after 7 days);
- lists who is still pending.

## Instructor: starting autosave when a workspace starts

`submit` starts autosave after a student's first submission. To capture work from the very start, add this to each weekly template's `startup_script`, after the starter files are written (use that week's folder):

```bash
curl -fsSL https://raw.githubusercontent.com/TGoetzUTF/csc124-tools/main/autosave.sh -o "$HOME/.csc124-autosave.sh" \
  && setsid nohup bash "$HOME/.csc124-autosave.sh" "$HOME/<week folder>" >/tmp/csc124-autosave.log 2>&1 < /dev/null &
```

## For instructors: course concepts check

Every push runs a "Check for concepts beyond CSC 124" step before compiling. It lists any line that uses something the course doesn't teach (try/catch, TryParse, out/ref, Dictionary, LINQ, lambdas, `var`, `??`/`?.`, switch expressions, records/interfaces/inheritance, Python syntax, and similar), ignoring comments and string text. Results appear in the run summary on the repository's Actions tab, and students see them too. The step never fails the run.

A flag is a reason to ask the student to explain that line, not proof of AI use. To change what's flagged, edit the `PATTERNS` list in `submit.sh`.
