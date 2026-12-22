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

## Instructor: autosave

The workspace templates (coder-deployment, `workspace-templates/_shared/main.tf`) start `autosave.sh` for `/home/coder` every time a workspace starts, so work is captured from the very start. `submit` also starts it if it isn't running.

## For instructors: course concepts check

Every push runs a "Check for concepts beyond CSC 124" step before compiling. It lists any line that uses something the course doesn't teach (try/catch, TryParse, out/ref, Dictionary, LINQ, lambdas, `var`, `??`/`?.`, switch expressions, records/interfaces/inheritance, Python syntax, and similar), ignoring comments and string text. Results appear in the run summary on the repository's Actions tab, and students see them too. The step never fails the run.

A flag is a reason to ask the student to explain that line, not proof of AI use. To change what's flagged, edit the `PATTERNS` list in `submit.sh`.

## For instructors: grading check (`grading/Get-Submissions.ps1`)

Downloads every student's repository for one assignment and writes a summary you can scan before grading. Run it in PowerShell from this folder, signed in to gh as TGoetzUTF:

```powershell
.\grading\Get-Submissions.ps1 -Assignment week6 -Org CSC124-OL1A-SP27
```

It finds repositories in the class org and ones still in a student's own account (submitted before they joined), clones or updates them under `~\csc124-grading\<assignment>\repos\`, and writes `summary.csv` with, for each student:

- number of submissions and autosaves, and the first and last commit times
- the biggest single jump in lines (and when), which is how a paste shows up
- whether the `Spec:` line is this term's code, whether a `namespace` was added, and any hit on the assignment's hidden canary word
- the notes the student typed at each submit

Add `-JPlagJar C:\path\to\jplag.jar` to also run [JPlag](https://github.com/jplag/JPlag/releases) (needs Java 25 for current JPlag). The starter file is used as base code, so starter lines don't count as matches. Open the report at https://jplag.github.io/JPlag/; it's read in your browser and not uploaded. `-SkipDownload` reruns the checks without fetching again; `-Term` changes the expected spec code (default `SP27`).

Assignment names: `week1-setup`, `week1` … `week6`, `final-project`. The canary words come from the AI integrity guide (csc124-course, `instructor/`).
