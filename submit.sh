#!/usr/bin/env bash
#
# CSC 124 assignment submitter — University of Toccoa Falls
# Students run this from their assignment folder in their Coder workspace:
#
#   bash <(curl -fsSL https://raw.githubusercontent.com/TGoetzUTF/csc124-tools/main/submit.sh)
#
# It is safe to run as many times as you want.

set -u

# The class GitHub organization is looked up by today's date from
# sessions.json in this repo (see step 2.5). Edit that file each term.
TOOLS_REPO="TGoetzUTF/csc124-tools"
INSTRUCTOR_GH="TGoetzUTF"

say()  { printf '\n\033[1;36m%s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m  ✓ %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m  ! %s\033[0m\n' "$*"; }
fail() { printf '\n\033[1;31m  ✗ %s\033[0m\n' "$*"; exit 1; }

# Fetch a file from this tools repo (uses the student's GitHub sign-in, no curl needed).
tools_file() {
  gh api "repos/$TOOLS_REPO/contents/$1" -H "Accept: application/vnd.github.raw+json" 2>/dev/null
}

# Pause the background autosave while we work on the repo, so the two never
# touch git at the same time. Removed automatically when this script exits.
PAUSE_FILE="$HOME/.csc124-autosave.pause"
touch "$PAUSE_FILE"
trap 'rm -f "$PAUSE_FILE"' EXIT

say "CSC 124 Assignment Submitter"

# ── 0. Make sure we're in a folder with C# code ──────────────────────
has_code() {
  [ -n "$(find . -maxdepth 2 \( -name '*.cs' -o -name '*.csproj' \) \
            -not -path '*/.*' -not -path '*/bin/*' -not -path '*/obj/*' 2>/dev/null | head -1)" ]
}
if ! has_code; then
  mapfile -t found < <(find "$HOME" -maxdepth 3 -name '*.cs' \
      -not -path '*/.*' -not -path '*/bin/*' -not -path '*/obj/*' -printf '%h\n' 2>/dev/null | sort -u)
  if [ "${#found[@]}" -eq 1 ]; then
    echo "  There are no C# files in $(pwd)."
    read -rp "  Submit the code in ${found[0]} instead? (Y/n) " ans
    case "$ans" in
      [nN]*) fail "Not submitted. Use cd to go to your assignment folder, then run submit again." ;;
      *) cd "${found[0]}" || fail "Could not open ${found[0]}." ;;
    esac
  elif [ "${#found[@]}" -gt 1 ]; then
    echo "  There are no C# files in $(pwd). I found C# files in these folders:"
    printf '    %s\n' "${found[@]}"
    fail "Use cd to go to the folder for this assignment (for example: cd ${found[0]}), then run submit again."
  else
    fail "No C# files found. Make sure your .cs file is saved, then run submit again from its folder."
  fi
fi
echo "  Folder being submitted: $(pwd)"

# ── 1. Make sure git knows who you are ───────────────────────────────
if [ -z "$(git config --global user.name || true)" ]; then
  read -rp "  Your full name (for your commits): " gitname
  [ -n "$gitname" ] || fail "A name is required."
  git config --global user.name "$gitname"
fi
if [ -z "$(git config --global user.email || true)" ]; then
  read -rp "  Your school email address: " gitemail
  [ -n "$gitemail" ] || fail "An email is required."
  git config --global user.email "$gitemail"
fi
ok "Committing as: $(git config --global user.name) <$(git config --global user.email)>"

# ── 2. Make sure you are signed in to GitHub ─────────────────────────
if ! gh auth status >/dev/null 2>&1; then
  say "You need to sign in to GitHub (one time only)."
  echo "  A one-time code will appear below. Open the link in a new browser"
  echo "  tab, sign in to GitHub, and type in the code."
  # Newer gh versions print an expiring-token tip and try to copy the code to a
  # clipboard the workspace doesn't have ("Failed to copy..."). Turn both off
  # where this gh supports the flags, so older versions still work.
  login_flags=(--web --git-protocol https)
  login_help=$(gh auth login --help 2>&1 || true)
  grep -q -- '--clipboard' <<<"$login_help" && login_flags+=(--clipboard=false)
  grep -q -- '--expiring' <<<"$login_help" && login_flags+=(--expiring=false)
  gh auth login "${login_flags[@]}" || fail "GitHub sign-in did not finish. Run the submitter again."
fi
gh auth setup-git >/dev/null 2>&1
me=$(gh api user -q .login)
ok "Signed in to GitHub as: $me"

# ── 2.5 Which class session is running today? ────────────────────────
# sessions.json lists each class org with a start and end date (YYYY-MM-DD).
# gh's built-in jq reads it, so students don't need jq or python installed.
today=$(date '+%Y-%m-%d')
ORG=$(gh api "repos/$TOOLS_REPO/contents/sessions.json" \
        -H "Accept: application/vnd.github.raw+json" \
        --jq "[.sessions[] | select(.start <= \"$today\" and \"$today\" <= .end) | .org] | first // empty" 2>/dev/null) \
  || ORG=""   # on an HTTP error gh prints the error body to stdout, so discard it
[ -n "$ORG" ] || fail "No class session is open for today ($today). Ask your instructor for help and include this screen."
ok "Class: $ORG"

# ── 2.6 Are you in the class organization? ───────────────────────────
# Students often never see the invitation email (wrong inbox, spam, or it
# expired after 7 days). The invitation can be accepted without the email,
# so handle it here instead of failing later.
membership() {
  local s
  s=$(gh api "user/memberships/orgs/$ORG" --jq .state 2>/dev/null) || s="none"
  [ -n "$s" ] || s="none"
  printf '%s' "$s"
}
state=$(membership)
if [ "$state" = "pending" ]; then
  # Try to accept automatically. If GitHub doesn't allow that with this
  # sign-in, fall back to the direct link below.
  gh api --method PATCH "user/memberships/orgs/$ORG" -f state=active >/dev/null 2>&1 && sleep 2
  state=$(membership)
fi
tries=0
while [ "$state" = "pending" ] && [ "$tries" -lt 3 ]; do
  say "You've been invited to the class on GitHub. You just need to accept."
  echo "  You don't need the invitation email. Open this link, sign in if asked,"
  echo "  and click the green Join button:"
  printf '\n    \033[1;33mhttps://github.com/orgs/%s/invitation\033[0m\n\n' "$ORG"
  read -rp "  Press Enter after you've clicked Join... " _
  state=$(membership)
  tries=$((tries + 1))
done

if [ "$state" = "active" ]; then
  ok "You're a member of $ORG."
  OWNER="$ORG"
else
  warn "You're not in the class organization on GitHub yet."
  echo "    That's OK. Your work will be saved to your own GitHub account for now,"
  echo "    and your instructor will get access to it. Once you've joined the class,"
  echo "    the next submit moves it into the class automatically, and your link"
  echo "    keeps working."
  OWNER="$me"
fi

# ── 3. Which assignment is this? ─────────────────────────────────────
# The workspace template writes its name to ~/.csc124-assignment on startup,
# so we can detect the assignment automatically. Fall back to asking.
assignment=""
if [ -f "$HOME/.csc124-assignment" ]; then
  assignment=$(tr '[:upper:]' '[:lower:]' < "$HOME/.csc124-assignment" | sed 's/^csc124-//' | tr -cd 'a-z0-9-')
fi
if [ -z "$assignment" ] || [ "$assignment" = "csharp" ]; then
  read -rp "  Assignment name (e.g. week2): " raw
  assignment=$(printf '%s' "$raw" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9-')
fi
[ -n "$assignment" ] || fail "Assignment name is required (letters and numbers only, e.g. week2)."
ok "Assignment: $assignment"
# Same repo name in the org and in a personal account, so a move keeps the name:
# csc124-week2-<you>
reponame="csc124-${assignment}-${me}"

# ── 3.2 Keep build output and hidden settings folders out of the repo ─
if [ ! -f .gitignore ]; then
  cat > .gitignore <<'IGNORE'
# Build output
bin/
obj/
# Hidden folders and files (editor settings, caches), except the ones we need
/.*
!/.gitignore
!/.github/
IGNORE
fi

# ── 3.4 Which file is the program? ───────────────────────────────────
# Same rules as the GitHub check below: a .csproj project if there is one,
# otherwise Program.cs, otherwise the file with Main, otherwise the first .cs file.
cs_files() {
  find . -maxdepth 2 -name '*.cs' -not -path '*/.*' -not -path '*/bin/*' -not -path '*/obj/*' 2>/dev/null | sort
}
proj=$(find . -maxdepth 2 -name '*.csproj' -not -path '*/.*' 2>/dev/null | head -1)
if [ -n "$proj" ]; then
  build_target="$proj"
else
  build_target=""
  [ -f Program.cs ] && build_target="./Program.cs"
  if [ -z "$build_target" ]; then
    build_target=$(cs_files | xargs -r grep -l -E 'static (async [A-Za-z<>]+|void|int) Main' 2>/dev/null | head -1)
  fi
  [ -n "$build_target" ] || build_target=$(cs_files | head -1)
  if [ "$(cs_files | wc -l)" -gt 1 ]; then
    warn "Your code is in more than one .cs file. Only $build_target will run."
    echo "    Put all of your classes in that one file, below Main, so they're included."
  fi
fi

# ── 3.5 Does it compile? ─────────────────────────────────────────────
if command -v dotnet >/dev/null 2>&1; then
  say "Checking that your code compiles (this can take up to a minute)..."
  if build_out=$(DOTNET_NOLOGO=1 DOTNET_CLI_TELEMETRY_OPTOUT=1 timeout 180 dotnet build "$build_target" 2>&1); then
    ok "Your code compiles."
  else
    echo
    printf '%s\n' "$build_out" | grep -E ' error ' | sed 's/^/    /' | head -10
    echo
    warn "Your code doesn't compile (errors above)."
    read -rp "  Submit anyway? (y/N) " ans
    case "$ans" in
      [yY]*) warn "Submitting code that doesn't compile." ;;
      *) fail "Not submitted. Fix the errors above, save, and run submit again." ;;
    esac
  fi
fi

# ── 3.6 Add the auto-run GitHub Action ───────────────────────────────
# Every push to GitHub will compile and run the student's code and show a
# green check (ran) or red X (didn't compile / crashed) on the commit. It also
# lists any code that uses things CSC 124 doesn't teach, for the instructor
# to ask about.
# Written fresh every submit so the latest version always ships.
mkdir -p .github/workflows
cat > .github/workflows/run-code.yml <<'RUNYML'
name: Run My Code

on:
  push:
  workflow_dispatch:

jobs:
  run:
    runs-on: ubuntu-latest
    container: mcr.microsoft.com/dotnet/sdk:10.0
    timeout-minutes: 10
    steps:
      - name: Get the code
        uses: actions/checkout@v5

      - name: Check for concepts beyond CSC 124
        shell: bash
        continue-on-error: true
        run: |
          set +e +o pipefail
          # Lists code that uses things CSC 124 doesn't teach. Comments (// and /* */)
          # and the text inside strings are ignored, so "Please try again" won't be flagged.
          found=0
          report=""
          while IFS= read -r f; do
            # Blank out string text, // comments and /* */ comments (keeping line
            # numbers), so prose such as Explain Your Code answers isn't flagged.
            clean=$(sed -e 's/"[^"]*"/""/g' -e 's#//.*$##' "$f" \
                    | perl -0777 -pe 's{/\*.*?\*/}{"\n" x ($& =~ tr/\n//)}gse')
            while IFS='|' read -r label regex; do
              [ -n "$label" ] || continue
              hits=$(printf '%s\n' "$clean" | grep -nE "$regex" | head -5)
              if [ -n "$hits" ]; then
                found=1
                report="$report"$'\n'"**$label** in \`$f\`"$'\n''```'$'\n'"$hits"$'\n''```'
              fi
            done <<'PATTERNS'
          try / catch / throw|\b(try|catch|throw|finally)\b
          TryParse or Parse|TryParse|\b(int|double|decimal)\.Parse\b
          out / ref parameters|\b(out|ref)[[:space:]]+[A-Za-z_]
          Dictionary or other collections|\b(Dictionary|HashSet|Queue|Stack|SortedList|LinkedList)<
          LINQ or other methods not taught|System\.Linq|\.(Where|Select|Any|All|First|FirstOrDefault|Last|OrderBy|OrderByDescending|Sum|Max|Min|Average|ToList|ToArray|Find|FindIndex|Exists|RemoveAll|Count|Distinct|GroupBy)\(
          Lambda / arrow (=>)|=>
          var|\bvar\b
          Null operators (?. or ??)|\?\.|\?\?
          String helpers not taught|string\.(Join|Format|IsNullOrEmpty|Concat)\b|StringBuilder
          Switch expression|[A-Za-z_)][[:space:]]+switch[[:space:]]*(\{|$)
          Advanced type features|\b(record|struct|interface|enum|abstract|virtual|override|sealed|delegate|event|async|await)\b
          Other C# features not taught|\b(goto|yield|nameof|params|const|readonly|is not|unsafe)\b
          Python syntax|^[[:space:]]*(def|elif|import)[[:space:]]|\bprint\(|\binput\(|\bTrue\b|\bFalse\b|\bNone\b
          PATTERNS
          done < <(find . -name '*.cs' -not -path '*/obj/*' -not -path '*/bin/*' | sort)

          {
            echo ""
            echo "## Course Concepts Check"
            if [ "$found" -eq 1 ]; then
              echo "⚠️ This code uses things CSC 124 doesn't teach. Be ready to explain each one in your own words."
              echo "$report"
            else
              echo "✅ Only course concepts found."
            fi
          } >> "$GITHUB_STEP_SUMMARY"

      - name: Compile and run the program
        run: |
          export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
          echo "## CSC 124 — Automated Run" >> "$GITHUB_STEP_SUMMARY"

          cs_files() {
            find . -maxdepth 2 -name '*.cs' -not -path '*/.*' -not -path '*/bin/*' -not -path '*/obj/*' | sort
          }
          # A .csproj project if there is one, otherwise Program.cs, otherwise
          # the file with Main, otherwise the first .cs file (.NET 10 file-based app)
          proj=$(find . -name '*.csproj' | head -1)
          if [ -n "$proj" ]; then
            target="--project $(dirname "$proj")"
          else
            csfile=""
            [ -f Program.cs ] && csfile="./Program.cs"
            [ -n "$csfile" ] || csfile=$(cs_files | xargs -r grep -l -E 'static (async [A-Za-z<>]+|void|int) Main' 2>/dev/null | head -1)
            [ -n "$csfile" ] || csfile=$(cs_files | head -1)
            [ -n "$csfile" ] || { echo "❌ No C# files found in this repository." | tee -a "$GITHUB_STEP_SUMMARY"; exit 1; }
            target="$csfile"
            if [ "$(cs_files | wc -l)" -gt 1 ]; then
              echo "⚠️ More than one .cs file and no .csproj: only \`$csfile\` was run." >> "$GITHUB_STEP_SUMMARY"
            fi
          fi
          echo "Running: \`dotnet run $target\`" >> "$GITHUB_STEP_SUMMARY"

          # Feed dummy input so programs that read input don't crash; cap at 60s.
          if timeout 60s bash -c "yes 0 | dotnet run $target" > output.txt 2>&1; then
            status="✅ Your program compiled and ran successfully."
            rc=0
          else
            rc=$?
            if [ "$rc" -eq 124 ]; then
              status="⚠️ Your program ran but did not finish within 60 seconds."
            else
              status="❌ Your program did not compile, or it crashed while running."
            fi
          fi

          echo "$status"
          {
            echo ""
            echo "$status"
            echo ""
            echo "<details><summary>Program output</summary>"
            echo ""
            echo '```'
            head -c 20000 output.txt
            echo '```'
            echo "</details>"
          } >> "$GITHUB_STEP_SUMMARY"

          # Red X only for a real compile error / crash; a timeout is a soft warning.
          [ "$rc" -eq 0 ] || [ "$rc" -eq 124 ]
RUNYML

# ── 4. Connect to the GitHub repo and sync with its history ──────────
if [ ! -d .git ]; then
  git init -q -b main 2>/dev/null || { git init -q; git branch -M main 2>/dev/null || true; }
fi

# Joined the class since an earlier submission went to your own account?
# Move that repo into the class org. GitHub redirects the old link, so the
# link already in Courses keeps working.
if [ "$OWNER" = "$ORG" ] \
   && ! gh repo view "$ORG/$reponame" >/dev/null 2>&1 \
   && gh repo view "$me/$reponame" >/dev/null 2>&1; then
  say "Moving your earlier submission into the class organization..."
  if gh api --method POST "repos/$me/$reponame/transfer" -f new_owner="$ORG" >/dev/null 2>&1; then
    for _ in $(seq 1 15); do
      gh repo view "$ORG/$reponame" >/dev/null 2>&1 && break
      sleep 2
    done
  fi
  if gh repo view "$ORG/$reponame" >/dev/null 2>&1; then
    ok "Moved to $ORG/$reponame."
  else
    warn "Couldn't move it yet. Submitting to your own account again; your instructor still has access."
    OWNER="$me"
  fi
fi

remote_url="https://github.com/$OWNER/$reponame.git"
if git remote get-url origin >/dev/null 2>&1; then
  git remote set-url origin "$remote_url"
else
  git remote add origin "$remote_url"
fi

# If the repo already exists on GitHub, make sure this submission builds on
# its history so the push fast-forwards. If this workspace already contains
# that history (the normal case), keep every local commit, including
# autosaves. Only re-base onto GitHub's copy for a brand-new or rebuilt
# workspace (prevents the "fetch first" / unrelated-history rejection).
repo_exists=no
if gh repo view "$OWNER/$reponame" >/dev/null 2>&1; then
  repo_exists=yes
  if git fetch -q origin main 2>/dev/null; then
    if git rev-parse -q --verify HEAD >/dev/null 2>&1 \
       && git merge-base --is-ancestor origin/main HEAD 2>/dev/null; then
      :   # local work already includes everything on GitHub
    else
      git reset -q --mixed origin/main
    fi
  fi
fi

# ── 5. Save your work and push ───────────────────────────────────────
git add -A
if git diff --cached --quiet 2>/dev/null && git rev-parse HEAD >/dev/null 2>&1; then
  ok "No new changes since your last save."
else
  echo
  read -rp "  In a few words, what did you get working since last time? (Enter to skip): " note
  msg="Submission: $reponame ($(date '+%Y-%m-%d %H:%M'))"
  [ -n "${note:-}" ] && msg="$msg - $note"
  git commit -q -m "$msg" || fail "Nothing to commit. Are your files in this folder? (run: ls)"
  ok "Work saved as a commit."
fi

# Create the repo the first time, then push.
if [ "$repo_exists" = no ]; then
  gh repo create "$OWNER/$reponame" --private >/dev/null 2>&1 \
    || fail "Could not create the repository $OWNER/$reponame. Ask your instructor for help and include this screen."
fi
git push -q -u origin main 2>/dev/null || fail "Push failed. Ask your instructor for help and include this screen."
ok "Your code is on GitHub (private repository: $OWNER/$reponame)."

# Not in the class org yet: give the instructor access to the personal repo.
# The access request also tells the instructor your GitHub username, so the
# class invitation can be sent to it.
if [ "$OWNER" = "$me" ]; then
  gh api --method PUT "repos/$me/$reponame/collaborators/$INSTRUCTOR_GH" -f permission=push >/dev/null 2>&1 \
    && ok "Your instructor ($INSTRUCTOR_GH) has been given access." \
    || warn "Couldn't give your instructor access automatically. Email your instructor your GitHub username: $me"
fi

# ── 5.5 Keep autosave running for this folder ────────────────────────
# Saves a snapshot of this folder every couple of minutes while you work.
# The snapshots stay in your workspace until your next submit.
autosave="$HOME/.csc124-autosave.sh"
if tools_file autosave.sh > "$autosave.tmp" && [ -s "$autosave.tmp" ]; then
  mv "$autosave.tmp" "$autosave"
else
  rm -f "$autosave.tmp"
fi
if [ -f "$autosave" ]; then
  running_dir=$(cat "$HOME/.csc124-autosave-dir" 2>/dev/null || true)
  running_pid=$(cat "$HOME/.csc124-autosave.pid" 2>/dev/null || true)
  if [ "$running_dir" != "$(pwd)" ] || [ -z "$running_pid" ] || ! kill -0 "$running_pid" 2>/dev/null; then
    setsid nohup bash "$autosave" "$(pwd)" >/tmp/csc124-autosave.log 2>&1 < /dev/null &
  fi
fi

# ── 6. Your submission link ──────────────────────────────────────────
say "DONE! Submit this link in Courses:"
printf '\n  \033[1;33mhttps://github.com/%s/%s\033[0m\n\n' "$OWNER" "$reponame"
if [ "$OWNER" = "$me" ]; then
  echo "  (This link will keep working after your work moves into the class.)"
  echo
fi
